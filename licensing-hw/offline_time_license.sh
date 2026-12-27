#!/usr/bin/env bash
# Lightweight offline time-lock validator using AES-256-CBC encrypted state.
# Detects both license expiration and system clock rollback tampering.
#
# Security fixes in v2.0:
#   - Uses `-pass env:LICENSE_KEY` (never passes secret via `-k` in ps aux).
#   - Keeps plaintext timestamp strictly in memory via pipes (never written to disk).
#   - Preserves existing state across restarts so rollback detection persists.
#
# Usage:
#   LICENSE_KEY="secret" LICENSE_EXPIRY="2027-12-31 00:00:00" ./offline_time_license.sh --once
#
# Requires: openssl, GNU date

set -euo pipefail

usage() {
    cat <<'USAGE'
Usage: offline_time_license.sh [-s <state_file>] [-e <expiry>] [-i <interval>] [--once]

Validates an offline time-lock license file encrypted with AES-256-CBC (PBKDF2),
detecting both expiry and clock rollback.

Options:
  -s, --state <path>     Encrypted state file (default: license_state.enc)
  -e, --expiry <date>    Expiry timestamp (default: $LICENSE_EXPIRY or "2099-01-01 00:00:00")
  -i, --interval <sec>   Poll interval in seconds when looping (default: 300)
  --once                 Run a single validation/update cycle and exit
  -h, --help             Show this help message

Environment:
  LICENSE_KEY            Required passphrase (passed via -pass env:LICENSE_KEY)
USAGE
}

state_enc="license_state.enc"
expiry="${LICENSE_EXPIRY:-2099-01-01 00:00:00}"
interval="${CHECK_INTERVAL:-300}"
run_once=0

while [[ $# -gt 0 ]]; do
    case "$1" in
        -s|--state)    state_enc="${2:-}"; shift 2 ;;
        -e|--expiry)   expiry="${2:-}"; shift 2 ;;
        -i|--interval) interval="${2:-}"; shift 2 ;;
        --once)        run_once=1; shift ;;
        -h|--help)     usage; exit 0 ;;
        *)             echo "Unknown option: $1" >&2; usage >&2; exit 2 ;;
    esac
done

if [[ -z "${LICENSE_KEY:-}" ]]; then
    echo "Error: LICENSE_KEY environment variable must be set." >&2
    exit 1
fi
export LICENSE_KEY

if ! command -v openssl >/dev/null 2>&1; then
    echo "Error: 'openssl' is required." >&2
    exit 1
fi

expiry_epoch=$(date -u -d "$expiry" +%s 2>/dev/null) || {
    echo "Error: invalid expiry date: $expiry" >&2
    exit 1
}

if [[ ! "$interval" =~ ^[0-9]+$ || "$interval" -lt 1 ]]; then
    echo "Error: interval must be a positive integer." >&2
    exit 1
fi

tmp_enc=""
cleanup() {
    if [[ -n "$tmp_enc" ]]; then
        rm -f "$tmp_enc"
    fi
}
trap cleanup EXIT INT TERM

write_state() {
    local epoch="$1"
    local dir
    dir=$(dirname "$state_enc")
    mkdir -p "$dir"
    tmp_enc=$(mktemp "${dir}/.license_state.XXXXXX")
    printf '%s\n' "$epoch" | openssl enc -aes-256-cbc -salt -pbkdf2 -iter 100000 \
        -pass env:LICENSE_KEY -out "$tmp_enc"
    mv -f "$tmp_enc" "$state_enc"
    tmp_enc=""
}

read_state() {
    openssl enc -d -aes-256-cbc -pbkdf2 -iter 100000 \
        -pass env:LICENSE_KEY -in "$state_enc" 2>/dev/null | tr -d '\r\n[:space:]'
}

check_cycle() {
    local now_epoch
    now_epoch=$(date -u +%s)

    if (( now_epoch >= expiry_epoch )); then
        echo "License expired." >&2
        return 1
    fi

    if [[ ! -s "$state_enc" ]]; then
        write_state "$now_epoch"
        echo "License state initialized and valid."
        return 0
    fi

    local stored_epoch
    if ! stored_epoch=$(read_state); then
        echo "Error: failed to decrypt state (key mismatch or tampered file)." >&2
        return 1
    fi

    if [[ ! "$stored_epoch" =~ ^[0-9]+$ ]]; then
        echo "Error: corrupt state file." >&2
        return 1
    fi

    if (( now_epoch < stored_epoch )); then
        echo "Error: clock rollback detected (now=${now_epoch} < stored=${stored_epoch})." >&2
        return 1
    fi

    write_state "$now_epoch"
    echo "License valid."
    return 0
}

if [[ "$run_once" -eq 1 ]]; then
    check_cycle
    exit $?
fi

while true; do
    check_cycle
    sleep "$interval"
done
