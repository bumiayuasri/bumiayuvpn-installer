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
if [[ -e "$DEFAULT_FILE" && ! -f "$DEFAULT_FILE" ]]; then
  bmy_fail "$DEFAULT_FILE exists but is not a regular file."
fi
if [[ -f "$DEFAULT_FILE" && ! -e "$DEFAULT_FILE.bmyvpn.bak" ]]; then
  cp -a "$DEFAULT_FILE" "$DEFAULT_FILE.bmyvpn.bak"
fi
# Debian's package normally creates this file during apt installation. Update
# only the three Dropbear settings owned by this installer; preserve all other
# administrator/package settings and retain a one-time backup.
python3 - "$DEFAULT_FILE" "$DROPBEAR_PORT" <<'PY'
import pathlib
import re
import sys

path = pathlib.Path(sys.argv[1])
port = sys.argv[2]
text = path.read_text() if path.exists() else ""
managed = {
    "NO_START": "0",
    "DROPBEAR_PORT": port,
    "DROPBEAR_EXTRA_ARGS": '"-w -g"',
}
lines = text.splitlines()
out = []
seen = set()
for line in lines:
    match = re.match(r"^\\s*(NO_START|DROPBEAR_PORT|DROPBEAR_EXTRA_ARGS)\\s*=", line)
    if match:
        key = match.group(1)
        if key not in seen:
            out.append(f"{key}={managed[key]}")
            seen.add(key)
        continue
    out.append(line)
for key, value in managed.items():
    if key not in seen:
        out.append(f"{key}={value}")
if not any(line.strip() == "# BUMIAYUVPN-MANAGED" for line in out):
    out.insert(0, "# BUMIAYUVPN-MANAGED")
path.write_text("\\n".join(out).rstrip() + "\\n")
PY
grep -Eq "^DROPBEAR_PORT=$DROPBEAR_PORT$" "$DEFAULT_FILE" ||
  bmy_fail "Dropbear port configuration did not persist."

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
