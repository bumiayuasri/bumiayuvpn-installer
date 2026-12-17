import json
import os
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
GENERATOR = ROOT / "modules" / "generate_xray_config.py"


class GeneratedXrayConfigTests(unittest.TestCase):
    def generate(self):
        tmp = tempfile.TemporaryDirectory()
        config = Path(tmp.name) / "xray.json"
        domain = Path(tmp.name) / "domain"
        env = os.environ.copy()
        env.update({
            "VPN_DOMAIN": "vpn.example.test",
            "XRAY_CONFIG": str(config),
            "XRAY_DOMAIN_FILE": str(domain),
            "XRAY_API_PORT": "10085",
        })
        result = subprocess.run(
            [sys.executable, str(GENERATOR)],
            env=env, capture_output=True, text=True, check=False,
        )
        self.assertEqual(result.returncode, 0, result.stderr)
        return tmp, json.loads(config.read_text()), domain.read_text().strip()

    def test_generator_creates_all_protocol_inbounds_and_api(self):
        tmp, config, domain = self.generate()
        self.addCleanup(tmp.cleanup)
        by_tag = {item["tag"]: item for item in config["inbounds"]}
        expected = {
            "vmess-ws-tls": ("vmess", 23456),
            "vmess-ws-nontls": ("vmess", 23457),
            "vmess-grpc": ("vmess", 31234),
            "vless-ws-tls": ("vless", 14016),
            "vless-ws-nontls": ("vless", 14017),
            "vless-grpc": ("vless", 24456),
            "trojan-ws-tls": ("trojan", 25432),
            "trojan-grpc": ("trojan", 33456),
            "ssws-ws-tls": ("shadowsocks", 30300),
            "ssws-ws-nontls": ("shadowsocks", 30301),
            "ssws-grpc": ("shadowsocks", 30310),
            "api": ("dokodemo-door", 10085),
        }
        self.assertEqual(set(by_tag), set(expected))
        for tag, (protocol, port) in expected.items():
            with self.subTest(tag=tag):
                self.assertEqual(by_tag[tag]["protocol"], protocol)
                self.assertEqual(by_tag[tag]["port"], port)
                self.assertEqual(by_tag[tag]["listen"], "127.0.0.1")
        self.assertEqual(domain, "vpn.example.test")

    def test_generator_refuses_to_replace_existing_config_by_default(self):
        with tempfile.TemporaryDirectory() as tmp:
            config = Path(tmp) / "xray.json"
            domain = Path(tmp) / "domain"
            config.write_text('{"keep":true}\n')
            env = os.environ.copy()
            env.update({
                "VPN_DOMAIN": "vpn.example.test",
                "XRAY_CONFIG": str(config),
                "XRAY_DOMAIN_FILE": str(domain),
            })
            result = subprocess.run(
                [sys.executable, str(GENERATOR)],
                env=env, capture_output=True, text=True, check=False,
            )
            self.assertNotEqual(result.returncode, 0)
            self.assertIn("already exists", result.stderr)
            self.assertEqual(json.loads(config.read_text()), {"keep": True})


if __name__ == "__main__":
    unittest.main()
