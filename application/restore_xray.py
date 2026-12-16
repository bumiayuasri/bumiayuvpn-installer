import json
import logging
import os
import sys
import tempfile

import database
import xray_manager

logging.basicConfig(level=logging.INFO, format="%(asctime)s %(levelname)s %(message)s")
log = logging.getLogger("bumiayuvpn.restore")


def user_exists(tag, email):
    raw = xray_manager.run_api([
        "inbounduser", f"--server={xray_manager.API}",
        f"-tag={tag}", f"-email={email}"
    ])
    data = json.loads(raw or "{}")
    return any(item.get("email") == email for item in data.get("users", []))


def restore(dry_run=True):
    config = xray_manager.load_config()
    available = {item.get("tag"): item for item in config.get("inbounds", [])}
    with database.connect() as db:
        accounts = db.execute("""
            SELECT id, protocol, username, credential, uuid
            FROM accounts
            WHERE status='active'
              AND protocol IN ('vless','vmess','trojan','shadowsocks')
        """).fetchall()

    restored = skipped = 0
    for account in accounts:
        protocol, email, secret = account["protocol"], account["credential"], account["uuid"]
        if not email or not secret:
            log.error("Incomplete Xray account record id=%s", account["id"])
            continue
        definition = xray_manager.PROTOCOLS[protocol]
        missing = []
        for tag in definition["tags"]:
            if tag not in available:
                raise RuntimeError(f"Required inbound missing: {tag}")
            if not user_exists(tag, email):
                inbound = json.loads(json.dumps(available[tag]))
                inbound["settings"]["clients"] = [
                    xray_manager.build_client(protocol, email, secret)
                ]
                missing.append(inbound)

        if not missing:
            skipped += 1
            continue
        log.info("%s requires restoration in %s inbounds", email, len(missing))
        if dry_run:
            continue

        fd, filename = tempfile.mkstemp(prefix="bmy-restore-", suffix=".json")
        try:
            with os.fdopen(fd, "w", encoding="utf-8") as stream:
                json.dump({"inbounds": missing}, stream)
            output = xray_manager.run_api(["adu", f"--server={xray_manager.API}", filename])
            if "Added" not in output or "in total" not in output:
                raise RuntimeError(f"Xray restore not confirmed: {output}")
            for inbound in missing:
                if not user_exists(inbound["tag"], email):
                    raise RuntimeError(f"Restore verification failed: {inbound['tag']}")
            restored += 1
        finally:
            if os.path.exists(filename):
                os.unlink(filename)

    return {"accounts": len(accounts), "restored": restored,
            "already_present": skipped, "dry_run": dry_run}


if __name__ == "__main__":
    database.init_db()
    apply = "--apply" in sys.argv
    print("BUMIAYUVPN XRAY RESTORE")
    print("MODE:", "APPLY" if apply else "DRY RUN")
    print("RESULT:", restore(dry_run=not apply))
