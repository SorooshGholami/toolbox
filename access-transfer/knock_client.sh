#!/usr/bin/env bash
# Sends a TCP port-knock sequence to a host via nmap, then opens an SSH session.
#
# Usage:
#   ./knock_client.sh -u <user> -H <host> [-p 1111,2222,3333] [-d 1] [--dry-run]
#   KNOCK_PORTS="1111 2222 3333" ./knock_client.sh -u admin -H 198.51.100.10
#
# Requires: nmap, ssh

set -euo pipefail

usage() {
    cat <<'USAGE'
Usage: knock_client.sh [-u <user>] [-H <host>] [-p <p1,p2,p3>] [-d <delay_sec>] [--dry-run]

Sends a TCP SYN knock sequence to each configured port and launches SSH.

Options:
  -u, --user <user>   SSH username
  -H, --host <host>   Target hostname or IP
  -p, --ports <list>  Comma- or space-separated TCP ports (default: $KNOCK_PORTS or 1111,2222,3333)
  -d, --delay <sec>   Delay between knocks in seconds (default: 1)
  --dry-run           Print planned knock & SSH commands without executing them
  -h, --help          Show this help message
USAGE
}

user=""
host=""
ports_spec="${KNOCK_PORTS:-1111,2222,3333}"
delay="1"
dry_run=0

while [[ $# -gt 0 ]]; do
    case "$1" in
        -u|--user)  user="${2:-}"; shift 2 ;;
        -H|--host)  host="${2:-}"; shift 2 ;;
        -p|--ports) ports_spec="${2:-}"; shift 2 ;;
        -d|--delay) delay="${2:-}"; shift 2 ;;
        --dry-run)  dry_run=1; shift ;;
        -h|--help)  usage; exit 0 ;;
        *)          echo "Unknown option: $1" >&2; usage >&2; exit 2 ;;
    esac
done

if [[ -z "$host" && -t 0 ]]; then
    read -r -p "Target host: " host
fi
if [[ -z "$user" && -t 0 ]]; then
    read -r -p "SSH user: " user
fi

if [[ -z "$host" || -z "$user" ]]; then
    echo "Error: host and SSH user are required." >&2
    exit 1
fi

if [[ ! "$host" =~ ^[A-Za-z0-9.:_-]+$ || ! "$user" =~ ^[A-Za-z0-9._-]+$ ]]; then
    echo "Error: invalid host or username." >&2
    exit 1
fi

if [[ ! "$delay" =~ ^[0-9]+(\.[0-9]+)?$ ]]; then
    echo "Error: delay must be a non-negative number." >&2
    exit 1
fi

ports_normalized="${ports_spec//,/ }"
read -ra ports <<< "$ports_normalized"
if [[ "${#ports[@]}" -eq 0 ]]; then
    echo "Error: at least one knock port is required." >&2
    exit 1
fi

for port in "${ports[@]}"; do
    if [[ ! "$port" =~ ^[0-9]+$ ]] || (( port < 1 || port > 65535 )); then
        echo "Error: invalid TCP port: $port" >&2
        exit 1
    fi
done

if [[ "$dry_run" -eq 0 ]]; then
    for bin in nmap ssh; do
        if ! command -v "$bin" >/dev/null 2>&1; then
            echo "Error: '$bin' is required." >&2
            exit 1
        fi
    done
fi

for port in "${ports[@]}"; do
    if [[ "$dry_run" -eq 1 ]]; then
        echo "[dry-run] nmap -Pn --host-timeout 500ms --max-retries 0 -p ${port} -- ${host}"
    else
        nmap -Pn --host-timeout 500ms --max-retries 0 -p "$port" -- "$host" >/dev/null 2>&1 || true
        sleep "$delay"
    fi
done

if [[ "$dry_run" -eq 1 ]]; then
    echo "[dry-run] ssh -- ${user}@${host}"
else
    exec ssh -- "${user}@${host}"
fi
