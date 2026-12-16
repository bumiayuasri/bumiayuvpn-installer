# BUMIAYUVPN source staging

This archive contains reviewed application source copied from the existing VPS. It is a porting input, not a runnable standalone installer.

## Contents

- application/: nine Python modules and dependency list
- services/: four systemd unit templates
- config/bumiayuvpn.env.example: placeholder-only environment template

## Important limitations

The application currently assumes an Xray installation and a SlowDNS service already exist. The supplied systemd units refer to xray.service and slowdns.service; the source archive does not include standalone provisioning modules for either service.

The install.sh in this repository is a safety guard only. It intentionally stops instead of changing a VPS. Do not treat this archive or repository as a production installer.

Before release, implement and review service installation, Xray configuration generation, SlowDNS setup, TLS, firewall rules, database migrations, idempotent account lifecycle, and backup/restore. Keep .env files, databases, user credentials, private keys, certificates, and VPS-specific secrets out of Git.
