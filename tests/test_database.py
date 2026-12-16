import tempfile
import unittest
from pathlib import Path

import database


class DatabaseTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.old_path = database.DB_PATH
        self.old_max = database.MAX_ACTIVE
        database.DB_PATH = Path(self.tmp.name) / "test.db"
        database.MAX_ACTIVE = 2
        database.init_db()

    def tearDown(self):
        database.DB_PATH = self.old_path
        database.MAX_ACTIVE = self.old_max
        self.tmp.cleanup()

    def test_schema_has_account_manager_fields(self):
        with database.connect() as db:
            columns = {row["name"] for row in db.execute("PRAGMA table_info(accounts)")}
        self.assertTrue({"password", "stats_up", "stats_down"}.issubset(columns))

    def test_activation_persists_credentials_and_password(self):
        database.register_user(101, "tester", "Test")
        account_id = database.reserve_account(
            101, "ssh_slowdns", "bmy1234567", 0, "2026-12-23"
        )
        database.activate_account(
            account_id, credential="bmy1234567",
            uuid="ssh-secret-placeholder", password="ssh-secret-placeholder"
        )
        with database.connect() as db:
            row = db.execute(
                "SELECT status, credential, password FROM accounts WHERE id=?",
                (account_id,)
            ).fetchone()
        self.assertEqual(row["status"], "active")
        self.assertEqual(row["credential"], "bmy1234567")
        self.assertEqual(row["password"], "ssh-secret-placeholder")

    def test_pending_and_active_consume_slots_and_deleted_releases_slot(self):
        database.register_user(101, "one", "One")
        database.register_user(102, "two", "Two")
        database.register_user(103, "three", "Three")
        first = database.reserve_account(101, "vless", "bmy0000001", 10, "2026-12-23")
        database.activate_account(first, "bmy0000001@bumiayu", "uuid")
        second = database.reserve_account(102, "vmess", "bmy0000002", 10, "2026-12-23")
        self.assertEqual(database.get_stats()["available"], 0)
        with self.assertRaises(ValueError):
            database.reserve_account(103, "trojan", "bmy0000003", 10, "2026-12-23")
        database.release_account(first, "deleted")
        self.assertEqual(database.get_stats()["available"], 1)
        database.reserve_account(103, "trojan", "bmy0000003", 10, "2026-12-23")
        self.assertEqual(database.get_stats()["occupied"], 2)

    def test_one_reserved_account_per_telegram_user(self):
        database.register_user(101, "one", "One")
        database.reserve_account(101, "vless", "bmy0000001", 10, "2026-12-23")
        with self.assertRaises(ValueError):
            database.reserve_account(101, "vmess", "bmy0000002", 10, "2026-12-23")


if __name__ == "__main__":
    unittest.main()
