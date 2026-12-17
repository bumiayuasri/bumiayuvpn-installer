#!/usr/bin/env bash
set -Eeuo pipefail
ROOT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)"
source "$ROOT_DIR/modules/common.sh"
bmy_require_root
bmy_require_debian12
bmy_require_command python3
bmy_require_command systemctl
bmy_require_command install
bmy_require_command cmp

: "${VPN_DOMAIN:?Set VPN_DOMAIN first}"
bmy_valid_domain "$VPN_DOMAIN" || bmy_fail "VPN_DOMAIN is invalid."
XRAY_BIN="${XRAY_BINARY:-/usr/local/bin/xray}"
XRAY_CONFIG="${XRAY_CONFIG:-/etc/xray/config.json}"
XRAY_DOMAIN_FILE="${XRAY_DOMAIN_FILE:-/etc/xray/domain}"
XRAY_UNIT="/etc/systemd/system/xray.service"

[[ -x "$XRAY_BIN" ]] || bmy_fail "Xray binary is missing or not executable: $XRAY_BIN"
install -d -m 0755 "$(dirname "$XRAY_CONFIG")" "$(dirname "$XRAY_DOMAIN_FILE")"

# The generator intentionally refuses to overwrite an existing config.
# Only an explicit, operator-confirmed replace flag enables that path.
export VPN_DOMAIN XRAY_CONFIG XRAY_DOMAIN_FILE
python3 "$ROOT_DIR/modules/generate_xray_config.py"

"$XRAY_BIN" run -test -config "$XRAY_CONFIG" ||
  bmy_fail "Generated Xray configuration did not pass Xray validation."

if [[ -e "$XRAY_UNIT" || -L "$XRAY_UNIT" ]]; then
  [[ -f "$XRAY_UNIT" && ! -L "$XRAY_UNIT" ]] ||
    bmy_fail "Existing Xray unit is not a regular file."
  grep -Fq "# BUMIAYUVPN-MANAGED" "$XRAY_UNIT" ||
    bmy_fail "An unmanaged xray.service exists; refusing to replace it."
else
  cat > "$XRAY_UNIT" <<EOF
# BUMIAYUVPN-MANAGED
[Unit]
Description=BUMIAYUVPN Xray Core
After=network-online.target
Wants=network-online.target

[Service]
Type=simple
User=root
ExecStart=$XRAY_BIN run -config $XRAY_CONFIG
Restart=on-failure
RestartSec=5
LimitNOFILE=1048576
NoNewPrivileges=true
PrivateTmp=true
UMask=0077

[Install]
WantedBy=multi-user.target
EOF
fi

systemctl daemon-reload
systemctl enable --now xray.service
systemctl is-active --quiet xray.service ||
  bmy_fail "Xray service did not become active; inspect journalctl -u xray."
bmy_info "Xray service is active and generated configuration passed validation."
