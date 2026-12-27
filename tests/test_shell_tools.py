"""Automated syntax, CLI help, validation, and offline runtime tests for Bash tools."""

from __future__ import annotations

import os
import shutil
import subprocess
import tempfile
import time
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SHELL_SCRIPTS = sorted(
    [
        *ROOT.glob("network-recon/*.sh"),
        *ROOT.glob("access-transfer/*.sh"),
        *ROOT.glob("licensing-hw/*.sh"),
    ]
)


class TestShellScripts(unittest.TestCase):
    def test_expected_shell_script_count(self) -> None:
        self.assertEqual(len(SHELL_SCRIPTS), 12)

    def test_all_scripts_pass_bash_syntax_and_help(self) -> None:
        for script in SHELL_SCRIPTS:
            with self.subTest(script=script.name):
                res = subprocess.run(["bash", "-n", str(script)], capture_output=True, text=True)
                self.assertEqual(res.returncode, 0, res.stderr)

                help_res = subprocess.run(
                    ["bash", str(script), "--help"], capture_output=True, text=True, timeout=5
                )
                self.assertEqual(help_res.returncode, 0, help_res.stderr)
                self.assertIn("Usage:", help_res.stdout)

    def test_ip_geolocation_rejects_out_of_range_octets(self) -> None:
        script = ROOT / "network-recon/ip_geolocation.sh"
        res = subprocess.run(
            ["bash", str(script), "999.1.1.1"], capture_output=True, text=True, timeout=5
        )
        self.assertNotEqual(res.returncode, 0)
        self.assertIn("invalid IPv4", res.stderr)

    def test_knock_client_dry_run_and_port_validation(self) -> None:
        script = ROOT / "access-transfer/knock_client.sh"
        ok = subprocess.run(
            ["bash", str(script), "-u", "ops", "-H", "198.51.100.10", "-p", "1111,2222,3333", "--dry-run"],
            capture_output=True,
            text=True,
            timeout=5,
        )
        self.assertEqual(ok.returncode, 0, ok.stderr)
        self.assertIn("-p 1111 -- 198.51.100.10", ok.stdout)
        self.assertIn("ssh -- ops@198.51.100.10", ok.stdout)

        bad = subprocess.run(
            ["bash", str(script), "-u", "ops", "-H", "198.51.100.10", "-p", "70000", "--dry-run"],
            capture_output=True,
            text=True,
            timeout=5,
        )
        self.assertNotEqual(bad.returncode, 0)

    def test_get_hardware_id_matches_case_insensitively(self) -> None:
        script = ROOT / "licensing-hw/get_hardware_id.sh"
        with tempfile.TemporaryDirectory() as td:
            uuid_file = Path(td) / "product_uuid"
            uuid_file.write_text("AABBCCDD-1122-3344-5566-77889900AABB\n", encoding="utf-8")

            show = subprocess.run(
                ["bash", str(script), "-f", str(uuid_file), "--show"],
                capture_output=True,
                text=True,
                timeout=5,
            )
            self.assertEqual(show.returncode, 0)
            self.assertEqual(show.stdout.strip(), "AABBCCDD-1122-3344-5566-77889900AABB")

            match = subprocess.run(
                ["bash", str(script), "-f", str(uuid_file), "-e", "aabbccdd-1122-3344-5566-77889900aabb"],
                capture_output=True,
                text=True,
                timeout=5,
            )
            self.assertEqual(match.returncode, 0, match.stderr)

            mismatch = subprocess.run(
                ["bash", str(script), "-f", str(uuid_file), "-e", "00000000-0000-0000-0000-000000000000"],
                capture_output=True,
                text=True,
                timeout=5,
            )
            self.assertNotEqual(mismatch.returncode, 0)

    @unittest.skipUnless(shutil.which("openssl"), "openssl not installed")
    def test_offline_time_license_roundtrip_rollback_and_expiry(self) -> None:
        script = ROOT / "licensing-hw/offline_time_license.sh"
        with tempfile.TemporaryDirectory() as td:
            state = Path(td) / "state.enc"
            env = {**os.environ, "LICENSE_KEY": "unit-test-passphrase"}

            r1 = subprocess.run(
                ["bash", str(script), "-s", str(state), "-e", "2099-01-01 00:00:00", "--once"],
                env=env,
                capture_output=True,
                text=True,
                timeout=10,
            )
            self.assertEqual(r1.returncode, 0, r1.stderr)
            self.assertTrue(state.exists())

            r2 = subprocess.run(
                ["bash", str(script), "-s", str(state), "-e", "2099-01-01 00:00:00", "--once"],
                env=env,
                capture_output=True,
                text=True,
                timeout=10,
            )
            self.assertEqual(r2.returncode, 0, r2.stderr)

            r_bad_key = subprocess.run(
                ["bash", str(script), "-s", str(state), "-e", "2099-01-01 00:00:00", "--once"],
                env={**os.environ, "LICENSE_KEY": "wrong-key"},
                capture_output=True,
                text=True,
                timeout=10,
            )
            self.assertNotEqual(r_bad_key.returncode, 0)

            future_epoch = str(int(time.time()) + 86400)
            subprocess.run(
                [
                    "openssl",
                    "enc",
                    "-aes-256-cbc",
                    "-salt",
                    "-pbkdf2",
                    "-iter",
                    "100000",
                    "-pass",
                    "env:LICENSE_KEY",
                    "-out",
                    str(state),
                ],
                input=f"{future_epoch}\n",
                env=env,
                text=True,
                check=True,
            )
            r_rollback = subprocess.run(
                ["bash", str(script), "-s", str(state), "-e", "2099-01-01 00:00:00", "--once"],
                env=env,
                capture_output=True,
                text=True,
                timeout=10,
            )
            self.assertNotEqual(r_rollback.returncode, 0)
            self.assertIn("rollback", r_rollback.stderr.lower())

            r_exp = subprocess.run(
                ["bash", str(script), "-s", str(state), "-e", "2020-01-01 00:00:00", "--once"],
                env=env,
                capture_output=True,
                text=True,
                timeout=10,
            )
            self.assertNotEqual(r_exp.returncode, 0)
            self.assertIn("expired", r_exp.stderr.lower())


if __name__ == "__main__":
    unittest.main()
