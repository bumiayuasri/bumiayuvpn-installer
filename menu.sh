#!/usr/bin/env bash
set -Eeuo pipefail
ROOT_DIR="${BUMIAYUVPN_REPO_DIR:-/root/bumiayuvpn-installer}"
APP_DIR="${BUMIAYUVPN_APP_DIR:-/opt/bumiayuvpn/application}"
VENV_PY="${BUMIAYUVPN_VENV_DIR:-/opt/bumiayuvpn/venv}/bin/python"
ENV_FILE="${BUMIAYUVPN_CONFIG_DIR:-/etc/bumiayuvpn}/bumiayuvpn.env"
DB_FILE="${BUMIAYUVPN_DB_PATH:-/var/lib/bumiayuvpn/bot.db}"
[[ "$EUID" -eq 0 ]] || { echo "Run as root: sudo menu" >&2; exit 1; }
if [[ -f "$ENV_FILE" ]]; then set -a; source "$ENV_FILE"; set +a; fi
pause() { read -r -p "Press Enter to continue..." _; }
header() {
  clear 2>/dev/null || true
  printf '\033[32m'
  cat <<'ART'
╔══════════════════════════════════════════════╗
║          BUMIAYUVPN CONTROL PANEL            ║
║          STANDALONE • DEBIAN 12              ║
╚══════════════════════════════════════════════╝
ART
  printf '\033[0m'
}
service_status() {
  local unit
  for unit in ssh dropbear xray nginx slowdns bmyvpn-bot bmyvpn-quota bmyvpn-expiry; do
    printf '%-18s : ' "$unit"
    systemctl is-active "$unit" 2>/dev/null || true
  done
}
account_list() {
  [[ -x "$VENV_PY" && -f "$APP_DIR/database.py" ]] || { echo "Application/database not installed."; return 1; }
  BUMIAYUVPN_DB_PATH="$DB_FILE" PYTHONPATH="$APP_DIR" "$VENV_PY" - <<'PY'
import os, sqlite3
p=os.environ["BUMIAYUVPN_DB_PATH"]
if not os.path.isfile(p):
    print("Database not found:",p); raise SystemExit(1)
db=sqlite3.connect(p); db.row_factory=sqlite3.Row
rows=db.execute("SELECT id,telegram_id,protocol,username,expires_at,status,quota_bytes,used_bytes FROM accounts ORDER BY id DESC LIMIT 100").fetchall()
print(f"{'ID':<5} {'TELEGRAM':<14} {'PROTOCOL':<14} {'USERNAME':<16} {'EXPIRES':<12} {'STATUS':<14} {'USAGE':<16}")
print("-"*100)
for r in rows:
    quota=r["quota_bytes"] or 0; used=r["used_bytes"] or 0
    usage="Unlimited" if quota==0 else f"{used/1024**3:.2f}/{quota/1024**3:.0f} GiB"
    print(f"{r['id']:<5} {r['telegram_id']:<14} {r['protocol']:<14} {r['username']:<16} {str(r['expires_at'] or '-'):<12} {r['status']:<14} {usage:<16}")
print(f"\nShowing {len(rows)} latest records."); db.close()
PY
}
delete_account() {
  [[ -x "$VENV_PY" && -f "$APP_DIR/account_manager.py" ]] || { echo "Account manager not installed."; return 1; }
  read -r -p "Account database ID to revoke: " account_id
  [[ "$account_id" =~ ^[0-9]+$ ]] || { echo "Invalid ID."; return 1; }
  BUMIAYUVPN_DB_PATH="$DB_FILE" PYTHONPATH="$APP_DIR" "$VENV_PY" - "$account_id" <<'PY'
import os,sqlite3,sys
db=sqlite3.connect(os.environ["BUMIAYUVPN_DB_PATH"])
row=db.execute("SELECT id,telegram_id,protocol,username,expires_at,status FROM accounts WHERE id=?",(int(sys.argv[1]),)).fetchone()
print(row if row else "Account not found")
db.close()
PY
  read -r -p "Type DELETE-$account_id to revoke and release slot: " confirm
  [[ "$confirm" == "DELETE-$account_id" ]] || { echo "Cancelled."; return 1; }
  BUMIAYUVPN_DB_PATH="$DB_FILE" PYTHONPATH="$APP_DIR" "$VENV_PY" - "$account_id" <<'PY'
import account_manager,sys
account_manager.delete_account(int(sys.argv[1]))
print("Account revoked; slot released.")
PY
}
service_control() {
  local action unit confirm
  read -r -p "Action (start/stop/restart): " action
  [[ "$action" == start || "$action" == stop || "$action" == restart ]] || { echo "Invalid action."; return 1; }
  read -r -p "Service (ssh/dropbear/xray/nginx/slowdns/bmyvpn-bot/bmyvpn-quota/bmyvpn-expiry): " unit
  case "$unit" in ssh|dropbear|xray|nginx|slowdns|bmyvpn-bot|bmyvpn-quota|bmyvpn-expiry) ;; *) echo "Not allowed."; return 1 ;; esac
  if [[ "$unit" == ssh && "$action" != start ]]; then echo "Refusing to stop/restart SSH from menu."; return 1; fi
  if [[ "$unit" == slowdns && "$action" != start ]]; then echo "Use upstream SlowDNS service procedure for stop/restart."; return 1; fi
  read -r -p "Confirm $action $unit? Type YES: " confirm
  [[ "$confirm" == YES ]] || { echo "Cancelled."; return 1; }
  systemctl "$action" "$unit"
  systemctl --no-pager --full status "$unit" || true
}
while true; do
  header
  cat <<'MENU'
  1. Server information and service status
  2. List accounts
  3. Revoke/delete account
  4. Telegram Bot logs
  5. Backup now
  6. Restore backup
  7. Service management
  8. Update source
  9. Account creation setting (view only)
 10. Change domain / Telegram settings
 11. View online accounts
  0. Exit
MENU
  read -r -p "Select menu [0-11]: " choice
  case "$choice" in
    1) echo "Hostname: $(hostname)"; . /etc/os-release; echo "OS: $PRETTY_NAME"; uptime -p; hostname -I || true; echo; service_status; systemctl --failed --no-pager || true; pause ;;
    2) account_list || true; pause ;;
    3) delete_account || true; pause ;;
    4) journalctl -u bmyvpn-bot -n 80 --no-pager || true; pause ;;
    5) bash "$ROOT_DIR/backup.sh" || true; pause ;;
    6) read -r -p "Full path to backup archive: " archive; if [[ -f "$archive" ]]; then bash "$ROOT_DIR/restore.sh" "$archive"; else echo "Archive not found."; fi; pause ;;
    7) service_status; echo; service_control || true; pause ;;
    8) read -r -p "Type UPDATE-BUMIAYUVPN to update source: " confirm; if [[ "$confirm" == UPDATE-BUMIAYUVPN ]]; then bash "$ROOT_DIR/update.sh"; else echo "Cancelled."; fi; pause ;;
    9)
      current=$(grep '^ENABLE_ACCOUNT_CREATION=' "$ENV_FILE" | tail -n1 | cut -d= -f2- || true)
      [ "$current" = true ] || current=false
      echo '===== ACCOUNT CREATION SETTINGS ====='
      echo "Current status: $current"
      echo '1. ENABLE account creation'
      echo '2. DISABLE account creation'
      echo '0. Back'
      read -r -p 'Select [0-2]: ' setting_choice
      case "$setting_choice" in
        1)
          echo 'WARNING: Telegram users who pass the group check can request real VPN accounts.'
          echo 'Provisioning and client connectivity have not been fully tested end-to-end.'
          read -r -p 'Type ENABLE-ACCOUNT-CREATION to confirm: ' confirm
          if [ "$confirm" = ENABLE-ACCOUNT-CREATION ]; then
            sed -i '/^ENABLE_ACCOUNT_CREATION=/d' "$ENV_FILE"
            printf '\nENABLE_ACCOUNT_CREATION=true\n' >> "$ENV_FILE"
            chmod 600 "$ENV_FILE"
            systemctl restart bmyvpn-bot
            echo 'Account creation enabled; bot restarted.'
          else echo 'Cancelled.'; fi
          ;;
        2)
          read -r -p 'Type DISABLE-ACCOUNT-CREATION to confirm: ' confirm
          if [ "$confirm" = DISABLE-ACCOUNT-CREATION ]; then
            sed -i '/^ENABLE_ACCOUNT_CREATION=/d' "$ENV_FILE"
            printf '\nENABLE_ACCOUNT_CREATION=false\n' >> "$ENV_FILE"
            chmod 600 "$ENV_FILE"
            systemctl restart bmyvpn-bot
            echo 'Account creation disabled; bot restarted.'
          else echo 'Cancelled.'; fi
          ;;
        0) ;;
        *) echo 'Invalid selection.' ;;
      esac
      pause ;;
    10) bash "$ROOT_DIR/settings.sh" || true; pause ;;
    11) if [[ -x "$VENV_PY" && -f "$APP_DIR/online_manager.py" ]]; then BUMIAYUVPN_DB_PATH="$DB_FILE" PYTHONPATH="$APP_DIR" "$VENV_PY" "$APP_DIR/online_manager.py"; else echo "Online monitor is not installed."; fi; pause ;;
    0) exit 0 ;;
    *) echo "Invalid selection."; pause ;;
  esac
done
