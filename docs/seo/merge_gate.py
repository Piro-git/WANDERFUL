"""Mechanical gate before an agent may merge an SEO pull request. Every check must pass.

    python3 docs/seo/merge_gate.py <PR number>       run from the seo-ops worktree after `git pull --ff-only`

Exit 0 and "GATE OPEN <sha>": the rules allow this commit; the reviewer's own review still decides.
Exit 1: leave the pull request for the owner. Never work around a reason printed here.
Rules: section "Review and automatic publishing" in PLAYBOOK.md.
GitHub is read through the REST API (pr.py), because cloud sessions refuse GraphQL. Same checks as before.
"""
from datetime import datetime, timedelta, timezone
from html import unescape
from pathlib import Path
import re
import subprocess
import sys
from zoneinfo import ZoneInfo

from pr import REPO, STOP_LABEL, api, pages

OWNER = 'Piro-git'
VETO_HOURS = 18
BERLIN = ZoneInfo('Europe/Berlin')
L = 'wanderful-landing-trail-buddy/'
OWNER_PAGES = {'index', 'datenschutz', 'impressum', 'privacy', 'support'}
COMPARISON = re.compile(re.escape(L) + r'(site/(guides|ratgeber)/)?komoot-alltrails-(ai|ki)\.html')
ALLOWED = [
    r'docs/handoff/seo-[a-z0-9-]+\.md',
    re.escape(L) + r'[a-z0-9-]+\.html',
    re.escape(L) + r'(content\.css|make_site\.py|tools/check_site\.py)',
    re.escape(L) + r'(route-maps|evidence)/[A-Za-z0-9_./-]+',
    re.escape(L) + r'site/(guides|ratgeber)(/[a-z0-9-]+)?\.html',
    re.escape(L) + r'site/(content\.css|llms\.txt|sitemap\.xml)',
]
# Images may be added, never replaced: an existing one can be in use on a homepage.
ADD_ONLY = re.escape(L) + r'(site/)?(images|media|social)/[A-Za-z0-9_./-]+\.(png|jpe?g|webp|svg)'


def run(*command):
    return subprocess.run(command, capture_output=True, text=True, check=True).stdout


def visible_text(html):
    html = re.sub(r'<(script|style)\b.*?</\1>', ' ', html, flags=re.S)
    return re.sub(r'\s+', ' ', unescape(re.sub(r'<[^>]+>', '', html))).strip()


def held(number, direction):
    return bool(re.search(rf'^HOLD: #{number}\b', direction, flags=re.M))


def changes_requested(reviews):
    """True when somebody's latest verdict asks for changes."""
    verdicts = {}
    for review in reviews:
        if review['state'] in ('APPROVED', 'CHANGES_REQUESTED', 'DISMISSED'):
            verdicts[review['user']['login']] = review['state']
    return 'CHANGES_REQUESTED' in verdicts.values()


def path_reasons(files, read_base, read_head, llms_diff):
    reasons = []
    for item in files:
        path, status = item['filename'], item['status']
        if status not in ('added', 'modified'):
            reasons.append(f'{path}: {status} files need the owner')
        elif COMPARISON.fullmatch(path):
            if status != 'modified' or visible_text(read_base(path)) != visible_text(read_head(path)):
                reasons.append(f'{path}: competitor comparison changed in more than links')
        elif re.fullmatch(ADD_ONLY, path):
            if status != 'added':
                reasons.append(f'{path}: replaces an existing image')
        elif '..' in path or not any(re.fullmatch(rule, path) for rule in ALLOWED):
            reasons.append(f'{path}: outside the area agents may publish')
        elif Path(path).stem in OWNER_PAGES and path.endswith('.html'):
            reasons.append(f'{path}: owner page')
        elif path.endswith('site/llms.txt'):
            for line in llms_diff().splitlines():
                if re.match(r'[+-](?![+-]{2} )', line) and line[1:].strip() and not re.search(r'/(guides|ratgeber)/', line):
                    reasons.append(f'{path}: changes more than the guide list: {line[:80]}')
                    break
    return reasons


def main(number):
    reasons = []
    run('git', 'fetch', '-q', 'origin', 'main', 'codex/seo-ops')
    if run('git', 'ls-tree', '--name-only', 'origin/codex/seo-ops', 'docs/seo/PAUSE').strip() or Path('docs/seo/PAUSE').exists():
        reasons.append('docs/seo/PAUSE exists: automatic publishing is paused')
    pr = api(f'pulls/{number}')
    sha = pr['head']['sha']
    if pr['state'] != 'open':
        reasons.append(f"state is {'merged' if pr['merged_at'] else pr['state']}")
    if pr['user']['login'] != OWNER or not pr['head']['repo'] or pr['head']['repo']['full_name'] != REPO:
        reasons.append('not opened from our own repository account')
    if pr['base']['ref'] != 'main' or not re.fullmatch(r'codex/seo-[a-z0-9-]+', pr['head']['ref']) or pr['head']['ref'] == 'codex/seo-ops':
        reasons.append('not a codex/seo-* branch into main')
    if any(label['name'] == STOP_LABEL for label in pr['labels']):
        reasons.append(f'label {STOP_LABEL} is set')
    if changes_requested(pages(f'pulls/{number}/reviews')):
        reasons.append('changes requested')
    if pr['mergeable'] is not True:
        reasons.append(f"mergeable is {'CONFLICTING' if pr['mergeable'] is False else 'UNKNOWN'} (if UNKNOWN, run again in a minute)")

    def when(value):
        return datetime.fromisoformat(value.replace('Z', '+00:00'))
    commits = pages(f'pulls/{number}/commits')
    if len(commits) != pr['commits']:
        reasons.append('could not read the complete commit list')
    content = [c['commit'] for c in commits if not c['commit']['message'].startswith("Merge remote-tracking branch 'origin/main'")]
    last = max([when(pr['created_at'])] + [when(c['committer']['date']) for c in content])
    ready = last + timedelta(hours=VETO_HOURS)
    if datetime.now(timezone.utc) < ready:
        reasons.append(f'owner can still object until {ready.astimezone(BERLIN):%d %b %H:%M} (Berlin)')

    direction = run('git', 'show', 'origin/codex/seo-ops:docs/seo/direction.md') + '\n' + Path('docs/seo/direction.md').read_text()
    if held(number, direction):
        reasons.append('held by the SEO lead in docs/seo/direction.md')

    files = pages(f'pulls/{number}/files')
    if not files or len(files) != pr['changed_files']:
        reasons.append('could not read the complete file list')
    run('git', 'fetch', '-q', 'origin', f'pull/{number}/head')
    if run('git', 'rev-parse', 'FETCH_HEAD').strip() != sha:
        reasons.append('head moved during the check; run again')
    base = run('git', 'merge-base', 'origin/main', sha).strip()
    reasons += path_reasons(files, lambda p: run('git', 'show', f'{base}:{p}'), lambda p: run('git', 'show', f'{sha}:{p}'),
                            lambda: run('git', 'diff', '-U0', base, sha, '--', f'{L}site/llms.txt'))
    if reasons:
        print(f'GATE CLOSED for #{number} at {sha}')
        for reason in reasons:
            print(' -', reason)
        return 1
    print(f'GATE OPEN {sha}')
    return 0


if __name__ == '__main__':
    sys.exit(main(int(sys.argv[1])))
