# Security policy

MWNet 1.1 uses protocol 13 with encrypted GameNetworkingSockets sessions, TOFU server identity pinning, Argon2id account credentials, and server-side gameplay authority ledgers. Linux x86_64 `1.1.0` is published under the scoped gates in [the release checklist](RELEASE_GATES.md), while Windows and macOS packages remain experimental pending native graphical qualification and final bundled notice co-delivery.

## Supported versions

| Version | Security support | Network exposure |
| --- | --- | --- |
| 1.1.x (Linux x86_64, protocol 13) | Supported | Loopback by default; opt-in public hosting with hardened deployment controls |
| 1.1.x (Windows / macOS, protocol 13) | Experimental | Private testing only until native graphical and distribution gates close |
| 1.0.x (Linux x86_64, protocol 13) | Superseded by 1.1.0 | Upgrade to 1.1.0 for post-1.0.0 security and authority fixes |
| 0.8.1 and protocol 10 / 11 | Unsupported | Do not expose to untrusted peers |
| Older releases | Unsupported | Do not expose |

Platform scope, sustained-operation receipts, and known limitations are tracked in [the release checklist](RELEASE_GATES.md). The maintainer has accepted a documented AI security review; its findings, remediation and limitations are recorded in the [October 30 assessment](docs/release-evidence/2026-10-30-ai-review.md) and the [December 12 1.1.0 delta assessment](docs/release-evidence/2026-12-12-1.1.0-ai-review.md). Any runtime or dependency change requires matching build and regression validation before promotion.

## Reporting a vulnerability

Do not open a public issue for an unpatched vulnerability. Email `dev@zetta.app` with the subject `MWNet security report`, or use the repository host's private security-reporting feature when one is available.

Include the affected commit or version, operating system, whether the client or server is affected, reproduction steps and the security impact. Attach only the smallest necessary logs and remove passwords, identity private keys, access tokens, player data and unrelated IP addresses. A proof of concept is welcome, but do not test against public servers or data you do not own.

The maintainer will acknowledge a report as soon as practical, coordinate a fix and disclosure date, and credit the reporter unless anonymity is requested. No response-time or bounty guarantee is made.

## Operational guidance

- Keep alpha servers bound to loopback unless every participant is trusted and public listening was explicitly enabled.
- Verify a server fingerprint over an independent channel before accepting it. Treat any later mismatch as a possible interception or server-key replacement; never bypass it silently.
- Protect the server identity key, account store and world/player data with operating-system permissions and backups. Never publish them with logs or bug reports.
- Use a dedicated unprivileged account or container, restrict filesystem access to game data, and expose only the selected game port.
- Keep clients, servers, CoreScripts, content files and load order identical.
- Do not load unreviewed server scripts. Server-side Lua is trusted operator code and can access gameplay state and the configured data directory.

See [THREAT_MODEL.md](THREAT_MODEL.md) for trust boundaries, implemented controls and known residual risks.
