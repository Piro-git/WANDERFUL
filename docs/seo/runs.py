"""The run record of the SEO agents: who ran when, and which planned run is missing.

    python3 docs/seo/runs.py start <agent>                 first step of a run (guard, keywords, content, review, outreach, lead)
    python3 docs/seo/runs.py end <agent> done|failed       last step, after everything else is pushed
    python3 docs/seo/runs.py due                           NOTHING DUE, BUSY, or one missed run per line, in working order
    python3 docs/seo/runs.py list                          the latest runs, for the SEO lead

Run it in the checkout of codex/seo-ops. start and end commit and push runs.json themselves.
schedule.json holds the plan (Berlin time, 0 is Sunday) and must match the cloud scheduled tasks.
"""
from datetime import datetime, timedelta, timezone
import json
from pathlib import Path
import subprocess
import sys
from zoneinfo import ZoneInfo

HERE = Path(__file__).resolve().parent
RUNS, SCHEDULE = HERE / 'runs.json', HERE / 'schedule.json'
BERLIN = ZoneInfo('Europe/Berlin')
# Order of the work chain: publish, measure, research, outreach, write, report.
ORDER = ['review', 'guard', 'keywords', 'outreach', 'content', 'lead']
KEEP = 12
CUT_SHORT = timedelta(hours=3)  # a run without an end counts as cut short after this time
LATE = timedelta(minutes=45)    # cloud tasks may start some minutes after the planned time
SOON = timedelta(hours=3)       # leave it to the regular run when that one starts soon anyway


def parse(stamp):
    return datetime.fromisoformat(stamp.replace('Z', '+00:00')) if stamp else None


def iso(moment):
    return moment.astimezone(timezone.utc).strftime('%Y-%m-%dT%H:%M:%SZ') if moment else None


def load():
    return json.loads(RUNS.read_text())


def plan():
    return json.loads(SCHEDULE.read_text())


def slot_on(schedule, day):
    hour, minute = map(int, schedule['timeOfDay'].split(':'))
    return day.astimezone(BERLIN).replace(hour=hour, minute=minute, second=0, microsecond=0)


def last_slot(schedule, now):
    """Latest planned start up to now, in Berlin time."""
    for back in range(8):
        slot = slot_on(schedule, now.astimezone(BERLIN) - timedelta(days=back))
        if slot <= now and slot.isoweekday() % 7 in schedule['weekdays']:
            return slot


def next_slot(schedule, now):
    for ahead in range(8):
        slot = slot_on(schedule, now.astimezone(BERLIN) + timedelta(days=ahead))
        if slot > now and slot.isoweekday() % 7 in schedule['weekdays']:
            return slot


def state(run, now):
    """running, done or failed."""
    if run['state'] == 'running' and now - parse(run['at']) > CUT_SHORT:
        return 'failed'
    return run['state']


def due(schedule, runs, now):
    """None while an agent works, else [(agent, planned start)] for the runs that never started.

    A run that started and then failed is not repeated; the lead names it in the update.
    """
    if any(run and state(run[-1], now) == 'running' for run in runs.values()):
        return None
    missed = []
    for key in ORDER:
        slot = last_slot(schedule['agents'][key], now)
        if slot < parse(schedule['since']) or now - slot < LATE or next_slot(schedule['agents'][key], now) - now < SOON:
            continue
        if not any(parse(run['at']) >= slot - timedelta(minutes=5) for run in runs.get(key, [])):
            missed.append((key, slot))
    return missed


def git(*command, check=True):
    return subprocess.run(['git', *command], cwd=HERE, capture_output=True, text=True, check=check)


def publish(change, message):
    """Apply one change to runs.json on top of the newest branch state and push it."""
    for _ in range(4):
        pulled = git('pull', '--rebase', '--autostash', 'origin', 'codex/seo-ops', check=False)
        if pulled.returncode:
            raise SystemExit(f'Could not update the branch: {pulled.stderr.strip()[-400:]}')
        runs = load()
        note = change(runs)
        if note:
            raise SystemExit(note)
        RUNS.write_text(json.dumps(runs, ensure_ascii=False, indent=1) + '\n')
        git('commit', '-q', '-m', message + '\n\nCo-Authored-By: Claude Code <noreply@anthropic.com>', '--', str(RUNS))
        pushed = git('push', 'origin', 'HEAD:codex/seo-ops', check=False)
        if not pushed.returncode:
            return
        git('reset', '-q', '--soft', 'HEAD~1')
        git('checkout', '-q', 'HEAD', '--', str(RUNS))
    raise SystemExit(f'Could not push: {pushed.stderr.strip()[-400:]}')


def start(key):
    now = datetime.now(timezone.utc)

    def change(runs):
        rows = runs.setdefault(key, [])
        if rows and state(rows[-1], now) == 'running':
            return f"ALREADY RUNNING: {key} since {rows[-1]['at']}. Stop here and change nothing."
        if rows and rows[-1]['state'] == 'running':
            rows[-1]['state'] = 'failed'
        rows.append({'at': iso(now), 'end': None, 'state': 'running'})
        del rows[:-KEEP]
    publish(change, f'SEO run: {key} started')
    print(f'{key} started {now.astimezone(BERLIN):%a %d %b %H:%M} Berlin. Planned start: {last_slot(plan()["agents"][key], now):%a %d %b %H:%M}.')


def end(key, result):
    now = datetime.now(timezone.utc)

    def change(runs):
        rows = runs.get(key) or []
        if not rows or rows[-1]['state'] != 'running':
            return f'{key} has no open run.'
        rows[-1].update(end=iso(now), state=result)
    publish(change, f'SEO run: {key} {result}')
    print(f'{key} {result}.')


def main(arguments):
    command, *rest = arguments or ['']
    now = datetime.now(timezone.utc)
    if command == 'start' and rest and rest[0] in ORDER:
        start(rest[0])
    elif command == 'end' and len(rest) == 2 and rest[0] in ORDER and rest[1] in ('done', 'failed'):
        end(*rest)
    elif command == 'due':
        missed = due(plan(), load(), now)
        print('BUSY' if missed is None else '\n'.join(f'{key} | missed since {slot:%a %d %b %H:%M} Berlin' for key, slot in missed) or 'NOTHING DUE')
    elif command == 'list':
        runs = load()
        for key in ORDER:
            for run in runs.get(key, [])[-4:]:
                end_at = parse(run['end'])
                print(f"{key} | {parse(run['at']).astimezone(BERLIN):%a %d %b %H:%M} | {state(run, now)}" + (f" | {round((end_at - parse(run['at'])).total_seconds() / 60)} min" if end_at else ''))
    else:
        raise SystemExit(__doc__)


if __name__ == '__main__':
    main(sys.argv[1:])
