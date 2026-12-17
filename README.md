# BUMIAYUVPN Standalone Installer

Independent VPN account-management platform for **Debian 12 amd64**, without ZNANDEV or another third-party VPN autoscript.

> **Development status: BETA / TEST VPS ONLY. NOT PRODUCTION-READY.**
>
> The verified HC-only SlowDNS binary and original upstream installer are now included and checked by CI. The top-level installer now orchestrates a guarded beta installation on a disposable Debian 12 amd64 test VPS. It requires an explicit `INSTALL-BUMIAYUVPN` confirmation and leaves public account creation disabled. Cross-service runtime behavior, provider firewall policy, and backup/restore still require end-to-end validation. Do not use on a production VPS.

## Intended capabilities

- SSH + HC SlowDNS account lifecycle
- Xray Core: VLESS, VMess, Trojan, Shadowsocks
- Nginx reverse proxy and Let's Encrypt TLS
- Telegram bot and administrator panel
- Shared SQLite account database
- Maximum 100 active/reserved accounts
- Maximum 7-day free-account lifetime
- SSH + SlowDNS traffic unlimited; Xray quota target 10 GiB/account
- Automatic expiry, recovery, online monitoring
- Backup, restore, update, and uninstall utilities

## Repository layout

- `assets/slowdns`: verified HC-only Linux AMD64 executable.
- `vendor/slowdns/`: original upstream installer and README.
- `application/`: Telegram bot, database, account manager, SSH/Xray managers, quota, expiry, recovery and online-monitor modules.
- `config/`: environment example and Nginx template.
- `modules/`: Debian, SSH, Xray, Nginx, SlowDNS and application setup scripts.
- `services/`: systemd unit templates.
- `tests/`: Python lifecycle tests.
- `install.sh`: guarded top-level installer.
- `backup.sh`, `restore.sh`, `update.sh`, `uninstall.sh`: helper scripts under continued review.

## SlowDNS HC source integrity

The original user-supplied binary is committed at `assets/slowdns` and CI checks its SHA-256 and ELF architecture.

Expected SHA-256:

```
4a455c89e219cc7d045beaf425f3870a023056bbe593aeb9be55f2f2948f98b7
```

The original upstream installer is preserved without modification at `vendor/slowdns/install.sh`. The project wrapper stages these files under `/opt/bumiayuvpn/slowdns` and delegates server provisioning to the upstream installer. This retains its IPv4/IPv6 address detection, UDP conflict checks, key-pair generation, systemd service, scoped UDP 53 NOTRACK rules, stop-time cleanup, and listener verification.

The wrapper currently requires direct UDP 53 and a local SSH upstream. Firewall allow rules, provider firewall configuration, and DNS delegation remain operator tasks.

## Configuration and security

- Copy `config/bumiayuvpn.env.example` to `/etc/bumiayuvpn/bumiayuvpn.env` and set mode 0600.
- Supply domains, public IP, Telegram token, administrator ID and group/channel ID locally.
- Never commit tokens, passwords, databases, customer credentials, private keys, or certificate material.
- Public account creation remains disabled by default.
- Never release account capacity until server-side access has been successfully revoked.
- Detect existing SSH/Xray/Nginx/firewall conflicts before changing host configuration.

## Validation status

GitHub Actions verifies Python compilation and tests, shell syntax, required SlowDNS source files, AMD64 ELF format, and the exact binary checksum. These checks do not replace a clean Debian 12 integration test.

The top-level installer is a beta orchestrator for a disposable test VPS only. It installs the base dependencies, SSH/Dropbear, Xray, Nginx/Certbot, upstream HC SlowDNS, Telegram application and systemd workers. It deliberately leaves public account creation disabled. Passing GitHub Actions does not prove runtime connectivity or correct protocol links. Do not use it on a production VPS.

## Requirements

- Debian 12 amd64
- Root access
- DNS records pointing to the VPS
- Telegram bot token and administrator ID configured locally
- Public connectivity for the selected service ports

## Quick installation (Debian 12 amd64)

Run these commands as `root` on a **fresh, disposable test VPS**:

```bash
apt-get update
apt-get install -y git
git clone https://github.com/bumiayuasri/bumiayuvpn-installer.git
cd bumiayuvpn-installer
bash install.sh
```

The installer opens an interactive configuration wizard. Enter the VPN domain, SSL email, public IPv4 address, SlowDNS domains, Telegram bot token, administrator ID, and group/channel ID. The bot token is entered without echo and is stored in `/etc/bumiayuvpn/bumiayuvpn.env` with permission `0600`.

Before provisioning, the installer asks for the exact confirmation `INSTALL-BUMIAYUVPN`. It modifies SSH/Dropbear, Xray, Nginx and SlowDNS services. Do not run it on a VPS that already hosts another VPN stack or important services. It refuses to overwrite detected existing service files.

After installation, install the interactive control menu:

```bash
bash install-menu.sh
menu
```

To update the repository source later:

```bash
cd /root/bumiayuvpn-installer
git pull --ff-only origin main
```

**Important:** this is a beta installer for test VPS use only. Public account creation remains disabled by default. DNS delegation and provider firewall rules must be configured separately. A successful installation or CI run is not proof that every VPN client protocol has passed end-to-end connectivity testing.

## Read-only VPS preflight

Before installation, run the read-only diagnostic on a fresh Debian 12 amd64 VPS:

```bash
apt-get update
apt-get install -y git
git clone https://github.com/bumiayuasri/bumiayuvpn-installer.git
cd bumiayuvpn-installer
chmod +x preflight.sh
./preflight.sh
```

This checks the OS/architecture, CPU/RAM/disk, occupied TCP/UDP ports,
known service states, and any existing local configuration. It does not
install packages, change firewall rules, edit SSH/Nginx/Xray configuration,
or start/stop services. Send the complete output for review before any
installation attempt.

**Important:** `./install.sh` is now a guarded BETA installer for a disposable Debian 12 test VPS only. It asks for explicit confirmation before changing SSH, Dropbear, Xray, SlowDNS and Nginx. Public account creation remains disabled. Passing preflight/CI is not a production certification.

## License

No license has been selected. All rights reserved by the copyright holder.
