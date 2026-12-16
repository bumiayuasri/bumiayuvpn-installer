# BUMIAYUVPN architecture

## Runtime layout

- Application: /opt/bumiayuvpn/application
- Virtual environment: /opt/bumiayuvpn/venv
- Configuration: /etc/bumiayuvpn
- Persistent database and state: /var/lib/bumiayuvpn
- Systemd units: /etc/systemd/system

## Components

- Telegram bot: user and administrator interface
- SQLite database: shared account source of truth
- Account manager: provisioning orchestration and capacity reservation
- SSH manager: Linux SSH account lifecycle
- Xray manager: VLESS, VMess, Trojan, and Shadowsocks provisioning
- Quota monitor: traffic counter polling and quota enforcement
- Expiry manager: expiry processing
- Xray recovery: restore active Xray users after Xray restarts
- Online manager: terminal online-member view

## Product defaults

- Maximum active/reserved accounts: 100
- Maximum free-account lifetime: 7 days
- SSH + SlowDNS traffic quota: unlimited
- Xray quota target: 10 GiB per account
- Account creation disabled until configuration and enforcement are reviewed

## Safety invariants

- Telegram and terminal tools must use the same database and account manager.
- A failed server-side revoke must not release the account slot.
- Public account creation defaults to disabled.
- Secrets and customer data must remain outside this public repository.
- Installer must detect conflicting services and ports before making changes.
