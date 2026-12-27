"""Unit tests for ToolBox Python CLI utilities (100% offline, zero external deps)."""

from __future__ import annotations

import importlib.util
import io
import json
import socket
import unittest
from contextlib import redirect_stdout
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent


def load_module(rel_path: str, name: str):
    spec = importlib.util.spec_from_file_location(name, ROOT / rel_path)
    assert spec and spec.loader
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


rev = load_module("network-recon/ip_range_reverse_lookup.py", "ip_range_reverse_lookup")
mail = load_module("mail-audit/mail_header_parser.py", "mail_header_parser")


class TestReverseLookup(unittest.TestCase):
    def test_expand_network_handles_ipv4_cidr(self) -> None:
        ips = rev.expand_network("192.0.2.0/30")
        self.assertEqual(ips, ["192.0.2.0", "192.0.2.1", "192.0.2.2", "192.0.2.3"])

    def test_scan_network_preserves_order_and_filters_only_found(self) -> None:
        mapping = {
            "192.0.2.1": ("gw.example.test", [], ["192.0.2.1"]),
            "192.0.2.2": ("mail.example.test", [], ["192.0.2.2"]),
        }

        def fake_resolver(ip: str):
            if ip in mapping:
                return mapping[ip]
            raise socket.herror("no ptr")

        all_rows = rev.scan_network("192.0.2.0/30", workers=4, resolver=fake_resolver)
        self.assertEqual(
            all_rows,
            [
                ("192.0.2.0", None),
                ("192.0.2.1", "gw.example.test"),
                ("192.0.2.2", "mail.example.test"),
                ("192.0.2.3", None),
            ],
        )

        found_only = rev.scan_network(
            "192.0.2.0/30", workers=4, only_found=True, resolver=fake_resolver
        )
        self.assertEqual(
            found_only,
            [("192.0.2.1", "gw.example.test"), ("192.0.2.2", "mail.example.test")],
        )

    def test_cli_rejects_invalid_cidr(self) -> None:
        self.assertEqual(rev.main(["999.999.999.999/24"]), 1)

    def test_cli_json_output_format(self) -> None:
        orig_scan = rev.scan_network
        rev.scan_network = lambda *a, **kw: [("192.0.2.1", "gw.example.test")]
        buf = io.StringIO()
        try:
            with redirect_stdout(buf):
                rc = rev.main(["192.0.2.1/32", "--format", "json"])
        finally:
            rev.scan_network = orig_scan
        self.assertEqual(rc, 0)
        self.assertEqual(json.loads(buf.getvalue()), [{"ip": "192.0.2.1", "ptr": "gw.example.test"}])


class TestMailHeaderParser(unittest.TestCase):
    SAMPLE_RAW = (
        b"Message-ID: <abc123@example.test>\r\n"
        b"Date: Sun, 27 Dec 2026 10:00:00 +0000\r\n"
        b"From: Alerts <alerts@example.test>\r\n"
        b"To: Ops <ops@example.test>\r\n"
        b"Return-Path: <bounce@example.test>\r\n"
        b"Subject: =?utf-8?B?VGVzdCBTdWJqZWN0?=\r\n"
        b"Authentication-Results: mx.example.test; spf=pass; dkim=pass; dmarc=pass\r\n"
        b"Received: from relay2.example.test by mx.example.test\r\n"
        b"Received: from app.example.test by relay2.example.test\r\n"
        b"Content-Type: text/plain; charset=utf-8\r\n"
        b"\r\n"
        b"Hello body.\r\n"
    )

    def test_parse_message_extracts_auth_and_hops(self) -> None:
        rec = mail.parse_message(self.SAMPLE_RAW, include_raw_headers=True)
        self.assertEqual(rec["subject"], "Test Subject")
        self.assertEqual(rec["from"], "Alerts <alerts@example.test>")
        self.assertEqual(rec["received_count"], 2)
        self.assertIn("spf=pass", rec["authentication_results"][0])
        self.assertFalse(rec["is_multipart"])
        self.assertEqual(rec["content_types"], ["text/plain"])
        self.assertTrue(any(k == "Message-ID" for k, _ in rec["headers"]))

    def test_fetch_latest_headers_respects_limit_newest_first(self) -> None:
        class FakeIMAP:
            def select(self, mailbox, readonly=True):
                assert mailbox == "INBOX" and readonly is True
                return "OK", [b"3"]

            def search(self, charset, criteria):
                return "OK", [b"1 2 3"]

            def fetch(self, msg_id, parts):
                raw = self.make_msg(msg_id.decode())
                return "OK", [(b"1 (RFC822)", raw)]

            @staticmethod
            def make_msg(num: str) -> bytes:
                return f"Subject: Msg {num}\r\nFrom: a@example.test\r\n\r\nbody\r\n".encode()

        records = mail.fetch_latest_headers(FakeIMAP(), limit=2)
        self.assertEqual([r["subject"] for r in records], ["Msg 3", "Msg 2"])


if __name__ == "__main__":
    unittest.main()
