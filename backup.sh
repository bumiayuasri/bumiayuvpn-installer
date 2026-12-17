#!/usr/bin/env bash
set -Eeuo pipefail
source "$(dirname "$0")/modules/common.sh"
bmy_require_root

DATA_DIR="${BUMIAYUVPN_DATA_DIR:-/var/lib/bumiayuvpn}"
CONFIG_DIR="${BUMIAYUVPN_CONFIG_DIR:-/etc/bumiayuvpn}"
BACKUP_DIR="${BUMIAYUVPN_BACKUP_DIR:-/var/backups/bumiayuvpn}"
STAMP="$(date -u +%Y%m%dT%H%M%SZ)"
install -d -m 0700 "$BACKUP_DIR"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

[[ -d "$DATA_DIR" ]] && cp -a "$DATA_DIR" "$TMP/data"
[[ -d "$CONFIG_DIR" ]] && cp -a "$CONFIG_DIR" "$TMP/config"
[[ -d /etc/xray ]] && cp -a /etc/xray "$TMP/xray"
[[ -d /opt/bumiayuvpn/slowdns ]] && cp -a /opt/bumiayuvpn/slowdns "$TMP/slowdns"
tar -czf "$BACKUP_DIR/bumiayuvpn-$STAMP.tar.gz" -C "$TMP" .
chmod 0600 "$BACKUP_DIR/bumiayuvpn-$STAMP.tar.gz"
printf 'Backup created: %s\n' "$BACKUP_DIR/bumiayuvpn-$STAMP.tar.gz"
printf 'WARNING: backup may contain secrets; store it securely and never commit it to Git.\n'
