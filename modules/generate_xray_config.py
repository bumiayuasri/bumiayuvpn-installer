#!/usr/bin/env python3
"""Generate the baseline Xray config used by BUMIAYUVPN standalone installs.

TLS is terminated by Nginx. Xray WebSocket/gRPC inbounds listen on loopback.
Review ports and Nginx locations together before deploying.
"""
import json
import os
from pathlib import Path

DOMAIN = os.environ["VPN_DOMAIN"]
CONFIG_PATH = Path(os.getenv("XRAY_CONFIG", "/etc/xray/config.json"))
API_PORT = int(os.getenv("XRAY_API_PORT", "10085"))

def inbound(tag, port, network, path=None):
    stream = {"network": network, "security": "none"}
    if network == "ws":
        stream["wsSettings"] = {"path": path}
    elif network == "grpc":
        stream["grpcSettings"] = {"serviceName": path}
    return {
        "tag": tag,
        "listen": "127.0.0.1",
        "port": port,
        "protocol": "vless" if tag.startswith("vless") else (
            "vmess" if tag.startswith("vmess") else (
                "trojan" if tag.startswith("trojan") else "shadowsocks"
            )
        ),
        "settings": {"clients": [], "decryption": "none"} if tag.startswith("vless") else {"clients": []},
        "streamSettings": stream,
        "sniffing": {"enabled": True, "destOverride": ["http", "tls", "quic"]}
    }

inbounds = [
    inbound("vmess-ws-tls", 23456, "ws", "/vmess"),
    inbound("vmess-ws-nontls", 23457, "ws", "/vmess"),
    inbound("vmess-grpc", 31234, "grpc", "vmess-grpc"),
    inbound("vless-ws-tls", 14016, "ws", "/vless"),
    inbound("vless-ws-nontls", 14017, "ws", "/vless"),
    inbound("vless-grpc", 24456, "grpc", "vless-grpc"),
    inbound("trojan-ws-tls", 25432, "ws", "/trojan-ws"),
    inbound("trojan-grpc", 33456, "grpc", "trojan-grpc"),
    inbound("ssws-ws-tls", 30300, "ws", "/ss-ws"),
    inbound("ssws-ws-nontls", 30301, "ws", "/ss-ws"),
    inbound("ssws-grpc", 30310, "grpc", "ss-grpc"),
    {
        "tag": "api",
        "listen": "127.0.0.1",
        "port": API_PORT,
        "protocol": " dokodemo-door".strip(),
        "settings": {"address": "127.0.0.1"},
        "sniffing": {"enabled": False}
    }
]

config = {
    "log": {"loglevel": "warning"},
    "api": {"tag": "api", "services": ["HandlerService", "StatsService"]},
    "stats": {},
    "policy": {"levels": {"0": {"statsUserUplink": True, "statsUserDownlink": True}},
               "system": {"statsInboundUplink": True, "statsInboundDownlink": True}},
    "routing": {"rules": [{"type": "field", "inboundTag": ["api"], "outboundTag": "api"}]},
    "inbounds": inbounds,
    "outbounds": [{"tag": "api", "protocol": "freedom"},
                  {"tag": "direct", "protocol": "freedom"},
                  {"tag": "blocked", "protocol": "blackhole"}]
}

CONFIG_PATH.parent.mkdir(parents=True, exist_ok=True)
tmp = CONFIG_PATH.with_suffix(".json.tmp")
tmp.write_text(json.dumps(config, indent=2) + "\n", encoding="utf-8")
tmp.replace(CONFIG_PATH)
print(f"Generated {CONFIG_PATH} for {DOMAIN}")
