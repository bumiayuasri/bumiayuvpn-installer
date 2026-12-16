import json
import os
import re
import subprocess
from collections import defaultdict

import database

XRAY = os.getenv("XRAY_BINARY", "/usr/local/bin/xray")
API = os.getenv("XRAY_API", "127.0.0.1:10085")
LABELS = {"vless":"VLESS","vmess":"VMESS","trojan":"TROJAN","shadowsocks":"SHADOWSOCKS"}


def api(*args):
    result = subprocess.run([XRAY, "api", *args, f"--server={API}"],
                            capture_output=True, text=True, timeout=15)
    if result.returncode:
        raise RuntimeError(result.stderr or result.stdout)
    return json.loads(result.stdout or "{}")


def extract_emails(obj, result):
    if isinstance(obj, dict):
        for key, value in obj.items():
            if isinstance(value, str) and key.lower() in ("email","user","username"):
                if re.fullmatch(r"[\w.+-]+@bumiayu", value):
                    result.add(value)
            elif isinstance(value, (dict,list)):
                extract_emails(value, result)
    elif isinstance(obj, list):
        for item in obj:
            extract_emails(item, result)


def get_xray_online():
    emails=set()
    extract_emails(api("statsgetallonlineusers"), emails)
    with database.connect() as db:
        rows=db.execute("""SELECT username,protocol,credential FROM accounts
            WHERE status='active' AND protocol IN ('vless','vmess','trojan','shadowsocks')""").fetchall()
    known={row["credential"]:row for row in rows if row["credential"]}
    return [{"username":known[e]["username"],"protocol":known[e]["protocol"]}
            for e in sorted(emails) if e in known]


def get_ssh_online():
    with database.connect() as db:
        rows=db.execute("""SELECT username FROM accounts
            WHERE status='active' AND protocol='ssh_slowdns'""").fetchall()
    known={row["username"] for row in rows}
    result=subprocess.run(["who"],capture_output=True,text=True,timeout=10,check=True)
    return sorted({line.split()[0] for line in result.stdout.splitlines()
                   if line.split() and line.split()[0] in known})


def display():
    database.init_db()
    print("="*60 + "\n       BUMIAYUVPN ONLINE MEMBERS\n" + "="*60)
    ssh=get_ssh_online()
    print("\n[ SSH + SLOWDNS ]\n" + "-"*60)
    for name in ssh:
        print(f"{name:<25} ONLINE")
    if not ssh:
        print("Tidak ada sesi SSH pelanggan yang terdeteksi.")
    print("TOTAL SSH ONLINE:",len(ssh))
    xray=get_xray_online()
    counts=defaultdict(int)
    print("\n[ XRAY VPN ]\n" + "-"*60)
    for user in xray:
        counts[user["protocol"]]+=1
        print(f"{user['username']:<20} {LABELS[user['protocol']]:<15} ONLINE")
    for proto,label in LABELS.items():
        print(f"{label:<15}: {counts[proto]} ONLINE")
    print("-"*60)
    print("TOTAL XRAY ONLINE:",len(xray))
    print("TOTAL VPN ONLINE:",len(ssh)+len(xray))


if __name__ == "__main__":
    while True:
        try:
            display()
        except Exception as exc:
            print("MONITOR ERROR:",exc)
        if input("\n[1] REFRESH | [0] KEMBALI: ").strip() != "1":
            break
