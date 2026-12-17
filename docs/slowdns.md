# HC SlowDNS integration

## Approved package and binary identity

The owner-supplied HC-only Linux AMD64 package is now stored in this repository:

- `assets/slowdns`: original executable.
- `vendor/slowdns/install.sh`: original upstream installer.
- `vendor/slowdns/README.md`: original upstream documentation.

Approved executable SHA-256:

```
4a455c89e219cc7d045beaf425f3870a023056bbe593aeb9be55f2f2948f98b7
```

The CI workflow verifies the exact SHA-256 and AMD64 ELF format on every push and pull request.

## Upstream behavior

`modules/install_slowdns.sh` stages the verified binary and upstream installer
under `/opt/bumiayuvpn/slowdns`, then delegates provisioning to the original
upstream script. The upstream script remains responsible for:

- Detecting available global IPv4 and IPv6 listener addresses.
- Checking UDP listener conflicts without stopping other DNS services.
- Generating a private/public key pair and preserving existing key material.
- Creating and validating the systemd unit.
- Applying scoped IPv4/IPv6 NOTRACK rules for direct UDP 53 only.
- Removing those rules through `ExecStopPost` when the service stops.
- Verifying the service and UDP listener after startup.

The project wrapper validates the binary checksum, configuration domains,
port, and local SSH upstream before staging the upstream installer. It uses
the upstream default address mode (auto), UDP 53, configured HC domain, and
local SSH endpoint.

## Project configuration

- `SLOWDNS_HOST`: host/domain displayed in generated account details.
- `SLOWDNS_NS_HC`: domain supplied to the HC SlowDNS server.
- `SLOWDNS_DNS_PORT`: currently must be 53 for the reviewed NOTRACK integration.
- `SLOWDNS_UPSTREAM`: local SSH endpoint; default `127.0.0.1:22`.

The upstream installer does not add firewall allow rules, configure provider
firewalls, or create DNS delegation records. Those remain explicit operator
tasks. The private key, public key, runtime environment file, and customer
configuration must never be committed to Git.

## Validation and release status

The binary and upstream source are committed. CI checks binary identity,
ELF architecture, shell syntax, and the existing Python checks. These checks
do not replace a clean Debian 12 integration test. The full BUMIAYUVPN
installer remains locked until all service orchestration and account lifecycle
integration has been reviewed. No production installation is claimed.
