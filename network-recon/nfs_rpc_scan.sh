#!/usr/bin/env bash
# Audits whether a host exposes NFS via RPC (rpcinfo) and enumerates exports (showmount).
#
# Usage: ./nfs_rpc_scan.sh [host]
# Requires: rpcinfo, showmount (nfs-common / nfs-utils)

set -euo pipefail

usage() {
    cat <<'USAGE'
Usage: nfs_rpc_scan.sh [host]

Checks whether rpcbind advertises NFS on the target host and lists its exports.

Options:
  -h, --help   Show this help message
USAGE
}

addr=""
while [[ $# -gt 0 ]]; do
    case "$1" in
        -h|--help) usage; exit 0 ;;
        -*)        echo "Unknown option: $1" >&2; usage >&2; exit 2 ;;
        *)         addr="$1"; shift ;;
    esac
done

if [[ -z "$addr" && -t 0 ]]; then
    read -r -p "Target host or IP: " addr
fi

if [[ -z "$addr" ]]; then
    echo "Error: target host is required." >&2
    exit 1
fi

if [[ ! "$addr" =~ ^[A-Za-z0-9.:_-]+$ ]]; then
    echo "Error: invalid hostname or IP: $addr" >&2
    exit 1
fi

for bin in rpcinfo showmount; do
    if ! command -v "$bin" >/dev/null 2>&1; then
        echo "Error: '$bin' is required (install nfs-common / nfs-utils)." >&2
        exit 1
    fi
done

rpc=$(rpcinfo -p "$addr" 2>/dev/null || true)

if [[ -z "$rpc" ]]; then
    echo "rpcbind not reachable on $addr." >&2
    exit 1
fi

if [[ "$rpc" != *"nfs"* ]]; then
    echo "No NFS service advertised by rpcbind on $addr."
    exit 1
fi

echo "NFS detected on $addr. Listing exports:"
showmount -e "$addr"
