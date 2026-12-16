#!/usr/bin/env bash
set -Eeuo pipefail
ROOT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
source "$ROOT_DIR/modules/common.sh"
bmy_require_root
bmy_require_command python3
: "${VPN_DOMAIN:?Set VPN_DOMAIN first}"
export VPN_DOMAIN
export XRAY_CONFIG="${XRAY_CONFIG:-/etc/xray/config.json}"
python3 "$ROOT_DIR/modules/generate_xray_config.py"
/usr/local/bin/xray run -test -config "$XRAY_CONFIG"
bmy_info "Xray configuration syntax validated."
