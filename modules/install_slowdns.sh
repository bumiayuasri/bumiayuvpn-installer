#!/usr/bin/env bash
set -Eeuo pipefail
source "$(dirname "$0")/common.sh"
bmy_require_root
bmy_require_debian12

cat >&2 <<'MSG'
[SAFE STOP] SlowDNS server implementation is not yet included.

The old VPS used an autoscript-provided SlowDNS daemon and key layout. A truly
standalone module must select and pin a maintained implementation, define its
protocol/ports, generate and protect keys, install a systemd unit, and verify
client interoperability. This module intentionally does not install an
unverified third-party binary or claim SlowDNS is ready.
MSG
exit 2
