import json, subprocess, sys, time, os
P = {
 'ehrwald': (10.92050, 47.39865), 'alm': (10.968118, 47.385131), 'eibsee': (10.98995, 47.45674),
 'gap': (11.09816, 47.49112), 'riess': (11.08034, 47.47784), 'hammersbach': (11.04561, 47.46525),
 'badersee': (11.01635, 47.47336), 'grainau': (11.02595, 47.47532), 'hochfeldern': (10.99603, 47.38410),
 'tillfuss': (11.03994, 47.37156), 'gaistalalm': (11.04939, 47.36967), 'leutasch_end': (11.1150, 47.3755),
 'knorr': (11.01273, 47.41001), 'reintal': (11.03568, 47.40530), 'coburger': (10.93353, 47.36001),
 'gatterl': (11.01652, 47.39635), 'partnach': (11.12212, 47.46465), 'skistadion': (11.1173, 47.4813),
 'mittenwald': (11.26143, 47.44178), 'leutasch': (11.14245, 47.37028), 'seeben': (10.9530, 47.3655),
 'eib_n': (10.972328, 47.462926), 'eib_w': (10.960262, 47.458745), 'eib_s': (10.971566, 47.450684), 'eib_se': (10.983658, 47.455056),
 'igelsee': (10.97335, 47.37604), 'seeben2': (10.93574, 47.367959), 'drachen': (10.935351, 47.359474), 'gaistal_end': (11.12411, 47.35980),
}
LEGS = {
 'loop_hike':  ('hiking-mountain', [['eibsee','eib_n','eib_w','eib_s','eib_se','eibsee']]),
 # The Seebensee loop in the page was routed leg by leg along these points and joined.
 'loop_run':   ('hiking-mountain', [['alm','seeben2','coburger','drachen','alm']]),
 'loop_ride':  ('trekking', [['gap','eibsee','hammersbach','gap']]),
 'ab_hike':    ('hiking-mountain', [['alm','tillfuss','gaistalalm','gaistal_end']]),
 'ab_run':     ('hiking-mountain', [['ehrwald','eibsee']]),
 'ab_ride':    ('trekking', [['ehrwald','gap']]),
 'multi_hike': ('hiking-mountain', [['ehrwald','alm','seeben2','coburger'], ['coburger','seeben2','alm','gatterl','knorr'], ['knorr','reintal','partnach','skistadion']]),
 'multi_run':  ('hiking-mountain', [['skistadion','partnach','reintal'], ['reintal','knorr','gatterl','alm','ehrwald']]),
 'multi_ride': ('trekking', [['ehrwald','gap','mittenwald'], ['mittenwald','leutasch','gaistalalm','ehrwald']]),
}
only = sys.argv[1:] or list(LEGS)
for key in only:
    prof, days = LEGS[key]
    for i, day in enumerate(days):
        out = f'routes/{key}_d{i+1}.json'
        ll = '|'.join(f'{P[n][0]},{P[n][1]}' for n in day)
        url = f'https://brouter.de/brouter?lonlats={ll}&profile={prof}&alternativeidx=0&format=geojson'
        subprocess.run(['curl','-s','--max-time','90','-o',out,url])
        try:
            p = json.load(open(out))['features'][0]['properties']
            print(key, i+1, prof, p['track-length'], 'm  up', p['filtered ascend'], ' time', round(int(p['total-time'])/3600,2), 'h')
        except Exception as e:
            print(key, i+1, 'FAIL', open(out).read()[:200])
        time.sleep(1)
