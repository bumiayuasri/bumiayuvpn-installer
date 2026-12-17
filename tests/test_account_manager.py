import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

import account_manager
import database
import ssh_manager
import xray_manager


class AccountManagerTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.old_path = database.DB_PATH
        self.old_max = database.MAX_ACTIVE
        database.DB_PATH = Path(self.tmp.name) / "accounts.db"
        database.MAX_ACTIVE = 10
        database.init_db()
        database.register_user(12345, "tester", "Test")
        self.username_patch = patch.object(
            account_manager, "make_username", return_value="bmy1234567"
        )
        self.username_patch.start()

    def tearDown(self):
        self.username_patch.stop()
        database.DB_PATH = self.old_path
        database.MAX_ACTIVE = self.old_max
        self.tmp.cleanup()

    def account_status(self):
        with database.connect() as db:
            row = db.execute(
                "SELECT status FROM accounts WHERE telegram_id=12345"
            ).fetchone()
        return row["status"] if row else None

    def test_uncertain_ssh_provisioning_keeps_pending_reservation(self):
        with patch.object(
            ssh_manager, "create_account",
            side_effect=ssh_manager.ProvisioningUncertainError("user still exists")
        ):
            with self.assertRaises(ssh_manager.ProvisioningUncertainError):
                account_manager.create_account(12345, "ssh_slowdns")
        self.assertEqual(self.account_status(), "pending")
        self.assertEqual(database.get_stats()["occupied"], 1)

    def test_uncertain_xray_provisioning_keeps_pending_reservation(self):
        with patch.object(
            xray_manager, "create_account",
            side_effect=xray_manager.ProvisioningUncertainError("rollback uncertain")
        ):
            with self.assertRaises(xray_manager.ProvisioningUncertainError):
                account_manager.create_account(12345, "vless")
        self.assertEqual(self.account_status(), "pending")
        self.assertEqual(database.get_stats()["occupied"], 1)

    def test_safe_preprovision_failure_releases_reservation(self):
        with patch.object(
            ssh_manager, "create_account", side_effect=RuntimeError("preflight failed")
        ):
            with self.assertRaisesRegex(RuntimeError, "preflight failed"):
                account_manager.create_account(12345, "ssh_slowdns")
        self.assertEqual(self.account_status(), "failed")
        self.assertEqual(database.get_stats()["occupied"], 0)

    def test_delete_failure_does_not_release_active_slot(self):
        account_id = database.reserve_account(
            12345, "ssh_slowdns", "bmy1234567", 0, "2099-01-01"
        )
        database.activate_account(
            account_id, credential="bmy1234567", uuid="secret", password="secret"
        )
        with patch.object(
            ssh_manager, "delete_account", side_effect=RuntimeError("userdel failed")
        ):
            with self.assertRaisesRegex(RuntimeError, "userdel failed"):
                account_manager.delete_account(account_id, 12345)
        self.assertEqual(self.account_status(), "active")
        self.assertEqual(database.get_stats()["occupied"], 1)

    def test_successful_delete_releases_slot_only_after_server_revoke(self):
        account_id = database.reserve_account(
            12345, "ssh_slowdns", "bmy1234567", 0, "2099-01-01"
        )
        database.activate_account(
            account_id, credential="bmy1234567", uuid="secret", password="secret"
        )
        with patch.object(ssh_manager, "delete_account", return_value=True) as revoke:
            self.assertTrue(account_manager.delete_account(account_id, 12345))
            revoke.assert_called_once_with("bmy1234567")
        self.assertEqual(self.account_status(), "deleted")
        self.assertEqual(database.get_stats()["occupied"], 0)


if __name__ == "__main__":
    unittest.main()
