"""Live check of every page in the sitemap: HTTP status, own canonical, no noindex. Needs no login.

    python3 docs/seo/live_check.py          exit 1 when a page has a problem; also updates dashboard/search.json
"""
import json
from pathlib import Path
import re
import subprocess
import sys
from xml.etree import ElementTree

ORIGIN = 'https://getwanderful.app'
SEARCH = Path(__file__).resolve().parent / 'dashboard/search.json'


def fetch(url):
    result = subprocess.run(['curl', '-s', '--max-time', '30', '-w', '\n%{http_code}', url], capture_output=True, text=True)
    body, _, status = result.stdout.rpartition('\n')
    return status, body


def sitemap_urls():
    status, sitemap = fetch(f'{ORIGIN}/sitemap.xml')
    if status != '200':
        raise SystemExit(f'Live sitemap returned HTTP {status}')
    return [node.text for node in ElementTree.fromstring(sitemap).findall('.//{*}loc')]


def live_problem(url):
    status, html = fetch(url)
    if status != '200':
        return f'HTTP {status}'
    if f'<link rel="canonical" href="{url}">' not in html:
        return 'canonical missing or different'
    if re.search(r'<meta name="robots"[^>]*noindex', html):
        return 'noindex'
    return None


def main():
    found = {url: live_problem(url) for url in sitemap_urls()}
    if SEARCH.exists():
        search = json.loads(SEARCH.read_text())
        for page in search['pages']:
            page['problem'] = found.get(ORIGIN + page['path'], 'not in the sitemap')
        SEARCH.write_text(json.dumps(search, ensure_ascii=False, indent=1) + '\n')
    broken = {url: problem for url, problem in found.items() if problem}
    print('\n'.join(f'- {url}: {problem}' for url, problem in broken.items()) or f'All {len(found)} pages are fine.')
    return 1 if broken else 0


if __name__ == '__main__':
    sys.exit(main())
