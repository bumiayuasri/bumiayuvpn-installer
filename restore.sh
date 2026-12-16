#!/usr/bin/env bash
set -Eeuo pipefail
[[ "$EUID" -eq 0 ]] || { echo "Run as root" >&2; exit 1; }
ARCHIVE="${1:-}"
[[ -n "$ARCHIVE" && -f "$ARCHIVE" ]] || { echo "Usage: ./restore.sh backup.tar.gz" >&2; exit 1; }
tar -tzf "$ARCHIVE" >/dev/null
read -r -p 'This overwrites matching BUMIAYUVPN data/config. Type RESTORE: ' confirm
[[ "$confirm" == RESTORE ]] || { echo "Cancelled"; exit 1; }
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
tar -xzf "$ARCHIVE" -C "$TMP"
if [[ -d "$TMP/data" ]]; then install -d -m 0700 /var/lib/bumiayuvpn; cp -a "$TMP/data/." /var/lib/bumiayuvpn/; fi
if [[ -d "$TMP/config" ]]; then install -d -m 0700 /etc/bumiayuvpn; cp -a "$TMP/config/." /etc/bumiayuvpn/; fi
if [[ -d "$TMP/xray" ]]; then install -d -m 0700 /etc/xray; cp -a "$TMP/xray/." /etc/xray/; fi
echo "Restore completed. Review permissions, domains and services before restart."
