#!/usr/bin/env bash
# Checks whether a DNS resolver has a record cached (non-recursive query)
# and compares it with a recursive query TTL to estimate cache age.
#
# Usage:
#   ./dns_cache_snooping.sh [-s <dns_server>] [-d <domain>] [-t <record_type>]
#   ./dns_cache_snooping.sh <dns_server> <domain> [record_type]
#
# Requires: dig

set -euo pipefail

usage() {
    cat <<'USAGE'
Usage: dns_cache_snooping.sh [-s <dns_server>] [-d <domain>] [-t <record_type>]
       dns_cache_snooping.sh <dns_server> <domain> [record_type]

Checks whether a DNS resolver currently holds a record in cache (+norecurse)
and prints the recursive TTL for comparison.

Options:
  -s <server>  Target DNS resolver IP or hostname
  -d <domain>  Domain name to query
  -t <type>    DNS record type (default: A)
  -h, --help   Show this help message
USAGE
}

dns=""
domain=""
rtype="A"

while [[ $# -gt 0 ]]; do
    case "$1" in
        -s|--server) dns="${2:-}"; shift 2 ;;
        -d|--domain) domain="${2:-}"; shift 2 ;;
        -t|--type)   rtype="${2:-}"; shift 2 ;;
        -h|--help)   usage; exit 0 ;;
        --)          shift; break ;;
        -*)          echo "Unknown option: $1" >&2; usage >&2; exit 2 ;;
        *)
            if [[ -z "$dns" ]]; then dns="$1"
            elif [[ -z "$domain" ]]; then domain="$1"
            else rtype="$1"
            fi
            shift
            ;;
    esac
done

if [[ -z "$dns" && -t 0 ]]; then
    read -r -p "Target DNS server: " dns
fi
if [[ -z "$domain" && -t 0 ]]; then
    read -r -p "Target domain: " domain
fi

if [[ -z "$dns" || -z "$domain" ]]; then
    echo "Error: DNS server and domain are required." >&2
    usage >&2
    exit 1
fi

if [[ ! "$dns" =~ ^[A-Za-z0-9.:_-]+$ || ! "$domain" =~ ^[A-Za-z0-9._-]+$ || ! "$rtype" =~ ^[A-Za-z0-9]+$ ]]; then
    echo "Error: invalid character in server, domain, or record type." >&2
    exit 1
fi

if ! command -v dig >/dev/null 2>&1; then
    echo "Error: 'dig' is required (install dnsutils / bind-utils)." >&2
    exit 1
fi

norecurse_ans=$(dig "@${dns}" "$domain" "$rtype" +norecurse +noall +answer +timeout=5 +tries=1)

if [[ -z "$norecurse_ans" ]]; then
    echo "Cache miss (or non-recursive queries refused) for ${domain} (${rtype}) on @${dns}."
    exit 1
fi

echo "Cache HIT on @${dns} for ${domain} (${rtype}):"
echo "$norecurse_ans"

cached_ttl=$(awk 'NR==1 {print $2}' <<< "$norecurse_ans")
recurse_ttl=$(dig "@${dns}" "$domain" "$rtype" +recurse +noall +answer +timeout=5 +tries=1 | awk 'NR==1 {print $2}')

if [[ "$cached_ttl" =~ ^[0-9]+$ ]]; then
    echo
    echo "Cached TTL remaining: ${cached_ttl}s"
    if [[ "$recurse_ttl" =~ ^[0-9]+$ && "$recurse_ttl" -ge "$cached_ttl" ]]; then
        echo "Recursive TTL:        ${recurse_ttl}s"
    fi
fi
