#!/usr/bin/env bash
set -Eeuo pipefail
ROOT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
source "$ROOT_DIR/modules/common.sh"
bmy_require_root
bmy_require_debian12

APP_DIR="${BUMIAYUVPN_APP_DIR:-/opt/bumiayuvpn/application}"
VENV_DIR="${BUMIAYUVPN_VENV_DIR:-/opt/bumiayuvpn/venv}"
install -d -m 0755 "$APP_DIR" "$(dirname "$VENV_DIR")"
python3 -m venv "$VENV_DIR"
"$VENV_DIR/bin/pip" install --upgrade pip
"$VENV_DIR/bin/pip" install -r "$ROOT_DIR/application/requirements.txt"
bmy_info "Python virtual environment and bot dependencies installed."
