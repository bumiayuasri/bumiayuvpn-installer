import unittest
from unittest.mock import Mock, patch

import ssh_manager


class SSHManagerTests(unittest.TestCase):
    def test_create_rejects_existing_reserved_username(self):
        with patch.object(ssh_manager, "check_ready"), patch.object(
            ssh_manager, "account_exists", return_value=True
        ):
            with self.assertRaisesRegex(ValueError, "sudah digunakan"):
                ssh_manager.create_account(days=3, username="bmy1234567")

    def test_create_rejects_username_outside_bot_namespace(self):
        with patch.object(ssh_manager, "check_ready"):
            with self.assertRaises(ValueError):
                ssh_manager.create_account(days=3, username="admin")

    def test_failed_password_setup_raises_uncertain_if_userdel_fails(self):
        def command(args, *, input_text=None):
            if args[0] == "chpasswd":
                raise RuntimeError("simulated password setup failure")
            return ""

        def run(args, **kwargs):
            if args[:2] == ["userdel", "bmy1234567"]:
                return Mock(returncode=1, stderr="user is busy", stdout="")
            return Mock(returncode=0)

        with patch.object(ssh_manager, "check_ready"), patch.object(
            ssh_manager, "account_exists", side_effect=[False, True]
        ), patch.object(ssh_manager, "generate_password", return_value="SafePass123456"), patch.object(
            ssh_manager, "command", side_effect=command
        ), patch.object(ssh_manager.subprocess, "run", side_effect=run):
            with self.assertRaises(ssh_manager.ProvisioningUncertainError):
                ssh_manager.create_account(days=3, username="bmy1234567")

    def test_delete_refuses_non_bumiayu_username(self):
        with self.assertRaises(ValueError):
            ssh_manager.delete_account("root")

    def test_delete_verifies_user_absent_after_userdel(self):
        def run(args, **kwargs):
            if args[:2] == ["id", "-nG"]:
                return Mock(returncode=0, stdout="bmy1234567 vpnusers")
            if args[:2] == ["id", "bmy1234567"]:
                return Mock(returncode=1)
            return Mock(returncode=0)

        with patch.object(ssh_manager.subprocess, "run", side_effect=run), patch.object(
            ssh_manager, "command", return_value=""
        ):
            self.assertTrue(ssh_manager.delete_account("bmy1234567"))


if __name__ == "__main__":
    unittest.main()
