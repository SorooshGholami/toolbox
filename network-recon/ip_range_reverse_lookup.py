#!/usr/bin/env python3
"""Concurrent reverse DNS (PTR) lookup across an IPv4/IPv6 CIDR network.

Uses Python's standard library only (zero third-party dependencies).

Examples:
    ./ip_range_reverse_lookup.py 192.0.2.0/28
    ./ip_range_reverse_lookup.py 198.51.100.0/24 --only-found --format json
"""

from __future__ import annotations

import argparse
import csv
import ipaddress
import json
import socket
import sys
from collections.abc import Callable
from concurrent.futures import ThreadPoolExecutor, as_completed

DEFAULT_WORKERS = 64
MAX_WORKERS = 256
DEFAULT_TIMEOUT = 2.0


def expand_network(cidr: str) -> list[str]:
    """Return every IP address in a CIDR block as strings."""
    net = ipaddress.ip_network(cidr.strip(), strict=False)
    return [str(ip) for ip in net]


def reverse_lookup(
    ip: str,
    resolver: Callable[[str], tuple[str, list[str], list[str]]] = socket.gethostbyaddr,
) -> tuple[str, str | None]:
    """Resolve a single IP's PTR record, returning (ip, hostname | None)."""
    try:
        hostname, _, _ = resolver(ip)
        return ip, hostname
    except (socket.herror, socket.gaierror, TimeoutError, OSError):
        return ip, None


def scan_network(
    cidr: str,
    *,
    workers: int = DEFAULT_WORKERS,
    timeout: float = DEFAULT_TIMEOUT,
    only_found: bool = False,
    resolver: Callable[[str], tuple[str, list[str], list[str]]] = socket.gethostbyaddr,
) -> list[tuple[str, str | None]]:
    """Run concurrent PTR lookups for every address in `cidr`, preserving IP order."""
    ips = expand_network(cidr)
    if not ips:
        return []

    bounded_workers = max(1, min(workers, MAX_WORKERS, len(ips)))
    previous_timeout = socket.getdefaulttimeout()
    socket.setdefaulttimeout(timeout)
    results_map: dict[str, str | None] = {}
    try:
        with ThreadPoolExecutor(max_workers=bounded_workers) as pool:
            futures = {pool.submit(reverse_lookup, ip, resolver): ip for ip in ips}
            for future in as_completed(futures):
                ip, name = future.result()
                results_map[ip] = name
    finally:
        socket.setdefaulttimeout(previous_timeout)

    ordered = [(ip, results_map[ip]) for ip in ips]
    if only_found:
        return [(ip, name) for ip, name in ordered if name is not None]
    return ordered


def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(
        description="Concurrent reverse DNS (PTR) lookup across an IPv4 or IPv6 CIDR range."
    )
    parser.add_argument("network", nargs="?", help="CIDR network, e.g. 192.0.2.0/24")
    parser.add_argument(
        "-w",
        "--workers",
        type=int,
        default=DEFAULT_WORKERS,
        help=f"Concurrent lookup threads (1-{MAX_WORKERS}, default: {DEFAULT_WORKERS})",
    )
    parser.add_argument(
        "-t",
        "--timeout",
        type=float,
        default=DEFAULT_TIMEOUT,
        help=f"Per-socket DNS timeout in seconds (default: {DEFAULT_TIMEOUT})",
    )
    parser.add_argument(
        "--only-found",
        action="store_true",
        help="Print only IP addresses that resolved to a PTR record",
    )
    parser.add_argument(
        "--format",
        choices=("table", "json", "csv"),
        default="table",
        help="Output format (default: table)",
    )
    return parser


def main(argv: list[str] | None = None) -> int:
    args = build_parser().parse_args(argv)
    target = args.network
    if not target:
        if not sys.stdin.isatty():
            print("Error: CIDR network argument is required.", file=sys.stderr)
            return 1
        target = input("Target network (CIDR, e.g. 192.0.2.0/24): ").strip()

    try:
        rows = scan_network(
            target,
            workers=args.workers,
            timeout=args.timeout,
            only_found=args.only_found,
        )
    except ValueError as exc:
        print(f"Error: invalid network '{target}': {exc}", file=sys.stderr)
        return 1

    if args.format == "json":
        print(json.dumps([{"ip": ip, "ptr": name} for ip, name in rows], indent=2))
    elif args.format == "csv":
        writer = csv.writer(sys.stdout)
        writer.writerow(["ip", "ptr"])
        for ip, name in rows:
            writer.writerow([ip, name or ""])
    else:
        for ip, name in rows:
            print(f"{ip:<22} -> {name or '(no PTR)'}")

    return 0


if __name__ == "__main__":
    sys.exit(main())
