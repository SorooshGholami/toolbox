#!/usr/bin/env bash
# Queries an LDAP directory using StartTLS (by default) without exposing the
# bind password on the command line / process list.
#
# Usage:
#   LDAP_HOST=ldap://dir.example.com:389 LDAP_USER='cn=reader,dc=example,dc=com' \
#     ./ldap_enum.sh -f "(uid=alice)" -a mail
#
# Requires: ldapsearch (ldap-utils / openldap-clients)

set -euo pipefail

usage() {
    cat <<'USAGE'
Usage: ldap_enum.sh [-H <uri>] [-D <bind_dn>] [-b <base_dn>] [-a <attr>] [--no-starttls] -f <filter>
       ldap_enum.sh "<ldap-filter>" [attribute]

Queries an LDAP server without passing the bind password via -w (uses -y file
descriptor so credentials never appear in ps output).

Environment variables:
  LDAP_HOST   LDAP URI (e.g. ldap://server:389 or ldaps://server:636)
  LDAP_USER   Bind DN (e.g. cn=reader,dc=example,dc=com)
  LDAP_PASS   Bind password (prompted securely if unset)
  LDAP_BASE   Optional search base DN
USAGE
}

host="${LDAP_HOST:-}"
user="${LDAP_USER:-}"
pass="${LDAP_PASS:-}"
base="${LDAP_BASE:-}"
filter=""
attr=""
use_starttls=1

while [[ $# -gt 0 ]]; do
    case "$1" in
        -H|--host)     host="${2:-}"; shift 2 ;;
        -D|--user)     user="${2:-}"; shift 2 ;;
        -b|--base)     base="${2:-}"; shift 2 ;;
        -f|--filter)   filter="${2:-}"; shift 2 ;;
        -a|--attr)     attr="${2:-}"; shift 2 ;;
        --no-starttls) use_starttls=0; shift ;;
        -h|--help)     usage; exit 0 ;;
        --)            shift; break ;;
        -*)            echo "Unknown option: $1" >&2; usage >&2; exit 2 ;;
        *)
            if [[ -z "$filter" ]]; then filter="$1"
            elif [[ -z "$attr" ]]; then attr="$1"
            fi
            shift
            ;;
    esac
done

if [[ -z "$filter" ]]; then
    echo "Error: LDAP filter is required." >&2
    usage >&2
    exit 1
fi

if [[ -z "$host" && -t 0 ]]; then
    read -r -p "LDAP URI (e.g. ldap://server:389): " host
fi
if [[ -z "$user" && -t 0 ]]; then
    read -r -p "Bind DN: " user
fi
if [[ -z "$pass" && -t 0 ]]; then
    read -r -s -p "Bind password: " pass
    echo
fi

if [[ -z "$host" || -z "$user" || -z "$pass" ]]; then
    echo "Error: LDAP_HOST, LDAP_USER, and LDAP_PASS are required." >&2
    exit 1
fi

if ! command -v ldapsearch >/dev/null 2>&1; then
    echo "Error: 'ldapsearch' is required (install ldap-utils / openldap-clients)." >&2
    exit 1
fi

cmd=(ldapsearch -LLL -H "$host" -D "$user" -y <(printf '%s' "$pass"))
if [[ "$use_starttls" -eq 1 && "$host" != ldaps://* ]]; then
    cmd+=(-ZZ)
fi
if [[ -n "$base" ]]; then
    cmd+=(-b "$base")
fi
cmd+=("$filter")

if [[ -z "$attr" ]]; then
    "${cmd[@]}"
else
    "${cmd[@]}" "$attr" | awk -v target="${attr}:" '
        BEGIN { buf = "" }
        /^ /  { buf = buf substr($0, 2); next }
        {
            if (buf != "" && index(buf, target) == 1) {
                val = substr(buf, length(target) + 1)
                sub(/^ +/, "", val)
                print val
            }
            buf = $0
        }
        END {
            if (buf != "" && index(buf, target) == 1) {
                val = substr(buf, length(target) + 1)
                sub(/^ +/, "", val)
                print val
            }
        }
    '
fi
