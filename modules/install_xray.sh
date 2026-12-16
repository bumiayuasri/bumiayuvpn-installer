#!/usr/bin/env bash
set -Eeuo pipefail
source "$(dirname "$0")/common.sh"
bmy_require_root
bmy_require_debian12
bmy_require_command curl
bmy_require_command jq
bmy_require_command unzip

VERSION="${XRAY_VERSION:-}"
if [[ -z "$VERSION" ]]; then
  VERSION="$(curl -fsSL https://api.github.com/repos/XTLS/Xray-core/releases/latest | jq -r '.tag_name')"
fi
[[ "$VERSION" =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ ]] || bmy_fail "Invalid Xray release tag."

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
curl -fL --retry 3 "https://github.com/XTLS/Xray-core/releases/download/$VERSION/Xray-linux-64.zip" -o "$TMP/xray.zip"
unzip -q "$TMP/xray.zip" -d "$TMP/unpacked"
[[ -x "$TMP/unpacked/xray" ]] || bmy_fail "Xray binary missing from official archive."

install -d -m 0755 /usr/local/bin /etc/xray
install -m 0755 "$TMP/unpacked/xray" /usr/local/bin/xray
for data in geoip.dat geosite.dat; do
  [[ ! -f "$TMP/unpacked/$data" ]] || install -m 0644 "$TMP/unpacked/$data" "/usr/local/bin/$data"
done
cat > /etc/systemd/system/xray.service <<'UNIT'
[Unit]
Description=Xray Service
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
systemctl daemon-reload
bmy_info "Installed Xray $VERSION. Service is not enabled until config validation."
