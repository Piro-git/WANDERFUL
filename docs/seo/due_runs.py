"""List SEO runs that T3 Code missed because this Mac was asleep or T3 was closed.

    python3 docs/seo/due_runs.py

Prints NOTHING DUE, BUSY, or one task per line, in the order in which they should run:
    <scheduled task id> | <title> | missed since <local time>
Reads T3's local database read-only. T3 marks a missed run once and never repeats it. As soon as
the task is started again, T3 replaces that mark, so a run is caught up only once.
"""
from datetime import datetime, timedelta
import json
from pathlib import Path
import sqlite3
import sys

DATABASE = Path.home() / '.t3/userdata/statev2.sqlite'
# Order of the work chain: publish, measure, research, outreach, write, report.
ORDER = ['seo-review', 'seo-guard', 'seo-keywords', 'seo-outreach', 'seo-content', 'seo-lead']
# Leave it to the regular run when that one starts soon anyway.
SOON = timedelta(hours=3)


def last_slot(schedule, now):
    """Latest planned start before now, in local time."""
    hour, minute = map(int, schedule['timeOfDay'].split(':'))
    for back in range(8):
        slot = (now - timedelta(days=back)).replace(hour=hour, minute=minute, second=0, microsecond=0)
        # T3 counts Sunday as 0, Python counts Monday as 0.
        if slot <= now and (slot.weekday() + 1) % 7 in schedule.get('weekdays', range(7)):
            return slot
    return None


def due(rows, now, active=frozenset()):
    """rows: (task_id, title, schedule_json, status, error, next_run_at, thread_id).

    active: threads with an open run. T3 calls a task "succeeded" as soon as its run is queued,
    so the task status alone does not show that an agent is still working.
    """
    team = [row for row in rows if any(f'schedule-task:{name}-' in row[0] for name in ORDER)]
    if any(row[3] == 'running' or row[6] in active for row in team):
        return None
    missed = []
    for task_id, title, schedule, status, error, next_run, _ in team:
        if status != 'failed' or not (error or '').startswith('Missed a scheduled run'):
            continue
        if next_run and datetime.fromisoformat(next_run.replace('Z', '+00:00')) - now < SOON:
            continue
        rank = next(i for i, name in enumerate(ORDER) if f'schedule-task:{name}-' in task_id)
        missed.append((rank, task_id, title, last_slot(json.loads(schedule), now)))
    return [item[1:] for item in sorted(missed, key=lambda item: item[0])]


def main():
    connection = sqlite3.connect(f'file:{DATABASE}?mode=ro', uri=True)
    rows = connection.execute('SELECT task_id, title, schedule_json, last_run_status, last_run_error, next_run_at, thread_id '
                              'FROM scheduled_tasks WHERE enabled = 1').fetchall()
    active = {thread for thread, in connection.execute(
        'SELECT thread_id FROM orchestration_v2_projection_runs WHERE completed_at IS NULL '
        "AND status IN ('queued', 'preparing', 'starting', 'running', 'waiting')")}
    result = due(rows, datetime.now().astimezone(), active)
    if result is None:
        print('BUSY')
    elif not result:
        print('NOTHING DUE')
    else:
        for task_id, title, slot in result:
            print(f"{task_id} | {title} | missed since {slot:%a %d %b %H:%M}" if slot else f'{task_id} | {title} | missed')


if __name__ == '__main__':
    sys.exit(main())
