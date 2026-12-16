#!/usr/bin/env bash
set -Eeuo pipefail

ROOT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
source "$ROOT_DIR/modules/common.sh"
bmy_require_root
bmy_require_debian12
bmy_require_command file
bmy_require_command ss

# The HC-only binary is supplied in the archive and must be committed at this
# exact path. No external/unverified binary is downloaded.
BINARY="$ROOT_DIR/assets/slowdns"
[[ -s "$BINARY" ]] || bmy_fail "Missing assets/slowdns. Upload the inspected HC-only AMD64 binary before installing."
file "$BINARY" | grep -q 'ELF 64-bit.*x86-64' || bmy_fail "assets/slowdns is not a Linux AMD64 executable."

: "${SLOWDNS_HOST:?Set SLOWDNS_HOST (Host field)}"
: "${SLOWDNS_NS_HC:?Set SLOWDNS_NS_HC (HTTP Custom nameserver)}"
: "${SLOWDNS_DNS_PORT:=53}"
: "${SLOWDNS_UPSTREAM:=127.0.0.1:22}"
: "${SLOWDNS_LISTENER_IP:=auto}"

bmy_valid_domain "$SLOWDNS_HOST" || bmy_fail "Invalid SLOWDNS_HOST."
bmy_valid_domain "$SLOWDNS_NS_HC" || bmy_fail "Invalid SLOWDNS_NS_HC."
[[ "$SLOWDNS_DNS_PORT" =~ ^[0-9]{1,5}$ ]] && ((10#$SLOWDNS_DNS_PORT > 0 && 10#$SLOWDNS_DNS_PORT <= 65535)) || bmy_fail "Invalid SLOWDNS_DNS_PORT."
[[ "$SLOWDNS_UPSTREAM" =~ ^(127\.0\.0\.1|localhost):[0-9]{1,5}$ ]] || bmy_fail "SLOWDNS_UPSTREAM must be a local SSH endpoint."

# The inspected upstream installer checks the selected address, listener
# collisions, service identity, key-pair integrity and scoped NOTRACK rules.
# We keep its per-folder service/key layout in a private application directory.
WORK_DIR=/opt/bumiayuvpn/slowdns
install -d -o root -g root -m 0700 "$WORK_DIR"
install -o root -g root -m 0755 "$BINARY" "$WORK_DIR/slowdns"

# Use the bundled standalone installer when it is available. It is separate
# from this wrapper so its systemd ExecStartPre/ExecStopPost hooks stay stable.
UPSTREAM="$ROOT_DIR/assets/slowdns-install.sh"
[[ -s "$UPSTREAM" ]] || bmy_fail "Missing assets/slowdns-install.sh (reviewed upstream installer)."

install -o root -g root -m 0755 "$UPSTREAM" "$WORK_DIR/install.sh"

export SLOWDNS_LISTENER_IP SLOWDNS_DNS_PORT SLOWDNS_NS_HC SLOWDNS_UPSTREAM
cd "$WORK_DIR"
bash ./install.sh install
[[ -s "$WORK_DIR/server.pub" ]] || bmy_fail "SlowDNS public key was not created."
install -d -m 0700 /etc/bumiayuvpn/slowdns
install -m 0600 "$WORK_DIR/server.key" /etc/bumiayuvpn/slowdns/server.key
install -m 0644 "$WORK_DIR/server.pub" /etc/bumiayuvpn/slowdns/server.pub
bmy_info "SlowDNS installed. Host: $SLOWDNS_HOST; NS HC: $SLOWDNS_NS_HC"
bmy_info "Public key: /etc/bumiayuvpn/slowdns/server.pub"
