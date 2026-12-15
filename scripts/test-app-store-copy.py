#!/usr/bin/env python3
"""Exercise the submission guide and fail closed on stale or unsafe exports."""
import json
from pathlib import Path
import runpy
import subprocess
import sys
import tempfile
import unittest

script = Path(__file__).with_name("app-store-copy.py")
copy = runpy.run_path(str(script))
guide = copy["GUIDE"].read_text(encoding="utf-8")
contract = json.loads(script.with_name("release-contract.json").read_text(encoding="utf-8"))
paywall = copy["PAYWALL"].read_text(encoding="utf-8")


class SubmissionCopyTests(unittest.TestCase):
    def test_export_is_complete_and_preserves_existing_files(self):
        with tempfile.TemporaryDirectory() as parent:
            target = Path(parent) / "copy with spaces"
            command = [sys.executable, str(script), "--output", str(target)]
            subprocess.run(command, cwd=parent, check=True, capture_output=True)
            self.assertEqual(len(list(target.rglob("*.txt"))), 33)
            for locale in ("en-US", "de-DE"):
                description = (target / locale / "description.txt").read_text(encoding="utf-8")
                self.assertIn(description, guide)
                self.assertIn("Google Gemini", description)
                self.assertIn("18", description)
                self.assertTrue((target / locale / "optional-marketing-url-after-launch.txt").is_file())
                self.assertFalse((target / locale / "marketing-url.txt").exists())
                beta = target / "testflight" / locale
                self.assertIn("18", (beta / "description.txt").read_text(encoding="utf-8"))
                self.assertIn("TestFlight", (beta / "what-to-test.txt").read_text(encoding="utf-8"))
            review = target / "review/app.txt"
            instructions = review.read_text(encoding="utf-8")
            self.assertIn("route path and planned start time", instructions)
            self.assertNotIn("stops, sources", instructions)
            review.write_text("owner edits", encoding="utf-8")
            self.assertNotEqual(subprocess.run(command, capture_output=True).returncode, 0)
            self.assertEqual(review.read_text(encoding="utf-8"), "owner edits")

    def test_rejects_stale_or_invalid_fields(self):
        for before, after in (
            ("### What to Test (de-DE)", "### Testing"),
            ("Try a loop from a public park", "TBD"),
            ("mehrtägig", "äääääääää"),  # Same character count, over 100 bytes
            ("Wanderful: AI Route Planner", "Wanderful: AI Route Planner for iOS"),
            ("https://getwanderful.app/privacy", "https://getwanderful.app/wrong"),
            ("https://www.apple.com/legal/internet-services/itunes/dev/stdeula/", "TODO"),
            ("com.trailmind.app.premium.weekly", "test.app.wanderful.premium.weekly"),
            ("Wanderful Premium Jahresabo", "x" * 31),
            ("Open more routes with Route Guidance.", "x" * 46),
            ("No account or sign-in is required.", "<owner contact>"),
        ):
            with self.subTest(field=before):
                self.assertIn(before, guide)
                with self.assertRaises(ValueError):
                    copy["fields"](guide.replace(before, after), contract, paywall)


if __name__ == "__main__":
    unittest.main()
