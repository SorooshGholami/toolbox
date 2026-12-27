#!/usr/bin/env bash
# Looks up geolocation and ASN metadata for an IPv4 address over HTTPS (ipwhois.app).
#
# Usage: ./ip_geolocation.sh [ipv4]
# Requires: curl (optional: jq or python3 for pretty-printing)

set -euo pipefail

usage() {
    cat <<'USAGE'
Usage: ip_geolocation.sh [ipv4]

Fetches geolocation and ASN JSON metadata for an IPv4 address over HTTPS.

Options:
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

ip=""
while [[ $# -gt 0 ]]; do
    case "$1" in
        -h|--help) usage; exit 0 ;;
        -*)        echo "Unknown option: $1" >&2; usage >&2; exit 2 ;;
        *)         ip="$1"; shift ;;
    esac
done

if [[ -z "$ip" && -t 0 ]]; then
    read -r -p "Target IPv4 address: " ip
fi

if [[ -z "$ip" ]]; then
    echo "Error: IPv4 address is required." >&2
    exit 1
fi

if ! is_valid_ipv4 "$ip"; then
    echo "Error: invalid IPv4 address: $ip" >&2
    exit 1
fi

if ! command -v curl >/dev/null 2>&1; then
    echo "Error: 'curl' is required." >&2
    exit 1
fi

body=$(curl -fsS --max-time 15 "https://ipwhois.app/json/${ip}")

if command -v jq >/dev/null 2>&1; then
    jq . <<< "$body"
elif command -v python3 >/dev/null 2>&1; then
    python3 -m json.tool <<< "$body"
else
    printf '%s\n' "$body"
fi
