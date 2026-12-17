#!/usr/bin/env bash
set -Eeuo pipefail
ROOT_DIR="$(cd -- "$(dirname -- "\${BASH_SOURCE[0]}")/.." && pwd -P)"
source "$ROOT_DIR/modules/common.sh"
bmy_require_root
bmy_require_debian12
bmy_require_command ss
export DEBIAN_FRONTEND=noninteractive

SSH_PORT="\${SSH_PORT:-22}"
DROPBEAR_PORT="\${DROPBEAR_PORT:-109}"
VPN_GROUP="\${VPN_GROUP:-vpnusers}"

[[ "$SSH_PORT" =~ ^[0-9]{1,5}$ ]] && ((SSH_PORT >= 1 && SSH_PORT <= 65535)) ||
  bmy_fail "SSH_PORT is invalid."
[[ "$DROPBEAR_PORT" =~ ^[0-9]{1,5}$ ]] && ((DROPBEAR_PORT >= 1 && DROPBEAR_PORT <= 65535)) ||
  bmy_fail "DROPBEAR_PORT is invalid."
[[ "$SSH_PORT" != "$DROPBEAR_PORT" ]] || bmy_fail "SSH_PORT and DROPBEAR_PORT must differ."

# Preserve the current administrative SSH daemon. Do not alter sshd_config.
if systemctl is-active --quiet ssh.service || systemctl is-active --quiet sshd.service; then
  CURRENT_SSH_PORTS="$(ss -H -lntp | awk '/sshd/ {print $4}' || true)"
  if [[ -n "$CURRENT_SSH_PORTS" ]] && ! grep -Eq "(:|\])\${SSH_PORT}$" <<<"$CURRENT_SSH_PORTS"; then
    bmy_fail "Existing sshd does not appear to listen on configured SSH_PORT=\${SSH_PORT}; refusing to continue."
  fi
fi

if systemctl is-active --quiet dropbear.service; then
  bmy_fail "Dropbear is already active. Review its current configuration before running this first-install module."
fi
if ss -H -lnt "( sport = :$DROPBEAR_PORT )" | grep -q .; then
  bmy_fail "DROPBEAR_PORT=$DROPBEAR_PORT is already occupied."
fi

# Configure NO_START=1 before installing Dropbear. Debian package post-install
# scripts then cannot accidentally bind Dropbear to port 22 during apt install.
DEFAULT_FILE="/etc/default/dropbear"
if [[ -e "$DEFAULT_FILE" && ! -f "$DEFAULT_FILE" ]]; then
  bmy_fail "$DEFAULT_FILE exists but is not a regular file."
fi
if [[ -f "$DEFAULT_FILE" && ! -e "$DEFAULT_FILE.bmyvpn.bak" ]]; then
  cp -a "$DEFAULT_FILE" "$DEFAULT_FILE.bmyvpn.bak"
fi

python3 - "$DEFAULT_FILE" "$DROPBEAR_PORT" "1" <<'PY'
import pathlib
import re
import sys

path = pathlib.Path(sys.argv[1])
port, no_start = sys.argv[2], sys.argv[3]
text = path.read_text() if path.exists() else ""
managed = {
    "NO_START": no_start,
    "DROPBEAR_PORT": port,
    "DROPBEAR_EXTRA_ARGS": '"-w -g"',
}
out, seen = [], set()
for line in text.splitlines():
    match = re.match(r"^\s*(NO_START|DROPBEAR_PORT|DROPBEAR_EXTRA_ARGS)\s*=", line)
    if match:
        key = match.group(1)
        if key not in seen:
            out.append(f"{key}={managed[key]}")
            seen.add(key)
    else:
        out.append(line)
for key, value in managed.items():
    if key not in seen:
        out.append(f"{key}={value}")
if not any(line.strip() == "# BUMIAYUVPN-MANAGED" for line in out):
    out.insert(0, "# BUMIAYUVPN-MANAGED")
path.write_text("\n".join(out).rstrip() + "\n")
PY

apt-get update
apt-get install -y --no-install-recommends openssh-server dropbear
command -v sshd >/dev/null 2>&1 || bmy_fail "OpenSSH server binary is missing."

if ! getent group "$VPN_GROUP" >/dev/null; then
  groupadd --system "$VPN_GROUP"
fi

# Turn on only after the package has read the safe NO_START=1 setting.
python3 - "$DEFAULT_FILE" <<'PY'
import pathlib
import re
import sys

path = pathlib.Path(sys.argv[1])
text = path.read_text()
text, count = re.subn(r"(?m)^\s*NO_START\s*=.*$", "NO_START=0", text, count=1)
if count != 1:
    raise SystemExit("Could not safely set NO_START=0")
path.write_text(text)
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
  bmy_fail "Dropbear is active but not listening on TCP $DROPBEAR_PORT."

bmy_info "OpenSSH configuration was preserved; expected SSH port: $SSH_PORT."
bmy_info "Dropbear is active on TCP $DROPBEAR_PORT; maxlogins=1 configured for $VPN_GROUP."
