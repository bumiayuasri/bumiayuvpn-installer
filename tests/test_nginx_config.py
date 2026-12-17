import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]


class NginxXrayIntegrationTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.nginx = (ROOT / "config/nginx-xray.conf.template").read_text()
        cls.xray = (ROOT / "modules/generate_xray_config.py").read_text()

    def test_websocket_proxy_ports_match_xray_inbounds(self):
        expected = {
            "/vmess": {"23457", "23456"},
            "/vless": {"14017", "14016"},
            "/trojan-ws": {"25432"},
            "/ss-ws": {"30301", "30300"},
        }
        blocks = re.findall(
            r"location\\s+(\\S+)\\s*\\{([^}]*)\\}",
            self.nginx,
            flags=re.DOTALL,
        )
        for path, ports in expected.items():
            with self.subTest(path=path):
                actual = set()
                for location, body in blocks:
                    if location == path:
                        actual.update(
                            re.findall(r"proxy_pass http://127\\.0\\.0\\.1:(\\d+);", body)
                        )
                self.assertEqual(actual, ports)

    def test_grpc_routes_match_xray_inbound_ports(self):
        expected = {"31234", "24456", "33456", "30310"}
        actual = set(re.findall(r"grpc_pass grpc://127\\.0\\.0\\.1:(\\d+);", self.nginx))
        self.assertEqual(actual, expected)

    def test_xray_inbounds_bind_only_loopback(self):
        self.assertIn('"listen": "127.0.0.1"', self.xray)
        self.assertNotIn('"listen": "0.0.0.0"', self.xray)

    def test_nginx_template_uses_managed_marker_and_certificate_paths(self):
        self.assertIn("# BUMIAYUVPN-MANAGED", self.nginx)
        self.assertIn("/etc/letsencrypt/live/__VPN_DOMAIN__/fullchain.pem", self.nginx)
        self.assertIn("/etc/letsencrypt/live/__VPN_DOMAIN__/privkey.pem", self.nginx)


if __name__ == "__main__":
    unittest.main()
