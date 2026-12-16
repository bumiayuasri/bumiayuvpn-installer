#!/usr/bin/env bash
set -Eeuo pipefail
ROOT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
source "$ROOT_DIR/modules/common.sh"
bmy_require_root
bmy_require_debian12

APP_DIR="${BUMIAYUVPN_APP_DIR:-/opt/bumiayuvpn/application}"
VENV_DIR="${BUMIAYUVPN_VENV_DIR:-/opt/bumiayuvpn/venv}"
CONFIG_DIR="${BUMIAYUVPN_CONFIG_DIR:-/etc/bumiayuvpn}"
DATA_DIR="${BUMIAYUVPN_DATA_DIR:-/var/lib/bumiayuvpn}"

[[ -s "$ROOT_DIR/application/requirements.txt" ]] || bmy_fail "Application requirements file missing."
[[ -s "$ROOT_DIR/application/bot.py" ]] || bmy_fail "Telegram bot source missing."

# Preserve an existing deployment rather than silently replacing its source.
if [[ -d "$APP_DIR" && -n "$(find "$APP_DIR" -mindepth 1 -maxdepth 1 -print -quit)" ]]; then
  if [[ ! -f "$APP_DIR/.bumiayuvpn-managed" ]]; then
    bmy_fail "$APP_DIR already contains unmanaged files; move/back them up before installing."
  fi
fi

install -d -m 0755 "$APP_DIR" "$(dirname "$VENV_DIR")"
install -d -m 0700 "$CONFIG_DIR" "$DATA_DIR"
if [[ ! -x "$VENV_DIR/bin/python" ]]; then
  python3 -m venv "$VENV_DIR"
fi
"$VENV_DIR/bin/pip" install --upgrade pip
"$VENV_DIR/bin/pip" install -r "$ROOT_DIR/application/requirements.txt"

# Copy source only; never copy .env, databases, generated credentials, or keys.
for file in "$ROOT_DIR"/application/*.py "$ROOT_DIR"/application/requirements.txt; do
  install -m 0644 "$file" "$APP_DIR/$(basename "$file")"
done
touch "$APP_DIR/.bumiayuvpn-managed"
chmod 0644 "$APP_DIR/.bumiayuvpn-managed"

# Keep public account creation disabled unless the operator explicitly changes it.
if [[ ! -f "$CONFIG_DIR/bumiayuvpn.env" ]]; then
  install -m 0600 "$ROOT_DIR/config/bumiayuvpn.env.example" "$CONFIG_DIR/bumiayuvpn.env"
fi
if ! grep -q '^ENABLE_ACCOUNT_CREATION=' "$CONFIG_DIR/bumiayuvpn.env"; then
  printf '\nENABLE_ACCOUNT_CREATION=false\n' >> "$CONFIG_DIR/bumiayuvpn.env"
fi

# Install the service definitions after verifying all referenced scripts exist.
for unit in bmyvpn-bot.service bmyvpn-quota.service bmyvpn-expiry.service bmyvpn-restore.service; do
  [[ -s "$ROOT_DIR/services/$unit" ]] || bmy_fail "Missing systemd unit: $unit"
  install -m 0644 "$ROOT_DIR/services/$unit" "/etc/systemd/system/$unit"
done
systemctl daemon-reload

# Initialize/migrate the configured database using the same path that systemd
# will use. Do not swallow errors: a failed migration must stop installation.
BUMIAYUVPN_DB_PATH="$DATA_DIR/bot.db" \
  "$VENV_DIR/bin/python" "$APP_DIR/migrate_db.py"

bmy_info "Application source, Python environment, database, and systemd units staged."
bmy_info "Account creation remains disabled. Review config before enabling services."
