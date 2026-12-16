import base64
import json
import os
import subprocess
import tempfile
import uuid
from pathlib import Path
from urllib.parse import quote

XRAY = os.getenv("XRAY_BINARY", "/usr/local/bin/xray")
API = os.getenv("XRAY_API", "127.0.0.1:10085")
CONFIG = Path(os.getenv("XRAY_CONFIG", "/etc/xray/config.json"))
DOMAIN_FILE = Path(os.getenv("XRAY_DOMAIN_FILE", "/etc/xray/domain"))

class ProvisioningUncertainError(RuntimeError):
    """Account creation may have left credentials in Xray; keep capacity reserved."""


PROTOCOLS = {
    "vless": {"tags": ["vless-ws-tls", "vless-ws-nontls", "vless-grpc"], "client_type": "id"},
    "vmess": {"tags": ["vmess-ws-tls", "vmess-ws-nontls", "vmess-grpc"], "client_type": "id"},
    "trojan": {"tags": ["trojan-ws-tls", "trojan-grpc"], "client_type": "password"},
    "shadowsocks": {"tags": ["ssws-ws-tls", "ssws-ws-nontls", "ssws-grpc"], "client_type": "password"},
}


def load_config():
    with CONFIG.open(encoding="utf-8") as stream:
        return json.load(stream)


def run_api(args):
    result = subprocess.run(
        [XRAY, "api", *args],
        capture_output=True, text=True, timeout=20, check=False
    )
    if result.returncode:
        raise RuntimeError(result.stderr.strip() or result.stdout.strip())
    return result.stdout


def get_domain():
    if not DOMAIN_FILE.is_file():
        raise RuntimeError("Domain Xray tidak ditemukan; konfigurasi domain belum dibuat")
    domain = DOMAIN_FILE.read_text(encoding="utf-8").strip()
    if not domain or any(ch.isspace() for ch in domain):
        raise RuntimeError("Domain Xray tidak valid")
    return domain


def build_client(protocol, email, credential):
    if protocol in ("vless", "vmess"):
        client = {"id": credential, "email": email}
        if protocol == "vmess":
            client["alterId"] = 0
        return client
    if protocol == "trojan":
        return {"password": credential, "email": email}
    if protocol == "shadowsocks":
        return {"password": credential, "method": "aes-128-gcm", "email": email}
    raise ValueError("Protokol tidak dikenal")


def build_links(protocol, email, credential):
    domain = get_domain()
    links = []
    if protocol == "vless":
        links.extend([
            f"vless://{credential}@{domain}:443?encryption=none&security=tls&sni={domain}&type=ws&host={domain}&path=%2Fvless#{quote(email)}",
            f"vless://{credential}@{domain}:80?encryption=none&type=ws&host={domain}&path=%2Fvless#{quote(email)}",
            f"vless://{credential}@{domain}:443?security=tls&encryption=none&type=grpc&serviceName=vless-grpc&sni={domain}#{quote(email)}",
        ])
    elif protocol == "vmess":
        for port, tls, network in [(443, "tls", "ws"), (80, "none", "ws"), (443, "tls", "grpc")]:
            data = {
                "v": "2", "ps": email, "add": domain, "port": str(port),
                "id": credential, "aid": "0", "net": network,
                "type": "none" if network == "ws" else "gun",
                "host": domain, "path": "/vmess" if network == "ws" else "vmess-grpc",
                "tls": tls,
            }
            if tls == "tls":
                data["sni"] = domain
            links.append("vmess://" + base64.b64encode(json.dumps(data).encode()).decode())
    elif protocol == "trojan":
        links.extend([
            f"trojan://{credential}@{domain}:443?path=%2Ftrojan-ws&security=tls&type=ws&host={domain}&sni={domain}#{quote(email)}",
            f"trojan://{credential}@{domain}:443?security=tls&type=grpc&serviceName=trojan-grpc&sni={domain}#{quote(email)}",
        ])
    elif protocol == "shadowsocks":
        encoded = base64.b64encode(f"aes-128-gcm:{credential}".encode()).decode()
        links.extend([
            f"ss://{encoded}@{domain}:443?plugin=xray-plugin%3Bpath%3D%2Fss-ws%3Bhost%3D{domain}%3Btls#{quote(email)}",
            f"ss://{encoded}@{domain}:80?plugin=xray-plugin%3Bpath%3D%2Fss-ws%3Bhost%3D{domain}#{quote(email)}",
        ])
    return links


def create_account(protocol, username):
    protocol = protocol.lower()
    if protocol not in PROTOCOLS:
        raise ValueError("Protokol tidak didukung")
    if not username or not all(ch.isalnum() or ch in "_-" for ch in username):
        raise ValueError("Username tidak valid")

    config = load_config()
    definition = PROTOCOLS[protocol]
    selected = {
        item.get("tag"): item for item in config.get("inbounds", [])
        if item.get("tag") in definition["tags"]
    }
    missing = set(definition["tags"]) - set(selected)
    if missing:
        raise RuntimeError("Inbound belum dikonfigurasi: " + ", ".join(sorted(missing)))

    email = f"{username}@bumiayu"
    credential = str(uuid.uuid4())
    api_inbounds = []
    for tag in definition["tags"]:
        inbound = json.loads(json.dumps(selected[tag]))
        inbound["settings"]["clients"] = [build_client(protocol, email, credential)]
        api_inbounds.append(inbound)

    fd, filename = tempfile.mkstemp(prefix="bmy-xray-", suffix=".json")
    api_attempted = False
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as stream:
            json.dump({"inbounds": api_inbounds}, stream)
        # The API can partially apply a multi-inbound request before returning
        # an error. Mark the attempt before the call and reconcile every tag.
        api_attempted = True
        output = run_api(["adu", f"--server={API}", filename])
        if "Added" not in output or "in total" not in output:
            raise RuntimeError("Xray API belum mengonfirmasi penambahan: " + output)

        return {
            "protocol": protocol, "username": username, "email": email,
            "credential": credential, "quota_gb": int(os.getenv("XRAY_QUOTA_GIB", "10")),
            "links": build_links(protocol, email, credential), "api_result": output,
        }
    except Exception:
        # Best-effort rollback. Any failed rollback is raised to caller so its
        # account reservation can remain held for manual reconciliation.
        rollback_errors = []
        if api_attempted:
            for tag in definition["tags"]:
                try:
                    run_api(["rmu", f"--server={API}", f"-tag={tag}", email])
                except Exception as exc:
                    if "not found" not in str(exc).lower():
                        rollback_errors.append(f"{tag}: {exc}")
                # Even a successful delete command needs server-side verification.
                try:
                    data = json.loads(run_api([
                        "inbounduser", f"--server={API}",
                        f"-tag={tag}", f"-email={email}"
                    ]) or "{}")
                    if any(user.get("email") == email for user in data.get("users", [])):
                        rollback_errors.append(f"{tag}: credential remains online")
                except Exception as verify_exc:
                    rollback_errors.append(f"{tag}: verification failed: {verify_exc}")
        if rollback_errors:
            raise ProvisioningUncertainError(
                "Provision failed; cleanup not verified: " + "; ".join(rollback_errors)
            ) from None
        raise
    finally:
        try:
            os.unlink(filename)
        except FileNotFoundError:
            pass


def delete_account(protocol, email):
    protocol = protocol.lower()
    if protocol not in PROTOCOLS:
        raise ValueError("Protokol tidak dikenal")
    results = {}
    for tag in PROTOCOLS[protocol]["tags"]:
        try:
            output = run_api(["rmu", f"--server={API}", f"-tag={tag}", email])
        except RuntimeError as exc:
            if "not found" not in str(exc).lower():
                raise
            output = "Already absent"
        data = json.loads(run_api([
            "inbounduser", f"--server={API}", f"-tag={tag}", f"-email={email}"
        ]))
        if any(user.get("email") == email for user in data.get("users", [])):
            raise RuntimeError(f"Akun masih terdaftar pada inbound {tag}")
        results[tag] = output or "Removed"
    return results


def get_stats(email):
    return run_api(["statsquery", f"--server={API}", "-pattern", f"user>>>{email}>>>traffic>>>"])


def check_api():
    return run_api(["statsquery", f"--server={API}", "-pattern", "user>>>"])


if __name__ == "__main__":
    print("BUMIAYUVPN XRAY MANAGER")
    print("API:", API)
    print("Domain:", get_domain())
    config = load_config()
    tags = {item.get("tag") for item in config.get("inbounds", [])}
    for protocol, definition in PROTOCOLS.items():
        missing = set(definition["tags"]) - tags
        print(protocol.upper(), "READY" if not missing else "MISSING " + ", ".join(sorted(missing)))
    print("API CHECK:")
    print(check_api())
