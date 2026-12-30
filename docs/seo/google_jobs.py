"""Work that needs the owner's Mac: Search Console in the signed-in browser, AI assistants, the Codex CLI.

    python3 docs/seo/google_jobs.py list                              open jobs
    python3 docs/seo/google_jobs.py add <kind> <target> <reason>      cloud agents put work here
    python3 docs/seo/google_jobs.py done|retry|failed <id> <result>   the Mac helper reports back
    python3 docs/seo/google_jobs.py due                               Mac only: what to do now, or NOTHING DUE

Kinds: index (URL), validate (issue in the pages report), read (a Search Console report or question),
links (monthly links report), ai-sample (monthly round), answers (branch codex/seo-<topic>: run its evidence script for GPT).
The file is google-jobs.json; commit it with your other files. Rules: playbook sections "Search Console" and "After a merge".
"""
from datetime import datetime, timezone
import json
from pathlib import Path
import sys

HERE = Path(__file__).resolve().parent
JOBS = HERE / 'google-jobs.json'
KINDS = ['index', 'validate', 'read', 'links', 'ai-sample', 'answers']
KEEP_CLOSED = 30
# Search Console snapshots stay on the Mac; the newest one also goes into the private dashboard database.
SNAPSHOTS = Path.home() / 'Library/Application Support/Wanderful/seo-snapshots'


def stamp():
    return datetime.now(timezone.utc).strftime('%Y-%m-%dT%H:%M:%SZ')


def newest_snapshot():
    files = sorted(SNAPSHOTS.glob('*.json'))
    return datetime.strptime(files[-1].stem, '%Y%m%d-%H%M%S').astimezone() if files else None


def load():
    return json.loads(JOBS.read_text())


def save(jobs):
    closed = [job for job in jobs if job['status'] != 'open'][-KEEP_CLOSED:]
    JOBS.write_text(json.dumps([job for job in jobs if job['status'] == 'open' or job in closed], ensure_ascii=False, indent=1) + '\n')


def show(jobs):
    return '\n'.join(f"{job['id']} | {job['kind']} | {job['target']} | {job['reason']} | since {job['added'][:10]}, tries {job['tries']}"
                     + (f", last: {job['result']}" if job['result'] else '') for job in jobs)


def add(jobs, kind, target, reason):
    if kind not in KINDS:
        raise SystemExit(f'Unknown kind. Use one of: {", ".join(KINDS)}')
    if kind == 'index' and not target.startswith('https://getwanderful.app/'):
        raise SystemExit('Only full https://getwanderful.app/ URLs.')
    if any(job['status'] == 'open' and (job['kind'], job['target']) == (kind, target) for job in jobs):
        return 'Already open, nothing added.'
    jobs.append({'id': max([job['id'] for job in jobs], default=0) + 1, 'kind': kind, 'target': target, 'reason': reason,
                 'added': stamp(), 'status': 'open', 'tries': 0, 'result': ''})
    return f"Added as job {jobs[-1]['id']}."


def close(jobs, action, number, result):
    job = next((job for job in jobs if job['id'] == number and job['status'] == 'open'), None)
    if not job:
        raise SystemExit(f'No open job {number}.')
    job.update(tries=job['tries'] + 1, result=result, status='open' if action == 'retry' else action, changed=stamp())
    return f'Job {number}: {action}.'


def main(arguments):
    command, *rest = arguments or ['']
    jobs = load()
    waiting = [job for job in jobs if job['status'] == 'open']
    if command == 'list':
        print(show(waiting) or 'No open job.')
    elif command == 'due':
        latest, today = newest_snapshot(), datetime.now().astimezone().date()
        # A job that could not be done is tried once a day, not in every run.
        ready = [job for job in waiting if not job['tries'] or datetime.fromisoformat(job['changed'].replace('Z', '+00:00')).astimezone().date() < today]
        lines = ([] if latest and latest.date() == today else ['SNAPSHOT | run seo_status.py']) + ([show(ready)] if ready else [])
        print('\n'.join(lines) or 'NOTHING DUE')
    elif command == 'add' and len(rest) == 3:
        print(add(jobs, *rest))
        save(jobs)
    elif command in ('done', 'retry', 'failed') and len(rest) == 2:
        print(close(jobs, command, int(rest[0]), rest[1]))
        save(jobs)
    else:
        raise SystemExit(__doc__)


if __name__ == '__main__':
    main(sys.argv[1:])
