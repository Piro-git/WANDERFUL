"""Search status of getwanderful.app: traffic, queries, index state and live checks.

Run with the Search Console MCP's Python (read-only access):
    "$(codex mcp get google_search_console --json | python3 -c 'import json,sys; print(json.load(sys.stdin)["transport"]["command"])')" docs/seo/seo_status.py

Runs on the owner's Mac only: the Google access stays there. Each run saves a snapshot outside the repository,
reports the index changes of the last eight days, writes dashboard/search.json (totals per page, no search queries)
and dashboard/.out/google.json (report, snapshot; for the private dashboard database, never commit it).
Only the local MCP configuration is read through the Codex CLI, so no Codex usage is spent.
"""
import asyncio
from contextlib import redirect_stdout
from datetime import date, datetime, timedelta, timezone
from io import StringIO
import json
from pathlib import Path
import subprocess

from mcp import ClientSession, StdioServerParameters
from mcp.client.stdio import stdio_client

from google_jobs import SNAPSHOTS
from live_check import ORIGIN, SEARCH, live_problem, sitemap_urls

CHANGE_DAYS = 8
LEGAL = {'/impressum', '/datenschutz', '/privacy', '/support'}


def iso(moment):
    return moment.astimezone(timezone.utc).strftime('%Y-%m-%dT%H:%M:%SZ')


def summary(data):
    """Totals for the dashboard. Leaves out the search queries."""
    seen = {}
    for row in data['pages']:  # Google counts #sections separately; add them to their page.
        path = row['keys'][0].split('#')[0].removeprefix(ORIGIN)
        seen[path] = seen.get(path, 0) + row['impressions']
    pages = [{'path': url.removeprefix(ORIGIN), 'indexed': row['indexed'], 'crawled': row['crawled'],
              'impressions': seen.get(url.removeprefix(ORIGIN), 0), 'problem': data['live'].get(url)}
             for url, row in data['index'].items() if url.removeprefix(ORIGIN) not in LEGAL]
    first, last = (datetime.fromisoformat(day) for day in data['period'])
    counted = {row['keys'][0]: row for row in data.get('days', [])}
    days = [(first + timedelta(days=n)).strftime('%Y-%m-%d') for n in range((last - first).days + 1)]
    return {'taken': iso(datetime.strptime(data['taken'], '%Y-%m-%d %H:%M').astimezone()), 'period': data['period'],
            'month': data['month']['impressions'], 'clicks': data['month']['clicks'],
            'week': data['week']['impressions'], 'previousWeek': data['previous_week']['impressions'],
            'indexed': sum(page['indexed'] for page in pages), 'pages': pages,
            'days': [[day, counted.get(day, {}).get('impressions', 0), counted.get(day, {}).get('clicks', 0)]
                     for day in days] if counted else []}


async def collect():
    transport = json.loads(subprocess.check_output(
        ['codex', 'mcp', 'get', 'google_search_console', '--json'], text=True))['transport']
    params = StdioServerParameters(command=transport['command'], args=transport['args'], cwd=transport.get('cwd'))
    urls = sitemap_urls()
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


def show(report, earlier):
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
    print(f'\n## Index changes in the last {CHANGE_DAYS} days')
    rows = earlier + [report]
    changes = [f'- {new["taken"]} {url.removeprefix(ORIGIN)}: {old["index"][url]["state"] if url in old["index"] else "new page"} -> {row["state"]}'
               for old, new in zip(rows, rows[1:]) for url, row in new['index'].items()
               if url not in old['index'] or old['index'][url]['state'] != row['state']]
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
    taken = sorted(SNAPSHOTS.glob('*.json'))
    limit = f'{datetime.now() - timedelta(days=CHANGE_DAYS):%Y%m%d-%H%M%S}'
    older = [file for file in taken if file.stem < limit][-1:]  # the state before the first change
    earlier = [json.loads(file.read_text()) for file in older + [file for file in taken if file.stem >= limit]]
    current = asyncio.run(collect())
    current['taken'] = datetime.now().strftime('%Y-%m-%d %H:%M')
    (SNAPSHOTS / f'{datetime.now():%Y%m%d-%H%M%S}.json').write_text(json.dumps(current, ensure_ascii=False, indent=1))
    text = StringIO()
    with redirect_stdout(text):
        show(current, earlier)
    print(text.getvalue())
    SEARCH.write_text(json.dumps(summary(current), ensure_ascii=False, indent=1) + '\n')
    out = SEARCH.parent / '.out/google.json'
    out.parent.mkdir(exist_ok=True)
    out.write_text(json.dumps({'taken': iso(datetime.now()), 'report': text.getvalue(), 'snapshot': current}, ensure_ascii=False))
    print('For the dashboard database:', out)
