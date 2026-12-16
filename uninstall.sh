#!/usr/bin/env bash
set -Eeuo pipefail
[[ "$EUID" -eq 0 ]] || { echo "Run as root" >&2; exit 1; }
cat <<'MSG'
This removes BUMIAYUVPN application services and application files only.
It preserves customer data, Xray, Nginx, SSH, SlowDNS and firewall settings.
MSG
read -r -p 'Type REMOVE-BUMIAYUVPN to continue: ' confirm
[[ "$confirm" == "REMOVE-BUMIAYUVPN" ]] || { echo "Cancelled"; exit 1; }
systemctl disable --now bmyvpn-bot.service bmyvpn-quota.service bmyvpn-expiry.service 2>/dev/null || true
rm -f /etc/systemd/system/bmyvpn-bot.service /etc/systemd/system/bmyvpn-quota.service /etc/systemd/system/bmyvpn-expiry.service /etc/systemd/system/bmyvpn-restore.service
systemctl daemon-reload
rm -rf /opt/bumiayuvpn
echo "Application files removed. Customer data and VPN services preserved."
