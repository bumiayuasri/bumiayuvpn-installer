#!/usr/bin/env bash
set -Eeuo pipefail
source "$(dirname "$0")/common.sh"
bmy_require_root
bmy_require_debian12

export DEBIAN_FRONTEND=noninteractive
apt-get update
apt-get install -y --no-install-recommends \
  ca-certificates curl wget unzip jq git python3 python3-venv \
  python3-pip sqlite3 nginx certbot python3-certbot-nginx \
  openssl dnsutils iproute2 procps sudo cron
bmy_info "Base Debian dependencies installed."
