#!/usr/bin/env bash
set -Eeuo pipefail

ROOT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
source "$ROOT_DIR/modules/common.sh"
bmy_require_root
bmy_require_debian12

BIN="$ROOT_DIR/assets/slowdns"
[[ -s "$BIN" ]] || bmy_fail "Missing assets/slowdns (HC-only Linux AMD64 binary)."
file "$BIN" | grep -q 'ELF 64-bit.*x86-64' || bmy_fail "SlowDNS binary is not Linux AMD64."

: "${SLOWDNS_HOST:?Set SLOWDNS_HOST (Host field)}"
: "${SLOWDNS_NS_HC:?Set SLOWDNS_NS_HC (delegated nameserver domain)}"
: "${SLOWDNS_DNS_PORT:=53}"
: "${SLOWDNS_UPSTREAM:=127.0.0.1:22}"
bmy_valid_domain "$SLOWDNS_HOST" || bmy_fail "Invalid SLOWDNS_HOST."
bmy_valid_domain "$SLOWDNS_NS_HC" || bmy_fail "Invalid SLOWDNS_NS_HC."
[[ "$SLOWDNS_DNS_PORT" =~ ^[0-9]{1,5}$ ]] && ((10#$SLOWDNS_DNS_PORT > 0 && 10#$SLOWDNS_DNS_PORT <= 65535)) || bmy_fail "Invalid SlowDNS UDP port."
[[ "$SLOWDNS_UPSTREAM" =~ ^[A-Za-z0-9.-]+:[0-9]{1,5}$ ]] || bmy_fail "SLOWDNS_UPSTREAM must be host:port."

if ss -H -lun "sport = :$SLOWDNS_DNS_PORT" | grep -q .; then
  bmy_fail "UDP port $SLOWDNS_DNS_PORT is occupied. Existing DNS service was not stopped."
fi

DIR=/etc/bumiayuvpn/slowdns
install -d -m 0700 "$DIR"
install -m 0755 "$BIN" /usr/local/bin/slowdns-bmy

# Preserve the existing key pair. Never regenerate over a pre-existing private key.
if [[ ! -s "$DIR/server.key" && ! -e "$DIR/server.pub" ]]; then
  TMP="$(mktemp -d)"
  trap 'rm -rf "$TMP"' EXIT
  /usr/local/bin/slowdns-bmy -gen-key -privkey-file "$TMP/server.key" -pubkey-file "$TMP/server.pub"
  install -m 0600 "$TMP/server.key" "$DIR/server.key"
  install -m 0644 "$TMP/server.pub" "$DIR/server.pub"
fi
[[ -s "$DIR/server.key" && -s "$DIR/server.pub" ]] || bmy_fail "SlowDNS key pair is incomplete; refusing to overwrite it."

cat > "$DIR/slowdns.env" <<EOF
SLOWDNS_HOST=$SLOWDNS_HOST
SLOWDNS_NS_HC=$SLOWDNS_NS_HC
SLOWDNS_DNS_PORT=$SLOWDNS_DNS_PORT
SLOWDNS_UPSTREAM=$SLOWDNS_UPSTREAM
EOF
chmod 0600 "$DIR/slowdns.env"

cat > /etc/systemd/system/slowdns.service <<EOF
[Unit]
Description=BUMIAYUVPN HC SlowDNS
After=network-online.target ssh.service
Wants=network-online.target

[Service]
Type=simple
User=root
WorkingDirectory=$DIR
EnvironmentFile=$DIR/slowdns.env
ExecStart=/usr/local/bin/slowdns-bmy -udp :${SLOWDNS_DNS_PORT} -privkey-file $DIR/server.key -record-type auto ${SLOWDNS_NS_HC} ${SLOWDNS_UPSTREAM}
Restart=on-failure
RestartSec=5
LimitNOFILE=1048576
UMask=0077

[Install]
WantedBy=multi-user.target
EOF

systemctl daemon-reload
systemctl enable --now slowdns.service
systemctl is-active --quiet slowdns.service || {
  journalctl -u slowdns.service -n 40 --no-pager >&2
  bmy_fail "SlowDNS did not start."
}
bmy_info "SlowDNS is active. Host: $SLOWDNS_HOST; NS HC: $SLOWDNS_NS_HC"
bmy_info "Public key: $DIR/server.pub"
bmy_info "Allow UDP $SLOWDNS_DNS_PORT in both VPS and provider firewalls; configure DNS delegation separately."
