import os
import sqlite3
from pathlib import Path

DB_PATH = Path(os.getenv("BUMIAYUVPN_DB_PATH", "/var/lib/bumiayuvpn/bot.db"))
MAX_ACTIVE = int(os.getenv("MAX_ACCOUNTS", "100"))
RESERVED = ("pending", "active")


def connect():
    DB_PATH.parent.mkdir(parents=True, exist_ok=True)
    db = sqlite3.connect(DB_PATH, timeout=30)
    db.row_factory = sqlite3.Row
    db.execute("PRAGMA foreign_keys=ON")
    db.execute("PRAGMA busy_timeout=30000")
    return db


def init_db():
    with connect() as db:
        db.execute("PRAGMA journal_mode=WAL")
        db.execute("""CREATE TABLE IF NOT EXISTS users (
            telegram_id INTEGER PRIMARY KEY, username TEXT, first_name TEXT,
            created_at TEXT DEFAULT CURRENT_TIMESTAMP, blocked INTEGER DEFAULT 0
        )""")
        db.execute("""CREATE TABLE IF NOT EXISTS accounts (
            id INTEGER PRIMARY KEY AUTOINCREMENT, telegram_id INTEGER NOT NULL,
            protocol TEXT NOT NULL, username TEXT NOT NULL, credential TEXT,
            uuid TEXT, quota_bytes INTEGER DEFAULT 0, used_bytes INTEGER DEFAULT 0,
            expires_at TEXT, status TEXT DEFAULT 'pending',
            created_at TEXT DEFAULT CURRENT_TIMESTAMP,
            stats_up INTEGER DEFAULT 0, stats_down INTEGER DEFAULT 0, stats_epoch TEXT, password TEXT,
            FOREIGN KEY (telegram_id) REFERENCES users(telegram_id)
        )""")
        columns = {row["name"] for row in db.execute("PRAGMA table_info(accounts)")}
        for name, definition in (("stats_up", "INTEGER DEFAULT 0"),
                                 ("stats_down", "INTEGER DEFAULT 0"),
                                 ("stats_epoch", "TEXT"),
                                 ("password", "TEXT")):
            if name not in columns:
                db.execute(f"ALTER TABLE accounts ADD COLUMN {name} {definition}")
        db.execute("DROP INDEX IF EXISTS one_active_account_per_user")
        db.execute("""CREATE UNIQUE INDEX IF NOT EXISTS one_reserved_account_per_user
            ON accounts(telegram_id) WHERE status IN ('pending','active')""")
        db.execute("CREATE INDEX IF NOT EXISTS account_status_idx ON accounts(status)")
        db.execute("CREATE INDEX IF NOT EXISTS account_expiry_idx ON accounts(expires_at)")


def register_user(telegram_id, username, first_name):
    with connect() as db:
        db.execute("""INSERT INTO users (telegram_id,username,first_name)
            VALUES (?,?,?) ON CONFLICT(telegram_id) DO UPDATE SET
            username=excluded.username,first_name=excluded.first_name""",
            (telegram_id, username, first_name))


def reserve_account(telegram_id, protocol, username, quota_bytes, expires_at,
                    max_accounts=None):
    if max_accounts is None:
        max_accounts = MAX_ACTIVE
    db = connect()
    try:
        db.execute("BEGIN IMMEDIATE")
        user = db.execute("SELECT blocked FROM users WHERE telegram_id=?",
                          (telegram_id,)).fetchone()
        if not user:
            raise ValueError("Pengguna belum terdaftar")
        if user["blocked"]:
            raise ValueError("Pengguna diblokir")
        existing = db.execute("""SELECT status FROM accounts WHERE telegram_id=?
            AND status IN ('pending','active')""", (telegram_id,)).fetchone()
        if existing:
            raise ValueError(f"Pengguna sudah memiliki akun: {existing['status']}")
        count = db.execute("""SELECT COUNT(*) FROM accounts
            WHERE status IN ('pending','active')""").fetchone()[0]
        if count >= max_accounts:
            raise ValueError("Kapasitas akun sudah penuh")
        cur = db.execute("""INSERT INTO accounts
            (telegram_id,protocol,username,quota_bytes,used_bytes,expires_at,status)
            VALUES (?,?,?,?,0,?,'pending')""",
            (telegram_id, protocol, username, quota_bytes, expires_at))
        db.commit()
        return cur.lastrowid
    except Exception:
        db.rollback()
        raise
    finally:
        db.close()


def activate_account(account_id, credential=None, uuid=None, password=None):
    with connect() as db:
        cur = db.execute("""UPDATE accounts SET status='active', credential=?, uuid=?, password=?
            WHERE id=? AND status='pending'""", (credential, uuid, password, account_id))
        if cur.rowcount != 1:
            raise ValueError("Reservasi akun tidak ditemukan")


def release_account(account_id, status="failed"):
    if status not in ("failed", "expired", "quota_exhausted", "deleted"):
        raise ValueError("Status pelepasan tidak valid")
    with connect() as db:
        db.execute("""UPDATE accounts SET status=? WHERE id=?
            AND status IN ('pending','active')""", (status, account_id))


def get_account(telegram_id):
    with connect() as db:
        return db.execute("""SELECT * FROM accounts WHERE telegram_id=?
            AND status='active' ORDER BY id DESC LIMIT 1""", (telegram_id,)).fetchone()


def get_stats():
    with connect() as db:
        active = db.execute("SELECT COUNT(*) FROM accounts WHERE status='active'").fetchone()[0]
        pending = db.execute("SELECT COUNT(*) FROM accounts WHERE status='pending'").fetchone()[0]
        users = db.execute("SELECT COUNT(*) FROM users").fetchone()[0]
        return {"active": active, "pending": pending, "users": users,
                "occupied": active + pending,
                "available": max(0, MAX_ACTIVE - active - pending)}


def is_blocked(telegram_id):
    with connect() as db:
        row = db.execute("SELECT blocked FROM users WHERE telegram_id=?",
                         (telegram_id,)).fetchone()
        return bool(row["blocked"]) if row else False
