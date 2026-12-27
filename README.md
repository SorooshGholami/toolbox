# ToolBox v2.0 — Linux & Network Operations Toolkit

[![CI](https://github.com/SorooshGholami/toolbox/actions/workflows/ci.yml/badge.svg)](https://github.com/SorooshGholami/toolbox/actions/workflows/ci.yml)
![Bash](https://img.shields.io/badge/Bash-5.x-4EAA25?logo=gnubash&logoColor=white)
![Python 3.10–3.13](https://img.shields.io/badge/Python-3.10--3.13-3776AB?logo=python&logoColor=white)
![Zero pip deps](https://img.shields.io/badge/Python%20Deps-stdlib%20only-0EA5E9)
![License: All Rights Reserved](https://img.shields.io/badge/License-All%20Rights%20Reserved-slate)

A curated, hardened collection of **14 standalone Bash and Python 3.10+ CLI utilities** for network diagnostics, reconnaissance, encrypted file transfer, IMAP header auditing, and offline/online licensing checks.

Every Python tool uses **Python's standard library only** (zero `pip` dependencies), and every Bash script enforces `set -euo pipefail`, strict input validation, `--help` flags, and clean `shellcheck` compliance.

> **Authorized use only:** Network reconnaissance and auditing tools (`network-recon/`, `access-transfer/`) are intended strictly for infrastructure you own or have explicit written permission to test.

![ToolBox v2.0 — Linux & NetOps CLI Kit](docs/preview-overview.png)

---

## Structure

```text
toolbox/
├── network-recon/       # DNS, CIDR PTR scan, HTTPS IP geo, LDAP, NFS, public IPv4, WHOIS
├── access-transfer/     # TCP port-knocking, AES-256 SCP transfer, DNS-leak-free SOCKS5 probe
├── mail-audit/          # Read-only IMAP SSL header & SPF/DKIM/DMARC/Received inspector
├── licensing-hw/        # DMI hardware UUID lock, encrypted offline time-lock, HTTPS time check
├── tests/               # Offline pytest / unittest suite covering Python & Bash tools
└── .github/workflows/   # CI across Python 3.10–3.13 (shellcheck, bash -n, ruff, pytest)
```

---

## Tool Inventory

### `network-recon/` — Network Diagnostics & Reconnaissance
| Script | Purpose | Dependencies |
|---|---|---|
| [`ip_range_reverse_lookup.py`](network-recon/ip_range_reverse_lookup.py) | Concurrent IPv4/IPv6 CIDR reverse-DNS (`PTR`) scanner with `--only-found`, `--workers`, and `table`/`json`/`csv` output | Python 3.10+ stdlib |
| [`dns_cache_snooping.sh`](network-recon/dns_cache_snooping.sh) | Non-recursive (`+norecurse`) resolver cache probe with recursive TTL comparison | `dig` |
| [`ip_geolocation.sh`](network-recon/ip_geolocation.sh) | Strict IPv4 validation (`0–255`) + HTTPS geolocation & ASN lookup (`ipwhois.app`) | `curl` (`jq` optional) |
| [`ldap_enum.sh`](network-recon/ldap_enum.sh) | StartTLS LDAP query & LDIF attribute extractor using `-y <(...)` (no password in `ps`) | `ldapsearch` |
| [`nfs_rpc_scan.sh`](network-recon/nfs_rpc_scan.sh) | RPC portmapper NFS service detection and export enumeration | `rpcinfo`, `showmount` |
| [`public_ipv4.sh`](network-recon/public_ipv4.sh) | Multi-endpoint HTTPS public IPv4 detection with strict response validation | `curl` |
| [`whois_domain.sh`](network-recon/whois_domain.sh) | Domain WHOIS lookup with automatic URL scheme/path/port stripping | `whois` |

### `access-transfer/` — Secure Access & Encrypted Transfer
| Script | Purpose | Dependencies |
|---|---|---|
| [`knock_client.sh`](access-transfer/knock_client.sh) | Array-safe TCP port-knock sequence (`--dry-run`, custom ports/delay) followed by SSH | `nmap`, `ssh` |
| [`secure_copy.sh`](access-transfer/secure_copy.sh) | AES-256-CBC (`-pbkdf2 -iter 100000`) encrypted `scp` transfer with `mktemp` + `trap` cleanup | `openssl`, `scp` |
| [`test_socks5.sh`](access-transfer/test_socks5.sh) | DNS-leak-free SOCKS5 connectivity probe (`--socks5-hostname`) with status & latency metrics | `curl` |

### `mail-audit/` — Email Forensics & Routing Audit
| Script | Purpose | Dependencies |
|---|---|---|
| [`mail_header_parser.py`](mail-audit/mail_header_parser.py) | Read-only IMAP SSL header & authentication inspector (`SPF`/`DKIM`/`DMARC`, `Received` hops, `--limit`, `--json`) | Python 3.10+ stdlib |

### `licensing-hw/` — Hardware & Time-Lock Checks
| Script | Purpose | Dependencies |
|---|---|---|
| [`get_hardware_id.sh`](licensing-hw/get_hardware_id.sh) | Case-insensitive DMI `product_uuid` verification (`--show`, `-e`, `GIVEN_UUID`) | Linux DMI sysfs |
| [`offline_time_license.sh`](licensing-hw/offline_time_license.sh) | AES-256-CBC encrypted state file detecting expiry & clock rollback (`-pass env:`, zero plaintext on disk, `--once`) | `openssl`, GNU `date` |
| [`online_auto_time.sh`](licensing-hw/online_auto_time.sh) | Verifies expiry against remote HTTPS `Date:` headers across fallback endpoints | `curl`, GNU `date` |

---

## What Changed in v2.0

- **Curated & hardened scope:** Removed 17 trivial one-liners, obsolete dependencies (`mechanize`, `netaddr`, `lynx`), dataset one-offs, and unsafe scripts (`log_cleanup.sh`, public-proxy append loops) to keep only daily-use systems & network tools.
- **Closed real security leaks:**
  - `ldap_enum.sh`: replaced `-w "$LDAP_PASS"` with `-y <(printf '%s' "$LDAP_PASS")` so bind passwords never appear in `ps`.
  - `offline_time_license.sh`: replaced `-k "$LICENSE_KEY"` with `-pass env:LICENSE_KEY`, eliminated plaintext temp files via pipes, and preserved encrypted state across restarts so clock-rollback checks actually persist.
  - `test_socks5.sh`: switched from `--socks5` to `--socks5-hostname` to prevent local DNS leaks, and switched default target to HTTPS.
  - `ip_geolocation.sh` & `public_ipv4.sh`: switched to HTTPS with strict `0–255` IPv4 octet validation.
- **Zero-dependency Python & proper CLIs:** Rewrote `ip_range_reverse_lookup.py` on stdlib `ipaddress` and upgraded `mail_header_parser.py` with read-only IMAP selection, `--limit`, MIME decoding, and `--json` output. All 14 scripts support `--help` and non-interactive flags.
- **Automated Verification:** Added `tests/` (`unittest` / `pytest`) and GitHub Actions CI running `shellcheck`, `bash -n`, `ruff`, and `pytest` on Python 3.10–3.13.

---

## Testing & Verification

```bash
shellcheck network-recon/*.sh access-transfer/*.sh licensing-hw/*.sh
python3 -m unittest discover -s tests -v
```

---

## License

**Proprietary — All Rights Reserved** (public source-available preview). Copyright © 2026 Soroosh Gholami. See [LICENSE](LICENSE).
