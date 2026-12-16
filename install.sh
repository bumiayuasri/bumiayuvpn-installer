#!/usr/bin/env bash
set -Eeuo pipefail

APP_NAME='BUMIAYUVPN Standalone Installer'
ROOT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
fail() { printf '\n[ERROR] %s\n' "$*" >&2; exit 1; }

[[ "$EUID" -eq 0 ]] || fail 'Run as root.'
[[ -r /etc/os-release ]] || fail 'Cannot identify operating system.'
. /etc/os-release
[[ "${ID:-}" == debian && "${VERSION_ID%%.*}" == 12 ]] || fail 'Only Debian 12 is supported.'
[[ "$(dpkg --print-architecture)" == amd64 ]] || fail 'Only Debian 12 amd64 is supported.'

printf '\n%s\n' "$APP_NAME"
printf '%s\n\n' 'Standalone mode — no ZNANDEV dependency'

missing=0
for module in modules/system.sh modules/xray.sh modules/nginx.sh modules/ssh.sh modules/slowdns.sh modules/telegram.sh; do
  [[ -f "$ROOT_DIR/$module" ]] || { printf '[MISSING] %s\n' "$module"; missing=1; }
done

if [[ "$missing" -eq 1 ]]; then
  cat <<'MSG'
[SAFE STOP] This repository is a development scaffold, not a complete installer.
No packages, firewall rules, VPN services, or system configuration were changed.
Port and audit the modules, then test on a clean Debian 12 VM before production use.
MSG
  exit 2
fi

fail 'Modules exist, but the reviewed production installation workflow is not implemented.'
