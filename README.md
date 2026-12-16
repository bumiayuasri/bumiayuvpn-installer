# BUMIAYUVPN Standalone Installer

Independent deployment project for BUMIAYUVPN on **Debian 12**. This project is designed to be independent of ZNANDEV and other third-party VPN panel scripts.

> **Development status: scaffold only — not production-ready.**
>
> The repository has been initialized, but the complete application modules have not yet been imported and audited from the existing VPS. Do not use this repository to provision a public VPN service yet.

## Intended components

- SSH and SlowDNS account management
- Xray Core: VLESS, VMess, Trojan, Shadowsocks
- Nginx reverse proxy and TLS
- Telegram bot and administrator panel
- SQLite account database
- Account expiry manager (maximum free-account lifetime: 7 days)
- Xray quota monitor (target: 10 GiB per Xray account; real-traffic enforcement still requires validation)
- Xray account recovery
- Terminal account manager and online-member view
- Backup, restore, update, and uninstall utilities

## Design principles

1. One SQLite database is the source of truth for Telegram and terminal account management.
2. Never release an account slot until server-side access has been successfully revoked.
3. Secrets, customer databases, private keys, certificates, and runtime .env files must never be committed.
4. Installation must validate Debian version, ports, DNS, dependencies, and existing services before changing the host.
5. Installation must be repeatable and must not overwrite existing VPN configurations without explicit backup and confirmation.

## Repository layout (planned)

```text
.
├── install.sh
├── uninstall.sh
├── update.sh
├── backup.sh
├── restore.sh
├── config/
│   ├── settings.example
│   └── ports.example
├── modules/
├── application/
└── services/
```

## Requirements

- Fresh Debian 12 amd64 VPS recommended
- Root access
- Domain names with DNS records pointing to the VPS
- Telegram bot token and administrator Telegram ID
- Public inbound connectivity for the selected services

## Current limitations

The current repository is a safe project scaffold. The production installer and application modules are not included yet. They must be ported from the existing BUMIAYUVPN VPS, reviewed for secrets and host-specific assumptions, then tested on a clean Debian 12 machine before release.

## Security

Never commit:
- `.env`, bot tokens, passwords, or API keys
- SQLite databases or customer/account exports
- SSH/SlowDNS private keys
- TLS private keys or certificate account credentials
- VPS IPs or other deployment-specific secrets unless intentionally public

Use `config/settings.example` as a template. Keep real configuration outside Git.

## License

License has not been selected yet. Until a license is added, all rights are reserved by the copyright holder.