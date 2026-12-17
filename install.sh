#!/usr/bin/env bash
set -Eeuo pipefail
ROOT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
source "$ROOT_DIR/modules/common.sh"
bmy_require_root
bmy_require_debian12

printf "\n============================================\n"
printf "       BUMIAYUVPN STANDALONE INSTALLER\n"
printf "       Debian 12 amd64 | No ZNANDEV\n"
printf "============================================\n\n"
required=(
  modules/system.sh modules/common.sh modules/configure_interactive.sh
  modules/install_xray.sh modules/configure_xray.sh
  modules/install_nginx.sh modules/configure_nginx.sh
  modules/install_ssh.sh modules/install_slowdns.sh
  assets/slowdns vendor/slowdns/install.sh vendor/slowdns/README.md
  modules/install_telegram.sh modules/generate_xray_config.py
  config/nginx-xray.conf.template
  application/bot.py application/database.py application/migrate_db.py
  application/account_manager.py application/ssh_manager.py
  application/xray_manager.py application/quota_monitor.py
  application/expiry_manager.py application/restore_xray.py
  application/online_manager.py application/requirements.txt
  services/bmyvpn-bot.service services/bmyvpn-quota.service
  services/bmyvpn-expiry.service services/bmyvpn-restore.service
)
for item in "${required[@]}"; do [[ -s "$ROOT_DIR/$item" ]] || bmy_fail "Missing required file: $item"; done

ENV_FILE="/etc/bumiayuvpn/bumiayuvpn.env"
bash "$ROOT_DIR/modules/configure_interactive.sh"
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
: "${CHANNEL_ID:?CHANNEL_ID is required}"
bmy_valid_domain "$VPN_DOMAIN" || bmy_fail "VPN_DOMAIN invalid."
bmy_valid_domain "$SLOWDNS_HOST" || bmy_fail "SLOWDNS_HOST invalid."
bmy_valid_domain "$SLOWDNS_NS_HC" || bmy_fail "SLOWDNS_NS_HC invalid."
[[ "$PUBLIC_IP" =~ ^[0-9.]+$ ]] || bmy_fail "PUBLIC_IP must be IPv4."
[[ "$ADMIN_ID" =~ ^[0-9]+$ ]] || bmy_fail "ADMIN_ID must be numeric."
[[ "$CHANNEL_ID" =~ ^-?[0-9]+$ ]] || bmy_fail "CHANNEL_ID must be numeric."

if [[ -e /etc/xray/config.json || -e /usr/local/bin/xray || -e /etc/nginx/sites-available/bumiayuvpn || -e /opt/bumiayuvpn/slowdns/slowdns ]]; then
  bmy_fail "Existing BUMIAYUVPN service files detected. Use repair/update; refusing overwrite."
fi
printf "\n[WARNING] This beta install changes SSH/Dropbear, Xray, SlowDNS and Nginx on this VPS.\n"
read -r -p "Type INSTALL-BUMIAYUVPN to continue: " confirmation
[[ "$confirmation" == "INSTALL-BUMIAYUVPN" ]] || bmy_fail "Installation cancelled."
export DEBIAN_FRONTEND=noninteractive
bmy_info "Step 1/7: base dependencies"; bash "$ROOT_DIR/modules/system.sh"
bmy_info "Step 2/7: OpenSSH and Dropbear"; bash "$ROOT_DIR/modules/install_ssh.sh"
bmy_info "Step 3/7: Xray Core"; bash "$ROOT_DIR/modules/install_xray.sh"
export VPN_DOMAIN
XRAY_API_PORT="${XRAY_API_PORT:-10085}"
XRAY_CONFIG="${XRAY_CONFIG:-/etc/xray/config.json}"
XRAY_DOMAIN_FILE="${XRAY_DOMAIN_FILE:-/etc/xray/domain}"
export XRAY_API_PORT XRAY_CONFIG XRAY_DOMAIN_FILE
bmy_info "Step 4/7: generate and validate Xray configuration"; bash "$ROOT_DIR/modules/configure_xray.sh"
bmy_info "Step 5/7: Nginx and Let\047s Encrypt"; bash "$ROOT_DIR/modules/install_nginx.sh"; bash "$ROOT_DIR/modules/configure_nginx.sh"
bmy_info "Step 6/7: upstream HC SlowDNS"; bash "$ROOT_DIR/modules/install_slowdns.sh"
bmy_info "Step 7/7: Telegram bot, database and workers"; bash "$ROOT_DIR/modules/install_telegram.sh"
systemctl enable bmyvpn-restore.service
systemctl enable --now bmyvpn-bot.service bmyvpn-quota.service bmyvpn-expiry.service
systemctl is-active --quiet xray.service || bmy_fail "Xray is not active."
systemctl is-active --quiet nginx.service || bmy_fail "Nginx is not active."
systemctl is-active --quiet slowdns.service || bmy_fail "SlowDNS is not active."
systemctl is-active --quiet bmyvpn-bot.service || bmy_fail "Telegram bot is not active."
grep -q "^ENABLE_ACCOUNT_CREATION=false$" "$ENV_FILE" || bmy_fail "Account creation must remain disabled during beta tests."
printf "\nBUMIAYUVPN BETA INSTALLATION STAGED\n"
printf "Domain: %s\nSlowDNS host: %s\n" "$VPN_DOMAIN" "$SLOWDNS_HOST"
printf "Account creation: DISABLED pending end-to-end tests\n"
printf "Provider firewall and DNS delegation must be checked separately.\n"
