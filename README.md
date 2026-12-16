# BUMIAYUVPN Standalone Installer

Independent VPN account-management platform for **Debian 12 amd64**, with no dependency on ZNANDEV or another third-party VPN autoscript.

> **Development status: NOT PRODUCTION-READY.**
>
> The installer currently performs platform and file-manifest checks, creates a local configuration template, and deliberately stops before provisioning services because the standalone SlowDNS server package and full integration are not yet available in the repository.

## Intended capabilities

- SSH and SlowDNS account lifecycle (SSH user shell and login restrictions still require final security review)
- Xray Core: VLESS, VMess, Trojan, Shadowsocks
- Nginx reverse proxy and Let's Encrypt TLS
- Telegram bot and administrator panel
- Shared SQLite account database for Telegram and terminal management
- Maximum 100 active/reserved accounts
- Maximum 7-day free-account lifetime
- SSH + SlowDNS traffic unlimited
- Xray quota target: 10 GiB per account
- Automatic expiry and Xray recovery
- Online-member terminal view
- Backup, restore, update, and uninstall utilities

## Current repository contents

- `application/`: bot, database, account manager, SSH/Xray managers, quota, expiry, recovery and online-monitor modules
- `config/`: environment example and Nginx reverse-proxy template
- `modules/`: Debian dependency, SSH, Xray, Nginx, certificate and Python-runtime setup scripts
- `services/`: systemd service templates
- `tests/`: SQLite lifecycle tests
- `install.sh`: guarded orchestrator; it does not yet provision a production VPN server
- `backup.sh`, `restore.sh`, `update.sh`, `uninstall.sh`: helper scripts under continued review

## SlowDNS blocker

The existing VPS used a SlowDNS daemon and key layout provided by an earlier autoscript. The user-supplied HC-only SlowDNS Linux AMD64 archive has now been inspected. Its installer creates a systemd service, generates a private/public key pair, supports record types TXT/NULL/ST/FT/RX/VX, and forwards to a local SSH upstream. The shell installer and integration wrapper are now in the repository. However, the binary itself is not yet committed at `assets/slowdns`, so the module and top-level installer intentionally stop before installing.

Do not substitute an arbitrary DNS-tunneling binary: protocol and key compatibility with the user's SlowDNS client must be preserved. The standalone SlowDNS installer remains a safe-stop placeholder until the exact archive or its upstream project/release URL is supplied and reviewed.

## Important safety rules

1. Telegram and terminal tools must use the same database and account manager.
2. Never free an account slot until server-side access has been successfully revoked.
3. Public account creation stays disabled by default.
4. Never commit tokens, passwords, customer databases, UUID inventories, private keys, or certificate credentials.
5. The installer must detect conflicts before changing SSH, Xray, Nginx, or firewall configuration.
6. A failed or incomplete install must stop without opening all firewall ports or weakening SSH security.

## Installation status

The current `install.sh` is a development orchestrator and is **not a working one-command production installer**. It checks required release files and validates local configuration, but intentionally stops before provisioning. The standalone SlowDNS binary is present in the model's working archive, but has not yet been committed as `assets/slowdns` in this repository. The generated service command and client interoperability also require verification before release.

## Requirements

- Debian 12 amd64
- Root access
- Domain DNS pointing to the VPS
- Telegram bot token and administrator ID supplied locally
- Public connectivity for selected services

## License

No license has been selected yet. Until a license is added, all rights are reserved by the copyright holder.
