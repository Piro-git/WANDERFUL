"""Place every spoken phrase on the film clock. python tools/make_timing.py -> src/timing/<film>.<lang>.json
One row: id, take, start and end in the take, time in the film, the text as shown."""
import json, os, subprocess
import numpy as np
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
A, Z, B = 'f1.de', 'f1.de.end', 'f1.en'
F = {}
F['f1.de'] = dict(end=46.5, rows=[
 ('sat', A, .06, .92, .70, 'Samstag.'), ('free', A, 1.09, 2.10, 1.75, 'Endlich frei.'), ('want', A, 2.52, 3.30, 3.15, 'Du willst wandern.'),
 ('so', A, 3.56, 3.95, 4.30, 'Also:'), ('map', A, 4.19, 4.73, 4.85, 'Karte auf.'), ('weather', A, 5.11, 5.66, 5.75, 'Wetter auf.'), ('forum', A, 6.07, 6.79, 6.65, 'Forum auf.'), ('blog', A, 7.13, 8.78, 7.55, 'Ein Blog von 2014.'),
 ('two', A, 9.17, 10.22, 9.60, 'Zwei Stunden später:'), ('tabs', A, 10.56, 11.36, 10.85, 'elf Tabs.'), ('zero', A, 11.58, 12.57, 12.00, 'Null Wanderung.'),
 ('or', A, 12.88, 13.42, 14.05, 'Oder du'), ('say', A, 13.65, 14.58, 14.76, 'sagst es einfach.'),
 ('km', A, 14.89, 15.90, 17.00, 'Fünfzehn Kilometer.'), ('day', A, 16.13, 16.64, 18.30, 'Samstag.'), ('wish', A, 16.88, 18.36, 19.15, 'Mit Wasser und Aussicht.'),
 ('real', A, 18.63, 20.78, 21.75, 'Wanderful macht daraus echte Routen.'), ('ways', A, 20.99, 22.76, 24.15, 'Auf Wegen, die es wirklich gibt.'),
 ('fast', A, 23.06, 23.68, 27.95, 'Passt fast?'), ('drag', A, 23.88, 24.85, 28.95, 'Dann zieh sie zurecht.'), ('orsay', A, 25.06, 25.64, 30.75, 'Oder sag:'), ('short', A, 25.87, 26.29, 31.55, 'kürzer.'),
 ('rain', A, 26.59, 27.49, 33.45, 'Regen ab eins?'), ('coat', A, 27.73, 28.94, 34.65, 'Buddy hat die Jacke schon an.'),
 ('then', A, 29.15, 29.58, 37.45, 'Und dann?'), ('go', A, 29.84, 30.70, 38.15, 'Einfach los.'),
 ('name', Z, .06, .84, 40.15, 'Wanderful.'), ('one', Z, 1.13, 2.44, 41.20, 'Ein einziger Satz.'), ('out', Z, 2.76, 3.45, 42.85, 'Und raus.')])
F['f1.en'] = dict(end=46.5, rows=[
 ('sat', B, .08, .90, .70, 'Saturday.'), ('free', B, 1.19, 2.31, 1.75, 'Finally free.'), ('want', B, 2.70, 3.46, 3.15, 'You want to hike.'),
 ('map', B, 3.89, 4.99, 4.40, 'So you open a map.'), ('weather', B, 5.43, 5.93, 5.80, 'The weather.'), ('forum', B, 6.32, 6.87, 6.70, 'A forum.'), ('blog', B, 7.20, 8.83, 7.55, 'A blog from 2014.'),
 ('two', B, 9.17, 10.09, 9.60, 'Two hours later:'), ('tabs', B, 10.37, 11.35, 10.80, 'eleven tabs.'), ('zero', B, 11.71, 12.62, 12.00, 'Zero hikes.'),
 ('or', B, 13.07, 13.66, 14.05, 'Or you'), ('say', B, 13.69, 14.46, 14.72, 'just say it.'),
 ('km', B, 14.90, 15.92, 17.00, 'Fifteen kilometers.'), ('day', B, 16.25, 16.75, 18.30, 'Saturday.'), ('wish', B, 17.03, 18.29, 19.20, 'With water and a view.'),
 ('real', B, 18.64, 20.98, 21.65, 'Wanderful turns that into real routes.'), ('ways', B, 21.02, 23.07, 24.05, 'On trails that actually exist.'),
 ('fast', B, 23.36, 24.02, 27.90, 'Almost right?'), ('drag', B, 24.33, 25.21, 28.95, 'Drag it into shape.'), ('orsay', B, 25.51, 26.38, 30.50, 'Or just say:'), ('short', B, 26.60, 27.02, 31.55, 'shorter.'),
 ('rain', B, 27.38, 28.14, 33.50, 'Rain at one?'), ('coat', B, 28.40, 29.96, 34.60, 'Buddy’s already wearing the jacket.'),
 ('then', B, 30.27, 30.69, 37.45, 'And then?'), ('go', B, 31.03, 31.61, 38.15, 'Just go.'),
 ('name', B, 32.02, 32.65, 40.20, 'Wanderful.'), ('one', B, 33.03, 33.81, 41.25, 'One sentence.'), ('out', B, 34.09, 35.10, 42.50, 'Then outside.')])
A, B = 'f2.de', 'f2.en'
F['f2.de'] = dict(end=49.2, rows=[
 ('voice', A, .07, 1.70, .90, 'Diese Stimme ist KI.'), ('mascot', A, 2.39, 4.35, 3.20, 'Dieses Maskottchen ist gezeichnet.'), ('trail', A, 4.97, 6.00, 5.85, 'Aber dieser Weg?'), ('real', A, 6.68, 7.70, 7.75, 'Den gibt es wirklich.'),
 ('sounds', A, 8.22, 9.42, 10.70, 'Klingt selbstverständlich.'), ('isnt', A, 9.83, 10.50, 12.24, 'Ist es nicht.'),
 ('check', A, 10.91, 14.63, 13.40, 'Wir haben 24 Wanderungen von KI-Chatbots nachgerechnet.'), ('six', A, 14.94, 16.66, 17.35, 'Sechs passten nicht zum Wunsch.'),
 ('prom', A, 17.05, 17.61, 19.70, 'Versprochen:'), ('twelve', A, 17.90, 18.80, 20.45, 'zwölf Kilometer.'), ('onmap', A, 19.24, 20.00, 22.30, 'Auf der Karte:'), ('nine', A, 20.18, 21.23, 23.35, 'neunzehn Komma vier.'),
 ('split', A, 21.65, 22.89, 25.65, 'Deshalb trennen wir das.'), ('ai', A, 23.28, 25.06, 27.25, 'Die KI versteht, was du willst.'), ('engine', A, 25.32, 27.18, 29.50, 'Den Weg berechnet ein Routendienst.'), ('mapped', A, 27.42, 28.51, 31.65, 'Auf kartierten Wegen.'),
 ('dont', A, 28.60, 29.91, 33.40, 'Und was wir nicht wissen,'), ('tell', A, 30.07, 30.92, 34.95, 'das sagen wir dir.'),
 ('who', A, 31.24, 32.76, 36.95, 'Auch, wer deine Daten bekommt.'), ('before', A, 33.04, 33.98, 38.75, 'Bevor du planst.'),
 ('name', A, 34.33, 35.14, 41.25, 'Wanderful.'), ('listen', A, 35.47, 36.59, 42.40, 'Die KI hört zu.'), ('decide', A, 36.92, 38.07, 43.95, 'Die Karte entscheidet.')])
F['f2.en'] = dict(end=49.2, rows=[
 ('voice', B, .10, 1.78, .90, 'This voice is AI.'), ('mascot', B, 2.42, 4.04, 3.20, 'This mascot is a drawing.'), ('trail', B, 4.66, 5.40, 5.95, 'But this trail?'), ('real', B, 6.07, 7.29, 7.75, 'This trail is real.'),
 ('sounds', B, 7.91, 8.75, 10.90, 'Sounds obvious.'), ('isnt', B, 9.12, 9.61, 12.24, 'It isn’t.'),
 ('check', B, 10.06, 13.12, 13.50, 'We checked 24 hikes planned by AI chatbots.'), ('six', B, 13.34, 15.01, 17.25, 'Six missed what we asked for.'),
 ('prom', B, 15.46, 16.00, 19.70, 'Promised:'), ('twelve', B, 16.25, 17.29, 20.45, 'twelve kilometers.'), ('onmap', B, 17.74, 18.34, 22.30, 'On the map:'), ('nine', B, 18.57, 19.82, 23.30, 'nineteen point four.'),
 ('split', B, 20.28, 21.60, 25.65, 'So we split the job.'), ('ai', B, 22.00, 23.83, 27.25, 'AI understands what you want.'), ('engine', B, 24.08, 25.88, 29.50, 'A routing engine calculates the way.'), ('mapped', B, 26.18, 27.37, 31.65, 'On mapped trails.'),
 ('dont', B, 27.62, 28.77, 33.40, 'And what we don’t know,'), ('tell', B, 28.78, 29.45, 34.95, 'we tell you.'),
 ('who', B, 29.70, 31.29, 36.95, 'Including who gets your data.'), ('before', B, 31.57, 32.51, 38.75, 'Before you plan.'),
 ('name', B, 33.00, 33.61, 41.25, 'Wanderful.'), ('listen', B, 33.99, 34.90, 42.45, 'AI listens.'), ('decide', B, 35.15, 36.27, 43.95, 'The map decides.')])
for key, f in F.items():
    P, last = {}, 0
    for i, take, a, z, at, text in f['rows']:
        assert at >= last - .001, (key, i, at, last); last = at + z - a
        w = text.split(); L = [len(x) + 1.2 for x in w]; tot = sum(L); s = 0; ws = []
        for x, l in zip(w, L): ws.append([x, round(at + (z - a) * s / tot, 3)]); s += l
        P[i] = dict(t=at, e=round(last, 3), text=text, words=ws)
    env = []
    if key.startswith('f2'):  # loudness of the first sentence, sixty values a second: the film draws the real voice
        _, take, a, z, at, _ = f['rows'][0]
        pcm = np.frombuffer(subprocess.run(['ffmpeg', '-v', 'error', '-i', os.path.join(ROOT, 'audio', take + '.mp3'), '-ss', str(a), '-to', str(z), '-ac', '1', '-ar', '24000', '-f', 'f32le', '-'], capture_output=True, check=True).stdout, np.float32)
        r = np.array([np.sqrt((pcm[i:i + 800] ** 2).mean()) for i in range(0, len(pcm) - 400, 400)]); env = [0] * round(at * 60) + [round(float(v), 3) for v in (r / r.max()) ** .8]
    json.dump(dict(env=env, end=f['end'], phrases=P, segments=[[t, a, z, at] for _, t, a, z, at, _ in f['rows']]), open(os.path.join(ROOT, 'src/timing', key + '.json'), 'w'), ensure_ascii=False, indent=1)
    print(key, 'voice until', round(last, 2), 'end', f['end'])
