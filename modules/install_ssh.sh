#!/usr/bin/env bash
set -Eeuo pipefail
source "$(dirname "$0")/common.sh"
bmy_require_root
bmy_require_debian12
export DEBIAN_FRONTEND=noninteractive
apt-get update
apt-get install -y --no-install-recommends openssh-server dropbear
getent group vpnusers >/dev/null || groupadd --system vpnusers
install -d -m 0755 /etc/security/limits.d
cat > /etc/security/limits.d/99-bmyvpn-vpnusers.conf <<'LIMIT'
@vpnusers - maxlogins 1
LIMIT
if ! grep -qE '^[[:space:]]*session[[:space:]]+required[[:space:]]+pam_limits\.so' /etc/pam.d/sshd; then
  printf '\nsession required pam_limits.so\n' >> /etc/pam.d/sshd
fi
sshd -t
systemctl enable ssh
bmy_info "SSH packages and vpnusers group are ready. Existing SSH port/auth configuration was not changed."
