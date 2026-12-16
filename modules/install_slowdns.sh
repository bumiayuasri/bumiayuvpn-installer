#!/usr/bin/env bash
set -Eeuo pipefail
ROOT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
source "$ROOT_DIR/modules/common.sh"
bmy_require_root
bmy_require_debian12
bmy_require_command file
bmy_require_command ss

# This is the exact HC-only binary from the archive supplied by the project
# owner. It must be committed at assets/slowdns before this installer runs.
BINARY="$ROOT_DIR/assets/slowdns"
[[ -s "$BINARY" ]] || bmy_fail "Missing assets/slowdns. The reviewed HC-only AMD64 binary has not yet been added to this repository."
file "$BINARY" | grep -q 'ELF 64-bit.*x86-64' || bmy_fail "assets/slowdns is not a Linux AMD64 executable."
EXPECTED_SHA256="4a455c89e219cc7d045beaf425f3870a023056bbe593aeb9be55f2f2948f98b7"
ACTUAL_SHA256="$(sha256sum "$BINARY" | awk '{print $1}')"
[[ "$ACTUAL_SHA256" == "$EXPECTED_SHA256" ]] || bmy_fail "SlowDNS binary checksum mismatch. Installation stopped."

# Never silently replace a DNS tunnel service created by a different installer.
UNIT=/etc/systemd/system/slowdns.service
if [[ -e "$UNIT" || -L "$UNIT" ]]; then
  bmy_fail "An existing slowdns.service was found. Refusing to overwrite or restart it."
fi

: "${SLOWDNS_HOST:?Set SLOWDNS_HOST (Host displayed in account details)}"
: "${SLOWDNS_NS_HC:?Set SLOWDNS_NS_HC (HTTP Custom SlowDNS domain)}"
: "${SLOWDNS_DNS_PORT:=53}"
: "${SLOWDNS_UPSTREAM:=127.0.0.1:22}"

bmy_valid_domain "$SLOWDNS_HOST" || bmy_fail "Invalid SLOWDNS_HOST."
bmy_valid_domain "$SLOWDNS_NS_HC" || bmy_fail "Invalid SLOWDNS_NS_HC."
[[ "$SLOWDNS_DNS_PORT" =~ ^[0-9]{1,5}$ ]] && ((10#$SLOWDNS_DNS_PORT > 0 && 10#$SLOWDNS_DNS_PORT <= 65535)) || bmy_fail "Invalid SLOWDNS_DNS_PORT."
[[ "$SLOWDNS_UPSTREAM" =~ ^(127\.0\.0\.1|localhost):[0-9]{1,5}$ ]] || bmy_fail "SLOWDNS_UPSTREAM must point to a local SSH service."

if ss -H -lun "sport = :$SLOWDNS_DNS_PORT" | grep -q .; then
  bmy_fail "UDP port $SLOWDNS_DNS_PORT is occupied. Existing DNS services are not stopped."
fi

install -d -m 0700 /etc/bumiayuvpn/slowdns
install -o root -g root -m 0755 "$BINARY" /usr/local/bin/slowdns-bmy

# The exact upstream-compatible command line is documented in
# docs/slowdns.md. Keep the private key and public key outside the repository.
DIR=/etc/bumiayuvpn/slowdns
if [[ ! -s "$DIR/server.key" && ! -e "$DIR/server.pub" ]]; then
  TMP="$(mktemp -d)"
  trap 'rm -rf "$TMP"' EXIT
  /usr/local/bin/slowdns-bmy -gen-key -privkey-file "$TMP/server.key" -pubkey-file "$TMP/server.pub"
  install -o root -g root -m 0600 "$TMP/server.key" "$DIR/server.key"
  install -o root -g root -m 0644 "$TMP/server.pub" "$DIR/server.pub"
fi
[[ -s "$DIR/server.key" && -s "$DIR/server.pub" ]] || bmy_fail "SlowDNS key pair is incomplete; refusing to replace existing key material."

cat > "$DIR/slowdns.env" <<EOF
SLOWDNS_HOST=$SLOWDNS_HOST
SLOWDNS_NS_HC=$SLOWDNS_NS_HC
SLOWDNS_DNS_PORT=$SLOWDNS_DNS_PORT
SLOWDNS_UPSTREAM=$SLOWDNS_UPSTREAM
EOF
chmod 0600 "$DIR/slowdns.env"

cat > /etc/systemd/system/slowdns.service <<EOF
[Unit]
Description=BUMIAYUVPN HC SlowDNS Server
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
  bmy_fail "SlowDNS service failed to start."
}
bmy_info "SlowDNS is active. Host: $SLOWDNS_HOST; NS HC: $SLOWDNS_NS_HC"
bmy_info "Public key: $DIR/server.pub"
bmy_info "Allow UDP $SLOWDNS_DNS_PORT in both VPS and provider firewalls; DNS delegation must point to this VPS."
