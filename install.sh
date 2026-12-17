#!/usr/bin/env bash
set -Eeuo pipefail

ROOT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
source "$ROOT_DIR/modules/common.sh"
bmy_require_root
bmy_require_debian12

printf '\n============================================\n'
printf '       BUMIAYUVPN STANDALONE INSTALLER\n'
printf '       Debian 12 amd64 | No ZNANDEV\n'
printf '============================================\n\n'

# Validate the complete release manifest before changing the host.
required=(
  modules/system.sh
  modules/common.sh
  modules/install_xray.sh
  modules/configure_xray.sh
  modules/install_nginx.sh
  modules/configure_nginx.sh
  modules/install_ssh.sh
  modules/install_slowdns.sh
  assets/slowdns
  vendor/slowdns/install.sh
  vendor/slowdns/README.md
  modules/install_telegram.sh
  modules/generate_xray_config.py
  config/nginx-xray.conf.template
  application/bot.py
  application/database.py
  application/migrate_db.py
  application/account_manager.py
  application/ssh_manager.py
  application/xray_manager.py
  application/quota_monitor.py
  application/expiry_manager.py
  application/restore_xray.py
  application/online_manager.py
  application/requirements.txt
  services/bmyvpn-bot.service
  services/bmyvpn-quota.service
  services/bmyvpn-expiry.service
  services/bmyvpn-restore.service
)
missing=0
for item in "${required[@]}"; do
  if [[ ! -s "$ROOT_DIR/$item" ]]; then
    printf '[MISSING] %s\n' "$item"
    missing=1
  fi
done
[[ "$missing" -eq 0 ]] || bmy_fail "Release manifest incomplete. No system changes made."

ENV_FILE="/etc/bumiayuvpn/bumiayuvpn.env"
if [[ ! -f "$ENV_FILE" ]]; then
  bmy_info "Creating local configuration template at $ENV_FILE"
  install -d -m 0700 /etc/bumiayuvpn
  install -m 0600 "$ROOT_DIR/config/bumiayuvpn.env.example" "$ENV_FILE"
  cat <<MSG
Configuration template created.
Edit $ENV_FILE and fill VPN_DOMAIN, ACME_EMAIL, PUBLIC_IP,
SLOWDNS_HOST, SLOWDNS_NS_HC, BOT_TOKEN, ADMIN_ID and CHANNEL_ID.
Then rerun ./install.sh.
MSG
  exit 0
fi

set -a
# shellcheck disable=SC1090
source "$ENV_FILE"
set +a

: "${VPN_DOMAIN:?VPN_DOMAIN is required}"
: "${ACME_EMAIL:?ACME_EMAIL is required}"
: "${PUBLIC_IP:?PUBLIC_IP is required}"
: "${SLOWDNS_HOST:?SLOWDNS_HOST is required}"
: "${SLOWDNS_NS_HC:?SLOWDNS_NS_HC is required}"
: "${BOT_TOKEN:?BOT_TOKEN is required}"
: "${ADMIN_ID:?ADMIN_ID is required}"

bmy_valid_domain "$VPN_DOMAIN" || bmy_fail "VPN_DOMAIN invalid."
bmy_valid_domain "$SLOWDNS_HOST" || bmy_fail "SLOWDNS_HOST invalid."
bmy_valid_domain "$SLOWDNS_NS_HC" || bmy_fail "SLOWDNS_NS_HC invalid."

# Keep production installation locked until full cross-service orchestration,
# account lifecycle integration, and release review are complete.
bmy_fail "Release validation is incomplete. No services, firewall, or SSH settings were changed. Do not enable account creation."
