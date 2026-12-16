#!/usr/bin/env bash
set -Eeuo pipefail
source "$(dirname "$0")/common.sh"
bmy_require_root
bmy_require_debian12
printf '%s\n' "BUMIAYUVPN preflight (read-only)"
printf 'Hostname: '; hostname
printf 'Architecture: '; dpkg --print-architecture
printf 'Disk: '; df -h / | awk 'NR==2 {print $4 " available"}'
printf 'Memory: '; free -h | awk '/Mem:/ {print $2 " total, " $7 " available"}'
printf 'Public IPv4: '; curl -4fsS --max-time 8 https://api.ipify.org || true
printf '\nRelevant listening ports:\n'
ss -lntup | grep -E ':(22|53|80|109|443|10085)\b' || true
printf '\nExisting services:\n'
for svc in xray nginx ssh slowdns; do systemctl is-active "$svc" 2>/dev/null || true; done
bmy_info "No firewall or SSH settings were changed."
