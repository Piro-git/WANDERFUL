#!/usr/bin/env python3
"""Compare public V1 pages and backend health with the submitted configuration."""
import argparse
from http.client import HTTPException, HTTPSConnection
import json
from pathlib import Path
import ssl
import sys

ROOT = Path(__file__).resolve().parents[1]
SITE = ROOT / "wanderful-landing-trail-buddy/site"
HOST = "getwanderful.app"
API = "api.getwanderful.app"
PAGES = {
    "privacy": "WANDERFUL_PRIVACY_POLICY_EN_URL",
    "datenschutz": "WANDERFUL_PRIVACY_POLICY_URL",
    "support": "WANDERFUL_SUPPORT_URL",
    "impressum": None,
}
LIMIT = 1_000_000


def fetch(host, path):
    """Direct HTTPS only. No cookies, proxy credentials, redirects or response logging."""
    context = ssl.create_default_context()
    # Some macOS Python packages have an empty default trust store. Keep both
    # normal chain validation and hostname checking when using system roots.
    if sys.platform == "darwin" and not context.get_ca_certs() and Path("/etc/ssl/cert.pem").is_file():
        context.load_verify_locations(cafile="/etc/ssl/cert.pem")
    conn = HTTPSConnection(host, timeout=10, context=context)
    try:
        conn.request("GET", path, headers={"Accept-Encoding": "identity", "Cache-Control": "no-cache"})
        response = conn.getresponse()
        return response.status, response.read(LIMIT + 1), response.getheader("x-vercel-error")
    finally:
        conn.close()


def checks(contract, get=fetch, site=SITE):
    def request(host, path, status=None):
        try:
            code, body, vercel_error = get(host, path)
            # Only report this known diagnostic. Never echo arbitrary headers or bodies.
            if code == 404 and vercel_error == "DEPLOYMENT_NOT_FOUND":
                return "HTTP 404 (Vercel DEPLOYMENT_NOT_FOUND, check the project domain and deployment)"
            if code != 200:
                return f"HTTP {code}"
            if len(body) > LIMIT:
                return "oversize response"
            if status:
                if json.loads(body) != {"status": status}:
                    return "unexpected health response"
            elif body != (site / (path[1:] + ".html")).read_bytes():
                return "published content differs from this checkout"
            return "OK"
        except ssl.SSLCertVerificationError:
            return "certificate verification failed"
        except (OSError, HTTPException, ValueError):
            return "unreadable response or local file"

    links = contract["public_link_configuration"]
    for slug, key in PAGES.items():
        if key and links.get(key) != f"https://{HOST}/{slug}":
            yield slug, "mismatched release URL"
        else:
            yield slug, request(HOST, "/" + slug)
    if contract["service_configuration"].get("INTENT_BACKEND_BASE_URL") != f"https://{API}/":
        yield "api", "mismatched release origin"
        return
    live = request(API, "/healthz", "live")
    yield "api/healthz", live
    # The personal planning service also answers /healthz. Check backend
    # admission separately, without making a billable planning request.
    if live == "OK":
        yield "api/readyz", request(API, "/readyz", "ready")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--live", action="store_true", required=True,
                        help="GET four public pages and the production API health endpoints")
    parser.parse_args()
    contract = json.loads((ROOT / "scripts/release-contract.json").read_text(encoding="utf-8"))
    failures = 0
    for name, result in checks(contract):
        failures += result != "OK"
        print(f"{name}  {result}")
    print("Public URLs only. App Attest, provider access and purchases need separate tests.")
    return 1 if failures else 0


if __name__ == "__main__":
    raise SystemExit(main())
