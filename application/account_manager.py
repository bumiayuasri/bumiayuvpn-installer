import os
import secrets
import string
from datetime import date, timedelta

import database
import ssh_manager
import xray_manager

MAX_ACCOUNTS = int(os.getenv("MAX_ACCOUNTS", "100"))
QUOTA_BYTES = int(os.getenv("XRAY_QUOTA_GIB", "10")) * 1024**3
DEFAULT_DAYS = min(7, int(os.getenv("MAX_FREE_ACCOUNT_DAYS", "7")))

XRAY_PROTOCOLS = ("vless", "vmess", "trojan", "shadowsocks")
ALL_PROTOCOLS = XRAY_PROTOCOLS + ("ssh_slowdns",)


def make_username():
    return "bmy" + "".join(secrets.choice(string.digits) for _ in range(7))


def create_account(telegram_id, protocol, days=DEFAULT_DAYS):
    protocol = protocol.lower()
    if protocol not in ALL_PROTOCOLS:
        raise ValueError("Protokol tidak tersedia")
    if not isinstance(days, int) or not 1 <= days <= DEFAULT_DAYS:
        raise ValueError("Masa aktif harus 1-7 hari")

    username = make_username()
    expiry = date.today() + timedelta(days=days)
    quota = 0 if protocol == "ssh_slowdns" else QUOTA_BYTES

    account_id = database.reserve_account(
        telegram_id, protocol, username, quota, expiry.isoformat(),
        max_accounts=MAX_ACCOUNTS
    )

    provisioned = False
    credential = None
    auth_secret = None

    try:
        if protocol == "ssh_slowdns":
            result = ssh_manager.create_account(days=days, username=username)
            credential = username
            auth_secret = result["password"]
            links = []
        else:
            result = xray_manager.create_account(protocol, username)
            credential = result["email"]
            auth_secret = result["credential"]
            links = result["links"]

        provisioned = True
        database.activate_account(
            account_id,
            credential=credential,
            uuid=auth_secret,
            password=auth_secret if protocol == "ssh_slowdns" else None
        )

        return {
            "id": account_id,
            "telegram_id": telegram_id,
            "protocol": protocol,
            "username": username,
            "password": auth_secret,
            "credential": credential,
            "expiry": expiry.isoformat(),
            "quota_bytes": quota,
            "quota": "Unlimited" if quota == 0 else f"{QUOTA_BYTES / 1024**3:g} GiB",
            "links": links,
            "slowdns": result if protocol == "ssh_slowdns" else None
        }

    except Exception as exc:
        # Xray API may have partially created an identity. Keep the pending
        # reservation if the manager could not verify a complete rollback.
        uncertain_errors = (
            xray_manager.ProvisioningUncertainError,
            ssh_manager.ProvisioningUncertainError,
        )
        if isinstance(exc, uncertain_errors):
            raise
        cleanup_ok = not provisioned
        if provisioned:
            try:
                if protocol == "ssh_slowdns":
                    ssh_manager.delete_account(username)
                else:
                    xray_manager.delete_account(protocol, credential)
                cleanup_ok = True
            except Exception:
                cleanup_ok = False

        # If cleanup failed, leave the reservation pending so capacity is not
        # reissued while an old server-side credential may still work.
        if cleanup_ok:
            database.release_account(account_id, "failed")
        raise


def delete_account(account_id, telegram_id=None, final_status="deleted"):
    if final_status not in ("deleted", "expired", "quota_exhausted"):
        raise ValueError("Status akhir tidak valid")

    with database.connect() as db:
        account = db.execute(
            "SELECT * FROM accounts WHERE id=? AND status='active'",
            (account_id,)
        ).fetchone()

    if not account:
        raise ValueError("Akun aktif tidak ditemukan")
    if telegram_id is not None and account["telegram_id"] != telegram_id:
        raise PermissionError("Akun bukan milik pengguna")

    protocol = account["protocol"]
    if protocol == "ssh_slowdns":
        ssh_manager.delete_account(account["username"])
    else:
        xray_manager.delete_account(protocol, account["credential"])

    # Release the capacity slot only after server-side revoke succeeded.
    database.release_account(account_id, final_status)
    return True


def get_my_account(telegram_id):
    return database.get_account(telegram_id)


if __name__ == "__main__":
    database.init_db()
    print("BUMIAYUVPN ACCOUNT MANAGER")
    print("Protocols:", ", ".join(ALL_PROTOCOLS))
    print("Capacity:", MAX_ACCOUNTS)
    print("Default lifetime:", DEFAULT_DAYS, "days")
    print("Xray quota:", QUOTA_BYTES)
    print("DRY RUN: no account created")
