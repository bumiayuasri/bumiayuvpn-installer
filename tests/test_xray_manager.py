import json
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

import xray_manager


class XrayManagerTests(unittest.TestCase):
    def test_partial_api_failure_rolls_back_every_inbound(self):
        protocol = "vless"
        tags = xray_manager.PROTOCOLS[protocol]["tags"]
        config = {
            "inbounds": [
                {
                    "tag": tag,
                    "protocol": "vless",
                    "settings": {"clients": [], "decryption": "none"},
                    "streamSettings": {"network": "ws", "security": "none"},
                }
                for tag in tags
            ]
        }
        with tempfile.TemporaryDirectory() as tmp:
            config_path = Path(tmp) / "xray.json"
            config_path.write_text(json.dumps(config))
            domain_path = Path(tmp) / "domain"
            domain_path.write_text("vpn.example.test")
            with patch.object(xray_manager, "CONFIG", config_path), \
                 patch.object(xray_manager, "DOMAIN_FILE", domain_path), \
                 patch.object(xray_manager, "run_api") as api:
                api.side_effect = [
                    RuntimeError("simulated partial API failure"),
                    "", '{"users":[]}',
                    "", '{"users":[]}',
                    "", '{"users":[]}',
                ]
                with self.assertRaisesRegex(RuntimeError, "simulated partial API failure"):
                    xray_manager.create_account("vless", "bmy1234567")
                rollback_tags = [
                    call.args[0][2]
                    for call in api.call_args_list[1:]
                    if call.args[0][0] == "rmu"
                ]
                self.assertEqual(rollback_tags, [f"-tag={tag}" for tag in tags])

    def test_build_client_uses_protocol_specific_identity(self):
        self.assertIn("id", xray_manager.build_client("vless", "x@bumiayu", "uuid"))
        self.assertIn("password", xray_manager.build_client("trojan", "x@bumiayu", "secret"))
        self.assertEqual(
            xray_manager.build_client("shadowsocks", "x@bumiayu", "secret")["method"],
            "aes-128-gcm"
        )

    def test_delete_account_revokes_and_verifies_every_inbound(self):
        tags = xray_manager.PROTOCOLS["vmess"]["tags"]
        calls = []

        def api(args):
            calls.append(args)
            if args[0] == "inbounduser":
                return '{"users":[]}'
            return "Removed"

        with patch.object(xray_manager, "run_api", side_effect=api):
            result = xray_manager.delete_account("vmess", "bmy1234567@bumiayu")

        self.assertEqual(list(result), list(tags))
        removed_tags = [call[2] for call in calls if call[0] == "rmu"]
        checked_tags = [call[2] for call in calls if call[0] == "inbounduser"]
        self.assertEqual(removed_tags, [f"-tag={tag}" for tag in tags])
        self.assertEqual(checked_tags, [f"-tag={tag}" for tag in tags])

    def test_delete_account_stops_if_any_inbound_still_has_user(self):
        tags = xray_manager.PROTOCOLS["trojan"]["tags"]
        calls = []

        def api(args):
            calls.append(args)
            if args[0] == "inbounduser":
                return '{"users":[{"email":"bmy1234567@bumiayu"}]}'
            return "Removed"

        with patch.object(xray_manager, "run_api", side_effect=api):
            with self.assertRaisesRegex(RuntimeError, "masih terdaftar"):
                xray_manager.delete_account("trojan", "bmy1234567@bumiayu")

        # It must not silently report deletion after the first inbound fails verification.
        self.assertEqual(
            [call[2] for call in calls if call[0] == "rmu"],
            [f"-tag={tags[0]}"]
        )

    def test_delete_account_does_not_ignore_unrelated_api_error(self):
        with patch.object(
            xray_manager, "run_api", side_effect=RuntimeError("connection refused")
        ):
            with self.assertRaisesRegex(RuntimeError, "connection refused"):
                xray_manager.delete_account("vless", "bmy1234567@bumiayu")


if __name__ == "__main__":
    unittest.main()
