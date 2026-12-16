# Source porting plan

The first source archive was reviewed from the existing BUMIAYUVPN VPS.

## Files present in the archive

Application modules:
- bot.py
- database.py
- account_manager.py
- ssh_manager.py
- xray_manager.py
- quota_monitor.py
- expiry_manager.py
- restore_xray.py
- online_manager.py

Systemd unit files:
- bmyvpn-bot.service
- bmyvpn-quota.service
- bmyvpn-expiry.service
- bmyvpn-restore.service

## Porting changes required

The source is not portable as-is. The existing VPS uses fixed paths, domain names, IP addresses, service assumptions, and an existing Xray configuration layout. The standalone release must:

1. Move runtime configuration to /etc/bumiayuvpn.
2. Move application code to /opt/bumiayuvpn/application.
3. Move persistent SQLite data to /var/lib/bumiayuvpn.
4. Read host, domains, Xray paths, API endpoint, public key path, and Telegram settings from configuration.
5. Replace assumptions about pre-existing Xray inbounds with installer-managed templates and validation.
6. Create and validate SSH/SlowDNS dependencies without relying on an autoscript.
7. Preserve account reservation semantics: never free capacity before server-side access is revoked.
8. Review Xray traffic statistics behavior. The current monitor reads Xray counters and stores deltas; behavior across Xray restarts must be verified.
9. Review online-member detection. Process-based SSH detection and Xray API online-user parsing need validation against real sessions.
10. Provide migration and backup safeguards before touching existing system configuration.

## Validation already performed

- The nine Python application files compile successfully with Python bytecode compilation.
- The initial archive contains four systemd service definitions.
- A first pass identified deployment-specific IP/domain/path references.
- A sanitized working copy was prepared for porting.

## Not yet completed

- The application modules have not yet been committed into this public repository.
- The installer modules are not implemented.
- No production installation has been performed or claimed.
- No clean Debian 12 VPS test was requested; therefore installation behavior remains unverified.

Do not advertise this repository as production-ready until these items are complete.
