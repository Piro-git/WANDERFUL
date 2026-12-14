"""Mechanical gate before an agent may merge an SEO pull request. Every check must pass.

    python3 docs/seo/merge_gate.py <PR number>       run from the seo-ops worktree after `git pull --ff-only`

Exit 0 and "GATE OPEN <sha>": the rules allow this commit; the reviewer's own review still decides.
Exit 1: leave the pull request for the owner. Never work around a reason printed here.
Rules: section "Review and automatic publishing" in PLAYBOOK.md.
"""
from datetime import datetime, timedelta, timezone
from html import unescape
import json
from pathlib import Path
import re
import subprocess
import sys

REPO = 'Piro-git/WANDERFUL'
OWNER = 'Piro-git'
STOP_LABEL = 'seo-stop'
VETO_HOURS = 18
OWNER_APPROVED_FIRST = 2
# Merged SEO pull requests count towards the first two from this date on (PR #90 came before).
COUNT_FROM = '2026-12-15'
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
    fields = 'state,author,baseRefName,headRefName,headRefOid,isCrossRepository,labels,createdAt,commits,mergeable,reviewDecision,changedFiles'
    pr = json.loads(run('gh', 'pr', 'view', str(number), '-R', REPO, '--json', fields))
    sha = pr['headRefOid']
    if pr['state'] != 'OPEN':
        reasons.append(f"state is {pr['state']}")
    if pr['author']['login'] != OWNER or pr['isCrossRepository']:
        reasons.append('not opened from our own repository account')
    if pr['baseRefName'] != 'main' or not re.fullmatch(r'codex/seo-[a-z0-9-]+', pr['headRefName']) or pr['headRefName'] == 'codex/seo-ops':
        reasons.append('not a codex/seo-* branch into main')
    if any(label['name'] == STOP_LABEL for label in pr['labels']):
        reasons.append(f'label {STOP_LABEL} is set')
    if pr['reviewDecision'] == 'CHANGES_REQUESTED':
        reasons.append('changes requested')
    if pr['mergeable'] != 'MERGEABLE':
        reasons.append(f"mergeable is {pr['mergeable']} (if UNKNOWN, run again in a minute)")

    def when(value):
        return datetime.fromisoformat(value.replace('Z', '+00:00'))
    content = [c for c in pr['commits'] if not c['messageHeadline'].startswith("Merge remote-tracking branch 'origin/main'")]
    last = max([when(pr['createdAt'])] + [when(c['committedDate']) for c in content])
    ready = last + timedelta(hours=VETO_HOURS)
    if datetime.now(timezone.utc) < ready:
        reasons.append(f'owner can still object until {ready.astimezone():%d %b %H:%M}')

    merged = json.loads(run('gh', 'pr', 'list', '-R', REPO, '--state', 'merged', '--base', 'main', '--limit', '200',
                            '--search', f'created:>={COUNT_FROM}', '--json', 'number,headRefName'))
    approved = [p['number'] for p in merged if p['headRefName'].startswith('codex/seo-') and not p['headRefName'].startswith('codex/seo-revert')]
    if len(approved) < OWNER_APPROVED_FIRST:
        reasons.append(f'the owner approves the first {OWNER_APPROVED_FIRST} pull requests; merged so far: {len(approved)}')

    files = [json.loads(line) for line in run('gh', 'api', '--paginate', f'repos/{REPO}/pulls/{number}/files?per_page=100',
                                              '-q', '.[] | {filename, status} | tojson').splitlines()]
    if not files or len(files) != pr['changedFiles']:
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
