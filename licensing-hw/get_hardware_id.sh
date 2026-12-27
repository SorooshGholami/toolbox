#!/usr/bin/env bash
# Reads or verifies this machine's DMI product UUID for hardware-bound checks.
#
# Usage:
#   ./get_hardware_id.sh --show
#   ./get_hardware_id.sh -e "xxxxxxxx-xxxx-xxxx-xxxx-xxxxxxxxxxxx"
#   GIVEN_UUID="xxxxxxxx-xxxx-xxxx-xxxx-xxxxxxxxxxxx" ./get_hardware_id.sh
#
# Requires: read access to /sys/class/dmi/id/product_uuid (typically root)

set -euo pipefail

usage() {
    cat <<'USAGE'
Usage: get_hardware_id.sh [--show] [-e <expected_uuid>] [-f <uuid_file>]

Compares the host's DMI product UUID case-insensitively against an expected value.

Options:
  --show              Print the system hardware UUID and exit
  -e, --expected <id> Expected UUID (or set GIVEN_UUID env var)
  -f, --file <path>   UUID file path (default: /sys/class/dmi/id/product_uuid)
  -h, --help          Show this help message
USAGE
}

uuid_file="/sys/class/dmi/id/product_uuid"
expected="${GIVEN_UUID:-}"
show_only=0

while [[ $# -gt 0 ]]; do
    case "$1" in
        --show)        show_only=1; shift ;;
        -e|--expected) expected="${2:-}"; shift 2 ;;
        -f|--file)     uuid_file="${2:-}"; shift 2 ;;
        -h|--help)     usage; exit 0 ;;
        *)             echo "Unknown option: $1" >&2; usage >&2; exit 2 ;;
    esac
done

if [[ ! -r "$uuid_file" ]]; then
    echo "Error: cannot read $uuid_file (run as root or verify DMI support)." >&2
    exit 1
fi

system_uuid=$(tr -d '[:space:]' < "$uuid_file")
if [[ -z "$system_uuid" ]]; then
    echo "Error: hardware UUID file is empty: $uuid_file" >&2
    exit 1
fi

if [[ "$show_only" -eq 1 ]]; then
    printf '%s\n' "$system_uuid"
    exit 0
fi

if [[ -z "$expected" && -t 0 ]]; then
    read -r -p "Expected hardware UUID: " expected
fi

if [[ -z "$expected" ]]; then
    echo "Error: expected UUID is required (use -e, GIVEN_UUID, or --show)." >&2
    exit 1
fi

if [[ "${system_uuid,,}" != "${expected,,}" ]]; then
    echo "Hardware ID does NOT match." >&2
    exit 1
fi

echo "Hardware ID matches."
