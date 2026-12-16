"""Idempotent SQLite schema upgrades for BUMIAYUVPN.

Run before starting the bot or background workers:
    python -m application.migrate_db

The migration is additive: it never drops or rewrites customer records.
"""
import os
import sqlite3
from pathlib import Path

DB_PATH = Path(os.getenv("BUMIAYUVPN_DB_PATH", "/var/lib/bumiayuvpn/bot.db"))

REQUIRED_COLUMNS = {
    "accounts": {
        "password": "TEXT",
        "stats_up": "INTEGER NOT NULL DEFAULT 0",
        "stats_down": "INTEGER NOT NULL DEFAULT 0",
        "stats_epoch": "TEXT",
    }
}


def migrate(conn: sqlite3.Connection) -> None:
    conn.execute("PRAGMA foreign_keys=ON")
    conn.execute("BEGIN IMMEDIATE")
    try:
        tables = {
            row[0] for row in conn.execute(
                "SELECT name FROM sqlite_master WHERE type='table'"
            )
        }
        for table, columns in REQUIRED_COLUMNS.items():
            if table not in tables:
                raise RuntimeError(
                    f"Required table '{table}' is missing; initialize the base schema first."
                )
            present = {
                row[1] for row in conn.execute(f'PRAGMA table_info("{table}")')
            }
            for name, declaration in columns.items():
                if name not in present:
                    conn.execute(
                        f'ALTER TABLE "{table}" ADD COLUMN "{name}" {declaration}'
                    )
        conn.commit()
    except Exception:
        conn.rollback()
        raise


def main() -> None:
    # Create the base schema first, then add fields required by newer code.
    import database
    database.init_db()
    DB_PATH.parent.mkdir(parents=True, exist_ok=True)
    conn = sqlite3.connect(DB_PATH, timeout=30)
    try:
        migrate(conn)
    finally:
        conn.close()
    print(f"BUMIAYUVPN schema migration complete: {DB_PATH}")


if __name__ == "__main__":
    main()
