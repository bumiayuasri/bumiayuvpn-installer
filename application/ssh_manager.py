"""SSH + SlowDNS account lifecycle.

The installer must provision the vpnusers group, Dropbear/SSH and the
configured SlowDNS service/key before account creation is enabled.
"""
import os
import secrets
import string
import subprocess
from datetime import date, timedelta
from pathlib import Path

GROUP = os.getenv("VPN_GROUP", "vpnusers")
SLOWDNS_SERVICE = os.getenv("SLOWDNS_SERVICE", "slowdns")
PUBLIC_IP = os.getenv("PUBLIC_IP", "")
SLOWDNS_DOMAIN = os.getenv("SLOWDNS_HOST", "")
NAMESERVER = os.getenv("SLOWDNS_NS_HC", "")
PUBLIC_KEY_FILE = Path(os.getenv(
    "SLOWDNS_PUBLIC_KEY_FILE", "/opt/bumiayuvpn/slowdns/server.pub"
))
SSH_PORT = int(os.getenv("SSH_PORT", "22"))
DNS_PORT = int(os.getenv("SLOWDNS_DNS_PORT", "53"))


class ProvisioningUncertainError(RuntimeError):
    """SSH account may still exist after a failed provisioning rollback."""


def account_exists(username):
    result = subprocess.run(
        ["id", username], stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL, check=False
    )
    return result.returncode == 0


def command(args, *, input_text=None):
    result = subprocess.run(
        args, input=input_text, capture_output=True, text=True,
        timeout=30, check=False
    )
    if result.returncode:
        raise RuntimeError(result.stderr.strip() or result.stdout.strip())
    return result.stdout.strip()


def check_ready():
    if command(["systemctl", "is-active", SLOWDNS_SERVICE]) != "active":
        raise RuntimeError(f"SlowDNS service '{SLOWDNS_SERVICE}' belum aktif")
    if not PUBLIC_IP or not SLOWDNS_DOMAIN or not NAMESERVER:
        raise RuntimeError("PUBLIC_IP, SLOWDNS_HOST, dan SLOWDNS_NS_HC wajib diisi")
    if not PUBLIC_KEY_FILE.is_file():
        raise RuntimeError("SlowDNS public key tidak ditemukan")
    command(["getent", "group", GROUP])
    return True


def generate_username():
    return "bmy" + "".join(secrets.choice(string.digits) for _ in range(7))


def generate_password(length=14):
    alphabet = string.ascii_letters + string.digits
    return "".join(secrets.choice(alphabet) for _ in range(length))


def create_account(days=7, username=None):
    if not isinstance(days, int) or not 1 <= days <= 7:
        raise ValueError("Masa aktif SSH harus 1 sampai 7 hari")
    check_ready()

    if username is None:
        username = generate_username()
    if not username.startswith("bmy") or not username[3:].isdigit():
        raise ValueError("Username akun harus berformat bmy diikuti angka")
    if account_exists(username):
        raise ValueError(f"Username {username} sudah digunakan")

    password = generate_password()
    expiry = date.today() + timedelta(days=days)

    created = False
    try:
        command([
            "useradd", "-M", "-g", GROUP, "-s", "/bin/bash",
            "-e", expiry.isoformat(), username
        ])
        created = True
        command(["chpasswd"], input_text=f"{username}:{password}\n")
        public_key = PUBLIC_KEY_FILE.read_text().strip()
        if not public_key:
            raise RuntimeError("SlowDNS public key is empty")
    except Exception as original_error:
        if created:
            subprocess.run(["pkill", "-KILL", "-u", username],
                           stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
                           check=False)
            cleanup = subprocess.run(
                ["userdel", username], capture_output=True,
                text=True, check=False
            )
            if cleanup.returncode != 0 or account_exists(username):
                detail = cleanup.stderr.strip() or cleanup.stdout.strip() or "user still exists"
                raise ProvisioningUncertainError(
                    f"SSH account {username} could not be fully rolled back: {detail}"
                ) from original_error
        raise

    return {
        "username": username,
        "password": password,
        "expiry": expiry.isoformat(),
        "days": days,
        "quota": "Unlimited",
        "login_limit": 1,
        "ssh_host": PUBLIC_IP,
        "ssh_port": SSH_PORT,
        "slowdns_domain": SLOWDNS_DOMAIN,
        "nameserver": NAMESERVER,
        "public_key": public_key,
        "dns_port": DNS_PORT
    }


def delete_account(username):
    if not username.startswith("bmy") or not username[3:].isdigit():
        raise ValueError("Username bukan akun bot BUMIAYU")

    result = subprocess.run(
        ["id", "-nG", username], capture_output=True, text=True
    )
    if result.returncode:
        return True
    if GROUP not in result.stdout.split():
        raise ValueError("Akun bukan anggota grup VPN")

    subprocess.run(
        ["pkill", "-KILL", "-u", username],
        stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, check=False
    )
    command(["userdel", username])
    if account_exists(username):
        raise RuntimeError(f"SSH account {username} still exists after userdel")
    return True


def get_account(username):
    result = subprocess.run(
        ["getent", "passwd", username], capture_output=True, text=True
    )
    if result.returncode:
        return None
    groups = command(["id", "-nG", username]).split()
    if GROUP not in groups:
        return None
    expiry = command(["chage", "-l", username])
    return {"username": username, "groups": groups, "expiry": expiry}
