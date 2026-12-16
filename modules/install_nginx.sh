#!/usr/bin/env bash
set -Eeuo pipefail
source "$(dirname "$0")/common.sh"
bmy_require_root
bmy_require_debian12
export DEBIAN_FRONTEND=noninteractive
apt-get update
apt-get install -y --no-install-recommends nginx certbot python3-certbot-nginx
nginx -t
systemctl enable nginx
bmy_info "Nginx and Certbot installed. No site or certificate changed."
