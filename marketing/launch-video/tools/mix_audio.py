"""Mix narration, the spoken request, the edited music bed and synthesised effects.
python tools/mix_audio.py     ->  out/mix.wav      (timings come from src/timing.json)
python tools/mix_audio.py de  ->  out/mix.de.wav   (src/timing.de.json, narration.de.mp3, user.de.mp3)"""
import json, os, subprocess, sys
import numpy as np, librosa, soundfile as sf
from scipy.signal import butter, sosfilt, sosfiltfilt
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__))); SR = 48000; X_ = '.de' if sys.argv[1:] == ['de'] else ''
T = json.load(open(os.path.join(ROOT, f'src/timing{X_}.json'))); END = T['end']; N = int(END * SR); BAR, DROP = T['bar'], T['drop']
rng = np.random.default_rng(4)
def load(f, mono): y, _ = librosa.load(os.path.join(ROOT, 'audio', f), sr=SR, mono=mono); return y if mono else np.atleast_2d(y)
def bus(): return np.zeros((2, N + SR * 4), np.float32)
def put(b, y, t, g=1., pan=0.):
    y = np.asarray(y, np.float32); y = np.stack([y * min(1, 1 - pan), y * min(1, 1 + pan)]) if y.ndim == 1 else y
    i = int(round(t * SR)); y = y[:, max(0, -i):]; i = max(0, i); n = min(y.shape[1], b.shape[1] - i); b[:, i:i + n] += y[:, :n] * g
def fade(y, a, z):
    y = y.copy(); a, z = int(a * SR), int(z * SR)
    if a: y[..., :a] *= np.sin(np.linspace(0, np.pi / 2, a))
    if z: y[..., -z:] *= np.cos(np.linspace(0, np.pi / 2, z))
    return y
def filt(y, f, kind): return sosfilt(butter(2, f, kind, fs=SR, output='sos'), y)
db = lambda x: 10 ** (x / 20)

# voices
def comp(y, th=-22, ratio=2.6):
    e = np.sqrt(np.maximum(sosfiltfilt(butter(1, 14, fs=SR, output='sos'), y ** 2), 1e-9)); l = 20 * np.log10(e); return y * db(-np.maximum(0, l - th) * (1 - 1 / ratio))
def voice(y, target):
    y = filt(y, 75, 'highpass'); y = y + .18 * filt(y, 3200, 'highpass'); y = comp(y); a = np.abs(y); return y * db(target) / np.sqrt(np.mean(y[a > .02] ** 2))
def tempo(y, q):  # pitch-preserving speed change
    if q == 1: return y
    return np.frombuffer(subprocess.run(['ffmpeg', '-v', 'error', '-f', 'f32le', '-ar', str(SR), '-ac', '1', '-i', '-', '-af', f'atempo={q}', '-f', 'f32le', '-'], input=y.astype(np.float32).tobytes(), capture_output=True, check=True).stdout, np.float32)
nar = voice(load(f'narration{X_}.mp3', True), -16.5); usr = voice(load(f'user{X_}.mp3', True), -17.5); vo = bus()
for a, z, at, *q in T['segments']: put(vo, fade(tempo(nar[int(a * SR):int(z * SR)], q[0] if q else 1), .008, .03), at)
for a, z, at, q in T.get('userSegments', []): put(vo, fade(tempo(usr[int(a * SR):int(z * SR)], q), .005, .03), at)
if 'userSegments' not in T: put(vo, fade(usr, .005, .05), T['userAt'])

# music: intro, build, sixteen bars of groove, calm bars, last groove and a ringing final chord
src = load('music.mp3', False); src = src if src.shape[0] == 2 else np.repeat(src, 2, 0); D = 38.60; X = .03
def cut(a, z, fi=X, fo=X): return fade(src[:, int(round((a - fi / 2) * SR)):int(round((z + fo / 2) * SR))], fi, fo)
mus = bus(); b = lambda n: DROP + n * BAR
put(mus, fade(src[:, int((8.60 - b(-8)) * SR):int((8.60 + X / 2) * SR)], .25, X), 0)
put(mus, cut(D - 8 * BAR, D + 16 * BAR), b(-8) - X / 2)
put(mus, cut(D + 16 * BAR, D + 20 * BAR), b(16) - X / 2)
tail = int((END - b(20)) * SR); s0 = int(round((D + 13 * BAR - X / 2) * SR)); put(mus, fade(src[:, s0:s0 + tail], X, 2.2), b(20) - X / 2)
# levels: quiet problem section, full energy after the drop
t = np.arange(mus.shape[1]) / SR
lvl = np.interp(t, [0, 8, 8.4, 21, 25.15, 25.2, 26.9, 28.2, 59.4, 60.2, 67.9, 68.06, 72, 74.4, 78], [-3, -3, -3.5, -3.5, -3.5, -5.2, -5.2, -7, -7, -5, -5, -5.2, -5.2, -4.6, -4.6]); mus *= db(lvl)
env = np.sqrt(np.maximum(sosfiltfilt(butter(1, 6, fs=SR, output='sos'), vo[0] ** 2), 0)); act = np.clip(env / db(-27), 0, 1)
h = int(.12 * SR); act = np.concatenate([act[h:], np.zeros(h)])                 # duck slightly ahead of the word
r = np.exp(-1 / (.32 * SR)); step = 64; a2 = act[::step].copy(); rr = r ** step
for i in range(1, len(a2)): a2[i] = max(a2[i], a2[i - 1] * rr)
act = np.interp(np.arange(len(act)), np.arange(len(a2)) * step, a2); depth = np.interp(t, [25.0, 25.25, 26, 26.4], [8.5, 4.0, 4.0, 8.5]); mus *= db(-depth * act)
mid = sosfilt(butter(1, [900, 3600], 'bandpass', fs=SR, output='sos'), mus, axis=1); mus -= mid * .32 * act                  # make room for speech

# effects
fx = bus(); tt = lambda d: np.arange(int(d * SR)) / SR
def noise_sweep(d, f0, f1, peak=.5, q=.7):
    n = int(d * SR); x = rng.standard_normal(n); out = np.zeros(n); K = 48; w = n // K + 1; win = np.hanning(2 * w)
    for i in range(K + 1):
        c = f0 * (f1 / f0) ** (i / K); s = i * w - w; sg = np.zeros(2 * w); a, z = max(0, s), min(n, s + 2 * w)
        if z <= a: continue
        sg[a - s:z - s] = x[a:z]; y = sosfilt(butter(2, [c * (1 - q / 2), min(c * (1 + q / 2), SR * .45)], 'bandpass', fs=SR, output='sos'), sg) * win; out[a:z] += y[a - s:z - s]
    u = np.linspace(0, 1, n); e = np.where(u < peak, (u / peak) ** 2, ((1 - u) / (1 - peak)) ** 1.6); return out * e / (np.abs(out * e).max() + 1e-9)
def whoosh(at, d=.7, g=.16, f=(300, 2600), pan=(-.5, .5), peak=.5):
    y = noise_sweep(d, *f, peak); p = np.linspace(*pan, len(y)); put(fx, np.stack([y * np.sqrt((1 - p) / 2), y * np.sqrt((1 + p) / 2)]) * 1.3, at, g)
def pop(at, g=.16, f=520, pan=0): d = tt(.11); put(fx, np.sin(2 * np.pi * np.cumsum(f * (1 + 1.3 * np.exp(-d * 70))) / SR) * np.exp(-d * 38) * np.minimum(1, d * 900), at, g, pan)
def tick(at, g=.05, pan=0, f=3500): d = tt(.03); put(fx, filt(rng.standard_normal(len(d)), f, 'highpass') * np.exp(-d * 220), at, g, pan)
def bell(at, f, g=.07, d=1.3, pan=0): x = tt(d); put(fx, sum(a * np.sin(2 * np.pi * f * m * x) * np.exp(-x * z) for m, a, z in [(1, 1, 4), (2.01, .35, 6), (3.02, .15, 9)]) * np.minimum(1, x * 600), at, g, pan)
def thud(at, g=.4, f=62, d=.5): x = tt(d); put(fx, np.sin(2 * np.pi * np.cumsum(f * (1 + 1.6 * np.exp(-x * 40))) / SR) * np.exp(-x * 9) + .12 * filt(rng.standard_normal(len(x)), 900, 'lowpass') * np.exp(-x * 40), at, g)
def shimmer(at, n=9, span=.7, g=.028, up=True):
    sc = [587.33, 739.99, 880, 987.77, 1174.66, 1479.98, 1760, 1975.5, 2349.3, 2959.96]
    for i in range(n): bell(at + i / n * span, sc[(i if up else n - 1 - i) % len(sc)], g, 1.4, rng.uniform(-.7, .7))
W = T.get('cues', {}); [W.setdefault(w.strip('.,?').lower(), []).append(a) for w, a, _ in T['words'] if 'cues' not in T]
whoosh(.42, .5, .10); thud(.80, .20, 80)
for i in range(4): tick(1.02 + i * .16, .05, .4, 2200); whoosh(1.0 + i * .16, .16, .035, (1500, 4200), (.2, .5))
whoosh(2.0, .55, .13, (500, 3200)); pop(2.62, .10, 440, .3)
for a in (W['free'][0], W['one'][0]): whoosh(a, .28, .06, (700, 2600))
whoosh(5.5, 1.1, .20, (180, 2400), (.7, -.4), .45)
for i in range(16): pop(7.26 + i * .05, .035, 420 + 30 * (i % 6), rng.uniform(-.1, .8))
whoosh(8.42, .95, .16, (160, 1500))
for i in range(26): tick(9.3 + i * .0425 + rng.uniform(-.008, .008), .032, rng.uniform(-.2, .2), 2600)
pop(10.55, .07, 380); pop(11.32, .12, 600); pop(12.55, .12, 680); pop(13.34, .16, 500, .3); bell(13.36, 880, .035)
whoosh(T['segments'][3][2] - .05, .85, .18, (220, 2200), (.8, -.3)); pop(14.95, .10, 460, .5)
for i in range(22): tick(15.02 + i * .058, .022, .3, 4200)
pop(16.32, .14, 420, .2); thud(16.66, .30, 58, .7)
for i in range(14): tick(16.66 + i * .066, .026, .3, 3000)
thud(17.62, .34, 48, .9)
for i in range(23): pop(18.40 + .032 * i, .045, 430 + 14 * (i % 8), -.6 + 1.2 * (i % 8) / 7)
for i in range(6): d = tt(.16); put(fx, np.sign(np.sin(2 * np.pi * 174 * d)) * np.exp(-d * 22) * .5, W['6'][0] + .1 + i * .13, .055, -.5 + .2 * i); thud(W['6'][0] + .1 + i * .13, .10, 90, .15)
whoosh(22.7, 1.0, .20, (2600, 240), (0, 0), .75); bell(23.45, 587.33, .06, 2.2)
x = tt(1.3); ris = noise_sweep(1.3, 260, 6000, .97) * .55 + .16 * np.sin(2 * np.pi * np.cumsum(146.83 * 2 ** (x / 1.3 * 2)) / SR) * (x / 1.3) ** 2.2; put(fx, fade(ris, .02, .012), DROP - 1.3, .20)
thud(DROP, .62, 46, 1.3); put(fx, filt(rng.standard_normal(int(1.6 * SR)), 5200, 'highpass') * np.exp(-tt(1.6) * 3.2), DROP, .045); shimmer(DROP + .05, 10, .6, .026)
thud(DROP + .74, .22, 85, .3); pop(DROP + .84, .10, 560)
whoosh(26.9, 1.15, .18, (2400, 260), (.5, -.5)); pop(29.86, .20, 700, -.4); bell(29.90, 880, .06, .8, -.4); bell(29.98, 1174.66, .06, .9, -.4)
for i in range(4): pop(35.45 + i * .09, .09, 520 + 70 * i, .2)
whoosh(35.7, .6, .10);
for a, f in ((36.55, 880), (37.15, 987.77)): bell(a, f, .05, .7, -.4)
whoosh(37.9, 1.05, .26, (140, 2800), (-.5, .2), .55); thud(38.5, .22, 52, .8); shimmer(38.6, 12, 1.5, .020)
line = W['draws'][0] - .1
for i in range(34): tick(line + 2.15 * (i / 34) ** .75, .020, -.4 + .8 * i / 34, 4500)
pop(39.05, .09, 520); pop(41.0, .09, 600); bell(line + 2.15, 1174.66, .05, 1.2, -.3)
whoosh(42.92, .75, .20, (2600, 240), (0, .6))
for w0, d in ((W['7'][0] - .02, .95), (W['99'][0] - .05, .8)):
    for i in range(14): tick(w0 + d * i / 14, .022, -.3, 3800)
    bell(w0 + d, 1174.66, .075, 1.1, -.3); bell(w0 + d + .07, 1479.98, .06, 1.2, -.3)
pop(W['right'][0] + .75, .11, 500, .1); whoosh(47.5, .7, .05, (600, 2200), (.4, .6)); whoosh(49.1, .85, .18, (170, 1700))
for w, f, p in ((W['lake'][0], 520, -.1), (W['hut'][0], 600, 0), (W['climb'][1], 460, .2)): pop(w, .14, f, p)
bell(W['lake'][0], 987.77, .035); bell(W['hut'][0], 1174.66, .035); bell(W['climb'][1], 880, .035)
for w, p in (('hike', -.5), ('run', 0), ('ride', .5)): whoosh(W[w][-1] - .16, .3, .14, (400, 2600), (p, p), .7); thud(W[w][-1] + .08, .30, 70, .3)
whoosh(55.72, .55, .15, (300, 3000))
for i in range(3): pop(W['three'][0] + .02 + i * .2, .10, 480 + 80 * i, -.4)
whoosh(57.35, .7, .20, (260, 3000), (-.3, .5), .55); bell(57.95, 880, .04, 1, .4); whoosh(59.68, .95, .13, (150, 1200))
whoosh(60.85, .45, .08); pop(61.08, .09, 420, .4); whoosh(W['says'][-1] - .05, .5, .07, (1800, 4200), (.2, .6)); whoosh(63.5, .55, .09, (1500, 300))
for i in range(3): pop(T.get('facts', 66.12) + i * .16, .11, 480 + 90 * i, -.5 + .5 * i)
whoosh(67.9, .85, .16, (170, 1800)); thud(b(20), .34, 50, .9); shimmer(W['wanderful'][-1] - .1, 9, .5, .022); thud(69.30, .16, 85, .3)
pop(72.32, .14, 520, -.4); pop(72.62, .08, 640, -.1); thud(b(23), .50, 46, 1.4); shimmer(b(23), 10, .8, .026); thud(b(23) + .64, .18, 85, .3)

mix = (vo + mus + fx)[:, :N]; mix = filt(mix, 28, 'highpass')
import pyloudnorm as pyln
m = pyln.Meter(SR); g = -14.5 - m.integrated_loudness(mix.T); mix *= db(g)
# look-ahead limiter at -1.2 dBFS
c = db(-1.3); pk = np.abs(librosa.resample(mix, orig_sr=SR, target_sr=SR * 2)).reshape(2, -1, 2).max((0, 2)); L = int(.004 * SR)
from scipy.ndimage import minimum_filter1d, uniform_filter1d
gr = uniform_filter1d(minimum_filter1d(np.minimum(1, c / np.maximum(pk, 1e-9)), 2 * L + 1), 2 * L + 1); mix = mix * gr; mix[:, -int(.35 * SR):] *= np.linspace(1, 0, int(.35 * SR)) ** 1.5
os.makedirs(os.path.join(ROOT, 'out'), exist_ok=True); sf.write(os.path.join(ROOT, f'out/mix{X_}.wav'), mix.T, SR, subtype='PCM_24')
print('gain %.1f dB  loudness %.1f LUFS  peak %.2f dBFS  max limiting %.1f dB' % (g, m.integrated_loudness(mix.T), 20 * np.log10(np.abs(mix).max()), 20 * np.log10(gr.min())))
seg = lambda x, a, z: 10 * np.log10(np.mean(x[:, int(a * SR):int(z * SR)] ** 2) + 1e-12)
for a, z in ((.3, 3.8), (9, 14), (18.2, 22.6), (25.2, 27.8), (30.2, 35.4), (38.6, 43), (49.6, 53.4), (61, 66.5), (68.5, 72)): print(f'{a:5.1f}-{z:5.1f}  voice {seg(vo, a, z):6.1f}  music {seg(mus, a, z):6.1f}  fx {seg(fx, a, z):6.1f}')
