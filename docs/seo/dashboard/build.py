"""Build the status document that the owner's SEO dashboard shows.

    python3 docs/seo/dashboard/build.py            in the checkout of codex/seo-ops, after `git pull`

Writes docs/seo/dashboard/.out/status.json (not committed) and prints its path. Upload it as described in
the playbook section "Dashboard". Sources, all in this branch or on GitHub, so it works in the cloud and on
the Mac: runs.json and schedule.json (runs), search.json (Search Console totals), google-jobs.json, open
codex/seo-* pull requests, PAUSE, direction.md (HOLD lines), outreach.md (drafts) and team.json, which holds
every sentence an agent writes for the owner.
"""
from datetime import datetime, timedelta, timezone
import json
from pathlib import Path
import re
import subprocess
import sys

HERE = Path(__file__).resolve().parent
SEO = HERE.parent
sys.path.insert(0, str(SEO))
from merge_gate import STOP_LABEL, VETO_HOURS, held  # noqa: E402
from pr import open_prs, pages  # noqa: E402
from runs import BERLIN, due, iso, load, next_slot, parse, plan, slot_on, state  # noqa: E402

KEYS = ['guard', 'keywords', 'content', 'review', 'outreach', 'lead']


def week_slots(schedule, runs, now):
    """This week's planned starts with what became of them. runs: oldest first."""
    monday = now.astimezone(BERLIN) - timedelta(days=now.astimezone(BERLIN).weekday())
    slots = [slot_on(schedule, monday + timedelta(days=(day - 1) % 7)) for day in sorted(schedule['weekdays'])]
    result = []
    for index, slot in enumerate(slots):
        end = slots[index + 1] if index + 1 < len(slots) else slot + timedelta(days=7)
        run = next((item for item in reversed(runs) if slot - timedelta(minutes=5) <= parse(item['at']) < end), None)
        kind = state(run, now) if run else 'planned' if slot > now - timedelta(minutes=45) else 'missed'
        result.append({'at': iso(slot), 'state': kind, 'late': bool(run and parse(run['at']) - slot > timedelta(hours=1))})
    return result


def agents(now):
    schedule, runs = plan(), load()
    missed = {key for key, _ in due(schedule, {key: [run for run in rows if state(run, now) != 'running'] for key, rows in runs.items()}, now) or []}
    result = []
    for key in KEYS:
        times, rows = schedule['agents'][key], runs.get(key, [])
        latest = rows[-1] if rows else None
        kind = state(latest, now) if latest else 'new'
        result.append({'key': key, 'state': 'running' if kind == 'running' else 'missed' if key in missed else {'done': 'ok'}.get(kind, kind),
                       'next': iso(next_slot(times, now)), 'last': (latest['end'] or latest['at']) if latest else None,
                       'week': week_slots(times, rows, now),
                       'runs': [{'at': run['at'], 'state': state(run, now),
                                 'minutes': max(1, round((parse(run['end']) - parse(run['at'])).total_seconds() / 60)) if run['end'] else None}
                                for run in reversed(rows[-8:])]})
    return result


def desk(now):
    """When the control desk looks at the owner's orders next."""
    hours = plan()['desk']
    moment = now.astimezone(BERLIN).replace(minute=hours['minute'], second=0, microsecond=0)
    while moment <= now or not hours['from'] <= moment.hour <= hours['to']:
        moment += timedelta(hours=1)
    return {'next': iso(moment), 'everyMinutes': 60, 'from': hours['from'], 'to': hours['to']}


def pull_requests(direction, notes, now):
    try:
        result = []
        for pr in open_prs():
            commits = pages(f"pulls/{pr['number']}/commits")
            ready = parse(commits[-1]['commit']['committer']['date']) + timedelta(hours=VETO_HOURS)
            kind = ('stopped' if any(label['name'] == STOP_LABEL for label in pr['labels'])
                    else 'held' if held(pr['number'], direction) else 'waiting' if ready > now else 'review')
            note = notes.get(str(pr['number']), {})
            result.append({'number': pr['number'], 'title': note.get('title', pr['title']), 'note': note.get('note', ''),
                           'url': pr['html_url'], 'state': kind, 'ready': iso(ready)})
        return result
    except (subprocess.SubprocessError, OSError, RuntimeError, KeyError, IndexError) as error:
        print(f'WARNING: pull requests not read ({type(error).__name__})', file=sys.stderr)
        return None


def stage(heading, status):
    """Where a draft stands: open, sent, answered, linked or declined. The table wins once an answer is noted."""
    word = re.match(r'(answered|linked|declined)', status.strip().lower())
    return word[1] if word else 'open' if 'not sent' in heading else 'sent'


def drafts(text, chosen):
    """Drafts in outreach.md, in the order of team.json; anything new comes last."""
    rows = {}
    for line in text.splitlines():
        cells = [cell.strip() for cell in line.strip('|').split('|')] if line.startswith('|') else []
        if len(cells) == 7 and cells[0].isdigit():
            rows[cells[1]] = cells
    found = {}
    for number, name, status, block in re.findall(r'^### (\d+)\. (.+?) \((.+?)\)\n(.*?)(?=^#|\Z)', text, flags=re.M | re.S):
        lines = [line[1:].removeprefix(' ') for line in block.splitlines() if line.startswith('>')]
        subject = re.sub(r'^(Betreff|Subject): ', '', lines[0]) if lines else ''
        row = rows.get(name, [''] * 7)
        mail = re.search(r'[\w.+-]+@[\w-]+\.[\w.]+\w', row[5])
        link = re.search(r'\]\((https://[^)]+)\)', row[5])
        found[number] = {'id': number, 'name': name, 'english': '/ EN' in row[2], 'subject': subject,
                         'body': '\n'.join(lines[1:]).strip(), 'mail': mail and mail[0], 'link': link and link[1],
                         'state': stage(status, row[6]), 'status': row[6]}
    order = [item['id'] for item in chosen] + [number for number in found if number not in {item['id'] for item in chosen}]
    extra = {item['id']: item for item in chosen}
    return [{**found[number], 'why': extra.get(number, {}).get('why', ''), 'now': extra.get(number, {}).get('now', False)}
            for number in order if number in found]


def main():
    now = datetime.now(timezone.utc)
    team = json.loads((HERE / 'team.json').read_text())
    direction = (SEO / 'direction.md').read_text()
    pause = SEO / 'PAUSE'
    reason = pause.read_text().strip()[:400] if pause.exists() else ''
    people = agents(now)
    for person in people:
        person['result'] = team['agents'].get(person['key'], '')
    jobs = [job for job in json.loads((SEO / 'google-jobs.json').read_text()) if job['status'] == 'open']
    status = {'updated': iso(now), 'desk': desk(now), 'agents': people, 'search': json.loads((HERE / 'search.json').read_text()),
              'mac': {'jobs': len(jobs), 'since': min([job['added'] for job in jobs], default=None)},
              'paused': {'on': pause.exists(), 'reason': '' if reason == 'Von dir pausiert.' else reason},
              'prs': pull_requests(direction, team['prs'], now),
              'drafts': drafts((SEO / 'outreach.md').read_text(), team['drafts']),
              **{name: team[name] for name in ('headline', 'update', 'question', 'events', 'visitors', 'signups', 'ai', 'bets', 'queue', 'dates', 'news')}}
    target = HERE / '.out/status.json'
    target.parent.mkdir(exist_ok=True)
    target.write_text(json.dumps(status, ensure_ascii=False, indent=1))
    print(target)


if __name__ == '__main__':
    main()
