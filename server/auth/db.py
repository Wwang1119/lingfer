from __future__ import annotations

import os
import sqlite3
import time
from contextlib import contextmanager
from pathlib import Path
from typing import Iterator

MIGRATIONS_DIR = Path(__file__).resolve().parent / "migrations"


def ensure_restricted_db_path(db_path: Path) -> None:
    parent = db_path.parent
    parent.mkdir(parents=True, exist_ok=True)
    try:
        os.chmod(parent, 0o700)
    except OSError:
        pass


def open_connection(db_path: Path) -> sqlite3.Connection:
    ensure_restricted_db_path(db_path)
    conn = sqlite3.connect(
        str(db_path),
        timeout=10.0,
        isolation_level=None,  # explicit BEGIN IMMEDIATE / COMMIT control
    )
    conn.row_factory = sqlite3.Row
    conn.execute("PRAGMA journal_mode = WAL;")
    conn.execute("PRAGMA synchronous = NORMAL;")
    conn.execute("PRAGMA foreign_keys = ON;")
    conn.execute("PRAGMA busy_timeout = 5000;")
    try:
        if db_path.exists():
            os.chmod(db_path, 0o600)
    except OSError:
        pass
    return conn


@contextmanager
def immediate_transaction(conn: sqlite3.Connection) -> Iterator[sqlite3.Connection]:
    conn.execute("BEGIN IMMEDIATE;")
    try:
        yield conn
        conn.execute("COMMIT;")
    except Exception:
        try:
            conn.execute("ROLLBACK;")
        except sqlite3.Error:
            pass
        raise


def run_migrations(db_path: Path, migrations_dir: Path = MIGRATIONS_DIR) -> list[str]:
    conn = open_connection(db_path)
    applied_now: list[str] = []
    try:
        with immediate_transaction(conn):
            conn.execute(
                """
                CREATE TABLE IF NOT EXISTS schema_migrations (
                    version TEXT PRIMARY KEY,
                    applied_at INTEGER NOT NULL
                );
                """
            )
            existing = {
                row["version"]
                for row in conn.execute("SELECT version FROM schema_migrations;").fetchall()
            }

        sql_files = sorted(
            p for p in migrations_dir.glob("*.sql")
            if " " not in p.name  # ignore iCloud duplicate stubs like '001 2.sql'
        )
        for sql_file in sql_files:
            version = sql_file.name
            if version in existing:
                continue
            script = sql_file.read_text(encoding="utf-8")
            with immediate_transaction(conn):
                for statement in _split_sql_statements(script):
                    conn.execute(statement)
                conn.execute(
                    "INSERT INTO schema_migrations (version, applied_at) VALUES (?, ?);",
                    (version, int(time.time())),
                )
            applied_now.append(version)
    finally:
        conn.close()
    try:
        if db_path.exists():
            os.chmod(db_path, 0o600)
    except OSError:
        pass
    return applied_now


def backup_database(source_db: Path, target_db: Path) -> None:
    ensure_restricted_db_path(target_db)
    src = open_connection(source_db)
    dst = sqlite3.connect(str(target_db))
    try:
        with dst:
            src.backup(dst)
        os.chmod(target_db, 0o600)
    finally:
        dst.close()
        src.close()


def _split_sql_statements(script: str) -> list[str]:
    lines = [
        line for line in script.splitlines()
        if not line.strip().startswith("--")
    ]
    cleaned = "\n".join(lines)
    return [stmt.strip() for stmt in cleaned.split(";") if stmt.strip()]
