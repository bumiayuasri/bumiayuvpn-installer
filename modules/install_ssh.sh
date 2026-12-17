#!/usr/bin/env bash
set -Eeuo pipefail
ROOT_DIR="$(cd -- "$(dirname -- "\${BASH_SOURCE[0]}")/.." && pwd -P)"
source "$ROOT_DIR/modules/common.sh"
bmy_require_root
bmy_require_debian12
bmy_require_command ss
bmy_require_command sshd
export DEBIAN_FRONTEND=noninteractive

SSH_PORT="\${SSH_PORT:-22}"
DROPBEAR_PORT="\${DROPBEAR_PORT:-109}"
VPN_GROUP="\${VPN_GROUP:-vpnusers}"

[[ "$SSH_PORT" =~ ^[0-9]{1,5}$ ]] && ((SSH_PORT >= 1 && SSH_PORT <= 65535)) ||
  bmy_fail "SSH_PORT is invalid."
[[ "$DROPBEAR_PORT" =~ ^[0-9]{1,5}$ ]] && ((DROPBEAR_PORT >= 1 && DROPBEAR_PORT <= 65535)) ||
  bmy_fail "DROPBEAR_PORT is invalid."
[[ "$SSH_PORT" != "$DROPBEAR_PORT" ]] || bmy_fail "SSH_PORT and DROPBEAR_PORT must differ."

# Do not disturb an existing SSH daemon or its configuration.
if systemctl is-active --quiet ssh.service || systemctl is-active --quiet sshd.service; then
  CURRENT_SSH_PORTS="$(ss -H -lntp | awk '/sshd/ {print $4}' || true)"
  if [[ -n "$CURRENT_SSH_PORTS" ]] && ! grep -Eq "(:|\])\${SSH_PORT}$" <<<"$CURRENT_SSH_PORTS"; then
    bmy_fail "Existing sshd does not appear to listen on configured SSH_PORT=\${SSH_PORT}. Review manually."
  fi
fi

# Dropbear must never take over port 22. Refuse if the requested port is held
# by another process, and preserve any pre-existing unmanaged config.
if ss -H -lnt "( sport = :$DROPBEAR_PORT )" | grep -q .; then
  bmy_fail "DROPBEAR_PORT=\${DROPBEAR_PORT} is already occupied; no listener was changed."
fi

apt-get update
apt-get install -y --no-install-recommends openssh-server dropbear

if ! getent group "$VPN_GROUP" >/dev/null; then
  groupadd --system "$VPN_GROUP"
fi

DEFAULT_FILE="/etc/default/dropbear"
if [[ -e "$DEFAULT_FILE" ]]; then
  grep -Fq "# BUMIAYUVPN-MANAGED" "$DEFAULT_FILE" ||
    bmy_fail "$DEFAULT_FILE exists and is not marked BUMIAYUVPN-managed; refusing to overwrite."
else
  cat > "$DEFAULT_FILE" <<EOF
# BUMIAYUVPN-MANAGED
NO_START=0
DROPBEAR_PORT=$DROPBEAR_PORT
DROPBEAR_EXTRA_ARGS="-w -g"
DROPBEAR_BANNER=""
DROPBEAR_RECEIVE_WINDOW=65536
EOF
fi

if ! grep -Eq "^DROPBEAR_PORT=$DROPBEAR_PORT$" "$DEFAULT_FILE"; then
  bmy_fail "Managed Dropbear config port differs from requested $DROPBEAR_PORT; review before changing it."
fi

install -d -m 0755 /etc/security/limits.d
LIMIT_FILE="/etc/security/limits.d/99-bmyvpn-vpnusers.conf"
if [[ -e "$LIMIT_FILE" ]]; then
  grep -Fq "# BUMIAYUVPN-MANAGED" "$LIMIT_FILE" ||
    bmy_fail "$LIMIT_FILE exists and is not managed by BUMIAYUVPN."
else
  cat > "$LIMIT_FILE" <<EOF
# BUMIAYUVPN-MANAGED
@$VPN_GROUP - maxlogins 1
EOF
fi

PAM_FILE="/etc/pam.d/sshd"
if ! grep -qE '^[[:space:]]*session[[:space:]]+required[[:space:]]+pam_limits\.so' "$PAM_FILE"; then
  printf '\nsession required pam_limits.so\n' >> "$PAM_FILE"
fi

sshd -t
systemctl enable ssh
systemctl enable --now dropbear
systemctl is-active --quiet dropbear ||
  bmy_fail "Dropbear did not start; inspect journalctl -u dropbear."
ss -H -lnt "( sport = :$DROPBEAR_PORT )" | grep -q . ||
  bmy_fail "Dropbear is active but not listening on port $DROPBEAR_PORT."

bmy_info "OpenSSH remains on its existing configuration (expected SSH port $SSH_PORT)."
bmy_info "Dropbear is active on TCP $DROPBEAR_PORT; one-login limit configured for $VPN_GROUP."
