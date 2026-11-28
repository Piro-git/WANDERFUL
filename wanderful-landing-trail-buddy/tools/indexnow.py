"""Tell IndexNow engines (Bing, Yandex, Seznam, Naver and others) about the site's URLs.

Run after a release is live, from wanderful-landing-trail-buddy:
    python3 tools/indexnow.py            # list what would be submitted
    python3 tools/indexnow.py --submit   # submit the sitemap URLs
    python3 tools/indexnow.py --submit https://getwanderful.app/guides/new-guide
The live site must already serve the key file, or the engines reject the request.
"""
import argparse
import json
from pathlib import Path
import sys
import urllib.error
import urllib.request
from xml.etree import ElementTree

HERE = Path(__file__).resolve().parent.parent
HOST = 'getwanderful.app'
ENDPOINT = 'https://api.indexnow.org/indexnow'


def site_key():
    keys = [file.stem for file in (HERE / 'site').glob('*.txt')
            if len(file.stem) == 32 and file.read_text().strip() == file.stem]
    if len(keys) != 1:
        raise SystemExit('Expected exactly one IndexNow key file in site/.')
    return keys[0]


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument('urls', nargs='*', help='URLs to submit (default: every sitemap URL)')
    parser.add_argument('--submit', action='store_true', help='send the request instead of listing it')
    args = parser.parse_args()

    key = site_key()
    urls = args.urls or [node.text for node in ElementTree.parse(HERE / 'site' / 'sitemap.xml').findall('.//{*}loc')]
    if any(not url.startswith(f'https://{HOST}/') for url in urls):
        raise SystemExit(f'Only https://{HOST}/ URLs can be submitted.')
    key_location = f'https://{HOST}/{key}.txt'
    for url in urls:
        print(url)
    if not args.submit:
        print(f'{len(urls)} URLs ready. Add --submit to send them.')
        return

    with urllib.request.urlopen(key_location, timeout=10) as response:
        if response.read().decode().strip() != key:
            raise SystemExit(f'{key_location} does not serve the expected key. Release the site first.')
    body = json.dumps({'host': HOST, 'key': key, 'keyLocation': key_location, 'urlList': urls}).encode()
    request = urllib.request.Request(ENDPOINT, data=body, method='POST',
                                     headers={'Content-Type': 'application/json; charset=utf-8'})
    try:
        with urllib.request.urlopen(request, timeout=20) as response:
            print(f'IndexNow accepted {len(urls)} URLs (HTTP {response.status}).')
    except urllib.error.HTTPError as error:
        sys.exit(f'IndexNow rejected the request: HTTP {error.code} {error.reason}')


if __name__ == '__main__':
    main()
