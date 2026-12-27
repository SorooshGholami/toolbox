#!/usr/bin/env bash
# Runs a WHOIS lookup against a domain (automatically stripping URL scheme/path/port).
#
# Usage: ./whois_domain.sh [domain_or_url]
# Requires: whois

set -euo pipefail

usage() {
    cat <<'USAGE'
Usage: whois_domain.sh [domain_or_url]

Strips URL scheme/path/port if provided and runs a WHOIS lookup.

Options:
  -h, --help   Show this help message
USAGE
}

target=""
while [[ $# -gt 0 ]]; do
    case "$1" in
        -h|--help) usage; exit 0 ;;
        -*)        echo "Unknown option: $1" >&2; usage >&2; exit 2 ;;
        *)         target="$1"; shift ;;
    esac
done

if [[ -z "$target" && -t 0 ]]; then
    read -r -p "Target domain or URL: " target
fi

if [[ -z "$target" ]]; then
    echo "Error: domain is required." >&2
    exit 1
fi

domain="${target#*://}"
domain="${domain##*@}"
domain="${domain%%/*}"
domain="${domain%%\?*}"
domain="${domain%%:*}"

if [[ ! "$domain" =~ ^[A-Za-z0-9.-]+$ || "$domain" == -* ]]; then
    echo "Error: invalid domain name: $domain" >&2
    exit 1
fi

if ! command -v whois >/dev/null 2>&1; then
    echo "Error: 'whois' is required." >&2
    exit 1
fi

whois -- "$domain"
