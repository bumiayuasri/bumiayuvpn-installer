import logging
import os
import time
from datetime import date

import database
import account_manager

INTERVAL = int(os.getenv("EXPIRY_CHECK_INTERVAL", "60"))
logging.basicConfig(level=logging.INFO, format="%(asctime)s %(levelname)s %(message)s")
log = logging.getLogger("bumiayuvpn.expiry")


def process_expired_accounts():
    today = date.today().isoformat()
    with database.connect() as db:
        rows = db.execute("""
            SELECT id, telegram_id, username
            FROM accounts
            WHERE status='active' AND expires_at IS NOT NULL AND expires_at <= ?
            ORDER BY id
        """, (today,)).fetchall()

    for row in rows:
        try:
            account_manager.delete_account(
                row["id"], row["telegram_id"], final_status="expired"
            )
            log.info("Expired account revoked: %s", row["username"])
        except Exception:
            # The account remains active and continues to consume capacity
            # until server-side revocation succeeds.
            log.exception("Could not revoke expired account %s", row["username"])


def main():
    database.init_db()
    log.info("BUMIAYUVPN expiry manager started")
    while True:
        try:
            process_expired_accounts()
        except Exception:
            log.exception("Expiry manager cycle failed")
        time.sleep(max(10, INTERVAL))


if __name__ == "__main__":
    main()
