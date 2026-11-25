"""Print a Search Console brief using the configured read-only local MCP."""

import argparse
import asyncio
import json
import subprocess

from mcp import ClientSession, StdioServerParameters
from mcp.client.stdio import stdio_client


async def make_brief(country):
    config = json.loads(subprocess.check_output(
        ['codex', 'mcp', 'get', 'google_search_console', '--json'], text=True
    ))
    transport = config['transport']
    if not config['enabled'] or transport['type'] != 'stdio':
        raise SystemExit('Enable the local google_search_console MCP in Codex first.')
    params = StdioServerParameters(
        command=transport['command'],
        args=transport['args'],
        cwd=transport.get('cwd'),
    )
    filters = {'country': country} if country else {}
    async with stdio_client(params) as (read, write):
        async with ClientSession(read, write) as session:
            await session.initialize()

            async def call(name, values):
                result = await session.call_tool(name, values)
                if result.isError:
                    raise RuntimeError(result.content[0].text)
                return result.structuredContent or json.loads(result.content[0].text)

            totals = await call('search_performance', {**filters, 'dimensions': []})
            queries = await call('search_performance', {**filters, 'dimensions': ['query'], 'row_limit': 30})
            pages = await call('search_performance', {**filters, 'dimensions': ['page'], 'row_limit': 10})
            sitemaps = await call('list_sitemaps', {})

    market = country.upper() if country else 'all countries'
    print(f'# Wanderful search brief\n\nFinalized Web data for {totals["start_date"]} through {totals["end_date"]}, {market}.')
    for sitemap in sitemaps['sitemaps']:
        state = 'pending' if sitemap.get('isPending') else f'{sitemap.get("errors", "0")} errors'
        print(f'- Sitemap {sitemap["path"]} — {state}')
    if not totals['rows']:
        print('\nGoogle returned no finalized performance rows for this period.')
        return
    total = totals['rows'][0]
    print(f'\n{total["impressions"]:,} impressions and {total["clicks"]:,} clicks.')
    for title, rows in [('Non-brand queries among returned rows',
                         [row for row in queries['rows'] if 'wanderful' not in row['keys'][0].lower()]),
                        ('Landing pages', pages['rows'])]:
        print(f'\n## {title}')
        for row in sorted(rows, key=lambda item: item['impressions'], reverse=True)[:5]:
            print(f'- {row["keys"][0]} — {row["impressions"]:,} impressions, {row["clicks"]:,} clicks')
        if not rows:
            print('Google returned no rows for this section.')


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--country', help='ISO alpha-3 country code, such as DEU')
    asyncio.run(make_brief(parser.parse_args().country))
