#!/usr/bin/env bash
set -Eeuo pipefail

ROOT_DIR="$(cd -- "$(dirname -- "\${BASH_SOURCE[0]}")/.." && pwd -P)"
source "$ROOT_DIR/modules/common.sh"
bmy_require_root

CONFIG_DIR="/etc/bumiayuvpn"
ENV_FILE="$CONFIG_DIR/bumiayuvpn.env"
install -d -m 0700 "$CONFIG_DIR"
if [[ ! -f "$ENV_FILE" ]]; then
  install -m 0600 "$ROOT_DIR/config/bumiayuvpn.env.example" "$ENV_FILE"
fi
chmod 0600 "$ENV_FILE"

# Load existing values so rerunning the wizard does not erase configuration.
set -a
# shellcheck disable=SC1090
source "$ENV_FILE"
set +a

ask() {
  local key="$1" prompt="$2" current="$3" value=""
  if [[ -n "$current" ]]; then
    read -r -p "$prompt [$current]: " value
    value="\${value:-$current}"
  else
    read -r -p "$prompt: " value
  fi
  [[ -n "$value" ]] || bmy_fail "$key cannot be empty."
  printf -v "$key" '%s' "$value"
}

ask_secret() {
  local key="$1" prompt="$2" current="$3" value=""
  if [[ -n "$current" ]]; then
    read -r -s -p "$prompt [leave blank to keep existing]: " value
    printf '\n'
    value="\${value:-$current}"
  else
    read -r -s -p "$prompt: " value
    printf '\n'
  fi
  [[ -n "$value" ]] || bmy_fail "$key cannot be empty."
  printf -v "$key" '%s' "$value"
}

printf '\n=== BUMIAYUVPN CONFIGURATION WIZARD ===\n'
printf 'Enter your domain, server and Telegram details.\n'
printf 'Telegram bot token is hidden while typing.\n\n'

ask VPN_DOMAIN "Domain utama VPN" "\${VPN_DOMAIN:-}"
ask ACME_EMAIL "Email untuk SSL" "\${ACME_EMAIL:-}"
ask PUBLIC_IP "IPv4 publik VPS" "\${PUBLIC_IP:-}"
ask SLOWDNS_HOST "Domain SlowDNS (host akun)" "\${SLOWDNS_HOST:-}"
ask SLOWDNS_NS_HC "Nameserver SlowDNS untuk HTTP Custom" "\${SLOWDNS_NS_HC:-}"
ask_secret BOT_TOKEN "Telegram Bot Token" "\${BOT_TOKEN:-}"
ask ADMIN_ID "Telegram Admin ID (angka)" "\${ADMIN_ID:-}"
ask CHANNEL_ID "Telegram Group/Channel ID (contoh -100...)" "\${CHANNEL_ID:-}"

bmy_valid_domain "$VPN_DOMAIN" || bmy_fail "VPN_DOMAIN is invalid."
bmy_valid_domain "$SLOWDNS_HOST" || bmy_fail "SLOWDNS_HOST is invalid."
bmy_valid_domain "$SLOWDNS_NS_HC" || bmy_fail "SLOWDNS_NS_HC is invalid."
[[ "$ACME_EMAIL" =~ ^[^[:space:]@]+@[^[:space:]@]+\.[^[:space:]@]+$ ]] ||
  bmy_fail "ACME_EMAIL is invalid."
[[ "$ADMIN_ID" =~ ^[0-9]+$ ]] || bmy_fail "ADMIN_ID must contain digits only."
[[ "$CHANNEL_ID" =~ ^-?[0-9]+$ ]] || bmy_fail "CHANNEL_ID must be a numeric Telegram chat ID."
python3 - "$PUBLIC_IP" <<'PY'
import ipaddress
import sys
try:
    ip = ipaddress.ip_address(sys.argv[1])
except ValueError:
    raise SystemExit("PUBLIC_IP must be a valid IP address")
if ip.version != 4:
    raise SystemExit("PUBLIC_IP must be IPv4 for this release")
PY

# Safely update only known keys; preserve every other setting and quote values
# so shell-special characters in a Telegram token remain literal.
python3 - "$ENV_FILE" "$VPN_DOMAIN" "$ACME_EMAIL" "$PUBLIC_IP" \
  "$SLOWDNS_HOST" "$SLOWDNS_NS_HC" "$BOT_TOKEN" "$ADMIN_ID" "$CHANNEL_ID" <<'PY'
import pathlib
import shlex
import sys

path = pathlib.Path(sys.argv[1])
keys = ("VPN_DOMAIN", "ACME_EMAIL", "PUBLIC_IP", "SLOWDNS_HOST",
        "SLOWDNS_NS_HC", "BOT_TOKEN", "ADMIN_ID", "CHANNEL_ID")
values = dict(zip(keys, sys.argv[2:]))
lines = path.read_text().splitlines()
seen = set()
out = []
for line in lines:
    stripped = line.strip()
    key = stripped.split("=", 1)[0] if "=" in stripped else ""
    if key in values:
        if key not in seen:
            out.append(f"{key}={shlex.quote(values[key])}")
            seen.add(key)
    else:
        out.append(line)
for key in keys:
    if key not in seen:
        out.append(f"{key}={shlex.quote(values[key])}")
tmp = path.with_suffix(".env.tmp")
tmp.write_text("\n".join(out) + "\n")
tmp.chmod(0o600)
tmp.replace(path)
PY
chmod 0600 "$ENV_FILE"

printf '\n[INFO] Configuration saved to %s\n' "$ENV_FILE"
printf '[INFO] Secret values are stored locally with permission 0600.\n'
