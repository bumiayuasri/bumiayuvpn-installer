#!/usr/bin/env bash
set -Eeuo pipefail

ROOT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)"
source "$ROOT_DIR/modules/common.sh"
bmy_require_root
bmy_require_debian12
bmy_require_command file
bmy_require_command sha256sum
bmy_require_command ss
bmy_require_command ip

SOURCE_BINARY="$ROOT_DIR/assets/slowdns"
SOURCE_INSTALLER="$ROOT_DIR/vendor/slowdns/install.sh"
EXPECTED_SHA256="4a455c89e219cc7d045beaf425f3870a023056bbe593aeb9be55f2f2948f98b7"

[[ -s "$SOURCE_BINARY" ]] || bmy_fail "Missing assets/slowdns."
[[ -s "$SOURCE_INSTALLER" ]] || bmy_fail "Missing vendor/slowdns/install.sh."
file "$SOURCE_BINARY" | grep -q 'ELF 64-bit.*x86-64' || bmy_fail "SlowDNS binary is not Linux AMD64."
ACTUAL_SHA256="$(sha256sum "$SOURCE_BINARY" | awk '{print $1}')"
[[ "$ACTUAL_SHA256" == "$EXPECTED_SHA256" ]] || bmy_fail "SlowDNS binary checksum mismatch."

: "${SLOWDNS_HOST:?Set SLOWDNS_HOST (account display host)}"
: "${PUBLIC_IP:?Set PUBLIC_IP to the VPS public IPv4 address}"
: "${SLOWDNS_NS_HC:?Set SLOWDNS_NS_HC (HTTP Custom SlowDNS domain)}"
: "${SLOWDNS_DNS_PORT:=53}"
: "${SLOWDNS_UPSTREAM:=127.0.0.1:22}"

bmy_valid_domain "$SLOWDNS_HOST" || bmy_fail "Invalid SLOWDNS_HOST."
python3 - "$PUBLIC_IP" <<'PY'
import ipaddress
import sys
try:
    address = ipaddress.ip_address(sys.argv[1])
except ValueError:
    raise SystemExit("PUBLIC_IP must be a valid IP address")
if address.version != 4 or address.is_loopback or address.is_link_local:
    raise SystemExit("PUBLIC_IP must be a public IPv4 address")
PY
bmy_valid_domain "$SLOWDNS_NS_HC" || bmy_fail "Invalid SLOWDNS_NS_HC."
[[ "$SLOWDNS_DNS_PORT" == "53" ]] || bmy_fail "The reviewed upstream integration currently supports direct UDP 53 only."
[[ "$SLOWDNS_UPSTREAM" =~ ^(127\.0\.0\.1|localhost):[0-9]{1,5}$ ]] || bmy_fail "SLOWDNS_UPSTREAM must point to local SSH."

INSTALL_DIR="/opt/bumiayuvpn/slowdns"
install -d -o root -g root -m 0755 /opt/bumiayuvpn
install -d -o root -g root -m 0755 "$INSTALL_DIR"

if [[ -e "$INSTALL_DIR/slowdns" ]]; then
  EXISTING_SHA="$(sha256sum "$INSTALL_DIR/slowdns" | awk '{print $1}')"
  [[ "$EXISTING_SHA" == "$EXPECTED_SHA256" ]] || bmy_fail "Existing SlowDNS binary differs; refusing to overwrite."
else
  install -o root -g root -m 0755 "$SOURCE_BINARY" "$INSTALL_DIR/slowdns"
fi

if [[ -e "$INSTALL_DIR/install.sh" ]]; then
  cmp -s "$SOURCE_INSTALLER" "$INSTALL_DIR/install.sh" ||
    bmy_fail "Existing upstream installer differs; refusing to overwrite."
else
  install -o root -g root -m 0755 "$SOURCE_INSTALLER" "$INSTALL_DIR/install.sh"
fi

# The upstream script owns IP-family detection, UDP conflict checks, key
# generation, systemd hooks, scoped NOTRACK, cleanup and listener verification.
# First install is non-interactive: auto-detect addresses, UDP 53, configured
# HC domain and local SSH upstream. Existing upstream config/keys are reused.
if [[ -s "$INSTALL_DIR/slowdns.env" ]]; then
  bash "$INSTALL_DIR/install.sh" install
else
  # Bind to the primary interface address, not wildcard UDP :53. This avoids
  # colliding with systemd-resolved loopback stub listeners and works behind NAT.
  LISTEN_IP="$(ip -4 route get 1.1.1.1 | awk '
    { for (i=1; i<=NF; i++) if ($i=="src") { print $(i+1); exit } }
  ')"
  [[ -n "$LISTEN_IP" ]] || bmy_fail "Could not determine VPS interface IPv4 address."
  printf '%s\n53\n%s\n%s\n' "$LISTEN_IP" "$SLOWDNS_NS_HC" "$SLOWDNS_UPSTREAM" |
    bash "$INSTALL_DIR/install.sh" install
fi

systemctl is-active --quiet slowdns.service ||
  bmy_fail "Upstream SlowDNS did not become active."
[[ -s "$INSTALL_DIR/server.pub" ]] ||
  bmy_fail "SlowDNS public key is missing after installation."

FINAL_SHA="$(sha256sum "$INSTALL_DIR/slowdns" | awk '{print $1}')"
[[ "$FINAL_SHA" == "$EXPECTED_SHA256" ]] ||
  bmy_fail "Installed SlowDNS binary checksum changed."

bmy_info "Upstream HC SlowDNS is active; upstream listener verification passed."
bmy_info "Public key: $INSTALL_DIR/server.pub"
bmy_info "Host shown in account details: $SLOWDNS_HOST"
bmy_info "Allow UDP 53 in VPS/provider firewalls and configure DNS delegation."
