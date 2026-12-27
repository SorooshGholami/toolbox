#!/usr/bin/env bash
# Encrypts a local file with AES-256-CBC (PBKDF2, 100k iterations) and transfers
# it via scp, guaranteeing local temp cleanup via trap.
#
# Usage:
#   ./secure_copy.sh <local_file> <user@remote_host> [remote_dir]
#
# Passphrase:
#   Provide ENCRYPT_PASS in the environment (passed via `-pass env:ENCRYPT_PASS`,
#   never exposed in ps) or omit it to be prompted interactively by openssl.
#
# Requires: openssl, scp

set -euo pipefail

usage() {
    cat <<'USAGE'
Usage: secure_copy.sh <local_file> <user@remote_host> [remote_dir]

Encrypts <local_file> with AES-256-CBC (PBKDF2, 100k iterations) into a secure
temporary file, copies it to <user@remote_host>:<remote_dir>/<filename>.enc,
and removes the local temporary file on exit.

Options:
  -h, --help   Show this help message
USAGE
}

if [[ "${1:-}" == "-h" || "${1:-}" == "--help" ]]; then
    usage
    exit 0
fi

src="${1:-}"
remote="${2:-}"
remote_dir="${3:-/tmp}"

if [[ -z "$src" || -z "$remote" ]]; then
    usage >&2
    exit 1
fi

if [[ ! -f "$src" ]]; then
    echo "Error: source file not found: $src" >&2
    exit 1
fi

for bin in openssl scp; do
    if ! command -v "$bin" >/dev/null 2>&1; then
        echo "Error: '$bin' is required." >&2
        exit 1
    fi
done

tmp_enc=$(mktemp "${TMPDIR:-/tmp}/secure_copy.XXXXXX.enc")
cleanup() { rm -f "$tmp_enc"; }
trap cleanup EXIT INT TERM

enc_cmd=(openssl enc -aes-256-cbc -salt -pbkdf2 -iter 100000 -in "$src" -out "$tmp_enc")
if [[ -n "${ENCRYPT_PASS:-}" ]]; then
    enc_cmd+=(-pass env:ENCRYPT_PASS)
fi

"${enc_cmd[@]}"

base_name="$(basename "$src").enc"
dest="${remote}:${remote_dir%/}/${base_name}"

scp -- "$tmp_enc" "$dest"
echo "Uploaded encrypted archive to: ${dest}"
echo "Decrypt on destination with:"
echo "  openssl enc -d -aes-256-cbc -pbkdf2 -iter 100000 -in '${base_name}' -out '$(basename "$src")'"
