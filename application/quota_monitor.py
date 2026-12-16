import json
import logging
import os
import subprocess
import time

import database
import xray_manager

XRAY = os.getenv("XRAY_BINARY", "/usr/local/bin/xray")
API = os.getenv("XRAY_API", "127.0.0.1:10085")
QUOTA_BYTES = int(os.getenv("XRAY_QUOTA_GIB", "10")) * 1024**3
INTERVAL = max(10, int(os.getenv("QUOTA_CHECK_INTERVAL", "30")))

logging.basicConfig(level=logging.INFO, format="%(asctime)s %(levelname)s %(message)s")
log = logging.getLogger("bumiayuvpn.quota")


def get_xray_epoch():
    result = subprocess.run(
        ["systemctl", "show", "xray", "-p", "MainPID", "--value"],
        capture_output=True, text=True, check=True, timeout=10
    )
    pid = int(result.stdout.strip())
    if pid <= 0:
        raise RuntimeError("Xray is not running")
    with open(f"/proc/{pid}/stat", encoding="utf-8") as stream:
        content = stream.read()
    fields = content[content.rfind(")") + 2:].split()
    return f"{pid}:{fields[19]}"


def read_stats(email):
    result = subprocess.run(
        [XRAY, "api", "statsquery", f"--server={API}", "-pattern",
         f"user>>>{email}>>>traffic>>>"],
        capture_output=True, text=True, timeout=15
    )
    if result.returncode:
        raise RuntimeError(result.stderr or result.stdout)
    data = json.loads(result.stdout or "{}")
    entries = data.get("stat", data.get("stats", []))
    if isinstance(entries, dict):
        entries = [entries]
    up = down = 0
    for item in entries:
        value = int(item.get("value", 0))
        if item.get("name", "").endswith(">>>uplink"):
            up = value
        elif item.get("name", "").endswith(">>>downlink"):
            down = value
    return up, down


def revoke_account(protocol, email):
    for tag in xray_manager.PROTOCOLS[protocol]["tags"]:
        try:
            xray_manager.run_api(["rmu", f"--server={API}", f"-tag={tag}", email])
        except Exception as exc:
            if "not found" not in str(exc).lower():
                raise
    for tag in xray_manager.PROTOCOLS[protocol]["tags"]:
        raw = xray_manager.run_api([
            "inbounduser", f"--server={API}", f"-tag={tag}", f"-email={email}"
        ])
        data = json.loads(raw or "{}")
        if any(user.get("email") == email for user in data.get("users", [])):
            raise RuntimeError(f"Account still present in inbound {tag}")
    return True


def process_accounts():
    with database.connect() as db:
        accounts = db.execute("""
            SELECT * FROM accounts
            WHERE status='active'
              AND protocol IN ('vless','vmess','trojan','shadowsocks')
        """).fetchall()

    for account in accounts:
        email = account["credential"]
        if not email or not email.endswith("@bumiayu"):
            log.error("Invalid Xray identity for account %s", account["id"])
            continue
        try:
            epoch_before = get_xray_epoch()
            up, down = read_stats(email)
            epoch_after = get_xray_epoch()
            if epoch_before != epoch_after:
                log.warning("Xray restarted while reading %s; sample skipped", email)
                continue

            old_epoch = account["stats_epoch"]
            old_up = account["stats_up"] or 0
            old_down = account["stats_down"] or 0
            if old_epoch == epoch_after:
                delta_up = max(0, up - old_up)
                delta_down = max(0, down - old_down)
            else:
                delta_up, delta_down = up, down

            used = (account["used_bytes"] or 0) + delta_up + delta_down
            quota = account["quota_bytes"] or QUOTA_BYTES
            if used >= quota:
                log.warning("Quota exhausted: %s", email)
                revoke_account(account["protocol"], email)
                database.release_account(account["id"], "quota_exhausted")
                log.info("Account disabled: %s", email)
                continue

            with database.connect() as db:
                db.execute("""
                    UPDATE accounts
                    SET used_bytes=?, stats_up=?, stats_down=?, stats_epoch=?
                    WHERE id=? AND status='active'
                """, (used, up, down, epoch_after, account["id"]))
            log.info("%s: %.3f / %.3f GiB", email, used / 1024**3, quota / 1024**3)
        except Exception:
            log.exception("Quota check failed for account %s", account["id"])


def main():
    database.init_db()
    log.info("BUMIAYUVPN quota monitor started")
    while True:
        try:
            process_accounts()
        except Exception:
            log.exception("Quota monitor cycle failed")
        time.sleep(INTERVAL)


if __name__ == "__main__":
    main()
