#!/bin/bash
# Monthly mobile Lighthouse check (lab values) of the main page types. Needs about 400 MB, removed afterwards.
#   bash docs/seo/tech_check.sh [path ...]      takes about two minutes; use a 5 minute timeout
set -u
pages=("$@")
[ $# -gt 0 ] || pages=(/ /de /guides /guides/plan-a-loop-hike /ratgeber/ki-wanderroute-pruefen)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
export npm_config_cache="$work/cache"
failed=0
flags="--headless=new"
[ "$(id -u)" = 0 ] && flags="$flags --no-sandbox"   # cloud sessions run as root
for page in "${pages[@]}"; do
  rm -f "$work/r.json"
  npx -y lighthouse@12 "https://getwanderful.app$page" --quiet --output=json --output-path="$work/r.json" \
    --chrome-flags="$flags" --no-enable-error-reporting >"$work/log" 2>&1
  if [[ ! -s "$work/r.json" ]]; then echo "$page: FAILED"; tail -3 "$work/log"; failed=1; continue; fi
  python3 - "$page" "$work/r.json" <<'P' || failed=1
import json, sys
d = json.load(open(sys.argv[2]))
if d.get('runtimeError'):
    sys.exit(f"{sys.argv[1]}: FAILED {d['runtimeError'].get('code')}")
a = d['audits']
print(sys.argv[1], {k: round((v['score'] or 0) * 100) for k, v in d['categories'].items()},
      'LCP', a['largest-contentful-paint']['displayValue'], 'CLS', a['cumulative-layout-shift']['displayValue'],
      'TBT', a['total-blocking-time']['displayValue'])
for c in ('seo', 'accessibility', 'best-practices'):
    for r in d['categories'][c]['auditRefs']:
        if a[r['id']]['score'] == 0:
            print('   fails:', a[r['id']]['title'])
P
done
exit $failed
