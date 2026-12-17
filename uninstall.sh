#!/usr/bin/env bash
set -Eeuo pipefail
[[ "$EUID" -eq 0 ]] || { echo "Run as root" >&2; exit 1; }

APP_DIR="${BUMIAYUVPN_APP_DIR:-/opt/bumiayuvpn/application}"
VENV_DIR="${BUMIAYUVPN_VENV_DIR:-/opt/bumiayuvpn/venv}"

cat <<'MSG'
This removes BUMIAYUVPN application services, application source and its
Python virtual environment only.
It preserves customer data, the SlowDNS executable/keys/service, Xray,
Nginx, SSH, Dropbear, certificates and firewall settings.
MSG
read -r -p 'Type REMOVE-BUMIAYUVPN to continue: ' confirm
[[ "$confirm" == "REMOVE-BUMIAYUVPN" ]] || { echo "Cancelled"; exit 1; }

systemctl disable --now \
  bmyvpn-bot.service bmyvpn-quota.service bmyvpn-expiry.service \
  bmyvpn-restore.service 2>/dev/null || true

rm -f \
  /etc/systemd/system/bmyvpn-bot.service \
  /etc/systemd/system/bmyvpn-quota.service \
  /etc/systemd/system/bmyvpn-expiry.service \
  /etc/systemd/system/bmyvpn-restore.service
systemctl daemon-reload

# Remove only the known app and venv paths. Do not rm -rf /opt/bumiayuvpn:
# that directory also contains the separately managed SlowDNS runtime keys.
rm -rf -- "$APP_DIR" "$VENV_DIR"

echo "Application source and venv removed. Customer data and VPN services preserved."
