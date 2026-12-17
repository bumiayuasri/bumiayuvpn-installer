import unittest
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]


class SSHInstallerSafetyTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.script = (ROOT / "modules/install_ssh.sh").read_text()

    def test_dropbear_is_configured_before_package_install(self):
        self.assertLess(
            self.script.index('python3 - "$DEFAULT_FILE" "$DROPBEAR_PORT" "1"'),
            self.script.index("apt-get install -y --no-install-recommends openssh-server dropbear"),
        )

    def test_dropbear_never_uses_openssh_port_by_default(self):
        self.assertIn('DROPBEAR_PORT="${DROPBEAR_PORT:-109}"', self.script)
        self.assertIn('[[ "$SSH_PORT" != "$DROPBEAR_PORT" ]] ||', self.script)

    def test_existing_dropbear_listener_causes_safe_stop(self):
        self.assertIn("Dropbear is already active.", self.script)
        self.assertIn('ss -H -lnt "( sport = :$DROPBEAR_PORT )"', self.script)

    def test_openssh_config_is_not_rewritten(self):
        self.assertNotIn("cat > /etc/ssh/sshd_config", self.script)
        self.assertNotIn("sed -i", self.script)

    def test_single_login_limit_is_configured_for_vpn_group(self):
        self.assertIn("@$VPN_GROUP - maxlogins 1", self.script)
        self.assertIn("session required pam_limits.so", self.script)


if __name__ == "__main__":
    unittest.main()
