// Film 1 · Eleven Tabs — pain, then the whole app in one sentence.
import { el, svg, $, $$, set, show, k, E, spring, pulse, keys, lerp, clamp, typo, buddy, walk, blinkAt, rand, C } from './lib.js'
import * as A from './app.js'
import { endCard } from './end.js'

export default async (stage, D) => {
  const { x, at, off, w, num, kit, map } = D
  // ---------- 1 · the evening before
  const s1 = el('<div class="scene"></div>', stage), night = A.clip(s1, 'night', 410), dim = el('<div class="scene" style="background:#07100c"></div>', s1), wins = el('<div class="scene"></div>', s1), veil = el('<div class="scene" style="background:#07100c"></div>', s1)
  const shade = el('<div class="scene" style="background:linear-gradient(90deg,rgba(6,14,10,.72),rgba(6,14,10,0) 52%)"></div>', s1); s1.insertBefore(shade, wins)
  const t1 = typo(s1, x('Saturday.', 'Samstag.'), { cls: 'wt', times: w('sat'), style: 'left:110px;top:96px;font-size:118px' }), t2 = typo(s1, x('Finally free.', 'Endlich frei.'), { cls: 'wt', times: w('free'), style: 'left:110px;top:224px;font-size:118px' }), t3 = typo(s1, x('You want\nto hike.', 'Du willst\nwandern.'), { cls: 'wt', times: w('want'), style: 'left:110px;top:352px;font-size:118px' })
  const mapPic = (X, Y, z, n, seed) => `<div style="position:absolute;inset:0;background:url(/assets/ilsenburg.jpg) ${X}px ${Y}px/${z}px auto;filter:saturate(.45) brightness(1.03)"></div><svg style="position:absolute;inset:0" width="700" height="460">${Array.from({ length: n }, (_, i) => `<g transform="translate(${30 + rand(i + seed) * 600} ${50 + rand(i * 3 + seed) * 350}) scale(1.5)"><path d="M0 0C-3-6-9-10-9-16a9 9 0 0 1 18 0C9-10 3-6 0 0Z" fill="${i % 7 ? '#7b8a82' : '#c0643c'}" stroke="#fff" stroke-width="1.6"/><circle cy="-16" r="3.2" fill="#fff"/></g>`).join('')}</svg>`
  const sky = { sun: '<circle cx="50" cy="42" r="22" fill="#f6b93b"/><g stroke="#f6b93b" stroke-width="6" stroke-linecap="round"><path d="M50 4v8M50 72v8M12 42h8M80 42h8M23 15l6 6M71 63l6 6M77 15l-6 6M29 63l-6 6"/></g>', rain: '<path d="M26 56a17 17 0 0 1 2-34 24 24 0 0 1 45 5 15 15 0 0 1 2 29Z" fill="#8fa3b0"/><g stroke="#3f86c4" stroke-width="6" stroke-linecap="round"><path d="M34 66l-5 12M52 66l-5 12M70 66l-5 12"/></g>', bolt: '<path d="M26 52a17 17 0 0 1 2-34 24 24 0 0 1 45 5 15 15 0 0 1 2 29Z" fill="#5a6b75"/><path d="M54 46 40 66h12l-6 18 20-24H54l6-14Z" fill="#f6b93b"/>' }
  const wx = (s, d, c) => `<div style="flex:1;text-align:center;border-right:2px solid #e3e9e5;padding-top:26px"><svg width="104" height="88" viewBox="0 0 100 86" style="margin:0 auto">${sky[s]}</svg><div style="font-size:60px;font-weight:900;line-height:1.15">${d}</div><div style="font-size:24px;font-weight:800;color:#66756c">${c}</div></div>`
  const post = (n, d, s) => `<div style="display:flex;gap:16px;padding:15px 0;border-top:2px solid #e8edea"><i style="width:46px;height:46px;border-radius:50%;background:#cfd8d2;flex:none"></i><div><div style="font-size:19px;font-weight:800;color:#7b8a82">${n} · ${d}</div><div style="font-size:27px;font-weight:800">${s}</div></div></div>`
  const broken = `<div style="flex:1;height:150px;border-radius:10px;background:#eceff0;display:grid;place-items:center;font-size:20px;font-weight:800;color:#93a099;text-align:center;border:2px dashed #c4cdc8">${x('image<br>not found', 'Bild nicht<br>gefunden')}</div>`
  const mid = (a, b, c = '#1f2b25') => `<div style="position:absolute;inset:0;display:flex;flex-direction:column;align-items:center;justify-content:center;gap:12px;text-align:center;padding:0 26px"><div style="font-size:78px;font-weight:900;line-height:1;color:${c}">${a}</div><div style="font-size:33px;font-weight:800;color:#56645c;line-height:1.2">${b}</div></div>`
  const m0 = at('two') + .1, W = [
    [x('Map', 'Karte'), at('map') + .1, 86, 106, 640, 430, -2, mapPic(-300, -300, 1700, 34, 5)],
    [x('Weather', 'Wetter'), at('weather') + .05, 1200, 96, 640, 330, 2, `<div style="display:flex;height:100%">${wx('sun', '22°', x('site one', 'Seite eins'))}${wx('rain', '14°', x('site two', 'Seite zwei'))}${wx('bolt', '??', x('site three', 'Seite drei'))}</div>`],
    [x('Forum', 'Forum'), at('forum') + .05, 1130, 500, 700, 440, -1.5, `<div style="padding:18px 28px"><h3 style="font-size:38px;margin-bottom:12px">Re: Re: Re: ${x('trail closed??', 'Weg gesperrt??')}</h3>${post(x('hillwalker72', 'wandermaus72'), '08/2019', x('Which trail do you mean?', 'Welchen Weg meinst du?'))}${post(x('boots_bob', 'gipfel_klaus'), '09/2019', x('Was open last year.', 'Letztes Jahr war er offen.'))}${post('Admin', '10/2019', x('Topic closed.', 'Thema geschlossen.'))}</div>`],
    ['Blog', at('blog') + .25, 130, 520, 660, 440, 2, `<div style="padding:22px 30px"><div style="font-size:21px;font-weight:800;color:#8a978f">${x('June 8, 2014', '8. Juni 2014')}</div><h3 style="margin:4px 0 16px">${x('Our loveliest hike', 'Unsere schönste Tour')}</h3><div style="display:flex;gap:16px">${broken}${broken}${broken}</div><div style="font-size:26px;font-weight:700;margin-top:16px;color:#56645c">${x('At the big tree, turn left …', 'Am großen Baum links abbiegen …')}</div></div>`],
    [x('Map (2)', 'Karte (2)'), m0, 640, 70, 560, 350, 3, mapPic(-900, -700, 2400, 26, 40)],
    [x('Parking', 'Parkplatz'), m0 + .13, 40, 330, 470, 300, -4, mid('P', x('usually full on Saturdays', 'samstags meist voll'), '#2f6db0')],
    [x('Bus', 'Bus'), m0 + .26, 1420, 380, 460, 300, 4, mid('11:47', x('Next bus: Monday', 'Nächster Bus: Montag'))],
    [x('Reviews', 'Bewertungen'), m0 + .39, 560, 650, 560, 330, -3, mid('<span style="color:#e2a52f">★</span><span style="color:#d5dcd8">★★★★</span>', x('“Too many trees.”', '„Zu viel Wald.“'))],
    ['GPX', m0 + .52, 330, 150, 560, 290, 3, mid('<span style="font-size:46px">tour_final_FINAL2.gpx</span>', x('Can’t be opened', 'Kann nicht geöffnet werden'))],
    [x('Packing', 'Packliste'), m0 + .65, 1010, 250, 500, 300, -3, mid('47', x('things you absolutely need', 'Dinge, die du unbedingt brauchst'))],
    [x('AI chat', 'KI-Chat'), m0 + .78, 680, 400, 620, 340, 1, `<div style="padding:26px 28px"><div style="float:right;background:#dcefe3;border-radius:24px;padding:14px 22px;font-size:28px;font-weight:800">${x('12 km loop?', 'Runde, 12 km?')}</div><div style="clear:both;height:18px"></div><div style="display:inline-block;background:#eef1ef;border-radius:24px;padding:16px 24px;font-size:30px;font-weight:800;line-height:1.3">${x('Sure! Roughly 12 km.<br>Probably. I think.', 'Gern! Ungefähr 12 km.<br>Vermutlich. Glaube ich.')}</div></div>`]]
  const wn = W.map(([ti, , , , ww, hh, , b]) => el(`<div class="win" style="width:${ww}px;height:${hh}px"><div class="hd"><i></i><i></i><i></i><span>${ti}</span></div><div class="bd">${b}</div></div>`, wins))
  const bar = el('<div class="tabs11"></div>', wins), tabs = W.map(([ti]) => el(`<div>${ti}</div>`, bar))
  const later = typo(s1, x('Two hours later:', 'Zwei Stunden später:'), { cls: 'ctr wt', times: w('two'), style: 'top:140px;font-size:92px' }), t11 = typo(s1, x('11 tabs.', '11 Tabs.'), { cls: 'ctr wt', times: w('tabs'), style: 'top:262px;font-size:210px' }), t0 = typo(s1, x('*0* hikes.', '*Null* Wanderung.'), { cls: 'ctr wt', times: w('zero'), style: 'top:494px;font-size:210px' })
  const ai1 = el(`<div class="ai" style="right:auto;left:36px">${x('AI scene', 'KI-Szene')}</div>`, s1)

  // ---------- 2/3 · mint world, phone
  const s2 = el(`<div class="scene" style="background:#e2f3ea"><svg class="full" style="opacity:.55"><path d="${D.contours}" fill="none" stroke="#bfe0cd" stroke-width="2"/></svg></div>`, stage)
  const or = typo(s2, x('Or you', 'Oder du'), { times: w('or'), style: 'left:150px;top:330px;font-size:176px' }), say = typo(s2, x('just *say* it.', '*sagst* es\neinfach.'), { times: w('say'), style: 'left:150px;top:520px;font-size:176px' })
  const words = [typo(s2, x('15 kilometers.', '15 Kilometer.'), { times: w('km'), style: 'left:110px;top:66px;font-size:118px' }), typo(s2, x('Saturday.', 'Samstag.'), { times: w('day'), style: 'left:110px;top:192px;font-size:118px' }), typo(s2, x('With water\nand a view.', 'Mit Wasser\nund Aussicht.'), { times: w('wish'), style: 'left:110px;top:318px;font-size:118px' })]
  const ph = A.phone(stage, kit, p => {
    const wd = A.world(p, D), rw = el(`<div class="abs" style="width:1920px;height:1080px;overflow:hidden;background:#8fb4bd"><svg class="abs sc" width="402" height="874" viewBox="0 0 402 874" style="transform-origin:0 0"><use href="#w-rain"/><svg x="70" y="196" width="262" height="275" viewBox="-8 -12 214 224.7"><use href="#b-rain"/></svg><g class="dr" stroke="#eaf6fb" stroke-width="2" stroke-linecap="round" opacity=".75"></g></svg></div>`, p)
    const rc = el('<div class="scene"></div>', p), rd = el('<div class="scene"></div>', p); return { wd, rw, rc, rd, rain: A.clip(rc, 'rain', 260), ridge: A.clip(rd, 'ridge', 308) } })
  const { wd, rw, rc, rd, rain, ridge } = ph.mid, dr = $(rw, '.dr'), drops = Array.from({ length: 130 }, (_, i) => svg('<path d="M0 0l-4 17"/>', dr))
  const hs = A.home(ph, D), pl = A.plan(ph, D), wt = A.wait(ph, D), cp = A.compare(ph, D), ed = A.editor(ph, D), rdy = A.ready(ph, D)
  // map contents
  const casing = wd.line(map.d.a, '#fff', 9), ra = wd.line(map.d.a, C.route, 5.4), ry = wd.line(map.d.a, C.sun, 5.6), dash = [0, 1].map(i => wd.line(map.old[i], '#5f7568', 4, '1 8')), rb = wd.line(map.d.b, C.route, 5.4), rcL = wd.line(map.d.c, C.route, 5.4), nw = [0, 1].map(i => wd.line(map.neu[i], C.orange, 6.4))
  const nm = { F: 'Ilsefälle', I: 'Ilsestein', K: 'Karlsklippe', P: 'Paternosterklippe', B: 'Bäumlersklippe' }, pins = Object.fromEntries(Object.entries(nm).map(([q, n]) => [q, wd.pin(map.p[q], q === 'F' ? 'drop' : 'peak', n)])), grab = wd.pin(map.p.K, 'peak', '', { r: 19, c: '#d9673a' })
  const nearF = Object.fromEntries(['F', 'I', 'K'].map(q => [q, wd.near(wd.R.a, map.p[q])])), head = svg('<g><circle r="17" fill="#fff" stroke="#12382a" stroke-width="3"/><svg x="-15" y="-15" width="30" height="30" viewBox="4 -4 192 192"><use href="#b-head"/></svg></g>', wd.pi)
  const cred = el(`<div class="foot" style="right:28px;bottom:20px;font-size:20px;color:#1f3b2d;background:rgba(255,255,255,.78);border-radius:10px;padding:4px 12px">${x('Example: Ilsenburg · © OpenStreetMap contributors · Route © openrouteservice', 'Beispiel: Ilsenburg · © OpenStreetMap-Mitwirkende · Route © openrouteservice')}</div>`, stage)
  // ---------- words over everything
  const over = el('<div class="scene" style="pointer-events:none"></div>', stage)
  const real = typo(over, x('Real routes.', '*Echte* Routen.').replace('Real', '*Real*'), { cls: 'halo', times: x([at('real') + 1.56, at('real') + 1.86], [P(D, 'real', 3), P(D, 'real', 4)]), style: 'left:96px;top:88px;font-size:140px' })
  const ways = typo(over, x('On trails that\n*actually* exist.', 'Auf Wegen, die es\n*wirklich* gibt.'), { cls: 'halo', times: w('ways'), style: 'left:96px;top:88px;font-size:116px' })
  const fast = typo(over, x('Almost right?', 'Passt fast?'), { times: w('fast'), style: 'left:96px;top:72px;font-size:138px' }), drag = typo(over, x('*Drag* it\ninto shape.', 'Dann *zieh*\nsie zurecht.'), { times: w('drag'), style: 'left:96px;top:226px;font-size:138px' })
  const orsay = typo(over, x('Or just say:', 'Oder sag:'), { times: w('orsay'), style: 'left:96px;top:120px;font-size:138px' }), sp = el(`<div class="pill" style="left:0;top:0;font-size:118px;padding:22px 64px 30px;background:#ffd66b;transform-origin:50% 50%">${x('“shorter”', '„kürzer“')}</div>`, over)
  const res = el(`<div class="ty num" style="left:96px;top:300px;font-size:210px;color:#2f6e4c;letter-spacing:-.035em;transform-origin:0 60%"></div>`, over)
  const rq = typo(over, x('Rain at one?', 'Regen ab eins?'), { cls: 'wt', times: w('rain'), style: 'left:100px;top:110px;font-size:150px;text-shadow:0 4px 40px rgba(0,30,20,.5)' })
  const coat = typo(over, x('Buddy’s *already*\nwearing the\njacket.', 'Buddy hat\ndie Jacke\n*schon an.*'.replace('*schon an.*', '*schon* *an.*')), { times: w('coat'), style: `left:100px;top:180px;font-size:${x(118, 142)}px` })
  const then = typo(over, x('And then?', 'Und dann?'), { times: w('then'), style: 'left:100px;top:52px;font-size:140px' }), go = typo(over, x('Just *go.*', 'Einfach *los.*'), { times: w('go'), style: 'left:900px;top:52px;font-size:140px' })
  go.root.style.left = `${100 + then.root.offsetWidth + 44}px`
  const ai2 = el(`<div class="ai">${x('AI scene', 'KI-Szene')}</div>`, over)
  const fl = [['km', '15 km', 'km', 17.0], ['day', x('Saturday', 'Samstag'), 'day', 18.3], ['water', x('water', 'Wasser'), 'wish', 19.5], ['view', x('views', 'Aussicht'), 'wish', 20.05]].map(([id, tx, ph0, t0]) => ({ id, t0: id === 'water' ? w('wish')[1] : id === 'view' ? w('wish').at(-1) : at(ph0), n: el(`<div class="pill" style="left:0;top:0;font-size:46px;padding:8px 30px 12px;transform-origin:50% 50%;color:#fff;background:#2f6e4c">${tx}</div>`, over) }))
  const tap = A.touch(over), bs = el('<svg class="full"></svg>', over), bud = buddy(bs)
  // ---------- end card
  const sun = el('<div class="abs" style="width:200px;height:200px;border-radius:50%;background:#ffd66b;margin:-100px 0 0 -100px"></div>', stage)
  const end = endCard(stage, D, { scene: 'morning', from: [1186, 150], a: ['one', x('One sentence.', 'Ein einziger Satz.')], b: ['out', x('Then *outside.*', 'Und *raus.*')], cta: 43.98, legal: x('App views redrawn for this film. Example route, check before you go. Map data © OpenStreetMap contributors · Routes © openrouteservice · Voice, music and live-action scenes made with AI.', 'App-Ansichten für den Film nachgezeichnet. Beispielroute, vor dem Start prüfen. Kartendaten © OpenStreetMap-Mitwirkende · Routen © openrouteservice · Stimme, Musik und Realszenen mit KI erzeugt.') })

  const T = { phone: 15.95, mic: 16.5, plan: 16.62, tap: 20.92, wait: 21.02, grow: 21.98, small: 25.95, edit: 27.6, cut: at('rain') - .2, match: at('coat') - .1, shrink: 35.35, go: 37.0, ridge: 37.12, sun: 39.72 }
  const screen = (n, on, y = 0, o = 1) => { show(n, on); if (on) set(n, { y, o }) }
  const pose = { x: 1240, y: 33, s: 1.16 }

  return [async t => {
    // ---- scene 1
    const on1 = t < 14.75; show(s1, on1)
    if (on1) {
      const f = (t * 60) % 818; await night.frame(f > 409 ? 818 - f : f); set(night.c, { s: 1.02 + .009 * t, y: -t * 1.5 })
      set(dim, { o: .3 * k(t, at('map') - .1, .6, E.io2) }); set(shade, { o: 1 - k(t, 4.3, .4, E.io2) })
      const o1 = (D.de ? at('so') : at('map')) + .1; t1.draw(t, o1); t2.draw(t, o1 + .04); t3.draw(t, o1 + .08)
      const away = i => k(t, 14.08 + i * .025, .42, E.in3)
      W.forEach(([, t0, X, Y, ww, hh, r], i) => { const n = wn[i], s = spring(t, t0, 1.9, .66), a = away(10 - i), on = t > t0; show(n, on); if (!on) return
        const cx = X + ww / 2, cy = Y + hh / 2; set(n, { x: lerp(960, cx, s) - ww / 2 - a * 2300, y: lerp(830, cy, s) - hh / 2 + Math.sin(t * .9 + i) * 4, s: .06 + .94 * s, r: r * s - a * 24 + (1 - s) * 14, o: k(t, t0, .1, E.lin) }) })
      const n = W.filter(v => t > v[1]).length; show(bar, n > 0); set(bar, { y: -60 + 60 * spring(t, W[0][1], 2, .8) - 70 * k(t, 14.05, .3, E.in3) })
      let cnt = 0; W.forEach(([, t0]) => cnt += clamp(spring(t, t0, 2, .9))); const tw = Math.min(330, 1860 / Math.max(1, cnt)); tabs.forEach((n, i) => { const v = clamp(spring(t, W[i][1], 2, .9)); set(n, { css: { left: `${(20 + i * tw).toFixed(1)}px`, width: `${Math.max(0, tw - 8).toFixed(1)}px` }, o: v }) })
      set(veil, { o: .6 * k(t, at('two') - .15, .25, E.io2) + .15 * k(t, at('two') + .75, .5, E.io2) + .08 * k(t, at('zero'), .3) - .83 * k(t, 14.08, .28) })
      later.draw(t, 13.93, { fast: true }); t11.draw(t, 13.95, { fast: true }); t0.draw(t, 13.97, { fast: true }); set(ai1, { o: k(t, .3, .5) * (1 - k(t, 14.05, .2)) })
    }
    // ---- mint world
    const on2 = t > 14.05 && t < T.ridge + .7; show(s2, on2)
    if (on2) { const c = k(t, 14.12, .75, E.io3); set(s2, { css: { 'clip-path': c >= 1 ? 'none' : `circle(${(c * 2100).toFixed(0)}px at 1560px 760px)` } }); or.draw(t, 15.72); say.draw(t, 15.74); words.forEach((q, i) => q.draw(t, 21.2 + i * .04)) }
    // ---- phone
    for (const q of [hs, pl, wt, cp, ed, rdy]) show(q.n, false)
    const onP = (t > T.phone && t < T.cut) || (t >= T.shrink - .05 && t < T.ridge + .6), z = k(t, T.edit, .6, E.io3), pan = k(t, at('short') - .55, .55, E.io3)
    const slam = spring(t, T.phone, 1.7, .62), P2 = t > T.cut
    ph.place(P2 ? pose.x : lerp(pose.x, 1190, z), P2 ? pose.y : lerp(pose.y, -58, z) - 128 * pan + (1 - slam) * 1150, P2 ? pose.s : lerp(pose.s, 1.42, z) * (1 + .012 * pulse(t, T.mic, .2) - .012 * pulse(t, T.tap, .2)))
    show(ph.bez, onP || t < T.phone); show(ph.ui, onP); show(ph.bez, onP)
    // map size: 0 phone, 1 full frame
    const mf = k(t, T.grow, .72, E.io4) - k(t, T.small, .7, E.io4), onM = t > T.wait + .5 && t < T.cut; show(wd.root, onM)
    if (onP && !P2) {
      screen(hs.n, t < T.plan + .5); A.idle(hs.b, t); set(hs.mic, { s: 1 - .12 * pulse(t, T.mic, .24) + .05 * Math.max(0, Math.sin(t * 6)) })
      const pu = spring(t, T.plan, 1.6, .85); screen(pl.n, t > T.plan && t < T.wait + .4, (1 - pu) * 880); A.idle(pl.b, t)
      pl.dial(lerp(8, 15, k(t, at('km') + .1, .6, E.io3))); set(pl.btn, { y: 4 * pulse(t, T.tap, .22) })
      for (const [id, n] of Object.entries(pl.tok)) { const q = fl.find(v => v.id === id), a = q ? q.t0 + .62 : 0, s = q ? spring(t, a, 2.6, .5) : 1; set(n, { o: q ? .3 + .7 * clamp(s) : 1, s: q ? 1 + .14 * pulse(t, a, .3) : 1, css: q && id !== 'km' ? { background: t > a && t < a + .6 ? '#ffd66b' : '#e0f2e6' } : {} }) }
      const wu = k(t, T.wait, .38, E.out4), wo = 1 - k(t, T.grow, .16, E.lin); screen(wt.n, t > T.wait && wo > 0, (1 - wu) * 880, wo); wt.draw(t, k(t, T.wait + .15, .85, E.io2))
      const cu = spring(t, T.small + .35, 1.6, .85), eu = spring(t, T.edit + .02, 1.7, .85)
      screen(cp.n, t > T.small && t < T.edit + .4); set(cp.sheet, { y: (1 - cu) * 420 + 500 * k(t, T.edit, .3, E.in3) }); set(cp.bar, { o: k(t, T.small + .4, .3) * (1 - k(t, T.edit, .2)) }); cp.nums(k(t, T.small + .45, .8, E.out4)); set(cp.adj, { y: 4 * pulse(t, T.edit - .16, .22), css: { background: t > T.edit - .16 && t < T.edit + .4 ? '#e9f7ed' : '#fff' } })
      screen(ed.n, t > T.edit); set(ed.sheet, { y: (1 - eu) * 420 }); set(ed.bar, { o: k(t, T.edit + .15, .3) })
      set(ph.st, { o: mf > .02 ? 0 : 1 }); set(ph.hm, { o: mf > .02 ? 0 : 1, css: { background: t > T.wait && t < T.grow ? '#fff' : '#1f2b25' } })
    }
    const dg = k(t, at('drag') + .2, .85, E.io3), t2b = at('drag') + 1.05, t2c = at('short') + .42, rB = k(t, t2b, .55, E.io3), rC = k(t, t2c, .75, E.io3)
    if (onM) {
      const ez = k(t, T.edit, .6, E.io3), pC = k(t, t2c - .1, .8, E.io3); wd.view(ph, mf, { mz: lerp(1, 1.06, ez) + .14 * rC, mc: [408 - 10 * ez, 300 + 190 * ez], off: [-128 * pC, 96 * pC] }); ph.clip(wd.root, mf)
      const dA = k(t, T.grow + .5, 1.75, E.io2); A.drawTo(casing, t < t2b ? dA : 0); A.drawTo(ra, t < t2b ? dA : 0); A.drawTo(ry, t < t2b ? dA : 0); set(ry, { at: { opacity: (k(t, at('ways') + .1, .6) * (1 - k(t, T.small, .5))).toFixed(3) } }); const tip = wd.R.a.at(dA), hv = spring(t, T.grow + .42, 2.4, .6) * (1 - k(t, T.grow + 2.35, .25)); wd.put(head, tip, hv * 1.05)
      wd.put(wd.homePin, [map.st[0], map.st[1] - 25], .92 * spring(t, T.grow + .3, 2.2, .55)); wd.paths(k(t, at('ways') + .05, 1.5, E.io2) * 820, (1 - k(t, T.small - .05, .6)) * .95)
      for (const q of ['F', 'I', 'K']) { const v = spring(t, T.grow + .5 + 1.75 * inv(nearF[q]), 2.4, .5); wd.put(pins[q], map.p[q], q === 'K' ? v * (1 - k(t, T.edit + .35, .2)) : q === 'F' || q === 'I' ? v * (1 - (t > t2c ? k(t, t2c, .25) : 0)) : v) }
      const gp = [lerp(map.p.K[0], map.p.P[0], dg), lerp(map.p.K[1], map.p.P[1], dg)], hold = k(t, at('drag') + .02, .2) * (1 - k(t, t2b, .2)); wd.put(grab, [gp[0], gp[1] - 6 * hold], spring(t, T.edit + .4, 2.4, .55) * (1 + .22 * hold) * (1 - k(t, t2b + .3, .2))); set($(grab, '.halo'), { at: { opacity: (.25 * hold).toFixed(2), r: 26 + 4 * Math.sin(t * 9) } })
      wd.put(pins.P, map.p.P, spring(t, t2b + .3, 2.4, .5) * (1 - k(t, t2c, .25))); wd.put(pins.B, map.p.B, spring(t, t2c + .5, 2.4, .5))
      const dsh = (n, a, z) => set(n, { at: { opacity: (k(t, a, .2) * (1 - k(t, z, .4))).toFixed(3) } }); dsh(dash[0], t2b, t2b + .9); dsh(dash[1], t2c, t2c + 1)
      set(rb, { at: { visibility: t >= t2b && t < t2c ? 'visible' : 'hidden', 'stroke-dasharray': 'none' } }); set(rcL, { at: { visibility: t >= t2c ? 'visible' : 'hidden', 'stroke-dasharray': 'none', opacity: k(t, t2c, .4).toFixed(2) } })
      A.drawTo(nw[0], t >= t2b && t < t2c ? rB : 0); set(nw[0], { at: { opacity: (1 - k(t, t2b + .8, .4)).toFixed(3) } }); A.drawTo(nw[1], rC); set(nw[1], { at: { opacity: (1 - k(t, t2c + 1.05, .4)).toFixed(3) } })
      if (t > T.edit) { const c = t > t2c; ed.state(c ? 'b' : 'a', c ? 'c' : 'b', c ? rC : rB); const j = c ? t2c + .35 : t2b + .25, u = pulse(t, j, .55); show(ed.b2, u > 0); show(ed.b1, u <= 0); A.idle(ed.b1, t); set(ed.b2, { y: -46 * u }); set(ed.un, { o: t > t2b ? 1 : .32 }); ed.sh.classList.toggle('on', t > t2c - .1)
        const arr = t > at('short') + .32; set(ed.tx, { text: arr ? x('shorter', 'kürzer') : x('Say what should be different', 'Sag, was anders sein soll'), css: { color: arr ? '#1f2b25' : '#5b6a61', 'font-weight': arr ? '700' : '400' } }); set(ed.talk, { s: 1 + .04 * pulse(t, at('short') + .3, .3) }) }
    }
    set(cred, { o: clamp(mf * 3 - 2) })
    // ---- rain
    const onR = t >= T.cut && t < T.match; show(rc, onR); if (onR) { await rain.frame(8 + (t - T.cut) * 60); set(rain.c, { s: 1.03 + .02 * (t - T.cut) }) }
    const onW = t >= T.match && t < T.ridge + .6, rf = 1 - k(t, T.shrink, .75, E.io4); show(rw, onW)
    if (onW) {
      const p = ph.pos, sz = Math.exp(lerp(Math.log(p.s), Math.log(3.1), rf)), q = 1 + .03 * (1 - k(t, T.match, .5)), pop = spring(t, T.match, 2.2, .5); ph.clip(rw, rf)
      set($(rw, '.sc'), { x: lerp(p.x, 1290 - 201 * 3.1, rf), y: lerp(p.y, 965 - 460 * 3.1, rf) - 24 * (1 - rf) * p.s, s: sz * q })
      set($(rw, 'svg svg'), { at: { y: (196 + 5 * (1 - pop) + 1.5 * Math.sin(t * 2.4)).toFixed(2) } })
      drops.forEach((n, i) => { const v = 520 + 160 * rand(i), Y = ((rand(i * 7) * 700 + t * v) % 700) - 60; set(n, { at: { transform: `translate(${(-430 + rand(i * 3) * 1290 - Y * .18).toFixed(1)} ${Y.toFixed(1)})` } }) })
      const ru = spring(t, T.shrink + .42, 1.6, .85), out = 1 - k(t, T.ridge, .15, E.lin); screen(rdy.n, t > T.shrink, 0, out); for (const s of [hs, pl, wt, cp, ed]) show(s.n, false)
      set(rdy.card, { y: (1 - ru) * 460 }); set(rdy.ft, { y: (1 - ru) * 460 }); set(rdy.say, { s: spring(t, T.shrink + .55, 2.2, .6), o: k(t, T.shrink + .55, .12) }); set(rdy.bar, { o: k(t, T.shrink + .5, .3) })
      const ck = [36.42, 0, 0]; rdy.ck.forEach((n, i) => set(n, { s: i ? 0 : spring(t, ck[i], 2.4, .5) })); set(rdy.cnt, { text: `${t > ck[0] + .05 ? 1 : 0} ${x('of', 'von')} 3` }); set(rdy.btn, { y: 4 * pulse(t, T.go - .06, .22) }); set(ph.st, { o: out }); set(ph.hm, { o: out, css: { background: '#1f2b25' } })
    }
    // ---- ridge
    const onG = t >= T.ridge && t < T.sun + .8; show(rd, onG); if (onG) { const g = k(t, T.ridge, .6, E.io4); await ridge.frame((t - T.ridge) * 60); ph.clip(rd, g); const b = ph.pos; set(ridge.c, { s: lerp(1.2, 1.02, g) + .012 * (t - T.ridge), x: lerp(b.x + 201 * b.s - 1040, 0, g) }) }
    // ---- words
    const small = T.small + .1; real.draw(t, at('ways') - .12); ways.draw(t, T.edit - .15); fast.draw(t, at('orsay') - .3); drag.draw(t, at('orsay') - .26)
    orsay.draw(t, T.cut - .17, { fast: true }); rq.draw(t, T.match - .16, { fast: true }); coat.draw(t, T.ridge); then.draw(t, T.sun + .3, { fast: true }); go.draw(t, T.sun + .3, { fast: true }); show(over, t > 13 && t < T.sun + .7)
    { const a = at('short'), v = spring(t, a - .04, 2.3, .55), g = k(t, a + .26, .4, E.io3), [tx, ty] = ph.to(130, 806); show(sp, t > a - .05 && g < 1); set(sp, { x: lerp(96, tx - 330, g), y: lerp(312, ty - 90, g) - 120 * Math.sin(Math.PI * g), s: (.6 + .4 * v) * lerp(1, .22, g), r: -3 * (1 - g), o: k(t, a - .04, .08) * (1 - k(t, a + .58, .08)) }) }
    { const v = spring(t, t2c + .25, 2.2, .6); show(res, t > t2c + .25 && t < T.cut); set(res, { s: .7 + .3 * v, o: k(t, t2c + .25, .12), text: `${num(lerp(14.3, 12.1, rC))} km` }) }
    fl.forEach(q => { const a = q.t0 + .2, g = k(t, a, .45, E.io3), on = t > a && t < a + .5; show(q.n, on); if (!on) return; const n = pl.tok[q.id], [px, py] = pl.at(n), [X, Y] = ph.to(px, py), W0 = q.n.offsetWidth, H0 = q.n.offsetHeight, s0 = { km: [480, 136], day: [400, 262], water: [640, 388], view: [660, 514] }[q.id]
      set(q.n, { x: lerp(s0[0], X, g) - W0 / 2, y: lerp(s0[1], Y, g) - H0 / 2 - 90 * Math.sin(Math.PI * g), s: lerp(1.3, .72, g), r: 8 * Math.sin(Math.PI * g), o: k(t, a, .08) * (1 - k(t, a + .42, .08)) }) })
    // ---- taps
    { let p = null; const near = (t0, d = .3) => t > t0 - d && t < t0 + .26 ? k(t, t0 - d, .18) * (1 - k(t, t0 + .1, .16)) : 0
      const c = [[near(T.mic), ph.to(346, 556), T.mic - .06], [near(T.tap + .06), ph.to(236, 814), T.tap], [near(T.edit - .1), ph.to(105, 806), T.edit - .16], [near(36.44), ph.to(367, 641), 36.4], [near(T.go), ph.to(201, 814), T.go - .06]].sort((a, b) => b[0] - a[0])[0]
      let o = c[0], q = c[1], pr = pulse(t, c[2], .24); const h = k(t, at('drag') - .1, .2) * (1 - k(t, t2b + .02, .2)); if (h > o) { const g = wd.px([lerp(map.p.K[0], map.p.P[0], dg), lerp(map.p.K[1], map.p.P[1], dg)]); o = h; q = [g[0] + 6, g[1] + 14]; pr = .5 } tap(q[0], q[1], o, pr) }
    // ---- Buddy
    const B = { blink: blinkAt(t + .4) }; let bo = true
    if (t < 14.05) { const p = spring(t, 13.08, 1.5, .7); Object.assign(B, { x: 1640, y: 1530 - 350 * p, s: 2.4, r: -5 * p, look: [-5, -5], mouth: t > 13.75 ? 'smile' : 'flat', stick: false }); bo = t > 13.05 }
    else if (t < 16.05) { const a = k(t, 14.05, .5, E.io2), up = Math.sin(Math.PI * a) * 120, s = pulse(t, 14.55, .3); Object.assign(B, { x: lerp(1640, 1500, a), y: lerp(1180, 975, a), s: lerp(2.4, 3.3, a), up, sq: .3 * s, r: -5 * (1 - a), mouth: t > 14.6 ? 'open' : 'smile', aL: t > 14.7 ? Math.sin(t * 13) * 26 : 0, look: [-3, 0] }); const go = k(t, 15.7, .5, E.in3); B.x += go * 700; B.r += go * 14 }
    else if (t < 21.45) { const e = spring(t, 16.25, 1.5, .7), l = k(t, 21.05, .4, E.in3); Object.assign(B, { x: -240 + 1230 * e - 1400 * l, y: 1012, s: 2, look: [5, -2], lean: 3, mouth: t > 20.3 ? 'open' : 'smile', happy: t > 20.35 && t < 20.9, up: 26 * pulse(t, 20.35, .4), aL: Math.sin(t * 5) * 5 }) }
    else if (t > T.small + .3 && t < T.cut) { const e = spring(t, T.small + .35, 1.5, .7), j = pulse(t, t2b + .2, .45) + pulse(t, t2c + .4, .45); Object.assign(B, { x: -240 + (z ? lerp(620, 1130, z) : 560) * e, y: 1012, s: 1.95, look: [5, t > T.edit ? -1 : -2], lean: 2, up: 44 * j, happy: j > .1, mouth: j > .1 || t < T.small + 1.2 ? 'open' : 'smile', aL: j > .1 ? 18 : Math.sin(t * 3) * 4 }) }
    else if (t > T.ridge + .15 && t < T.sun + .7) { const g = k(t, T.ridge + .2, 3.1, E.lin), e = spring(t, T.ridge + .3, 1.8, .7), s = lerp(2.25, 1.35, g); Object.assign(B, { x: lerp(830, 1045, g), y: lerp(1015, 800, g), s: s * e, ...walk(t * 9.2, .95), mouth: t > at('go') ? 'open' : 'smile', look: [2, 0] }) }
    else bo = false
    show(bs, bo); if (bo) bud.pose(B)
    set(ai2, { o: onR ? 1 : onG ? k(t, T.ridge + .5, .3) * (1 - k(t, T.sun + .1, .2)) : 0 })
    // ---- end card
    const g0 = k(t, T.sun, .55, E.in3), g1 = k(t, T.sun + .22, .62, E.io3); show(sun, t > T.sun && g1 < 1); set(sun, { x: 1186, y: 150, s: g0 * 23 }); end(t, T.sun + .22)
  }]
}
const P = (D, id, i) => D.P[id].words[i][1]
// inverse of E.io2, so that pins pop exactly when the line reaches them
const inv = f => f < .5 ? Math.sqrt(f / 2) : 1 - Math.sqrt((1 - f) / 2)
