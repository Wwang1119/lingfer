from __future__ import annotations

import os
import sqlite3
import tempfile
import time
from contextlib import closing, contextmanager
from pathlib import Path
from typing import Iterator

MIGRATIONS_DIR = Path(__file__).resolve().parent / "migrations"


def ensure_restricted_db_path(db_path: Path) -> None:
    # Never change permissions on the caller's existing parent (e.g. /tmp).
    db_path.parent.mkdir(parents=True, mode=0o700, exist_ok=True)
    if db_path.is_symlink():
        raise ValueError("A database path must not be a symbolic link")


def open_connection(db_path: Path) -> sqlite3.Connection:
    ensure_restricted_db_path(db_path)
    if not db_path.exists():
        db_path.touch(mode=0o600, exist_ok=True)
    if not db_path.is_file():
        raise ValueError("A regular database file is required")
    if db_path.stat().st_mode & 0o077:
        os.chmod(db_path, 0o600)
    conn = sqlite3.connect(
        str(db_path),
        timeout=10.0,
        isolation_level=None,  # explicit BEGIN IMMEDIATE / COMMIT control
    )
    try:
        conn.row_factory = sqlite3.Row
        conn.execute("PRAGMA busy_timeout = 5000;")
        conn.execute("PRAGMA journal_mode = WAL;")
        conn.execute("PRAGMA synchronous = NORMAL;")
        conn.execute("PRAGMA foreign_keys = ON;")
        return conn
    except Exception:
        conn.close()
        raise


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
                if conn.execute("SELECT 1 FROM schema_migrations WHERE version=?", (version,)).fetchone():
                    continue
                for statement in _split_sql_statements(script):
                    conn.execute(statement)
                conn.execute(
                    "INSERT INTO schema_migrations (version, applied_at) VALUES (?, ?);",
                    (version, int(time.time())),
                )
            applied_now.append(version)
    finally:
        conn.close()
    return applied_now


def open_existing(path: Path) -> sqlite3.Connection:
    if path.is_symlink() or not path.is_file() or path.stat().st_size == 0:
        raise FileNotFoundError("Expected an existing non-empty SQLite file")
    return sqlite3.connect(path.resolve().as_uri() + "?mode=ro", uri=True, timeout=5)


def verify_sqlite_integrity(path: Path) -> bool:
    try:
        with closing(open_existing(path)) as conn:
            return (conn.execute("PRAGMA page_count").fetchone()[0] > 0
                    and conn.execute("PRAGMA integrity_check").fetchall() == [("ok",)]
                    and not conn.execute("PRAGMA foreign_key_check").fetchone())
    except (sqlite3.Error, OSError, ValueError):
        return False


def publish_snapshot(source: Path, target: Path) -> None:
    """Publish only a completed, verified file, without ever replacing a target."""
    if not verify_sqlite_integrity(source):
        raise ValueError("SQLite integrity check failed")
    os.chmod(source, 0o600)
    with source.open("rb") as stream:
        os.fsync(stream.fileno())
    os.link(source, target)


def backup_database(source_db: Path, target_db: Path) -> None:
    ensure_restricted_db_path(target_db)
    if target_db.exists():
        raise FileExistsError("Choose a new backup path")
    with tempfile.TemporaryDirectory(dir=target_db.parent) as tmp:
        temp = Path(tmp) / "snapshot.sqlite3"
        temp.touch(mode=0o600, exist_ok=False)
        with closing(open_existing(source_db)) as src, closing(sqlite3.connect(temp)) as dst:
            src.backup(dst, pages=512)
            dst.execute("PRAGMA journal_mode=DELETE")
        publish_snapshot(temp, target_db)


def _split_sql_statements(script: str) -> list[str]:
    lines = [
        line for line in script.splitlines()
        if not line.strip().startswith("--")
    ]
    cleaned = "\n".join(lines)
    return [stmt.strip() for stmt in cleaned.split(";") if stmt.strip()]
