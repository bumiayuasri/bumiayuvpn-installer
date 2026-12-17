#!/usr/bin/env bash
set -Eeuo pipefail
ROOT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
source "$ROOT_DIR/modules/common.sh"
bmy_require_root
bmy_require_command sqlite3
bmy_require_command tar
DATA_DIR="${BUMIAYUVPN_DATA_DIR:-/var/lib/bumiayuvpn}"
CONFIG_DIR="${BUMIAYUVPN_CONFIG_DIR:-/etc/bumiayuvpn}"
BACKUP_DIR="${BUMIAYUVPN_BACKUP_DIR:-/var/backups/bumiayuvpn}"
DB_FILE="$DATA_DIR/bot.db"
STAMP="$(date -u +%Y%m%dT%H%M%SZ)"
install -d -o root -g root -m 0700 "$BACKUP_DIR"
TMP="$(mktemp -d)"
trap 'rm -rf -- "$TMP"' EXIT
chmod 0700 "$TMP"
# SQLite online backup API provides a consistent snapshot while services run.
if [[ -f "$DB_FILE" ]]; then
  install -d -m 0700 "$TMP/data"
  sqlite3 "$DB_FILE" ".timeout 30000" ".backup '$TMP/data/bot.db'"
  chmod 0600 "$TMP/data/bot.db"
fi
if [[ -d "$DATA_DIR" ]]; then find "$DATA_DIR" -mindepth 1 -maxdepth 1 ! -name bot.db -exec cp -a -t "$TMP/data" -- {} +; fi
[[ ! -d "$CONFIG_DIR" ]] || cp -a "$CONFIG_DIR" "$TMP/config"
[[ ! -d /etc/xray ]] || cp -a /etc/xray "$TMP/xray"
[[ ! -d /opt/bumiayuvpn/slowdns ]] || cp -a /opt/bumiayuvpn/slowdns "$TMP/slowdns"
ARCHIVE="$BACKUP_DIR/bumiayuvpn-$STAMP.tar.gz"
tar -czf "$ARCHIVE" -C "$TMP" .
chmod 0600 "$ARCHIVE"
chown root:root "$ARCHIVE"
tar -tzf "$ARCHIVE" >/dev/null
printf "Backup created: %s\n" "$ARCHIVE"
printf "Includes SQLite snapshot, app config, Xray config and SlowDNS runtime/key files when present.\n"
printf "WARNING: archive contains secrets; store securely and never commit to Git.\n"
