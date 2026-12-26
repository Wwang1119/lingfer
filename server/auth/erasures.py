"""Durable restore barrier kept separately from rolling account snapshots.

Only random user IDs, timestamps and replacement generations are retained.
The latest ledger must be preserved independently of an older backup.
"""
from __future__ import annotations

import os
import tempfile
import uuid
from contextlib import closing
from pathlib import Path

from .db import (
    backup_database, ensure_restricted_db_path, immediate_transaction,
    open_connection, open_existing, publish_snapshot, run_migrations,
)


def ledger_path(db: Path) -> Path:
    return db.with_name(db.name + ".erasures.sqlite3")


def _binding(conn):
    return conn.execute("SELECT ledger_id, last_event FROM restore_metadata WHERE singleton=1").fetchone()


def _identity(ledger):
    row = ledger.execute("SELECT ledger_id FROM identity WHERE singleton=1").fetchone()
    if not row or not row[0]:
        raise ValueError("Erasure ledger is missing an identity")
    return row[0]


def _ledger_head(ledger, binding):
    if _identity(ledger) != binding[0]:
        raise ValueError("Erasure ledger belongs to another database")
    head = ledger.execute("SELECT COALESCE(MAX(event), 0) FROM erasures").fetchone()[0]
    if head < binding[1]:
        raise ValueError("Erasure ledger predates this snapshot")
    return head


def _apply(conn, user_id, generation, created_at):
    if generation is None:
        conn.execute("""DELETE FROM email_challenges WHERE email_hmac IN
                         (SELECT email_hmac FROM users WHERE id=?)""", (user_id,))
        conn.execute("DELETE FROM users WHERE id=?", (user_id,))
    else:
        conn.execute("DELETE FROM sync_spaces WHERE user_id=? AND generation<>?", (user_id, generation))
        conn.execute("""INSERT OR IGNORE INTO sync_spaces(user_id, generation, created_at)
                        SELECT id, ?, ? FROM users WHERE id=?""", (generation, created_at, user_id))


def _replay(conn, ledger):
    binding = _binding(conn)
    head = _ledger_head(ledger, binding)
    last = binding[1]
    for event, user, generation, created in ledger.execute(
        "SELECT event, user_id, generation, created_at FROM erasures WHERE event>? ORDER BY event",
        (last,),
    ):
        if event != last + 1:
            raise ValueError("Incomplete erasure ledger")
        _apply(conn, user, generation, created)
        last = event
    if last != head:
        raise ValueError("Inconsistent erasure ledger")
    if last != binding[1]:
        conn.execute("UPDATE restore_metadata SET last_event=? WHERE singleton=1", (last,))


def initialize_erasures(db: Path, *, restoring: bool = False) -> None:
    path = ledger_path(db)
    with closing(open_connection(db)) as conn, immediate_transaction(conn):
        binding = _binding(conn)
        if not binding:
            if restoring:
                raise ValueError("Snapshot lacks a restore identity")
            # A fresh, migrated installation has no prior ledger. If interrupted,
            # reuse only an initialized, empty journal from that first startup.
            with closing(open_connection(path)) as ledger, immediate_transaction(ledger):
                ledger.execute("""CREATE TABLE IF NOT EXISTS identity (
                    singleton INTEGER PRIMARY KEY CHECK(singleton=1), ledger_id TEXT NOT NULL)""")
                ledger.execute("""CREATE TABLE IF NOT EXISTS erasures (
                    event INTEGER PRIMARY KEY, user_id TEXT NOT NULL, generation TEXT, created_at INTEGER NOT NULL)""")
                if ledger.execute("SELECT 1 FROM erasures LIMIT 1").fetchone():
                    raise ValueError("Existing ledger requires a matching backup")
                ledger.execute("INSERT OR IGNORE INTO identity VALUES (1, ?)", (uuid.uuid4().hex,))
                conn.execute("INSERT INTO restore_metadata VALUES (1, ?, 0)", (_identity(ledger),))
        with closing(open_existing(path)) as ledger:
            _replay(conn, ledger)
        if restoring:
            # Credentials and single-use challenges in an older backup are stale.
            conn.execute("DELETE FROM sessions")
            conn.execute("DELETE FROM email_challenges")


def record_erasure(conn, db: Path, user_id: str, generation: str | None, now: int) -> None:
    """Called inside the primary write transaction. The restore barrier commits first."""
    path = ledger_path(db)
    if not path.is_file() or path.is_symlink():
        raise FileNotFoundError("Latest erasure ledger is required")
    with closing(open_connection(path)) as ledger:
        ledger.execute("PRAGMA synchronous=FULL")
        with immediate_transaction(ledger):
            binding = _binding(conn)
            if _ledger_head(ledger, binding) != binding[1]:
                raise ValueError("Restart to finish replaying pending erasures")
            event = ledger.execute(
                "INSERT INTO erasures(user_id, generation, created_at) VALUES (?,?,?)",
                (user_id, generation, now),
            ).lastrowid
        conn.execute("UPDATE restore_metadata SET last_event=? WHERE singleton=1", (event,))


def restore_database(snapshot: Path, latest_ledger: Path, target: Path) -> None:
    """Offline restore to a NEW pair of files. Supply a current, independently kept ledger."""
    ensure_restricted_db_path(target)
    side = ledger_path(target)
    if target.exists() or side.exists() or side.is_symlink():
        raise FileExistsError("Restore requires a new destination")
    with tempfile.TemporaryDirectory(dir=target.parent) as directory:
        db = Path(directory) / "restored.sqlite3"
        backup_database(snapshot, db)
        backup_database(latest_ledger, ledger_path(db))
        run_migrations(db)
        initialize_erasures(db, restoring=True)
        # Both databases are closed, with no uncheckpointed WAL frames.
        for path in (db, ledger_path(db)):
            with closing(open_connection(path)) as conn:
                conn.execute("PRAGMA wal_checkpoint(TRUNCATE)")
                conn.execute("PRAGMA journal_mode=DELETE")
        publish_snapshot(ledger_path(db), side)
        try:
            publish_snapshot(db, target)
        except Exception:
            if os.path.samefile(ledger_path(db), side):
                side.unlink()
            raise
