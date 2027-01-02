#!/usr/bin/env python3
"""Exercise the submission guide and fail closed on stale or unsafe exports."""
import csv
import json
from pathlib import Path
import re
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
            with (target / "privacy-checks.csv").open(encoding="utf-8-sig", newline="") as file:
                privacy = {row["data_type"]: row for row in csv.DictReader(file)}
            self.assertEqual(len(privacy), 35)
            self.assertEqual({name for name, row in privacy.items() if row["expected_manifest"]},
                             {"User ID", "Device ID", "Precise Location", "Other User Content", "Purchase History"})
            self.assertEqual(privacy["User ID"]["expected_manifest"], "Wanderful (linked, AppFunctionality)")
            self.assertIn("SuperwallKit", privacy["Purchase History"]["expected_manifest"])
            self.assertEqual(privacy["Purchase History"]["draft_purposes"], "App Functionality, Analytics")
            self.assertEqual(privacy["Search History"]["draft_collected"], "No")
            self.assertTrue(all(not cell for row in privacy.values() for k, cell in row.items()
                                if k.startswith("final_") or k == "evidence"))
            with (target / "screenshot-plan.csv").open(encoding="utf-8-sig", newline="") as file:
                captures = list(csv.DictReader(file))
            self.assertEqual(len(captures), 32)
            for locale in ("en-US", "de-DE"):
                for size in ("1206x2622", "1320x2868"):
                    group = [c for c in captures if (c["locale"], c["pixels"]) == (locale, size)]
                    self.assertEqual([int(c["position"]) for c in group], list(range(1, 9)))
                    self.assertTrue(all(c["caption"] and not c["reviewed"] and not c["captured"] for c in group))
                    self.assertEqual(group[5]["caption"], "Wetter unterwegs" if locale == "de-DE" else "Check the forecast")
            with (target / "testflight/route-checks.csv").open(encoding="utf-8-sig", newline="") as file:
                trials = list(csv.DictReader(file))
            self.assertEqual(len(trials), 25)
            self.assertTrue(all(not row["outcome"] and not row["seconds"] for row in trials))
            self.assertIn("Boulder, Colorado", trials[9]["prompt"])
            self.assertIn("Central Park", trials[10]["prompt"])
            self.assertTrue((target / "testflight/TESTFLIGHT_ACCEPTANCE_V1.md").is_file())
            self.assertEqual((target / "asc-fields.json").read_text(encoding="utf-8"),
                             copy["ASC_FIELDS"].read_text(encoding="utf-8"))
            intro = (target / "LIESMICH.md").read_text(encoding="utf-8")
            self.assertIn(contract["product"]["bundle_identifier"], intro)
            for entry in re.findall(r"`([^`]+\.(?:txt|csv|md)|[^`]+/)`", intro):
                self.assertTrue((target / entry).exists(), entry)
            exported = (target / copy["GUIDE"].name).read_text(encoding="utf-8")
            self.assertIn("repository file `backend/docs/apple-account-lane.md`", exported)
            self.assertIn("](testflight/TESTFLIGHT_ACCEPTANCE_V1.md)", exported)
            for link in re.findall(r"\]\(([^)]+)\)", exported):
                if not link.startswith("https://"):
                    self.assertTrue((target / link).is_file(), link)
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
            ("Delete account", "Remove local files"),
            ("Apple Weather", "Weather"),
            ("Profil > Konto", "Profil"),
            ("To report an answer", "For questions"),
            ("Google Gemini writes his answers", "He answers"),
            ("Buddy answers with AI.", "Buddy answers."),
            ("Buddy antwortet mit KI.", "Buddy antwortet."),
        ):
            with self.subTest(field=before):
                self.assertIn(before, guide)
                with self.assertRaises(ValueError):
                    copy["fields"](guide.replace(before, after), contract, paywall)

    def test_app_store_connect_file_follows_the_guide(self):
        fields = copy["fields"](guide, contract, paywall)
        committed = copy["ASC_FIELDS"].read_text(encoding="utf-8")
        self.assertEqual(committed, copy["asc_json"](guide, contract, fields))
        entry = json.loads(committed)
        for locale in ("en-US", "de-DE"):
            self.assertEqual(entry["appStoreVersion"]["localizations"][locale]["description"],
                             fields[f"{locale}/description.txt"])
        self.assertEqual(entry["appInfo"]["primaryCategory"], "NAVIGATION")
        self.assertEqual(entry["ageRatingDeclaration"]["ageRatingOverrideV2"], "EIGHTEEN_PLUS")
        self.assertEqual(len(entry["ageRatingDeclaration"]), 32)
        # The chat is with an AI; Apple means contact between users.
        self.assertIs(entry["ageRatingDeclaration"]["messagingAndChat"], False)
        self.assertTrue(entry["appStoreReviewDetail"]["contactEmail"].startswith("{{"))
        self.assertNotRegex(committed, r"[\w.+-]+@[\w-]+\.\w+")

        # Same length, so only the comparison with the committed file can catch it.
        changed = guide.replace("Dress your own Buddy", "Style your own Buddy")
        self.assertNotEqual(changed, guide)
        self.assertNotEqual(committed, copy["asc_json"](changed, contract, copy["fields"](changed, contract, paywall)))
        for before, after in (
            ("| `ageAssurance` | `false` |", "| `ageAssurance` | `maybe` |"),
            ("| `messagingAndChat` |", "| `chat` |"),
            ("| `ageRatingOverrideV2` | `EIGHTEEN_PLUS` |", "| `ageRatingOverrideV2` | `NONE` |"),
        ):
            with self.subTest(field=before):
                self.assertIn(before, guide)
                with self.assertRaises(ValueError):
                    copy["age_rating"](guide.replace(before, after))

    def test_privacy_disagreements_require_review(self):
        for change in (
            guide.replace("**Location — Precise** | **Yes**", "Location — Precise | No"),
            guide.replace("Other Data Types", "Contacts"),
            guide.replace("User Content — Other User Content", "User Content — Request text"),
        ):
            with self.assertRaises(ValueError):
                copy["privacy_worksheet"](change, contract)
        changed = json.loads(json.dumps(contract))
        changed["privacy_manifest"]["expected"]["NSPrivacyTracking"] = True
        with self.assertRaises(ValueError):
            copy["privacy_worksheet"](guide, changed)

    def test_feature_mismatch_and_incomplete_worksheets_fail_closed(self):
        for key in ("WANDERFUL_ACCOUNT_ENABLED", "WANDERFUL_APPLE_SIGN_IN_ENABLED",
                    "SUPERWALL_ENABLED", "REMOTE_INTENT_ENABLED", "ROUTE_WEATHER_ENABLED",
                    "RESEARCH_GUIDED_PLANNING_ENABLED"):
            changed = {**contract, "feature_flags": {**contract["feature_flags"], key: "false"}}
            with self.subTest(key=key), self.assertRaises(ValueError):
                copy["fields"](guide, changed, paywall)
        prompts = copy["PROMPTS"].read_text(encoding="utf-8")
        for content, trials in (
            (guide.replace("Check the forecast", "Check weather"), prompts),
            (guide.replace("| 6 | Hourly route weather", "| 7 | Hourly route weather"), prompts),
            (guide, prompts.replace("| 24 | de |", "| 23 | de |")),
        ):
            with self.assertRaises(ValueError):
                copy["worksheets"](content, trials)


if __name__ == "__main__":
    unittest.main()
