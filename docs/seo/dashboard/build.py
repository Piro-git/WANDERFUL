"""Build the status document that the owner's SEO dashboard shows.

    python3 docs/seo/dashboard/build.py            from the seo-ops worktree, after `git pull --ff-only`

Writes docs/seo/dashboard/.out/status.json (not committed) and prints its path. Upload it as described in
the playbook section "Dashboard". Sources: T3's local database (read-only), the newest Search Console
snapshot, open codex/seo-* pull requests, PAUSE, direction.md (HOLD lines), outreach.md (drafts) and
team.json, which holds every sentence an agent writes for the owner.
"""
from datetime import datetime, timedelta, timezone
import json
from pathlib import Path
import re
import sqlite3
import subprocess
import sys

HERE = Path(__file__).resolve().parent
SEO = HERE.parent
sys.path.insert(0, str(SEO))
from due_runs import last_slot  # noqa: E402
from merge_gate import STOP_LABEL, VETO_HOURS, held  # noqa: E402

DATABASE = Path.home() / '.t3/userdata/statev2.sqlite'
SNAPSHOTS = Path.home() / 'Library/Application Support/Wanderful/seo-snapshots'
ORIGIN = 'https://getwanderful.app'
LEGAL = {'/impressum', '/datenschutz', '/privacy', '/support'}
KEYS = ['guard', 'keywords', 'content', 'review', 'outreach', 'lead']
OPEN = {'queued', 'preparing', 'starting', 'running', 'waiting'}


def parse(stamp):
    return datetime.fromisoformat(stamp.replace('Z', '+00:00')) if stamp else None


def iso(moment):
    return moment.astimezone(timezone.utc).strftime('%Y-%m-%dT%H:%M:%SZ') if moment else None


def key_of(task_id, title):
    return next((key for key in KEYS if f'schedule-task:seo-{key}-' in task_id),
                'desk' if title.startswith('SEO-Leitstelle') else None)


def week_slots(schedule, runs, now):
    """This week's planned starts with what became of them. runs: (start, end, status), oldest first."""
    hour, minute = map(int, schedule['timeOfDay'].split(':'))
    monday = (now - timedelta(days=now.weekday())).replace(hour=hour, minute=minute, second=0, microsecond=0)
    slots = [monday + timedelta(days=(day - 1) % 7) for day in sorted(schedule['weekdays'])]
    result = []
    for index, slot in enumerate(slots):
        end = slots[index + 1] if index + 1 < len(slots) else slot + timedelta(days=7)
        run = next((item for item in reversed(runs) if slot - timedelta(minutes=5) <= item[0] < end), None)
        if run:
            state = 'running' if run[2] in OPEN else 'done' if run[2] == 'completed' else 'failed'
        else:
            state = 'planned' if slot > now else 'missed'
        result.append({'at': iso(slot), 'state': state, 'late': bool(run and run[0] - slot > timedelta(hours=1))})
    return result


def agents(connection, now):
    result, desk = [], None
    tasks = connection.execute('SELECT task_id, title, enabled, schedule_json, thread_id, last_run_status, last_run_error, '
                               "last_run_at, next_run_at FROM scheduled_tasks WHERE title LIKE 'SEO%'").fetchall()
    for task_id, title, enabled, schedule, thread, status, error, last, upcoming in tasks:
        key, schedule = key_of(task_id, title), json.loads(schedule)
        if key == 'desk':
            desk = {'next': upcoming if enabled else None, 'everyMinutes': schedule.get('everyMs', 0) // 60000}
        if key not in KEYS:
            continue
        # Only runs that the schedule or a manual start created; the owner also chats in these threads.
        runs = [(parse(start), parse(end), state) for start, end, state in connection.execute(
            'SELECT requested_at, completed_at, status FROM orchestration_v2_projection_runs WHERE thread_id = ? '
            "AND json_extract(payload_json, '$.userMessageId') LIKE 'scheduled-task-message:%' ORDER BY ordinal", (thread,))]
        missed = status == 'failed' and (error or '').startswith('Missed a scheduled run')
        latest = runs[-1] if runs else None
        state = ('off' if not enabled else 'missed' if missed else 'new' if not latest else 'running' if latest[2] in OPEN
                 else 'ok' if latest[2] == 'completed' else 'failed')
        result.append({'key': key, 'state': state, 'next': upcoming if enabled else None,
                       'last': iso(latest[1] or latest[0]) if latest else None,
                       'week': week_slots(schedule, runs, now) if enabled else [],
                       'runs': [{'at': iso(start), 'state': 'running' if state in OPEN else 'done' if state == 'completed' else 'failed',
                                 'minutes': max(1, round((end - start).total_seconds() / 60)) if end else None}
                                for start, end, state in reversed(runs[-8:])]})
    return sorted(result, key=lambda item: KEYS.index(item['key'])), desk


def search():
    data = json.loads(sorted(SNAPSHOTS.glob('*.json'))[-1].read_text())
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


def pull_requests(direction, notes, now):
    try:
        listed = json.loads(subprocess.run(
            ['gh', 'pr', 'list', '-R', 'Piro-git/WANDERFUL', '--state', 'open', '--limit', '100', '--json',
             'number,title,url,headRefName,labels'], capture_output=True, text=True, check=True, timeout=60).stdout)
        result = []
        for pr in listed:
            if not pr['headRefName'].startswith('codex/seo-'):
                continue
            commits = json.loads(subprocess.run(
                ['gh', 'pr', 'view', str(pr['number']), '-R', 'Piro-git/WANDERFUL', '--json', 'commits'],
                capture_output=True, text=True, check=True, timeout=60).stdout)['commits']
            ready = parse(commits[-1]['committedDate']) + timedelta(hours=VETO_HOURS)
            state = ('stopped' if any(label['name'] == STOP_LABEL for label in pr['labels'])
                     else 'held' if held(pr['number'], direction) else 'waiting' if ready > now else 'review')
            note = notes.get(str(pr['number']), {})
            result.append({'number': pr['number'], 'title': note.get('title', pr['title']), 'note': note.get('note', ''),
                           'url': pr['url'], 'state': state, 'ready': iso(ready)})
        return result
    except (subprocess.SubprocessError, OSError, KeyError, IndexError) as error:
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
    now = datetime.now().astimezone()
    team = json.loads((HERE / 'team.json').read_text())
    direction = (SEO / 'direction.md').read_text()
    pause = SEO / 'PAUSE'
    reason = pause.read_text().strip()[:400] if pause.exists() else ''
    connection = sqlite3.connect(f'file:{DATABASE}?mode=ro', uri=True)
    people, desk = agents(connection, now)
    for person in people:
        person['result'] = team['agents'].get(person['key'], '')
    status = {'updated': iso(now), 'desk': desk, 'agents': people, 'search': search(),
              'paused': {'on': pause.exists(), 'reason': '' if reason == 'Von dir pausiert.' else reason},
              'prs': pull_requests(direction, team['prs'], now),
              'drafts': drafts((SEO / 'outreach.md').read_text(), team['drafts']),
              **{name: team[name] for name in ('headline', 'question', 'events', 'visitors', 'signups', 'ai', 'bets', 'queue', 'dates', 'news')}}
    target = HERE / '.out/status.json'
    target.parent.mkdir(exist_ok=True)
    target.write_text(json.dumps(status, ensure_ascii=False, indent=1))
    print(target)


if __name__ == '__main__':
    main()
