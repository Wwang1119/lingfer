from __future__ import annotations

import argparse
import sys
from pathlib import Path

from .db import backup_database, run_migrations, verify_sqlite_integrity
from .erasures import initialize_erasures, restore_database


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Lingfer Auth SQLite migration & online backup utility")
    sub = parser.add_subparsers(dest="cmd", required=True)

    p_mig = sub.add_parser("migrate", help="Apply idempotent SQL migrations")
    p_mig.add_argument("--db", required=True, type=Path, help="Target SQLite file path")

    p_bak = sub.add_parser("backup", help="Create atomic online SQLite backup (0600)")
    p_bak.add_argument("--src", required=True, type=Path, help="Live SQLite database path")
    p_bak.add_argument("--dst", required=True, type=Path, help="Destination backup file path")

    p_ver = sub.add_parser("verify", help="Run PRAGMA integrity_check on a SQLite backup")
    p_ver.add_argument("--db", required=True, type=Path, help="SQLite database/backup path")

    p_restore = sub.add_parser("restore", help="Restore offline into a new location and revoke old sessions")
    p_restore.add_argument("--src", required=True, type=Path)
    p_restore.add_argument("--latest-ledger", required=True, type=Path)
    p_restore.add_argument("--dst", required=True, type=Path)
    args = parser.parse_args(argv)
    if args.cmd == "restore":
        restore_database(args.src, args.latest_ledger, args.dst)
        print("Restored with erasures applied and previous sessions revoked.")
        return 0
    if args.cmd == "migrate":
        applied = run_migrations(args.db)
        initialize_erasures(args.db)
        print(f"Applied migrations ({len(applied)}): {', '.join(applied) if applied else 'up-to-date'}")
        return 0

    if args.cmd == "backup":
        backup_database(args.src, args.dst)
        if not verify_sqlite_integrity(args.dst):
            print("Backup integrity_check failed!", file=sys.stderr)
            return 1
        print(f"Online backup verified: {args.dst}")
        return 0

    if args.cmd == "verify":
        ok = verify_sqlite_integrity(args.db)
        print("integrity_check=ok" if ok else "integrity_check=failed")
        return 0 if ok else 1

    return 1


if __name__ == "__main__":
    raise SystemExit(main())
