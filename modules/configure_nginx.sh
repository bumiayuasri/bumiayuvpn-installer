#!/usr/bin/env bash
set -Eeuo pipefail
ROOT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
source "$ROOT_DIR/modules/common.sh"
bmy_require_root
bmy_require_debian12

: "${VPN_DOMAIN:?Set VPN_DOMAIN in the environment file}"
: "${ACME_EMAIL:?Set ACME_EMAIL in the environment file}"
bmy_valid_domain "$VPN_DOMAIN" || bmy_fail "VPN_DOMAIN is not a valid DNS name."

SITE="/etc/nginx/sites-available/bumiayuvpn"
ENABLED="/etc/nginx/sites-enabled/bumiayuvpn"
WEBROOT="/var/www/letsencrypt"
install -d -m 0755 "$WEBROOT/.well-known/acme-challenge"

# Start with HTTP-only ACME challenge routing; do not reference a certificate
# before Certbot has created it.
cat > "$SITE" <<EOF
server {
    listen 80;
    listen [::]:80;
    server_name $VPN_DOMAIN;

    location ^~ /.well-known/acme-challenge/ {
        root $WEBROOT;
        default_type "text/plain";
        try_files \$uri =404;
    }
    location / { return 404; }
}
EOF
ln -sfn "$SITE" "$ENABLED"
nginx -t
systemctl enable --now nginx
systemctl reload nginx

certbot certonly --webroot -w "$WEBROOT" \
  -d "$VPN_DOMAIN" --email "$ACME_EMAIL" \
  --agree-tos --non-interactive --keep-until-expiring

CERT="/etc/letsencrypt/live/$VPN_DOMAIN"
[[ -s "$CERT/fullchain.pem" && -s "$CERT/privkey.pem" ]] || bmy_fail "Let's Encrypt certificate was not created."

# Install the HTTPS reverse-proxy template only after certificate exists.
TEMPLATE="$ROOT_DIR/config/nginx-xray.conf.template"
[[ -s "$TEMPLATE" ]] || bmy_fail "Missing Nginx Xray template."
TMP="$(mktemp)"
trap 'rm -f "$TMP"' EXIT
sed "s/__VPN_DOMAIN__/$VPN_DOMAIN/g" "$TEMPLATE" > "$TMP"
install -m 0644 "$TMP" "$SITE"
nginx -t
systemctl reload nginx
bmy_info "Nginx reverse proxy and TLS certificate configured for $VPN_DOMAIN."
