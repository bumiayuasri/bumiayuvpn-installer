#!/usr/bin/env bash
set -Eeuo pipefail

bmy_fail() { printf '[ERROR] %s\n' "$*" >&2; exit 1; }
bmy_info() { printf '[INFO] %s\n' "$*"; }
bmy_require_root() { [[ "$EUID" -eq 0 ]] || bmy_fail "Run this installer as root."; }
bmy_require_debian12() {
  [[ -r /etc/os-release ]] || bmy_fail "Cannot read /etc/os-release."
  . /etc/os-release
  [[ "${ID:-}" == debian && "${VERSION_ID%%.*}" == 12 ]] || bmy_fail "Only Debian 12 is supported."
  [[ "$(dpkg --print-architecture)" == amd64 ]] || bmy_fail "Only amd64 is supported."
}
bmy_require_command() { command -v "$1" >/dev/null 2>&1 || bmy_fail "Required command missing: $1"; }
bmy_valid_domain() {
  local d="$1"
  [[ "$d" =~ ^([A-Za-z0-9]([A-Za-z0-9-]{0,61}[A-Za-z0-9])?\.)+[A-Za-z]{2,63}$ ]]
}
