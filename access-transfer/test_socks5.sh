#!/usr/bin/env bash
# Tests connectivity through a SOCKS5 proxy without leaking DNS queries locally
# (uses curl --socks5-hostname) and prints HTTP status & timing metrics.
#
# Usage: ./test_socks5.sh [-t <timeout>] <proxy_host:port> [target_url]
# Requires: curl

set -euo pipefail

usage() {
    cat <<'USAGE'
Usage: test_socks5.sh [-t <timeout_sec>] <proxy_host:port> [target_url]

Tests a SOCKS5 proxy using --socks5-hostname (remote DNS resolution to avoid
local DNS leaks).

Options:
  -t <sec>     Maximum request time in seconds (default: 10)
  -h, --help   Show this help message

Example:
  test_socks5.sh 127.0.0.1:1080 https://www.cloudflare.com/cdn-cgi/trace
USAGE
}

timeout_sec=10
proxy=""
target="https://www.cloudflare.com/cdn-cgi/trace"

while [[ $# -gt 0 ]]; do
    case "$1" in
        -t|--timeout) timeout_sec="${2:-}"; shift 2 ;;
        -h|--help)    usage; exit 0 ;;
        -*)           echo "Unknown option: $1" >&2; usage >&2; exit 2 ;;
        *)
            if [[ -z "$proxy" ]]; then proxy="$1"
            else target="$1"
            fi
            shift
            ;;
    esac
done

if [[ -z "$proxy" ]]; then
    echo "Error: proxy host:port is required." >&2
    usage >&2
    exit 1
fi

if [[ ! "$timeout_sec" =~ ^[0-9]+$ || "$timeout_sec" -lt 1 ]]; then
    echo "Error: timeout must be a positive integer." >&2
    exit 1
fi

if ! command -v curl >/dev/null 2>&1; then
    echo "Error: 'curl' is required." >&2
    exit 1
fi

curl -fsS --max-time "$timeout_sec" --socks5-hostname "$proxy" \
    -o /dev/null \
    -w "http_code=%{http_code} connect_s=%{time_connect} total_s=%{time_total} remote_ip=%{remote_ip}\n" \
    "$target"
