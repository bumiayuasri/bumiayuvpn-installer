#!/usr/bin/env bash
set -Eeuo pipefail
[[ "$EUID" -eq 0 ]] || { echo "Run as root" >&2; exit 1; }
ARCHIVE="${1:-}"
[[ -n "$ARCHIVE" && -f "$ARCHIVE" ]] || { echo "Usage: ./restore.sh backup.tar.gz" >&2; exit 1; }
if tar -tzf "$ARCHIVE" | awk '
  /^\\// { bad=1 }
  { n=split($0,p,"/"); for(i=1;i<=n;i++) if(p[i]=="..") bad=1 }
  END { exit bad ? 0 : 1 }
'; then echo 'Unsafe archive paths detected; restore refused.' >&2; exit 1; fi
tar -tzf "$ARCHIVE" >/dev/null
read -r -p "Restore overwrites matching data/config and stops app workers. Type RESTORE: " confirm
[[ "$confirm" == RESTORE ]] || { echo "Cancelled"; exit 1; }
TMP="$(mktemp -d)"
trap 'rm -rf -- "$TMP"' EXIT
tar -xzf "$ARCHIVE" -C "$TMP"
for unit in bmyvpn-bot.service bmyvpn-quota.service bmyvpn-expiry.service bmyvpn-restore.service; do systemctl stop "$unit" 2>/dev/null || true; done
if [[ -d "$TMP/data" ]]; then install -d -o root -g root -m 0700 /var/lib/bumiayuvpn; cp -a "$TMP/data/." /var/lib/bumiayuvpn/; chmod 0600 /var/lib/bumiayuvpn/bot.db 2>/dev/null || true; fi
if [[ -d "$TMP/config" ]]; then install -d -o root -g root -m 0700 /etc/bumiayuvpn; cp -a "$TMP/config/." /etc/bumiayuvpn/; chmod 0600 /etc/bumiayuvpn/bumiayuvpn.env 2>/dev/null || true; fi
if [[ -d "$TMP/xray" ]]; then install -d -o root -g root -m 0700 /etc/xray; cp -a "$TMP/xray/." /etc/xray/; chmod 0600 /etc/xray/config.json /etc/xray/*.key 2>/dev/null || true; fi
if [[ -d "$TMP/slowdns" ]]; then install -d -o root -g root -m 0700 /opt/bumiayuvpn/slowdns; cp -a "$TMP/slowdns/." /opt/bumiayuvpn/slowdns/; chmod 0600 /opt/bumiayuvpn/slowdns/server.key /opt/bumiayuvpn/slowdns/slowdns.env 2>/dev/null || true; chmod 0644 /opt/bumiayuvpn/slowdns/server.pub 2>/dev/null || true; fi
echo "Restore files copied. Review domains, permissions, Xray config and DNS before restarting services."
echo "Services were intentionally left stopped."
