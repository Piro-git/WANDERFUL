#!/usr/bin/env python3
"""Exercise the public URL checks with local fixtures only."""
import json
from pathlib import Path
import runpy
import ssl
import unittest

check = runpy.run_path(str(Path(__file__).with_name("check-submission-urls.py")))
contract = json.loads(Path(__file__).with_name("release-contract.json").read_text(encoding="utf-8"))


class PublicSubmissionTests(unittest.TestCase):
    def probe(self, overrides=None, config=contract, vercel_errors=None):
        self.visits = []

        def fake(host, path):
            self.visits.append((host, path))
            if path in (overrides or {}):
                result = overrides[path]
                if isinstance(result, Exception):
                    raise result
                return (*result, (vercel_errors or {}).get(path))
            if host == "api.getwanderful.app":
                return 200, {"/healthz": b'{"status":"live"}', "/readyz": b'{"status":"ready"}'}[path], None
            self.assertEqual(host, "getwanderful.app")
            return 200, (check["SITE"] / (path[1:] + ".html")).read_bytes(), None

        return dict(check["checks"](config, get=fake))

    def test_exact_published_pages_and_both_health_checks(self):
        self.assertEqual(self.probe(), dict.fromkeys(
            ("privacy", "datenschutz", "support", "impressum", "api/healthz", "api/readyz"), "OK"))

    def test_successful_liveness_alone_is_insufficient(self):
        for response in ((200, b'{"status":"live"}'), (503, b"private"), (200, b"<html>")):
            with self.subTest(response=response):
                result = self.probe({"/readyz": response})
                self.assertNotEqual(result["api/readyz"], "OK")
                self.assertNotIn("private", str(result))
        result = self.probe({"/healthz": (404, b"unbound")})
        self.assertEqual(result["api/healthz"], "HTTP 404")
        self.assertNotIn("api/readyz", result)

    def test_vercel_missing_deployment_is_distinct_from_an_application_404(self):
        response = {"/healthz": (404, b"private details")}
        result = self.probe(response, vercel_errors={"/healthz": "DEPLOYMENT_NOT_FOUND"})
        self.assertIn("Vercel DEPLOYMENT_NOT_FOUND", result["api/healthz"])
        self.assertNotIn("api/readyz", result)
        self.assertNotIn("private", str(result))
        unknown = self.probe(response, vercel_errors={"/healthz": "untrusted diagnostic"})
        self.assertEqual(unknown["api/healthz"], "HTTP 404")

    def test_old_html_redirects_and_transport_failure_are_visible_without_content(self):
        failures = self.probe({"/privacy": (200, b"stale page"), "/support": (301, b"redirect target"),
                               "/datenschutz": TimeoutError("local network details")})
        self.assertIn("differs", failures["privacy"])
        self.assertEqual(failures["support"], "HTTP 301")
        self.assertIn("unreadable", failures["datenschutz"])
        self.assertNotIn("local network details", str(failures))
        self.assertNotIn("stale page", str(failures))
        tls = self.probe({"/healthz": ssl.SSLCertVerificationError("details")})
        self.assertEqual(tls["api/healthz"], "certificate verification failed")

    def test_unexpected_hosts_are_never_contacted(self):
        config = {**contract, "service_configuration": {"INTENT_BACKEND_BASE_URL": "https://wrong.invalid/"},
                  "public_link_configuration": {}}
        failures = self.probe(config=config)
        self.assertEqual(self.visits, [("getwanderful.app", "/impressum")])
        self.assertIn("mismatched", failures["api"])
        self.assertIn("mismatched", failures["privacy"])


if __name__ == "__main__":
    unittest.main()
