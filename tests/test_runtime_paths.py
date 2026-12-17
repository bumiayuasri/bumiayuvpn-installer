import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]


class RuntimePathIntegrationTests(unittest.TestCase):
    def test_database_path_matches_installer_and_systemd_environment(self):
        env = (ROOT / "config/bumiayuvpn.env.example").read_text()
        installer = (ROOT / "modules/install_telegram.sh").read_text()
        units = [
            (ROOT / "services/bmyvpn-bot.service").read_text(),
            (ROOT / "services/bmyvpn-quota.service").read_text(),
            (ROOT / "services/bmyvpn-expiry.service").read_text(),
            (ROOT / "services/bmyvpn-restore.service").read_text(),
        ]
        self.assertIn("BUMIAYUVPN_DB_PATH=/var/lib/bumiayuvpn/bot.db", env)
        self.assertIn('DATA_DIR="${BUMIAYUVPN_DATA_DIR:-/var/lib/bumiayuvpn}"', installer)
        self.assertIn('BUMIAYUVPN_DB_PATH="$DATA_DIR/bot.db"', installer)
        for unit in units:
            self.assertIn("EnvironmentFile=/etc/bumiayuvpn/bumiayuvpn.env", unit)

    def test_slowdns_public_key_path_matches_ssh_manager_and_env(self):
        env = (ROOT / "config/bumiayuvpn.env.example").read_text()
        ssh = (ROOT / "application/ssh_manager.py").read_text()
        slowdns = (ROOT / "modules/install_slowdns.sh").read_text()
        self.assertIn("SLOWDNS_PUBLIC_KEY_FILE=/opt/bumiayuvpn/slowdns/server.pub", env)
        self.assertIn('"/opt/bumiayuvpn/slowdns/server.pub"', ssh)
        self.assertIn('INSTALL_DIR="/opt/bumiayuvpn/slowdns"', slowdns)
        self.assertIn('"$INSTALL_DIR/server.pub"', slowdns)

    def test_xray_api_port_matches_generator_and_environment(self):
        env = (ROOT / "config/bumiayuvpn.env.example").read_text()
        generator = (ROOT / "modules/generate_xray_config.py").read_text()
        manager = (ROOT / "application/xray_manager.py").read_text()
        self.assertIn("XRAY_API=127.0.0.1:10085", env)
        self.assertIn('API_PORT = int(os.getenv("XRAY_API_PORT", "10085"))', generator)
        self.assertIn('API = os.getenv("XRAY_API", "127.0.0.1:10085")', manager)

    def test_installer_keeps_account_creation_disabled_during_beta(self):
        installer = (ROOT / "install.sh").read_text()
        self.assertIn('ENABLE_ACCOUNT_CREATION=false', installer)
        self.assertIn("INSTALL-BUMIAYUVPN", installer)
        self.assertIn('systemctl enable --now bmyvpn-bot.service', installer)

    def test_slowdns_binds_configured_public_ipv4_not_wildcard(self):
        script = (ROOT / 'modules/install_slowdns.sh').read_text()
        self.assertIn(': "${PUBLIC_IP:?Set PUBLIC_IP to the VPS public IPv4 address}"', script)
        self.assertIn('LISTEN_IP="$(ip -4 route get 1.1.1.1', script)
        self.assertIn('"$LISTEN_IP" "$SLOWDNS_NS_HC" "$SLOWDNS_UPSTREAM"', script)

if __name__ == "__main__":
    unittest.main()
