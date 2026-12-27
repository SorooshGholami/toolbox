#!/usr/bin/env bash
# Validates a license expiry timestamp against remote HTTPS server Date headers
# rather than trusting the local system clock.
#
# Usage:
#   ./online_auto_time.sh -e "2027-12-31 00:00:00"
#   LICENSE_EXPIRY="2027-12-31 00:00:00" ./online_auto_time.sh
#
# Requires: curl, GNU date

set -euo pipefail

usage() {
    cat <<'USAGE'
Usage: online_auto_time.sh [-e <expiry>] [-t <timeout_sec>]

Compares remote HTTPS Date headers against an expiry timestamp.

Options:
  -e, --expiry <date>  Expiry timestamp (default: $LICENSE_EXPIRY or "2099-01-01 00:00:00")
  -t, --timeout <sec>  Per-endpoint timeout in seconds (default: 5)
  -h, --help           Show this help message
USAGE
}

expiry="${LICENSE_EXPIRY:-2099-01-01 00:00:00}"
timeout_sec=5

while [[ $# -gt 0 ]]; do
    case "$1" in
        -e|--expiry)  expiry="${2:-}"; shift 2 ;;
        -t|--timeout) timeout_sec="${2:-}"; shift 2 ;;
        -h|--help)    usage; exit 0 ;;
        *)            echo "Unknown option: $1" >&2; usage >&2; exit 2 ;;
    esac
done

if [[ ! "$timeout_sec" =~ ^[0-9]+$ || "$timeout_sec" -lt 1 ]]; then
    echo "Error: timeout must be a positive integer." >&2
    exit 1
fi

expiry_epoch=$(date -u -d "$expiry" +%s 2>/dev/null) || {
    echo "Error: invalid expiry date: $expiry" >&2
    exit 1
}

if ! command -v curl >/dev/null 2>&1; then
    echo "Error: 'curl' is required." >&2
    exit 1
fi

endpoints=(
    "https://www.cloudflare.com"
    "https://www.google.com"
    "https://www.bing.com"
)

remote_date=""
for ep in "${endpoints[@]}"; do
    remote_date=$(curl -Is --max-time "$timeout_sec" "$ep" 2>/dev/null \
        | awk 'BEGIN{IGNORECASE=1} /^date:/ {sub(/^[^:]+:[ \t]*/, ""); sub(/\r$/, ""); print; exit}' || true)
    [[ -n "$remote_date" ]] && break
done

if [[ -z "$remote_date" ]]; then
    echo "Error: could not reach any remote time source." >&2
    exit 1
fi

remote_epoch=$(date -u -d "$remote_date" +%s 2>/dev/null) || {
    echo "Error: could not parse remote Date header: $remote_date" >&2
    exit 1
}

if (( remote_epoch > expiry_epoch )); then
    echo "License expired (remote UTC: ${remote_date})." >&2
    exit 1
fi

echo "License valid (remote UTC: ${remote_date})."
