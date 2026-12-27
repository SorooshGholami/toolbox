#!/usr/bin/env bash
# Prints your current public IPv4 address over HTTPS with multi-endpoint fallback
# and strict IPv4 validation (ignores captive-portal HTML or malformed replies).
#
# Usage: ./public_ipv4.sh [-t <timeout_seconds>]
# Requires: curl

set -euo pipefail

usage() {
    cat <<'USAGE'
Usage: public_ipv4.sh [-t <timeout_seconds>]

Queries HTTPS IP-echo endpoints in order and prints the first validated IPv4.

Options:
  -t <sec>     Per-endpoint timeout in seconds (default: 5)
  -h, --help   Show this help message
USAGE
}

is_valid_ipv4() {
    local ip="$1"
    [[ "$ip" =~ ^([0-9]{1,3}\.){3}[0-9]{1,3}$ ]] || return 1
    local IFS='.'
    local -a octets
    read -ra octets <<< "$ip"
    for octet in "${octets[@]}"; do
        (( 10#$octet >= 0 && 10#$octet <= 255 )) || return 1
    done
    return 0
}

timeout_sec=5
while [[ $# -gt 0 ]]; do
    case "$1" in
        -t|--timeout) timeout_sec="${2:-}"; shift 2 ;;
        -h|--help)    usage; exit 0 ;;
        *)            echo "Unknown option: $1" >&2; usage >&2; exit 2 ;;
    esac
done

if [[ ! "$timeout_sec" =~ ^[0-9]+$ || "$timeout_sec" -lt 1 ]]; then
    echo "Error: timeout must be a positive integer." >&2
    exit 1
fi

if ! command -v curl >/dev/null 2>&1; then
    echo "Error: 'curl' is required." >&2
    exit 1
fi

endpoints=(
    "https://icanhazip.com"
    "https://ifconfig.me/ip"
    "https://api.ipify.org"
)

for ep in "${endpoints[@]}"; do
    ip=$(curl -4 -fsS --max-time "$timeout_sec" "$ep" 2>/dev/null | tr -d '\r\n[:space:]' || true)
    if is_valid_ipv4 "$ip"; then
        printf '%s\n' "$ip"
        exit 0
    fi
done

echo "Error: could not determine public IPv4 from any endpoint." >&2
exit 1
