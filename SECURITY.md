# Security Policy

## Scope & Authorized Use

Tools under `network-recon/`, `access-transfer/`, `mail-audit/`, and `licensing-hw/` are built strictly for systems you own or have explicit written authorization to administer or test.

## Security Design Practices

- **No hardcoded credentials or private IPs:** Secrets are read from environment variables, file descriptors, or hidden interactive prompts.
- **No process-list credential leaks:** OpenSSL commands use `-pass env:...` rather than `-k <secret>`, and `ldapsearch` uses `-y <(...)` rather than `-w <secret>`.
- **Zero plaintext temp files for license state:** `offline_time_license.sh` encrypts/decrypts via stdin/stdout pipes and atomic file replacement.
- **DNS-leak-safe SOCKS5 testing:** `test_socks5.sh` uses `curl --socks5-hostname` so DNS resolution traverses the proxy.

## Reporting a Vulnerability

If you discover a security bug in any script, please open a private report or contact the repository owner before public disclosure.
