#!/usr/bin/env bash
set -Eeuo pipefail
ROOT_DIR="$(cd -- "$(dirname -- "\${BASH_SOURCE[0]}")/.." && pwd -P)"
source "$ROOT_DIR/modules/common.sh"
bmy_require_root
bmy_require_debian12
bmy_require_command curl
bmy_require_command jq
bmy_require_command unzip

VERSION="\${XRAY_VERSION:-}"
if [[ -z "$VERSION" ]]; then
  VERSION="$(curl -fsSL https://api.github.com/repos/XTLS/Xray-core/releases/latest | jq -r '.tag_name')"
fi
[[ "$VERSION" =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ ]] || bmy_fail "Invalid Xray release tag."

XRAY_BIN="/usr/local/bin/xray"
XRAY_UNIT="/etc/systemd/system/xray.service"
if [[ -e "$XRAY_BIN" || -L "$XRAY_BIN" ]]; then
  [[ -f "$XRAY_BIN" && -x "$XRAY_BIN" ]] ||
    bmy_fail "Existing Xray binary path is not an executable regular file."
  bmy_fail "An Xray binary already exists at $XRAY_BIN. Review/version it manually; refusing to overwrite."
fi
if [[ -e "$XRAY_UNIT" || -L "$XRAY_UNIT" ]]; then
  [[ -f "$XRAY_UNIT" && ! -L "$XRAY_UNIT" ]] ||
    bmy_fail "Existing xray.service path is not a regular file."
  grep -Fq "# BUMIAYUVPN-MANAGED" "$XRAY_UNIT" ||
    bmy_fail "An unmanaged xray.service already exists; refusing to overwrite."
  bmy_fail "A managed xray.service already exists. Use the update workflow instead of reinstalling."
fi

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
curl -fL --retry 3 "https://github.com/XTLS/Xray-core/releases/download/$VERSION/Xray-linux-64.zip" -o "$TMP/xray.zip"
unzip -q "$TMP/xray.zip" -d "$TMP/unpacked"
[[ -x "$TMP/unpacked/xray" ]] || bmy_fail "Xray binary missing from official archive."

install -d -m 0755 /usr/local/bin /etc/xray
install -m 0755 "$TMP/unpacked/xray" "$XRAY_BIN"
for data in geoip.dat geosite.dat; do
  [[ ! -f "$TMP/unpacked/$data" ]] || install -m 0644 "$TMP/unpacked/$data" "/usr/local/bin/$data"
done

cat > "$XRAY_UNIT" <<'UNIT'
# BUMIAYUVPN-MANAGED
[Unit]
Description=BUMIAYUVPN Xray Service
After=network-online.target
Wants=network-online.target

[Service]
User=root
CapabilityBoundingSet=CAP_NET_ADMIN CAP_NET_BIND_SERVICE
AmbientCapabilities=CAP_NET_ADMIN CAP_NET_BIND_SERVICE
NoNewPrivileges=true
ExecStart=/usr/local/bin/xray run -config /etc/xray/config.json
Restart=on-failure
RestartSec=5
LimitNOFILE=1048576

[Install]
WantedBy=multi-user.target
UNIT
systemd-analyze verify "$XRAY_UNIT"
systemctl daemon-reload
bmy_info "Installed Xray $VERSION. Managed service is staged but not enabled until configuration validation."
