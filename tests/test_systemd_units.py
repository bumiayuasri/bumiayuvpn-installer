import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
UNITS = ROOT / "services"


class SystemdUnitIntegrationTests(unittest.TestCase):
    def read(self, name):
        return (UNITS / name).read_text()

    def test_application_units_use_shared_application_and_environment_paths(self):
        for name in (
            "bmyvpn-bot.service",
            "bmyvpn-quota.service",
            "bmyvpn-expiry.service",
            "bmyvpn-restore.service",
        ):
            with self.subTest(unit=name):
                text = self.read(name)
                self.assertIn("WorkingDirectory=/opt/bumiayuvpn/application", text)
                self.assertIn("EnvironmentFile=/etc/bumiayuvpn/bumiayuvpn.env", text)
                self.assertIn("/opt/bumiayuvpn/venv/bin/python", text)
                self.assertIn("UMask=0077", text)

    def test_background_workers_run_expected_modules(self):
        expected = {
            "bmyvpn-bot.service": "application/bot.py",
            "bmyvpn-quota.service": "application/quota_monitor.py",
            "bmyvpn-expiry.service": "application/expiry_manager.py",
            "bmyvpn-restore.service": "application/restore_xray.py --apply",
        }
        for unit, command in expected.items():
            with self.subTest(unit=unit):
                self.assertIn(command, self.read(unit))

    def test_quota_monitor_waits_for_xray(self):
        text = self.read("bmyvpn-quota.service")
        self.assertIn("After=network-online.target xray.service", text)

    def test_restore_worker_is_bound_to_xray_lifecycle(self):
        text = self.read("bmyvpn-restore.service")
        self.assertIn("PartOf=xray.service", text)
        self.assertIn("WantedBy=xray.service", text)

    def test_telegram_installer_stages_all_units_but_does_not_enable_them(self):
        script = (ROOT / "modules/install_telegram.sh").read_text()
        for name in (
            "bmyvpn-bot.service",
            "bmyvpn-quota.service",
            "bmyvpn-expiry.service",
            "bmyvpn-restore.service",
        ):
            self.assertIn(name, script)
        self.assertNotIn("systemctl enable --now bmyvpn-bot.service", script)


if __name__ == "__main__":
    unittest.main()
