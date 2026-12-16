# HC SlowDNS integration

## Source package reviewed

The project owner supplied `slowdns-linux-amd64.tar.gz`. The archive contains:

- `slowdns`: statically linked Linux x86-64 executable
- `install.sh`: upstream service installer
- `README.md`: Indonesian and English instructions

The executable SHA-256 observed during review is:

`4a455c89e219cc7d045beaf425f3870a023056bbe593aeb9be55f2f2948f98b7`

The package is marked **HC-only** and requires a compatible HTTP Custom build. Its README says it supports TXT, NULL, ST, FT, RX, and VX record types. It generates a private/public key pair and forwards DNS tunnel traffic to an SSH upstream such as `127.0.0.1:22`.

## Configuration meanings

- `SLOWDNS_HOST`: host/domain displayed in the generated SSH account details.
- `SLOWDNS_NS_HC`: the SlowDNS domain/name-server value used by HTTP Custom and passed as the server tunnel domain.
- `SLOWDNS_DNS_PORT`: UDP listener port, normally 53.
- `SLOWDNS_UPSTREAM`: local SSH endpoint, normally `127.0.0.1:22`.

The public key is distributed to clients. The private key must remain on the VPS with mode 0600 and must never be committed to Git.

## Current installer integration

`modules/install_slowdns.sh` expects the reviewed executable at:

`assets/slowdns`

It checks that the file is an AMD64 ELF executable, refuses to take an occupied UDP port, preserves an existing key pair, writes a root-only environment file and systemd unit, then verifies that the service starts.

The current repository connector cannot upload binary Git blobs through the normal contents-file operation. Consequently the executable has not yet been committed. The wrapper intentionally stops with a clear missing-binary message until that asset is added.

## Important differences from the upstream installer

The upstream `install.sh` in the archive also includes listener-address detection, service ownership checks, IPv4/IPv6 NOTRACK hooks for UDP 53, and listener verification. The current project wrapper does not yet vendor or reproduce all of those protections. It should not be described as fully equivalent to the upstream installer or production-ready.

The project wrapper currently does not add firewall allow rules or DNS delegation records. Those must be configured separately after confirming that UDP 53 is available.

## Manual packaging step

After the binary is added to the repository at `assets/slowdns`, verify it with:

```bash
file assets/slowdns
sha256sum assets/slowdns
```

Expected SHA-256:

```
4a455c89e219cc7d045beaf425f3870a023056bbe593aeb9be55f2f2948f98b7
```

Do not commit `server.key`, `server.pub`, `slowdns.env`, or customer configuration exports.
