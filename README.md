# BUMIAYUVPN Standalone Installer

Independent VPN account-management platform for **Debian 12 amd64**, designed without a dependency on ZNANDEV or another third-party VPN autoscript.

> **Development status: NOT PRODUCTION-READY.**
>
> The public repository currently contains project documentation, configuration examples, security guidance, and a guarded installer scaffold. Application modules from the existing VPS have been reviewed in a staging archive but have not yet been fully ported into this repository. Do not run this installer to provision a production VPN service.

## Intended capabilities

- SSH and SlowDNS account lifecycle
- Xray Core: VLESS, VMess, Trojan, Shadowsocks
- Nginx reverse proxy and TLS
- Telegram bot and administrator panel
- Shared SQLite account database for Telegram and terminal management
- Maximum 100 active/reserved accounts
- Maximum 7-day lifetime for free accounts
- SSH + SlowDNS traffic unlimited
- Xray quota target: 10 GiB per account
- Automatic expiry and Xray recovery
- Online-member terminal view
- Backup, restore, update, and uninstall utilities

## Repository layout

- `application/`: Python application modules (being ported)
- `config/`: safe example configuration only
- `services/`: systemd unit templates
- `modules/`: standalone OS and VPN installation modules (not yet complete)
- `docs/`: architecture, source audit, and porting notes
- `install.sh`: guarded Debian 12 entrypoint; currently stops safely because required modules are not yet implemented

## Source audit

A staging archive from the existing BUMIAYUVPN VPS was inspected. It contains nine Python modules and four systemd units. The Python modules passed syntax compilation in the review environment.

Portability work remains necessary: the existing application was written for a configured VPS and contains assumptions about paths, Xray configuration, API services, and SlowDNS deployment. Those assumptions must be converted to installer-managed configuration before release.

## Safety rules

1. Telegram and terminal tools must use the same database and account manager.
2. Never free an account slot until server-side access has been successfully revoked.
3. Public account creation must remain disabled until provisioning, quota enforcement, and expiry paths are reviewed.
4. Never commit tokens, passwords, customer databases, UUID inventories, private keys, or certificate credentials.
5. The installer must detect conflicting ports/services, create backups, and avoid overwriting existing VPN configuration without explicit confirmation.
6. A failed installation must stop without opening all firewall ports or weakening SSH security.

## Requirements

- Debian 12 amd64
- Root access
- Domain DNS pointing to the VPS
- Telegram bot token and administrator Telegram ID supplied locally during setup
- Public connectivity for the selected services

## Current installation behavior

`install.sh` checks the operating system and required module presence. It intentionally exits without modifying the server while the standalone installation modules are incomplete.

## License

No license has been selected yet. Until a license is added, all rights are reserved by the copyright holder.
