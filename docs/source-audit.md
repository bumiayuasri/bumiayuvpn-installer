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


## Additional code-level review of staging archive

A deeper inspection found an important schema/API mismatch that must be fixed before porting:

- `account_manager.py` reads `os.getenv(...)` but the displayed module does not import `os`.
- `account_manager.py` writes `password`, `stats_up`, and `stats_down` columns.
- The supplied `database.py` schema shown in the archive does not define those three columns.
- The account activation update is issued through a database connection without checking that exactly one pending row was changed.
- The cleanup path must be reviewed for partial provisioning failures; a failed provision must not mark capacity free while server-side resources remain.

These are functional defects, not just portability details. The modules must be reconciled and tested together before they are published as a runnable application.

The staging Python syntax compilation only verifies syntax. It does not verify imports, database compatibility, Telegram handlers, provisioning, or service operation.


## Follow-up integration correction committed

The repository's current `application/database.py` now includes `password`, `stats_up`, and `stats_down` fields and its `activate_account` function accepts and persists the optional password value expected by the corrected account manager.

The current `application/account_manager.py` imports `os`, uses the shared database activation helper, and retains a pending capacity reservation if server-side cleanup fails.

This addresses the specific schema/API mismatch identified above. It does not resolve the remaining portability, Xray provisioning, SlowDNS deployment, or end-to-end runtime validation items.
