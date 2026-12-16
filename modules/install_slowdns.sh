#!/usr/bin/env bash
set -Eeuo pipefail

ROOT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
source "$ROOT_DIR/modules/common.sh"
bmy_require_root
bmy_require_debian12

# The exact HC-only AMD64 binary and its upstream installer were inspected
# from the user's supplied archive. The binary itself must be present at
# assets/slowdns before this module can install it.
BINARY="$ROOT_DIR/assets/slowdns"
UPSTREAM_INSTALLER="$ROOT_DIR/modules/slowdns-upstream-install.sh"

[[ -s "$BINARY" ]] || bmy_fail "Missing assets/slowdns. The binary must be committed or supplied before installing SlowDNS."
[[ -s "$UPSTREAM_INSTALLER" ]] || bmy_fail "Missing modules/slowdns-upstream-install.sh."
file "$BINARY" | grep -q 'ELF 64-bit.*x86-64' || bmy_fail "SlowDNS binary is not Linux AMD64."

install -d -m 0700 /opt/bumiayuvpn/slowdns
install -m 0755 "$BINARY" /opt/bumiayuvpn/slowdns/slowdns
install -m 0755 "$UPSTREAM_INSTALLER" /opt/bumiayuvpn/slowdns/install.sh

# Preserve existing key/config state if the service was already installed.
# The upstream installer validates ownership, service identity, UDP listeners,
# address binding and scoped NOTRACK hooks before it writes or restarts.
if [[ -f /opt/bumiayuvpn/slowdns/slowdns.env ]]; then
  exec bash /opt/bumiayuvpn/slowdns/install.sh install
fi

cat <<'MSG'
SlowDNS binary and installer are staged.
The first-time configuration is interactive. Run:
  bash /opt/bumiayuvpn/slowdns/install.sh install

Choose UDP 53, enter the SlowDNS domain, and use 127.0.0.1:22
as the SSH upstream when SSH listens locally on port 22.
The installer generates server.key and server.pub and creates slowdns.service.
Do not enable public account creation until the service and HTTP Custom client
have been verified.
MSG
