#!/usr/bin/env python3
"""Inspect IMAP message headers and authentication metadata (SPF/DKIM/DMARC/Received).

Zero third-party dependencies (stdlib imaplib + email). Credentials are never
hardcoded — pass them via IMAP_HOST / IMAP_USER / IMAP_PASS or interactive prompt.

Examples:
    IMAP_HOST=imap.gmail.com IMAP_USER=you@example.com ./mail_header_parser.py --limit 10
    ./mail_header_parser.py --host imap.example.com --user you@example.com --limit 5 --json
"""

from __future__ import annotations

import argparse
import email
import getpass
import imaplib
import json
import os
import sys
from contextlib import contextmanager
from email.header import decode_header, make_header
from email.message import Message
from typing import Any


def decode_mime_header(value: str | None) -> str:
    if not value:
        return ""
    try:
        return str(make_header(decode_header(value))).strip()
    except Exception:
        return value.strip()


def parse_message(raw_bytes: bytes, *, include_raw_headers: bool = False) -> dict[str, Any]:
    """Extract structured routing and authentication headers from raw RFC822 bytes."""
    msg: Message = email.message_from_bytes(raw_bytes)
    received = [decode_mime_header(item) for item in msg.get_all("Received", [])]
    auth_results = [decode_mime_header(item) for item in msg.get_all("Authentication-Results", [])]

    content_types: list[str] = []
    if msg.is_multipart():
        for part in msg.walk():
            content_types.append(part.get_content_type())
    else:
        content_types.append(msg.get_content_type())

    record: dict[str, Any] = {
        "message_id": decode_mime_header(msg.get("Message-ID")),
        "date": decode_mime_header(msg.get("Date")),
        "from": decode_mime_header(msg.get("From")),
        "to": decode_mime_header(msg.get("To")),
        "return_path": decode_mime_header(msg.get("Return-Path")),
        "subject": decode_mime_header(msg.get("Subject")),
        "authentication_results": auth_results,
        "received_count": len(received),
        "received": received,
        "is_multipart": msg.is_multipart(),
        "content_types": content_types,
    }
    if include_raw_headers:
        record["headers"] = [[k, decode_mime_header(v)] for k, v in msg.items()]
    return record


@contextmanager
def imap_connection(host: str, port: int, user: str, password: str):
    conn = imaplib.IMAP4_SSL(host=host, port=port)
    try:
        conn.login(user, password)
        yield conn
    finally:
        try:
            conn.logout()
        except imaplib.IMAP4.error:
            pass


def fetch_latest_headers(
    conn: Any,
    *,
    mailbox: str = "INBOX",
    limit: int = 20,
    include_raw_headers: bool = False,
) -> list[dict[str, Any]]:
    """Fetch up to `limit` newest messages (headers + MIME structure) from `mailbox`."""
    typ, _ = conn.select(mailbox, readonly=True)
    if typ != "OK":
        raise imaplib.IMAP4.error(f"Could not select mailbox: {mailbox}")

    typ, data = conn.search(None, "ALL")
    if typ != "OK" or not data:
        raise imaplib.IMAP4.error("IMAP SEARCH failed")

    ids = data[0].split()
    selected = list(reversed(ids[-limit:])) if limit > 0 else list(reversed(ids))

    parsed: list[dict[str, Any]] = []
    for msg_id in selected:
        typ, msg_data = conn.fetch(msg_id, "(RFC822)")
        if typ != "OK" or not msg_data or not isinstance(msg_data[0], tuple):
            continue
        parsed.append(parse_message(msg_data[0][1], include_raw_headers=include_raw_headers))
    return parsed


def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(
        description="Inspect recent IMAP message headers and SPF/DKIM/DMARC authentication results."
    )
    parser.add_argument("--host", default=os.environ.get("IMAP_HOST", "imap.gmail.com"))
    parser.add_argument("--port", type=int, default=int(os.environ.get("IMAP_PORT", "993")))
    parser.add_argument("--user", default=os.environ.get("IMAP_USER", ""))
    parser.add_argument("--mailbox", default="INBOX", help="Mailbox name (default: INBOX)")
    parser.add_argument(
        "--limit",
        type=int,
        default=20,
        help="Maximum number of newest messages to inspect (default: 20, 0 = all)",
    )
    parser.add_argument("--json", action="store_true", dest="as_json", help="Emit JSON output")
    parser.add_argument(
        "--include-raw",
        action="store_true",
        help="Include full raw header list in JSON output",
    )
    return parser


def main(argv: list[str] | None = None) -> int:
    args = build_parser().parse_args(argv)
    user = args.user.strip()
    if not user and sys.stdin.isatty():
        user = input("IMAP username/email: ").strip()

    password = os.environ.get("IMAP_PASS", "")
    if not password and sys.stdin.isatty():
        password = getpass.getpass("IMAP password (use an App Password if 2FA is enabled): ")

    if not user or not password:
        print("Error: IMAP username and password are required.", file=sys.stderr)
        return 1

    try:
        with imap_connection(args.host, args.port, user, password) as conn:
            records = fetch_latest_headers(
                conn,
                mailbox=args.mailbox,
                limit=args.limit,
                include_raw_headers=args.include_raw,
            )
    except (imaplib.IMAP4.error, OSError) as exc:
        print(f"IMAP error: {exc}", file=sys.stderr)
        return 1

    if args.as_json:
        print(json.dumps(records, indent=2, ensure_ascii=False))
        return 0

    for idx, rec in enumerate(records, start=1):
        print(f"=== Message #{idx} ===")
        print(f"Date:    {rec['date']}")
        print(f"From:    {rec['from']}")
        print(f"To:      {rec['to']}")
        print(f"Subject: {rec['subject']}")
        types = ", ".join(rec["content_types"])
        print(f"Hops:    {rec['received_count']} | Multipart: {rec['is_multipart']} ({types})")
        for auth in rec["authentication_results"]:
            print(f"Auth:    {auth}")
        print()

    return 0


if __name__ == "__main__":
    sys.exit(main())
