"""Measure real pilot tables, full pulls, replays and offline restore on synthetic databases only."""
from __future__ import annotations

import argparse
import json
import math
import os
import shutil
import sqlite3
import statistics
import subprocess
import tempfile
import threading
import time
from contextlib import closing
from pathlib import Path

from server.auth.db import backup_database, open_connection, open_existing, verify_sqlite_integrity
from server.auth.erasures import ledger_path, restore_database
from server.auth.learning_sync import LearningSync
from server.auth.sync_rules import MAX_BATCH, canonical
from server.auth.tests.synthetic import example, lemma, login, position, synthetic_service, word

MIB = 1024 * 1024
SNAPSHOT = Path(__file__).with_name("snapshot.mjs")


def summary(samples):
    return {"n": len(samples), "mean": int(statistics.mean(samples)),
            "median": int(statistics.median(samples)), "p95": sorted(samples)[math.ceil(.95 * len(samples)) - 1]}


def space(conn):
    return (conn.execute("PRAGMA page_size").fetchone()[0]
            * conn.execute("PRAGMA page_count").fetchone()[0])


def run_chunks(sync, token, epoch, records):
    batch = []
    for record in records:
        batch.append(record)
        if len(batch) == MAX_BATCH:
            send(sync, token, epoch, batch)
            batch = []
    if batch:
        send(sync, token, epoch, batch)


def send(sync, token, epoch, batch):
    outcomes = sync.request("POST", "push", token, {"generation": epoch, "operations": batch})["outcomes"]
    if len(outcomes) != len(batch) or any(r["status"] != "applied" or r["replayed"] for r in outcomes):
        raise AssertionError("Unexpected operation result")


def synthetic_records(words, examples):
    for i in range(words):
        name = lemma(i)
        yield word(name, answer=True, days=["2026-12-13", "2026-12-15", "2026-12-17"])
        if examples:
            yield example(name, paragraph=i)
    for i in range(30):
        yield position(i)


def seed(sync, index, words, examples):
    credentials = login(sync.auth, index)
    token = credentials["session"]["access_token"]
    epoch = sync.request("POST", "enable", token, {"generation": None, "examples": examples,
                                                    "positions": True})["generation"]
    run_chunks(sync, token, epoch, synthetic_records(words, examples))
    return token, epoch


def full_pull(sync, token, epoch, expected):
    started = time.monotonic()
    cursor = ""
    pages = total = count = seq = 0
    while True:
        response = sync.request("GET", "pull", token, {"generation": epoch, "cursor": cursor})
        cursor = response["cursor"]
        pages += 1
        total += len(canonical(response).encode())
        for obj in response["changes"]:
            if obj["sequence"] <= seq:
                raise AssertionError("Repeated or out-of-order pull")
            seq = obj["sequence"]
            count += 1
        if not response["more"]:
            break
    if count != expected:
        raise AssertionError("Missing objects")
    return dict(rows=count, pages=pages, body_bytes=total, seconds=round(time.monotonic() - started, 3))


def measure(directory: Path, samples: int, words: int, examples: bool):
    service = synthetic_service(directory)
    sync = LearningSync(service)
    sizes, monthly = [], []
    wal_peak = 0
    wal = Path(str(service.config.db_path) + "-wal")
    with closing(open_connection(service.config.db_path)) as conn:
        for i in range(samples):
            if shutil.disk_usage(directory).free < 300 * MIB:
                raise RuntimeError("Insufficient scratch space")
            before = space(conn)
            token, epoch = seed(sync, i, words, examples)
            seeded = space(conn)
            sizes.append(seeded - before)
            # 20 updated positions/day for 30 days, with receipts retained.
            run_chunks(sync, token, epoch, (position(0, j, j) for j in range(1, 601)))
            monthly.append(space(conn) - seeded)
            wal_peak = max(wal_peak, wal.stat().st_size)
        conn.execute("PRAGMA wal_checkpoint(TRUNCATE)")
        pull = full_pull(sync, token, epoch, words * (1 + int(examples)) + 30)
    return dict(words=words, examples=examples, bytes_per_account=summary(sizes),
                bytes_per_600_position_writes=summary(monthly), first_pull=pull, wal_sample_max=wal_peak)


def protect(mode, src, target, key):
    subprocess.run(["node", SNAPSHOT, mode, src, target, key], check=True, timeout=180)


def size_tree(root):
    unique = {}
    for path in root.rglob("*"):
        try:
            if path.is_file():
                info = path.stat()
                unique[info.st_dev, info.st_ino] = info.st_size
        except FileNotFoundError:
            continue
    return sum(unique.values())


def sample_drill(root, accounts, words):
    stop = threading.Event()
    peak = 0

    def sample():
        nonlocal peak
        while not stop.is_set():
            peak = max(peak, size_tree(root))
            stop.wait(.01)

    thread = threading.Thread(target=sample, daemon=True)
    thread.start()
    try:
        result = restore_drill(root, accounts, words)
        return dict(result, peak_sampled_bytes=max(peak, result["staged_bytes"]))
    finally:
        stop.set()
        thread.join()


def restore_drill(root: Path, accounts: int, words: int):
    service = synthetic_service(root / "live")
    db = service.config.db_path
    sync = LearningSync(service)
    with closing(open_connection(db)) as conn:
        for i in range(accounts):
            if i % 20 == 0 and shutil.disk_usage(root).free < 350 * MIB:
                raise RuntimeError("Insufficient scratch space")
            token, epoch = seed(sync, i, words, True)
        conn.execute("PRAGMA wal_checkpoint(TRUNCATE)")
        base_size = db.stat().st_size
    backup = root / "offline"
    backup.mkdir(mode=0o700)
    key = root / "independent-drill.key"
    key.touch(mode=0o600)
    key.write_bytes(os.urandom(32))
    start = time.monotonic()
    raw = root / "online.backup"
    backup_database(db, raw)
    protect("seal", raw, backup / "snapshot", key)
    raw.unlink()
    encrypted = backup / "snapshot"
    seal_s = time.monotonic() - start
    # Erase the last synthetic profile AFTER the backup and store its latest barrier.
    sync.request("DELETE", "cloud", token, {"generation": epoch, "confirm": True})
    barrier = root / "latest.backup"
    backup_database(ledger_path(db), barrier)
    protect("seal", barrier, backup / "ledger", key)
    barrier.unlink()
    restore_start = time.monotonic()
    protect("open", encrypted, raw, key)
    protect("open", backup / "ledger", barrier, key)
    restored = root / "isolated" / "restored.db"
    restore_database(raw, barrier, restored)
    restore_s = time.monotonic() - restore_start
    if not verify_sqlite_integrity(restored):
        raise AssertionError("Invalid restored database")
    with closing(open_existing(restored)) as conn:
        objects = conn.execute("SELECT COUNT(*) FROM sync_objects").fetchone()[0]
        sessions = conn.execute("SELECT COUNT(*) FROM sessions").fetchone()[0]
        if sessions or objects != (accounts - 1) * (words * 2 + 30):
            raise AssertionError("Unexpected contents after restore")
        if conn.execute("SELECT COUNT(*) FROM sync_spaces WHERE generation=?", (epoch,)).fetchone()[0]:
            raise AssertionError("Erased generation returned")
    return dict(accounts=accounts, words=words, db_bytes=base_size, encrypted_bytes=encrypted.stat().st_size,
                staged_bytes=size_tree(root), backup_s=round(seal_s, 3), restore_s=round(restore_s, 3),
                surviving_objects=objects, surviving_sessions=sessions, discrepancies=0)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--quick", action="store_true", help="tiny smoke test")
    parser.add_argument("--restore-only", action="store_true")
    args = parser.parse_args()
    print(json.dumps(dict(sqlite=sqlite3.sqlite_version, free_bytes=shutil.disk_usage(tempfile.gettempdir()).free)))
    sizes = [] if args.restore_only else [(1000, False), (1000, True), (5000, True)]
    for words, examples in sizes:
        with tempfile.TemporaryDirectory() as folder:
            print(json.dumps(measure(Path(folder), 2 if args.quick else 20, 10 if args.quick else words, examples)),
                  flush=True)
    # Count-only light profiles. Do not claim these are 1000 full 5000-word users.
    for accounts in ([3] if args.quick else [100, 1000]):
        with tempfile.TemporaryDirectory() as folder:
            print(json.dumps(sample_drill(Path(folder), accounts, 10)), flush=True)


if __name__ == "__main__":
    main()
