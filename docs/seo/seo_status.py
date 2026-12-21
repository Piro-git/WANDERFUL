"""Search status of getwanderful.app: traffic, queries, index state and live checks.

Run with the Search Console MCP's Python (read-only access):
    "$(codex mcp get google_search_console --json | python3 -c 'import json,sys; print(json.load(sys.stdin)["transport"]["command"])')" docs/seo/seo_status.py

Each run saves a snapshot outside the repository and reports index changes since the previous one.
Only the local MCP configuration is read through the Codex CLI, so no Codex usage is spent.
"""
import asyncio
from datetime import date, datetime, timedelta
import json
from pathlib import Path
import re
import subprocess
from xml.etree import ElementTree

from mcp import ClientSession, StdioServerParameters
from mcp.client.stdio import stdio_client

ORIGIN = 'https://getwanderful.app'
SNAPSHOTS = Path.home() / 'Library/Application Support/Wanderful/seo-snapshots'
LEGAL = {'/impressum', '/datenschutz', '/privacy', '/support'}


def fetch(url):
    result = subprocess.run(['curl', '-s', '--max-time', '30', '-w', '\n%{http_code}', url], capture_output=True, text=True)
    body, _, status = result.stdout.rpartition('\n')
    return status, body


def live_problem(url):
    status, html = fetch(url)
    if status != '200':
        return f'HTTP {status}'
    if f'<link rel="canonical" href="{url}">' not in html:
        return 'canonical missing or different'
    if re.search(r'<meta name="robots"[^>]*noindex', html):
        return 'noindex'
    return None


async def collect():
    transport = json.loads(subprocess.check_output(
        ['codex', 'mcp', 'get', 'google_search_console', '--json'], text=True))['transport']
    params = StdioServerParameters(command=transport['command'], args=transport['args'], cwd=transport.get('cwd'))
    status, sitemap = fetch(f'{ORIGIN}/sitemap.xml')
    if status != '200':
        raise SystemExit(f'Live sitemap returned HTTP {status}')
    urls = [node.text for node in ElementTree.fromstring(sitemap).findall('.//{*}loc')]
    async with stdio_client(params) as streams, ClientSession(*streams) as session:
        await session.initialize()

        async def call(name, **values):
            result = await session.call_tool(name, values)
            if result.isError:
                raise RuntimeError(result.content[0].text)
            return result.structuredContent or json.loads(result.content[0].text)

        month = await call('search_performance', dimensions=[])
        end = date.fromisoformat(month['end_date'])

        async def totals(first, last):
            rows = (await call('search_performance', dimensions=[], start_date=str(first), end_date=str(last)))['rows']
            return rows[0] if rows else {'clicks': 0, 'impressions': 0, 'position': 0}

        report = {
            'period': [month['start_date'], month['end_date']],
            'month': month['rows'][0] if month['rows'] else {'clicks': 0, 'impressions': 0, 'position': 0},
            'week': await totals(end - timedelta(6), end),
            'previous_week': await totals(end - timedelta(13), end - timedelta(7)),
            'days': (await call('search_performance', dimensions=['date'], row_limit=60))['rows'],
            'pages': (await call('search_performance', dimensions=['page'], row_limit=50))['rows'],
            'queries': (await call('search_performance', dimensions=['query', 'page'], row_limit=200))['rows'],
            'index': {}, 'live': {},
        }
        for url in urls:
            state = (await call('inspect_url', url=url))['inspectionResult']['indexStatusResult']
            report['index'][url] = {'state': state['coverageState'], 'indexed': state['verdict'] == 'PASS',
                                    'crawled': state.get('lastCrawlTime', '')[:10]}
            report['live'][url] = live_problem(url)
    return report


def show(report, previous):
    def line(name, row):
        print(f'- {name}: {row["impressions"]} impressions, {row["clicks"]} clicks, average position {row["position"]:.1f}')
    print(f'# SEO status {date.today()}\n\nFinal Google data {report["period"][0]} to {report["period"][1]}.')
    line('28 days', report['month'])
    line('Latest 7 days', report['week'])
    line('7 days before', report['previous_week'])

    content = {url: row for url, row in report['index'].items() if url.removeprefix(ORIGIN) not in LEGAL}
    print(f'\n## Index: {sum(row["indexed"] for row in content.values())} of {len(content)} content pages')
    for url, row in content.items():
        print(f'- {"OK " if row["indexed"] else "OUT"} {url.removeprefix(ORIGIN)} | {row["state"]} | last crawl {row["crawled"] or "never"}')
    print('\n## Index changes since ' + (previous['taken'] if previous else 'the start (no earlier snapshot)'))
    changes = [f'- {url.removeprefix(ORIGIN)}: {previous["index"][url]["state"] if url in previous["index"] else "new page"} -> {row["state"]}'
               for url, row in report['index'].items()
               if previous and (url not in previous['index'] or previous['index'][url]['state'] != row['state'])]
    print('\n'.join(changes) or '- none')
    print('\n## Live problems')
    print('\n'.join(f'- {url}: {problem}' for url, problem in report['live'].items() if problem) or '- none')
    print('\n## Pages (28 days)')
    for row in sorted(report['pages'], key=lambda row: -row['impressions'])[:15]:
        line(row['keys'][0].removeprefix(ORIGIN), row)
    print('\n## Disclosed queries with page (28 days; Google hides rare queries)')
    for row in sorted(report['queries'], key=lambda row: (-row['impressions'], row['position']))[:40]:
        line(f'"{row["keys"][0]}" on {row["keys"][1].removeprefix(ORIGIN)}', row)


if __name__ == '__main__':
    SNAPSHOTS.mkdir(parents=True, exist_ok=True)
    earlier = sorted(SNAPSHOTS.glob('*.json'))
    last = json.loads(earlier[-1].read_text()) if earlier else None
    current = asyncio.run(collect())
    current['taken'] = datetime.now().strftime('%Y-%m-%d %H:%M')
    (SNAPSHOTS / f'{datetime.now():%Y%m%d-%H%M%S}.json').write_text(json.dumps(current, ensure_ascii=False, indent=1))
    show(current, last)
