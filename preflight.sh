#!/usr/bin/env bash
set -Eeuo pipefail

ROOT_DIR="$(cd -- "$(dirname -- "\${BASH_SOURCE[0]}")" && pwd -P)"
source "$ROOT_DIR/modules/common.sh"

bmy_require_root
bmy_require_debian12
bmy_require_command awk
bmy_require_command df
bmy_require_command free
bmy_require_command ss
bmy_require_command python3

WARNINGS=0
FAILURES=0
warn() { printf '[WARN] %s\n' "$*"; WARNINGS=$((WARNINGS + 1)); }
fail() { printf '[FAIL] %s\n' "$*" >&2; FAILURES=$((FAILURES + 1)); }
ok() { printf '[ OK ] %s\n' "$*"; }

printf '\n=== BUMIAYUVPN VPS PREFLIGHT (READ-ONLY) ===\n'
printf 'This script does not install packages, edit files, open ports, or start services.\n\n'

ARCH="$(dpkg --print-architecture)"
[[ "$ARCH" == amd64 ]] && ok "Architecture: $ARCH" || fail "Expected amd64, found $ARCH"

CPU_COUNT="$(nproc)"
if (( CPU_COUNT >= 2 )); then ok "CPU: $CPU_COUNT vCPU"; else warn "CPU: $CPU_COUNT vCPU; 2 or more recommended."; fi

MEM_KIB="$(awk '/MemTotal:/ {print $2}' /proc/meminfo)"
MEM_GIB="$(awk -v n="$MEM_KIB" 'BEGIN {printf "%.1f", n/1048576}')"
if (( MEM_KIB >= 1900000 )); then ok "RAM: \${MEM_GIB} GiB"; else warn "RAM: \${MEM_GIB} GiB; 2 GiB or more recommended."; fi

DISK_KIB="$(df -Pk / | awk 'NR==2 {print $4}')"
DISK_GIB="$(awk -v n="$DISK_KIB" 'BEGIN {printf "%.1f", n/1048576}')"
if (( DISK_KIB >= 10485760 )); then ok "Free disk: \${DISK_GIB} GiB"; else warn "Free disk: \${DISK_GIB} GiB; at least 10 GiB recommended."; fi

printf '\n=== PORT OCCUPANCY (TCP/UDP) ===\n'
for port in 22 53 80 443 109 111 2082 2095 2053 1080 10001 10002; do
  tcp="$(ss -H -lnt "( sport = :$port )" 2>/dev/null | wc -l)"
  udp="$(ss -H -lnu "( sport = :$port )" 2>/dev/null | wc -l)"
  if (( tcp > 0 || udp > 0 )); then
    printf '[INFO] Port %s: TCP listeners=%s, UDP listeners=%s\n' "$port" "$tcp" "$udp"
  else
    printf '[ OK ] Port %s: no listener\n' "$port"
  fi
done

printf '\n=== EXISTING SERVICES ===\n'
for unit in ssh.service sshd.service dropbear.service nginx.service xray.service slowdns.service; do
  if systemctl is-active --quiet "$unit" 2>/dev/null; then
    printf '[INFO] %s is active\n' "$unit"
  else
    printf '[ OK ] %s is not active\n' "$unit"
  fi
done

ENV_FILE="/etc/bumiayuvpn/bumiayuvpn.env"
if [[ -f "$ENV_FILE" ]]; then
  set -a
  source "$ENV_FILE"
  set +a
  for key in VPN_DOMAIN ACME_EMAIL PUBLIC_IP SLOWDNS_HOST SLOWDNS_NS_HC BOT_TOKEN ADMIN_ID; do
    value="\${!key:-}"
    if [[ -n "$value" ]]; then ok "$key is configured"; else warn "$key is empty in $ENV_FILE"; fi
  done
  for key in VPN_DOMAIN SLOWDNS_HOST SLOWDNS_NS_HC; do
    value="\${!key:-}"
    if [[ -n "$value" ]] && ! bmy_valid_domain "$value"; then
      fail "$key is not a valid DNS hostname"
    fi
  done
else
  warn "No config file found at $ENV_FILE. Installer configuration has not been created."
fi

printf '\n=== SUMMARY ===\n'
printf 'Warnings: %s\nFailures: %s\n' "$WARNINGS" "$FAILURES"
if (( FAILURES > 0 )); then
  printf 'Preflight failed. Do not install until failures are resolved.\n' >&2
  exit 1
fi
printf 'Preflight checks passed (warnings may require review).\n'
printf 'NOTE: This is not an installer. The production installer remains locked pending integration review.\n'
