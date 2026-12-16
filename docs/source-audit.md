# Initial source audit

## Archive contents

The supplied archive contained nine Python modules and four systemd unit files. All nine Python files passed Python syntax compilation in the review environment.

## Portability issues found

- SSH manager contains a fixed public IPv4 address.
- SSH manager contains fixed SlowDNS host and NS values.
- SSH manager uses a fixed public-key path under /root.
- Bot uses a fixed application directory and loads .env from that directory.
- Database uses a fixed database path.
- Xray manager and monitoring modules assume a local Xray API endpoint and standard Xray paths.
- Systemd units assume the previous /opt/bumiayuvpn/bot layout and an existing slowdns.service.

These values must be made configurable before the source is suitable for other VPS deployments.

## Security review scope

A first-pass scan found no Telegram token pattern or PEM private-key marker in the supplied source archive. This is not a full security audit and does not prove the code is free of secrets or vulnerabilities.

## Functional risks requiring review

- Quota counters across Xray restarts and counter resets.
- SSH session counting and enforcement for all SSH/SlowDNS connection paths.
- Online Xray user response parsing and IP association.
- Idempotent provisioning and cleanup after partial failures.
- Expiry behavior when Linux account deletion or Xray user removal fails.

## Release status

Development scaffold. Not production-ready. The supplied source has not yet been committed as application code to this repository.
