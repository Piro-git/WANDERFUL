#!/usr/bin/env python3
"""Runs the guide benchmark cases against the personal test lane and scores them.

Usage: guide_benchmark.py <PersonalTest.xcconfig> <cases.json> <out-dir> [case-id ...]
The lane token is read from the xcconfig, sent via a 0600 header file and never
printed. Each research run counts against the lane's daily research limit.
Scores only measured facts: route state, stops on the route and their mapped
categories, expected names, street share, distance and time.
"""
import json, math, os, re, subprocess, sys, tempfile, time, uuid

STREETS = {"residential", "living_street", "unclassified", "tertiary", "secondary", "primary", "trunk", "service"}
BASE_BODY = {"schemaVersion": 3, "parserSource": "remoteAI", "plannedStartAt": None, "researchMode": "web_and_map",
             "constraints": {"maximumDistanceKm": None, "maximumDurationMinutes": None, "maximumElevationGainMeters": None, "hardAvoidances": []}}
PREFS = {"avoidFeatures": [], "targetDurationMinutes": None, "distanceOrigin": "prompt", "preferenceOrigin": "prompt"}


def lane(path):
    cfg = open(path).read()
    val = lambda k: (re.search(r'^' + k + r'\s*=\s*(.+)$', cfg, re.M) or [None, None])[1]
    return val('WANDERFUL_PERSONAL_TEST_BACKEND_URL').strip().replace('$()', ''), val('WANDERFUL_PERSONAL_TEST_TOKEN').strip()


def post(base, token, body):
    hdr = tempfile.NamedTemporaryFile('w', delete=False, suffix='.h'); os.chmod(hdr.name, 0o600)
    hdr.write('Authorization: TrailMindRouteSession ' + token + '\n'); hdr.close()
    started = time.time()
    try:
        r = subprocess.run(['curl', '-sS', '-m', '200', '-o', '-', '-w', '\n%{http_code}', '-X', 'POST', '-H', 'Content-Type: application/json',
                            '-H', '@' + hdr.name, '-H', 'X-TrailMind-Request-ID: ' + str(uuid.uuid4()), '--data-binary', json.dumps(body),
                            base.rstrip('/') + '/api/llm-plan-route'], capture_output=True, text=True)
    finally:
        os.unlink(hdr.name)
    text, _, code = r.stdout.rpartition('\n')
    out = {'status': code, 'seconds': round(time.time() - started, 1)}
    try: out['data'] = json.loads(text)
    except Exception: out['raw'] = (r.stderr or text)[:400].replace(token, '***')
    return out


def metres(a, b):
    p1, p2 = math.radians(a[1]), math.radians(b[1]); dp = p2 - p1; dl = math.radians(b[0] - a[0])
    return 2 * 6371000 * math.asin(math.sqrt(math.sin(dp / 2) ** 2 + math.cos(p1) * math.cos(p2) * math.sin(dl / 2) ** 2))


def score(case, result):
    data = result.get('data') or {}
    route = data.get('route') or {}
    s = {'id': case['id'], 'http': result['status'], 'seconds': result['seconds'], 'state': data.get('state')}
    if not route.get('accepted'):
        error = data.get('error')
        s['error'] = (error.get('code') if isinstance(error, dict) else error) or data.get('state') or result.get('raw', '')[:160]
        s.update(kindsOk=False, namesOk=False)
        return s
    reached = {v['placeId'] for v in route.get('stopVisits', []) if v.get('targetReached')}
    stops = [{'name': p.get('name'), 'kind': p.get('category'), 'reached': p.get('id') in reached} for p in route.get('places', [])]
    kinds = {p['kind'] for p in stops if p['reached']}
    names = {(p['name'] or '').lower() for p in stops if p['reached']}
    stats = route.get('statistics') or {}
    coords = (route.get('path') or {}).get('points', {}).get('coordinates') or []
    share = {}
    for start, end, cls in ((route.get('path') or {}).get('details') or {}).get('road_class') or []:
        share[cls] = share.get(cls, 0) + sum(metres(coords[i], coords[i + 1]) for i in range(start, min(end, len(coords) - 1)))
    total = sum(share.values()) or 1
    s.update(stops=stops, distanceKm=round(stats.get('distanceMeters', 0) / 1000, 1), ascentM=round(stats.get('elevationGainMeters') or 0),
             streetShare=round(sum(v for k, v in share.items() if k in STREETS) / total, 2),
             kindsOk=all(k in kinds for k in case['expectKinds']),
             namesOk=(not case['expectNames']) or any(n.lower() in names for n in case['expectNames']),
             remainingWishes=(route.get('qualityReview') or {}).get('remainingWishes'))
    return s


def main():
    xcconfig, cases_path, out_dir, *only = sys.argv[1:]
    base, token = lane(xcconfig)
    os.makedirs(out_dir, exist_ok=True)
    scores = []
    for case in json.load(open(cases_path)):
        if only and case['id'] not in only: continue
        body = {**BASE_BODY, **case['body'], 'preferences': {**PREFS, **case['body']['preferences']}}
        result = post(base, token, body)
        json.dump(result, open(os.path.join(out_dir, case['id'] + '.json'), 'w'), ensure_ascii=False, indent=1)
        s = score(case, result); scores.append(s)
        print(json.dumps(s, ensure_ascii=False), flush=True)
    json.dump(scores, open(os.path.join(out_dir, 'scores.json'), 'w'), ensure_ascii=False, indent=1)


if __name__ == '__main__':
    main()
