"""Subtitles from the voice timing: python tools/captions.py f1|f2 de|en <out.srt>"""
import json, os, sys
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__))); film, lang, out = sys.argv[1:4]
P = list(json.load(open(os.path.join(ROOT, f'src/timing/{film}.{lang}.json')))['phrases'].values()); C = []
for p in P:
    if C and p['t'] - C[-1][1] < .42 and len(C[-1][2]) + len(p['text']) < 44 and C[-1][2][-1] not in '.?': C[-1][1] = p['e']; C[-1][2] += ' ' + p['text']
    else: C.append([p['t'], p['e'], p['text']])
for i, c in enumerate(C): c[1] = min(c[1] + .45, C[i + 1][0] - .04 if i + 1 < len(C) else 1e9)
f = lambda s: f'{int(s // 3600):02}:{int(s % 3600 // 60):02}:{int(s % 60):02},{int(round(s % 1 * 1000)) % 1000:03}'
open(out, 'w').write('\n'.join(f'{i + 1}\n{f(a)} --> {f(z)}\n{t[0].upper() + t[1:]}\n' for i, (a, z, t) in enumerate(C)))
