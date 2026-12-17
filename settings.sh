#!/usr/bin/env bash
set -Eeuo pipefail
[[ "$EUID" -eq 0 ]] || { echo "Run as root." >&2; exit 1; }
ENV_FILE="${BUMIAYUVPN_CONFIG_DIR:-/etc/bumiayuvpn}/bumiayuvpn.env"
[[ -f "$ENV_FILE" ]] || { echo "Config not found: $ENV_FILE"; exit 1; }
python3 - "$ENV_FILE" <<'PY'
import pathlib, re, shlex, shutil, tempfile, termios
from datetime import datetime
import sys
path=pathlib.Path(sys.argv[1])
tty_in=open("/dev/tty","r",encoding="utf-8")
tty_out=open("/dev/tty","w",encoding="utf-8")
def ask(prompt):
    tty_out.write(prompt); tty_out.flush()
    value=tty_in.readline()
    if value == "":
        raise SystemExit("Interactive terminal unavailable; no changes saved.")
    return value.rstrip("\\r\\n")

def ask_secret(prompt):
    tty.write(prompt); tty.flush()
    fd=tty_in.fileno()
    old=termios.tcgetattr(fd)
    new=old.copy()
    new[3] &= ~termios.ECHO
    try:
        termios.tcsetattr(fd, termios.TCSADRAIN, new)
        value=tty.readline()
    finally:
        termios.tcsetattr(fd, termios.TCSADRAIN, old)
    tty.write("\\n"); tty.flush()
    if value == "":
        raise SystemExit("Interactive terminal unavailable; no changes saved.")
    return value.rstrip("\\r\\n")
keys=("VPN_DOMAIN","CHANNEL_ID","BOT_TOKEN","ADMIN_ID")
current={}
for line in path.read_text().splitlines():
    if "=" in line and not line.lstrip().startswith("#"):
        k,v=line.split("=",1)
        if k in keys:
            try: current[k]=shlex.split(v)[0] if v.strip() else ""
            except ValueError: current[k]=""
print("Current settings:")
for k in keys:
    v=current.get(k,"")
    print(f"  {k}: " + ("(configured; hidden)" if k=="BOT_TOKEN" and v else (v or "(empty)")))
values={}
for k in keys:
    v=ask_secret("New BOT_TOKEN (blank keeps current): ") if k=="BOT_TOKEN" else ask(f"New {k} (blank keeps current): ")
    values[k]=v.strip() or current.get(k,"")
domain=values["VPN_DOMAIN"]
if not re.fullmatch(r"(?=.{1,253}$)(?:[A-Za-z0-9](?:[A-Za-z0-9-]{0,61}[A-Za-z0-9])?)(?:\.(?:[A-Za-z0-9](?:[A-Za-z0-9-]{0,61}[A-Za-z0-9])?))*",domain):
    raise SystemExit("Invalid VPN_DOMAIN; nothing saved.")
if not re.fullmatch(r"-?[0-9]+",values["CHANNEL_ID"]):
    raise SystemExit("CHANNEL_ID must be numeric; nothing saved.")
if not re.fullmatch(r"[0-9]+",values["ADMIN_ID"]):
    raise SystemExit("ADMIN_ID must be numeric; nothing saved.")
if not re.fullmatch(r"[0-9]+:[A-Za-z0-9_-]{20,}",values["BOT_TOKEN"]):
    raise SystemExit("BOT_TOKEN format invalid; nothing saved.")
backup=path.with_name(path.name+".bak-"+datetime.utcnow().strftime("%Y%m%dT%H%M%SZ"))
shutil.copy2(path,backup)
lines=path.read_text().splitlines()
out=[]; seen=set()
for line in lines:
    if "=" in line and not line.lstrip().startswith("#") and line.split("=",1)[0] in values:
        k=line.split("=",1)[0]
        if k not in seen: out.append(k+"="+shlex.quote(values[k])); seen.add(k)
    else: out.append(line)
for k in keys:
    if k not in seen: out.append(k+"="+shlex.quote(values[k]))
fd,name=tempfile.mkstemp(prefix=path.name+".",dir=str(path.parent))
with open(fd,"w",encoding="utf-8",closefd=True) as f: f.write("\n".join(out)+"\n")
tmp=pathlib.Path(name); tmp.chmod(0o600); tmp.replace(path)
print("Settings saved. Backup:",backup)
PY
read -r -p "Restart Telegram bot now? Type RESTART-BOT: " confirm
if [[ "$confirm" == RESTART-BOT ]]; then
  systemctl restart bmyvpn-bot
  systemctl --no-pager --full status bmyvpn-bot || true
else
  echo "Bot not restarted."
fi
echo "NOTE: changing VPN_DOMAIN only updates the saved value. DNS, TLS certificate, Nginx and Xray domain migration must be applied separately."
