"""Loopback-only learning sync drill. Uses real HTTP, SQLite, fake accounts and no external services."""
from __future__ import annotations

import argparse
import collections
import concurrent.futures
import http.client
import json
import math
import resource
import shutil
import sys
import tempfile
import threading
import time
from contextlib import closing
from pathlib import Path

from server.auth.db import open_connection, verify_sqlite_integrity
from server.auth.server import LingferAuthHTTPServer
from server.auth.tests.synthetic import login, position, synthetic_service


def p95(samples):
    values = sorted(samples)
    return round(values[math.ceil(len(values) * 0.95) - 1] * 1000, 2) if values else None


class Client:
    def __init__(self, httpd, index):
        payload = login(httpd.auth_service, index)
        self.owner = payload["user"]["id"]
        self.index, self.revision, self.cursor = index, 0, ""
        self.connection = http.client.HTTPConnection(*httpd.server_address, timeout=10)
        self.headers = {"Content-Type": "application/json", "X-Lingfer-Sync": "1",
                        "Authorization": "Bearer " + payload["session"]["access_token"]}
        result, _ = self.call("enable", {"generation": None, "examples": False, "positions": True})
        self.epoch = result["generation"]

    def call(self, route, body=None):
        encoded = None if body is None else json.dumps(body, separators=(",", ":")).encode()
        self.connection.request("GET" if body is None else "POST", "/v1/sync/" + route, encoded, self.headers)
        response = self.connection.getresponse()
        content = response.read()
        if response.status != 200:
            raise RuntimeError("status_%d" % response.status)
        result = json.loads(content)
        if result["user_id"] != self.owner or result["protocol"] != 1:
            raise AssertionError("wrong_owner")
        return result, len(content)

    def next_write(self):
        op = position(self.index, paragraph=self.revision % 130, base=self.revision)
        return {"generation": self.epoch, "operations": [op]}

    def write(self, body):
        reply, size = self.call("push", body)
        ack, = reply["outcomes"]
        if ack["op_id"] != body["operations"][0]["op_id"]:
            raise AssertionError("wrong_receipt")
        if ack["status"] == "conflict":
            raise RuntimeError("conflict")
        if ack["status"] != "applied" or ack["revision"] != self.revision + 1:
            raise AssertionError("wrong_revision")
        self.revision += 1
        return size

    def read(self):
        reply, size = self.call("pull?generation=%s&cursor=%s" % (self.epoch, self.cursor))
        if reply["more"] or reply["generation"] != self.epoch:
            raise AssertionError("wrong_epoch")
        for change in reply["changes"]:
            if (change["key"] != "file:%064x" % self.index or change["revision"] != self.revision
                    or change["payload"]["paragraph"] != (self.revision - 1) % 130):
                raise AssertionError("wrong_object")
        if reply["cursor"] != "%s.%s" % (self.epoch, self.revision):
            raise AssertionError("missed_update")
        self.cursor = reply["cursor"]
        return size

    def reconcile(self):
        reply, _ = self.call("pull?generation=" + self.epoch)
        return int(len(reply["changes"]) != 1 or reply["changes"][0]["revision"] != self.revision
                   or reply["changes"][0]["key"] != "file:%064x" % self.index)


def steady(root: Path, count: int, seconds: int):
    service = synthetic_service(root)
    db = service.config.db_path
    wal = Path(str(db) + "-wal")
    started = threading.Event()
    clients, timings, lock_waits, errors = [], [], [], []
    with LingferAuthHTTPServer(("127.0.0.1", 0), service) as httpd, closing(open_connection(db)) as anchor:
        server = threading.Thread(target=httpd.serve_forever, daemon=True)
        server.start()
        try:
            for index in range(count):
                client = Client(httpd, index)
                client.write(client.next_write())
                client.read()
                clients.append(client)
            anchor.execute("PRAGMA wal_checkpoint(TRUNCATE)")
            before = db.stat().st_size
            httpd.learning.lock_observer = lock_waits.append

            def worker(client):
                started.wait()
                slot = start + client.index / count
                pending = None
                write = client.index % 2 == 0
                while slot < end:
                    wait = slot - time.monotonic()
                    if wait > 0:
                        time.sleep(wait)
                    if time.monotonic() >= end:
                        break
                    t = time.monotonic()
                    try:
                        if write:
                            pending = pending or client.next_write()
                            size = client.write(pending)
                            pending = None
                        else:
                            size = client.read()
                        timings.append((write, time.monotonic() - t, size))
                        write = not write
                    except (OSError, http.client.HTTPException, RuntimeError, AssertionError, ValueError) as exc:
                        errors.append(str(exc) if isinstance(exc, (RuntimeError, AssertionError)) else type(exc).__name__)
                        client.connection.close()
                    slot = max(slot + 1, time.monotonic())

            with concurrent.futures.ThreadPoolExecutor(count) as pool:
                jobs = [pool.submit(worker, client) for client in clients]
                start, cpu = time.monotonic(), time.process_time()
                end = start + seconds
                peak_wal, last = 0, start
                started.set()
                while time.monotonic() < end:
                    if wal.exists():
                        peak_wal = max(peak_wal, wal.stat().st_size)
                    if time.monotonic() - last >= 60:
                        last = time.monotonic()
                        print("steady", count, int(last - start), "seconds", len(timings), "ok", len(errors), "errors", flush=True)
                    time.sleep(min(0.2, max(0, end - time.monotonic())))
                for job in jobs:
                    job.result()
                duration = time.monotonic() - start
                cpu_used = time.process_time() - cpu
            differences = sum(client.reconcile() for client in clients)
            for c in clients:
                count_on_disk = anchor.execute("SELECT count(*) FROM sync_receipts WHERE user_id=?", (c.owner,)).fetchone()[0]
                differences += int(count_on_disk != c.revision)
            anchor.execute("PRAGMA wal_checkpoint(TRUNCATE)")
            after = db.stat().st_size
            if not verify_sqlite_integrity(db):
                raise AssertionError("Integrity check failed")
            rss = resource.getrusage(resource.RUSAGE_SELF).ru_maxrss
            return dict(clients=count, duration_s=round(duration, 2), success=len(timings),
                        read_p95_ms=p95([t for w, t, _ in timings if not w]),
                        write_p95_ms=p95([t for w, t, _ in timings if w]),
                        lock_p95_ms=p95(lock_waits), lock_max_ms=round(max(lock_waits, default=0) * 1000, 2),
                        success_per_s=round(len(timings) / duration, 3), errors=dict(collections.Counter(errors)),
                        discrepancies=differences, process_cpu_pct=round(100 * cpu_used / duration, 2),
                        rss_high_water_bytes=rss * (1 if sys.platform == "darwin" else 1024),
                        peak_wal_bytes=peak_wal, db_start_bytes=before, db_end_bytes=after,
                        response_body_bytes=sum(n for _, _, n in timings))
        finally:
            for client in clients:
                client.connection.close()
            httpd.shutdown()
            server.join()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--seconds", type=int, default=600)
    parser.add_argument("--clients", nargs="+", type=int, default=[5, 20, 50])
    args = parser.parse_args()
    if not 1 <= args.seconds <= 1800 or not all(1 <= n <= 50 for n in args.clients):
        parser.error("Choose 1-1800 seconds and 1-50 loopback clients")
    ok = True
    for count in args.clients:
        with tempfile.TemporaryDirectory() as tmp:
            if shutil.disk_usage(tmp).free < 200 * 1024 * 1024:
                raise RuntimeError("Insufficient temporary space")
            result = steady(Path(tmp), count, args.seconds)
            print(json.dumps(result, sort_keys=True), flush=True)
            ok &= (not result["errors"] and not result["discrepancies"]
                   and result["success"] >= count * args.seconds * .995
                   and result["read_p95_ms"] < 1000 and result["write_p95_ms"] < 1000)
    return 0 if ok else 1


if __name__ == "__main__":
    raise SystemExit(main())
