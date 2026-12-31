"""Mix voice, edited music and synthesised effects: python tools/mix_audio.py f1|f2 de|en -> out/<film>.<lang>.wav"""
import json, os, sys
import numpy as np, librosa, soundfile as sf, pyloudnorm as pyln
from scipy.signal import butter, sosfilt, sosfiltfilt
from scipy.ndimage import minimum_filter1d, uniform_filter1d
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__))); SR = 48000; FILM, LANG = sys.argv[1:3]
T = json.load(open(os.path.join(ROOT, f'src/timing/{FILM}.{LANG}.json'))); END = T['end']; N = int(END * SR); P = T['phrases']
at = lambda i: P[i]['t']; w = lambda i: [a for _, a in P[i]['words']]
rng = np.random.default_rng(4); db = lambda x: 10 ** (x / 20); tt = lambda d: np.arange(int(d * SR)) / SR
def load(f, mono): y, _ = librosa.load(os.path.join(ROOT, 'audio', f + '.mp3'), sr=SR, mono=mono); return y if mono else np.repeat(np.atleast_2d(y), 2, 0)[:2] if y.ndim == 1 else y
def bus(): return np.zeros((2, N + SR * 6), np.float32)
def put(b, y, t, g=1., pan=0.):
    y = np.asarray(y, np.float32); y = np.stack([y * min(1, 1 - pan), y * min(1, 1 + pan)]) if y.ndim == 1 else y
    i = int(round(t * SR)); y = y[:, max(0, -i):]; i = max(0, i); n = min(y.shape[1], b.shape[1] - i); b[:, i:i + n] += y[:, :n] * g
def fade(y, a, z):
    y = y.copy(); a, z = int(a * SR), int(z * SR)
    if a: y[..., :a] *= np.sin(np.linspace(0, np.pi / 2, a))
    if z: y[..., -z:] *= np.cos(np.linspace(0, np.pi / 2, z))
    return y
def filt(y, f, kind): return sosfilt(butter(2, f, kind, fs=SR, output='sos'), y)

# ---- voice
def comp(y, th=-22, ratio=2.6):
    e = np.sqrt(np.maximum(sosfiltfilt(butter(1, 14, fs=SR, output='sos'), y ** 2), 1e-9)); l = 20 * np.log10(e); return y * db(-np.maximum(0, l - th) * (1 - 1 / ratio))
def voice(y, target=-16.5):
    y = filt(y, 75, 'highpass'); y = y + .18 * filt(y, 3200, 'highpass'); y = comp(y); a = np.abs(y); return y * db(target) / np.sqrt(np.mean(y[a > .02] ** 2))
takes = {k: voice(load(k, True)) for k in {s[0] for s in T['segments']}}; vo = bus()
for take, a, z, t0 in T['segments']: put(vo, fade(takes[take][int(max(0, a - .02) * SR):int((z + .04) * SR)], .012, .04), t0 - min(a, .02))

# ---- music
src = load('music.' + FILM, False); meter = pyln.Meter(SR); X = .03; mus = bus(); t = np.arange(mus.shape[1]) / SR
def lay(s0, s1, film, fi=X, fo=X): put(mus, fade(src[:, max(0, int(round((s0 - fi / 2) * SR))):int(round((s1 + fo / 2) * SR))], fi, fo), film - (fi / 2 if s0 > fi else 0))
if FILM == 'f1':
    src = src * db(-20 - meter.integrated_loudness(src[:, int(20 * SR):int(52 * SR)].T))
    for s0, f in ((0.0, .10), (4.0, 4.45), (8.0, 9.5)): lay(s0, s0 + 3.9, f, 0, .5)              # single hits, far apart
    lay(17.796, 21.796, 16.0); lay(33.796, 62.0, 20.0, X, 1.2)
    lvl = np.interp(t, [0, 9, 9.4, 14, 15.9, 16, 40, 40.4, 47], [1, 1, 3, 3, 0, 0, 0, -.5, -.5])
else:
    src = src * db(-20 - meter.integrated_loudness(src[:, int(19 * SR):int(52 * SR)].T)); n = lambda i: 7.604 + 2.3077 * i
    lay(1.67, 23.12, 0, .5, X); lay(18.505, 36.967, n(6)); lay(36.967, 41.582, n(14)); lay(53.12, 59.5, n(16), X, 1.6)
    lvl = np.interp(t, [0, 7.4, 7.6, 10.5, 11, 25, 25.5, 40, 50], [-1, -1, 1, 1, 0, 0, 0, .5, .5])
mus *= db(lvl)
if FILM == 'f1':  # the band goes behind the window while it rains, and comes back with the sun
    wet = np.interp(t, [33.2, 33.26, 36.9, 37.15], [0, 1, 1, 0]); mus = (mus * (1 - wet) + sosfilt(butter(3, 620, fs=SR, output='sos'), mus, axis=1) * wet * 1.35).astype(np.float32)
env = np.sqrt(np.maximum(sosfiltfilt(butter(1, 6, fs=SR, output='sos'), vo[0] ** 2), 0)); act = np.clip(env / db(-27), 0, 1); h = int(.10 * SR); act = np.concatenate([act[h:], np.zeros(h)])
step = 64; a2 = act[::step].copy(); rr = np.exp(-1 / (.26 * SR)) ** step
for i in range(1, len(a2)): a2[i] = max(a2[i], a2[i - 1] * rr)
act = np.interp(np.arange(len(act)), np.arange(len(a2)) * step, a2); mus *= db(-6.5 * act)
mus -= sosfilt(butter(1, [900, 3600], 'bandpass', fs=SR, output='sos'), mus, axis=1) * .3 * act

# ---- effects
fx = bus()
def sweep(d, f0, f1, peak=.5, q=.7):
    n = int(d * SR); x = rng.standard_normal(n); out = np.zeros(n); K = 48; W = n // K + 1; win = np.hanning(2 * W)
    for i in range(K + 1):
        c = f0 * (f1 / f0) ** (i / K); s = i * W - W; sg = np.zeros(2 * W); a, z = max(0, s), min(n, s + 2 * W)
        if z <= a: continue
        sg[a - s:z - s] = x[a:z]; y = sosfilt(butter(2, [c * (1 - q / 2), min(c * (1 + q / 2), SR * .45)], 'bandpass', fs=SR, output='sos'), sg) * win; out[a:z] += y[a - s:z - s]
    u = np.linspace(0, 1, n); e = np.where(u < peak, (u / peak) ** 2, ((1 - u) / (1 - peak)) ** 1.6); return out * e / (np.abs(out * e).max() + 1e-9)
def whoosh(at, d=.7, g=.16, f=(300, 2600), pan=(-.5, .5), peak=.5):
    y = sweep(d, *f, peak); p = np.linspace(*pan, len(y)); put(fx, np.stack([y * np.sqrt((1 - p) / 2), y * np.sqrt((1 + p) / 2)]) * 1.3, at, g)
def pop(at, g=.13, f=520, pan=0): d = tt(.11); put(fx, np.sin(2 * np.pi * np.cumsum(f * (1 + 1.3 * np.exp(-d * 70))) / SR) * np.exp(-d * 38) * np.minimum(1, d * 900), at, g, pan)
def tick(at, g=.05, pan=0, f=3500): d = tt(.03); put(fx, filt(rng.standard_normal(len(d)), f, 'highpass') * np.exp(-d * 220), at, g, pan)
def bell(at, f, g=.07, d=1.3, pan=0): x = tt(d); put(fx, sum(a * np.sin(2 * np.pi * f * m * x) * np.exp(-x * z) for m, a, z in [(1, 1, 4), (2.01, .35, 6), (3.02, .15, 9)]) * np.minimum(1, x * 600), at, g, pan)
def thud(at, g=.4, f=62, d=.5): x = tt(d); put(fx, np.sin(2 * np.pi * np.cumsum(f * (1 + 1.6 * np.exp(-x * 40))) / SR) * np.exp(-x * 9) + .12 * filt(rng.standard_normal(len(x)), 900, 'lowpass') * np.exp(-x * 40), at, g)
def crash(at, g=.045, d=1.6): put(fx, filt(rng.standard_normal(int(d * SR)), 5200, 'highpass') * np.exp(-tt(d) * 3.2), at, g)
def shimmer(at, n=9, span=.7, g=.028):
    sc = [587.33, 739.99, 880, 987.77, 1174.66, 1479.98, 1760, 1975.5, 2349.3, 2959.96]
    for i in range(n): bell(at + i / n * span, sc[i % len(sc)], g, 1.4, rng.uniform(-.7, .7))
def chirp(at, g=.05, pan=.4):
    for i, f in enumerate((3100, 3700, 3300)): d = tt(.075); put(fx, np.sin(2 * np.pi * np.cumsum(f * (1 + .22 * np.sin(np.pi * d / .075))) / SR) * np.sin(np.pi * d / .075), at + i * .1, g, pan)
def tap(at, g=.10): tick(at, .07, 0, 2200); pop(at + .01, g, 380)
def steps(a, z, every, g=.06):
    for i, s in enumerate(np.arange(a, z, every)): d = tt(.07); put(fx, filt(rng.standard_normal(len(d)), [250, 1500], 'bandpass') * np.exp(-d * 60), s, g, -.12 + .24 * (i % 2))
def count(a, d, n=16, g=.022, pan=.2):
    for i in range(n): tick(a + d * (i / n) ** 1.5, g, pan, 3800)
def riser(at, d, g=.20):
    x = tt(d); put(fx, fade(sweep(d, 260, 6000, .97) * .55 + .16 * np.sin(2 * np.pi * np.cumsum(146.83 * 2 ** (x / d * 2)) / SR) * (x / d) ** 2.2, .02, .012), at, g)
def noise(a, z, lo, hi, g, fi=.05, fo=.4): n = int((z - a) * SR); put(fx, np.stack([fade(filt(rng.standard_normal(n), [lo, hi], 'bandpass'), fi, fo) for _ in (0, 1)]), a, g)

if FILM == 'f1':
    noise(0, 14.0, 60, 260, .012, .8, .1)                                                          # the quiet kitchen
    s = 0.5
    while s < 12.98: tick(s, .075 if round(s * 4) % 2 == 0 else .05, .25, 2600); s += 1 if s < 4.5 else .5 if s < 9.5 else .25   # and its clock, getting faster
    for i, (t0, pan) in enumerate(((at('map') + .1, -.5), (at('weather') + .05, .5), (at('forum') + .05, .5), (at('blog') + .25, -.5))): whoosh(t0 - .08, .34, .10, (500, 2800), (0, pan)); pop(t0 + .1, .12, 460 + 40 * i, pan)
    for i in range(7): pop(at('two') + .15 + i * .13, .11, 420 + 55 * i, (-1) ** i * .4); tick(at('two') + .1 + i * .13, .06, 0, 2000)
    thud(at('tabs') - .02, .42, 56, .8); thud(at('zero') - .02, .62, 44, 1.3)
    whoosh(13.05, .3, .05, (500, 1400), (.5, .5)); pop(13.2, .07, 620, .5)
    whoosh(14.0, .62, .24, (260, 3200), (.6, -.7)); pop(14.06, .10, 330, .5); thud(14.56, .22, 80, .3); bell(w('say')[-1] + .3, 880, .04)
    whoosh(15.6, .4, .12, (400, 2600), (0, .7)); riser(14.95, 1.05, .16); thud(16.0, .60, 46, 1.2); crash(16.0); thud(16.12, .25, 90, .3)
    tap(16.5); whoosh(16.6, .4, .08, (500, 2200)); pop(16.52, .06, 700, .3)
    count(at('km') + .12, .55, 14); ws = w('wish')
    for i, a in enumerate((at('km'), at('day'), ws[1], ws[-1])): whoosh(a + .2, .42, .07, (600, 3000), (-.4, .4)); pop(a + .64, .13, 520 + 80 * i, .4); bell(a + .66, [587.33, 739.99, 880, 1174.66][i], .035, .8, .4)
    tap(20.92, .14); whoosh(21.0, .4, .09, (500, 2000)); steps(21.15, 21.95, .19, .05)
    whoosh(21.9, .8, .24, (200, 3000), (.5, 0), .5); thud(22.45, .16, 60, .6)
    for i in range(30): tick(22.5 + 1.75 * i / 30, .018, .5 - .7 * np.sin(np.pi * i / 30), 4500)
    for q, f in ((23.05, 520), (23.45, 600), (23.8, 680)): pop(q, .11, f, .1)
    whoosh(at('ways'), 1.5, .10, (700, 5200), (.3, -.5), .7); shimmer(at('ways') + .1, 14, 1.3, .017); bell(24.25, 1174.66, .05)
    whoosh(25.88, .75, .20, (2800, 260), (0, .5)); count(26.42, .7, 16, .022, .4); pop(26.32, .09, 440, .4); tap(27.44, .11); whoosh(27.6, .5, .10, (400, 2200), (0, .4))
    pop(at('drag') + .02, .14, 640, .4); whoosh(at('drag') + .2, .85, .06, (500, 1500), (.5, .2)); b = at('drag') + 1.05; thud(b, .20, 90, .3); bell(b + .05, 880, .06, 1, .3); bell(b + .13, 1174.66, .05, 1, .3)
    s = at('short'); pop(s - .02, .16, 460, -.4); whoosh(s + .24, .45, .11, (600, 3200), (-.5, .5)); pop(s + .62, .12, 700, .4); count(s + .5, .65, 14, .024, .3); bell(s + 1.15, 987.77, .055, 1.1, .3); bell(s + 1.23, 1318.5, .05, 1.1, .3)
    r = at('rain') - .2; noise(r, 37.25, 1400, 9000, .030, .02, .25); noise(r, 37.25, 250, 900, .018, .02, .25); thud(r, .40, 40, 1.6)
    for i in range(150): tick(r + rng.uniform(0, 3.7), rng.uniform(.006, .026), rng.uniform(-.9, .9), 2400)
    pop(at('coat') - .1, .18, 420, .3); thud(at('coat') - .1, .22, 75, .35); whoosh(35.3, .75, .16, (2600, 280), (0, .5)); pop(35.95, .09, 480, .4); tap(36.36, .06); bell(36.42, 1174.66, .06, 1, .5); bell(36.50, 1479.98, .045, 1, .5)
    tap(36.95, .14); whoosh(37.0, .8, .26, (180, 3400), (.6, 0), .5); chirp(37.75, .04, -.5); chirp(38.9, .035, .6); steps(37.5, 39.7, .34, .085)
    whoosh(39.55, .95, .22, (200, 3600), (0, 0), .6); shimmer(39.85, 11, .8, .022); thud(40.03, .28, 60, .6); pop(at('name') - .1, .12, 520, -.5); thud(at('name') + .55, .14, 85, .25)
    pop(43.98, .13, 560, -.4); thud(at('out') + .68, .14, 85, .25); shimmer(44.02, 9, .7, .024); chirp(44.95, .040, .55); chirp(45.65, .030, -.4)
else:
    noise(0, 7.5, 60, 240, .008, .6, .2)
    def slap(a, pan, g=.34): thud(a + .03, g, 95, .28); tick(a + .03, .14, pan, 1500); whoosh(a - .1, .18, .06, (900, 3000), (pan, pan), .8)
    slap(at('voice') + 1.42, .4); whoosh(2.75, .4, .08, (2400, 400), (.3, .3))
    s = 3.12
    while s < 4.42:                                                                                # pencil on paper
        d = rng.uniform(.05, .13); y = filt(rng.standard_normal(int(d * SR)), [2200, 7000], 'bandpass') * np.sin(np.linspace(0, np.pi, int(d * SR))); put(fx, y, s, rng.uniform(.03, .06), rng.uniform(.2, .6)); s += d + rng.uniform(.0, .035)
    m = w('mascot'); whoosh(m[3] - .28, .6, .13, (400, 2400), (.4, .4)); pop(m[3] + .36, .12, 480, .4); slap(m[-1] + .16, .55); whoosh(at('trail') - .34, .42, .12, (500, 2600), (.4, 1)); steps(at('trail') - .32, at('trail') + .05, .1, .05)
    for i in range(34): tick(at('trail') + .05 + 1.35 * i / 34, .022, .2 + .3 * np.sin(i / 5), 4500)
    riser(6.85, .75, .11); whoosh(7.45, .95, .26, (180, 3200), (0, 0), .35); thud(7.604, .50, 48, 1.2); crash(7.604, .035); shimmer(7.7, 10, .7, .018)
    pop(8.4, .09, 520); slap(w('real')[-1] + .18, .5); pop(9.3, .09, 620, .3); chirp(8.9, .03, -.6)
    whoosh(10.3, .85, .17, (170, 1700)); thud(at('isnt') + .3, .26, 60, .6)
    a = at('check') + .1
    for i in range(24): pop(a + (i % 8) * .13 + (i // 8) * .32, .045, 430 + 26 * (i % 8), -.6 + 1.2 * (i % 8) / 7)
    for i in range(6): d = tt(.16); q = at('six') + .07 + i * .13; put(fx, np.sign(np.sin(2 * np.pi * 174 * d)) * np.exp(-d * 22) * .5, q, .05, -.5 + .2 * i); thud(q, .12, 90, .15)
    whoosh(19.32, .75, .16, (300, 2400), (-.6, .3)); steps(19.7, at('twelve') + .5, .15, .075); c = at('twelve'); pop(c - .02, .16, 460, .5); bell(c + .55, 880, .06, 1, .4); bell(c + .63, 1174.66, .06, 1, .4); crash(c + .55, .02, .7)
    whoosh(at('onmap') - .4, .95, .18, (2400, 240), (.4, .2), .5); o = at('onmap'); x = tt(.55); put(fx, fade(np.sin(2 * np.pi * np.cumsum(330 * 2 ** (-x * 1.5) * (1 + .012 * np.sin(2 * np.pi * 6 * x))) / SR), .02, .2), o + .1, .05, .2)
    count(at('nine'), .85, 18, .03, .4); thud(at('nine') + .85, .30, 58, .6); steps(at('nine') - .3, 25.4, .3, .07)
    whoosh(25.32, .5, .22, (900, 6500), (-.8, .6), .75); thud(25.8, .34, 62, .5); tick(25.8, .12, 0, 3000)
    whoosh(at('ai') - .1, .5, .10, (400, 1800), (-.2, .3)); pop(at('ai') + .12, .10, 420, -.4)
    for i in range(6): pop(at('ai') + .77 + i * .14, .10, 500 + 60 * i, -.5 + .1 * i)
    e = at('engine'); whoosh(e - .25, .55, .11, (1800, 400), (.3, -.3))
    for i in range(30): tick(e - .05 + 1.75 * i / 30, .020, .5 - .5 * np.sin(np.pi * i / 30), 4500)
    for q, f in ((e + .5, 520), (e + .95, 600), (e + 1.3, 680)): pop(q, .10, f, .4)
    q = at('mapped'); whoosh(q - .3, .6, .14, (300, 2600), (.4, -.6)); shimmer(q, 14, 1.2, .018)
    whoosh(33.1, .8, .19, (2800, 260), (0, .5)); pop(33.65, .08, 440, .4)
    for i in range(3): pop(33.2 + .97 + i * .42, .11, 470 + 50 * i, .4)
    whoosh(36.55, .5, .12, (400, 2300), (.2, .5))
    for i in range(3): pop(at('who') + .52 + i * .42, .10, 520 + 60 * i, .4)
    tap(39.42, .14); whoosh(39.5, .85, .22, (200, 3400), (.4, 0), .5); thud(39.91, .34, 50, .9); shimmer(39.95, 11, .8, .022); pop(at('name') - .1, .12, 520, -.5); thud(at('name') + .55, .14, 85, .25)
    pop(45.35, .13, 560, -.4); thud(at('decide') + .68, .14, 85, .25)

# ---- master
mix = filt((vo + mus + fx)[:, :N], 28, 'highpass'); g = -14.5 - meter.integrated_loudness(mix.T); mix *= db(g)
c = db(-1.4); pk = np.abs(librosa.resample(mix, orig_sr=SR, target_sr=SR * 2)); pk = pk[:, :2 * mix.shape[1]].reshape(2, -1, 2).max((0, 2)); L = int(.004 * SR)
gr = uniform_filter1d(minimum_filter1d(np.minimum(1, c / np.maximum(pk, 1e-9)), 2 * L + 1), 2 * L + 1); mix = mix * gr; mix[:, -int(.35 * SR):] *= np.linspace(1, 0, int(.35 * SR)) ** 1.5
os.makedirs(os.path.join(ROOT, 'out'), exist_ok=True); sf.write(os.path.join(ROOT, f'out/{FILM}.{LANG}.wav'), mix.T, SR, subtype='PCM_24')
print(FILM, LANG, 'gain %.1f dB  loudness %.1f LUFS  peak %.2f dBFS  max limiting %.1f dB' % (g, meter.integrated_loudness(mix.T), 20 * np.log10(np.abs(mix).max()), 20 * np.log10(gr.min())))
seg = lambda x, a, z: 10 * np.log10(np.mean(x[:, int(a * SR):int(z * SR)] ** 2) + 1e-12)
for i in P: a, z = P[i]['t'], P[i]['e']; print(f"{a:6.2f} {i:8s} voice {seg(vo, a, z):6.1f}  music {seg(mus, a, z):6.1f}  fx {seg(fx, a, z):6.1f}")
