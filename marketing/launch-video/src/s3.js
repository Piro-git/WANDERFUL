import { C, E, k, keys, spring, pulse, lerp, clamp, rand, el, svg, $, $$, set, show, typo, icon, treeSVG, blinkAt, walk } from './lib.js'
import { device, homeScreen, planningScreen } from './phone.js'
import { NIGHT_MOUNTAINS } from './s1.js'

export const PH = { x: 232, y: 59, s: 1.1 }, HERO = { x: 960 - 201 * 2.74, y: 63, s: 2.74 }

export function scene3(root, D) {
  const { V, timing, de, x, say } = D, T0 = timing.drop
  // pre-drop: a dot of light over dark mountains
  const n = el(`<div class="scene" style="background:linear-gradient(#0c1a14,#17342a 62%,#2a5445);z-index:0"><svg class="full" viewBox="0 0 1920 1080"><path d="${D.contours}" fill="none" stroke="#fff" stroke-opacity=".045" stroke-width="2"/><g class="mt" transform="translate(0 210)">${NIGHT_MOUNTAINS}</g></svg><svg class="full gl" viewBox="0 0 1920 1080"><circle cx="960" cy="600" r="300" fill="#ffd66b" opacity=".10"/><circle cx="960" cy="600" r="190" fill="#ffd66b" opacity=".14"/></svg></div>`, root)
  root.insertBefore(n, root.firstChild)
  const h0 = typo(n, x('So we built', 'Deshalb bauen wir'), { cls: 'ctr', style: 'top:270px;font-size:150px;color:#f4f1e6', times: de ? say('Deshalb bauen wir', 24) : [V('So', 1), V('we', 1), V('built')] })
  // day
  const s = el(`<div class="scene" style="background:${C.mint}"><svg class="full" viewBox="0 0 1920 1080"><path d="${D.contours}" fill="none" stroke="#2f6e4c" stroke-opacity=".10" stroke-width="2"/></svg></div>`, root)
  const dot = el(`<svg class="full" viewBox="0 0 1920 1080"><circle class="rg" cx="960" cy="600" fill="none" stroke="${C.ink}"/><circle class="d" cx="960" cy="600" r="60" fill="#ffd66b" stroke="${C.ink}" stroke-width="5.5"/></svg>`, root)
  const kick = el(`<div class="pill" style="font-size:40px;padding:12px 38px 15px;transform-origin:50% 50%">${x('AI hiking route planner for iPhone', 'Der KI-Wanderplaner fürs iPhone')}</div>`, s)
  const h1 = typo(s, x('Just say\nthe day\nyou want.', 'Sag einfach,\nwas du\nvorhast.'), { style: `left:${x(880, 850)}px;top:300px;font-size:${x(168, 156)}px`, times: de ? say('Sag einfach, was du vorhast.', 28) : [V('just'), V('say'), V('the', 1), V('day'), V('you', 5), V('want', 1)] })
  // the request, spoken
  const toks = timing.user, Q = el(`<div class="abs" style="left:800px;top:270px;width:1040px;font-weight:900;font-size:${x(104, 98)}px;letter-spacing:-.025em;line-height:1.16"></div>`, s)
  const phr = de ? ['Eine', 'Runde', 'um den', 'Eibsee,', '7 bis 9 km,', 'mit', 'weniger als 150', 'Höhenmetern.'] : ['A', '7 to 9 km', 'loop', 'around', 'Eibsee', 'with', 'less than 150 m', 'of climbing.'], tm = de ? [0, 1, 2, 4, 5, 9, 10, 13].map(i => toks[i][1]) : [toks[0][1], toks[1][1], toks[3][1], toks[4][1], toks[5][1], toks[6][1], toks[7][1], toks[11][1]], key = de ? { 1: 0, 3: 1, 4: 2, 6: 3 } : { 1: 0, 2: 1, 4: 2, 6: 3 }
  const spans = phr.map((p, i) => { const q = el(`<span style="display:inline-block;position:relative;margin-right:.26em;white-space:nowrap">${i in key ? '<i style="position:absolute;left:-.12em;right:-.12em;top:.12em;bottom:.02em;background:#ffd66b;border-radius:.18em;transform-origin:0 50%"></i>' : ''}<b style="position:relative;font-weight:inherit">${p}</b></span>`, Q); return { q, hl: $(q, 'i') } })
  const wave = el(`<svg class="full" viewBox="0 0 1920 1080"><g></g></svg>`, s), NB = 56, bars = Array.from({ length: NB }, (_, i) => svg(`<rect x="${804 + i * 18}" width="10" rx="5" fill="${C.meadow}"/>`, wave.firstElementChild))
  const h2 = typo(s, x('AI works out\nwhat you mean.', 'Die KI versteht,\nwas du meinst.'), { style: 'left:800px;top:120px;font-size:112px', times: de ? say('Die KI versteht, was du meinst.', 35.9) : [V('AI', 2), V('works'), V('out'), V('what'), V('you', 6), V('mean.')] })
  const I = D.icons, chips = (de ? [['loop', 'Form', 'Rundtour', 'loop'], ['map', 'Wo', 'Eibsee', 'pointToPoint'], ['ascent', 'Strecke', '7–9 km', 'map'], ['ascent', 'Aufstieg', 'max. 150 m', 'ascent']] : [['ascent', 'Distance', '7–9 km', 'map'], ['loop', 'Shape', 'Loop', 'loop'], ['map', 'Where', 'Eibsee', 'pointToPoint'], ['ascent', 'Climb', 'max. 150 m', 'ascent']]).map(([, a, b, ic], i) => el(`<div class="stk" style="left:0;top:0;width:492px;height:206px;border-radius:40px;transform-origin:0 0"><div class="p" style="left:30px;top:44px;width:112px;height:112px;border-radius:50%;background:${C.mint};border:4px solid ${C.ink};display:grid;place-items:center">${icon(I, ic, 72)}</div><div class="p" style="left:168px;top:42px;font-size:32px;font-weight:800;color:${C.ink2}">${a}</div><div class="p" style="left:168px;top:80px;font-size:51px;font-weight:900;letter-spacing:-.02em">${b}</div></div>`, s))
  const dev = device(s), home = homeScreen(dev, D), plan = planningScreen(dev, D)
  const finger = el('<svg class="abs" width="140" height="140" viewBox="-70 -70 140 140"><circle class="a" r="30" fill="#1f2b25" fill-opacity=".22" stroke="#1f2b25" stroke-width="4"/><circle class="b" r="30" fill="none" stroke="#1f2b25" stroke-width="5"/></svg>', s)
  const lvl = t => { const e = timing.env, x = (t - timing.userAt) * 30, i = Math.floor(x); return i < 0 || i >= e.length - 1 ? 0 : lerp(e[i], e[i + 1], x - i) }
  const Z0 = 26.95, Z1 = 1.15, TAP = 29.86, P0 = 35.72
  return t => {
    show(n, t > 22.5 && t < 26); show(s, t >= T0 - .02 && t < 39.3); show(dot, t > 22.9 && t < 27)
    if (t > 22.5 && t < 26) { h0.draw(t, 26); const e = k(t, 24.1, 1.1, E.in3); set($(n, '.mt'), { at: { transform: `translate(0 ${210 - 40 * k(t, 22.6, 2.6, E.out2)})` } }); set($(n, '.gl'), { css: { 'transform-origin': '960px 600px' }, s: k(t, 23.3, .8) * (.5 + .7 * e) + .06 * Math.sin(t * 12) * e, o: 1 }) }
    if (t < T0 - 2.4 || t >= 39.3) return
    // the dot becomes the sun
    const ds = spring(t, 23.42, 2.2, .45) * (.55 + .45 * k(t, 23.9, 1.3, E.in3)) * (1 + .035 * Math.sin(t * 30) * k(t, 24.3, .9, E.in2)), op = k(t, T0, .62, E.out3), go = k(t, T0 + .02, .72, E.io3)
    const sx = 1716, sy = 172
    const d = $(dot, '.d'); set(d, { at: { cx: lerp(960, sx, go), cy: lerp(600, sy, go) - 160 * Math.sin(Math.PI * go), r: (60 * ds).toFixed(2), visibility: t < T0 + .74 ? 'visible' : 'hidden' } })
    set($(dot, '.rg'), { at: { r: (op * 1500).toFixed(1), 'stroke-width': 16, visibility: op > 0 && op < 1 ? 'visible' : 'hidden' } }); if (t < T0 - .02) return
    set(s, { css: { 'clip-path': op >= 1 ? 'none' : `circle(${(op * 1500).toFixed(1)}px at 960px 600px)` } })
    // day scene -> phone
    const z = k(t, Z0, Z1, E.io4), ui = k(t, Z0 + .25, Z1 + .05, E.io4), dive = k(t, 37.98, .9, E.io3)
    const X = lerp(HERO.x, PH.x, z), Y = lerp(HERO.y, PH.y, z), SC = Math.exp(lerp(Math.log(HERO.s), Math.log(PH.s), z)) * (1 + .03 * (1 - z) * k(t, T0, 2.2, E.lin))
    dev.place(X - dive * 160, Y - dive * 40, SC * (1 + dive * .16), { f: z, o: 1 - k(t, 38.25, .4) })
    const slide = k(t, P0, .5, E.io3); set(home.s, { x: -slide * 130, css: { filter: slide > 0 ? `brightness(${1 - .25 * slide})` : 'none' } }); show(home.s, slide < 1); set(plan.s, { x: (1 - slide) * 402 }); show(plan.s, slide > 0)
    if (slide < 1) {
      const ld = [0, .04, .02, .32, .38, .36, .42, .47, .46, .52, .3, .42, .5], j = t - (T0 + .12), JT = .62, up = j < 0 ? -190 : j < JT ? -190 + 190 * E.out2(clamp(j / (JT * .72))) + (j > JT * .3 ? 90 * Math.sin(Math.PI * clamp((j - JT * .3) / (JT * .7))) : 0) : 0
      const sqz = j > JT ? .34 * Math.exp(-(j - JT) * 9) * Math.cos((j - JT) * 22) : 0, wave1 = keys(t, [[T0 + .8, 0], [T0 + 1.0, 1], [27.0, 1], [27.5, 0]])
      const words = toks.filter(w => t >= w[1] - .03).map(w => w[0]).join(' ').replace('Kilometer', 'km'), ls = k(t, TAP + .06, .4, E.out4)
      home.draw(t, { f: z, ui, land: i => spring(t, T0 + .06 + ld[i], 1.9, .55), rise: i => spring(t, T0 + .1 + i * .042, 1.75, .56), sunPos: t < T0 + .74 ? [0, -900, 1] : [lerp(126.6, 0, z), lerp(-96.6, 0, z), 1 + .03 * Math.sin(t * 2)],
        pose: { up: up, sq: sqz, mouth: wave1 > .3 || (t > 28 && t < 29.6) ? 'open' : 'smile', aL: wave1 * (26 + 24 * Math.sin(t * 15)), aR: wave1 * -5, lean: Math.sin(t * 2.2) * 1.6 + wave1 * Math.sin(t * 7.5) * 2, blink: blinkAt(t), look: t > 30 && t < 35.8 ? [0, 6] : [0, 0], bob: Math.sin(t * 3.4) * 1.4 },
        listen: ls, words, level: lvl(t), tap: pulse(t, TAP - .1, .3) })
    }
    const kp = spring(t, T0 + .82, 2, .55); set(kick, { pre: 'translate(-50%,-50%) ', x: 960, y: 150 - z * 200, s: kp, o: kp > .01 ? 1 - k(t, Z0, .3) : 0 })
    // finger tap on the mic
    const mx = PH.x + (18 + 2 + 14 + 334 - 4 - 21) * PH.s, my = PH.y + (306 + 2 + 72 + 26) * PH.s, fi = k(t, TAP - .55, .5), fo = k(t, TAP + .2, .3)
    set(finger, { x: mx - 70 + (1 - fi) * 260, y: my - 70 + (1 - fi) * 330, o: fi * (1 - fo) }); const pr = pulse(t, TAP - .12, .3); set($(finger, '.a'), { at: { r: 30 - 7 * pr } }); set($(finger, '.b'), { at: { r: 30 + 44 * k(t, TAP, .45), opacity: t > TAP ? 1 - k(t, TAP, .45) : 0 } })
    h1.draw(t, TAP - .12)
    // spoken request, then the parts Wanderful understood
    const up2 = k(t, P0 + .1, .5, E.io3), qo = t > 30 ? 1 : 0; show(Q, qo && t < 37.2)
    if (qo) { spans.forEach((o, i) => { const a = spring(t, tm[i] - .04, 2.3, .6); set(o.q, { y: (1 - a) * 40, s: .9 + .1 * a, o: k(t, tm[i] - .04, .1, E.lin) }); if (o.hl) set(o.hl, { sx: k(t, 35.45 + key[i] * .09, .28) }) }); set(Q, { y: up2 * -120, o: 1 - k(t, P0 + .12, .22, E.lin) }) }
    const wo = k(t, 30.05, .3) * (1 - k(t, 35.5, .3)); show(wave, wo > 0); if (wo > 0) bars.forEach((b, i) => { const a = lvl(t - Math.abs(i - NB / 2) * .012), h = 10 + 92 * a * (.35 + .65 * Math.abs(Math.sin(i * 1.7 + t * 9))) * (1 - Math.abs(i - NB / 2) / NB * 1.1); set(b, { at: { height: (h * wo).toFixed(1), y: (842 - h * wo / 2).toFixed(1) } }) })
    h2.draw(t, 37.85)
    const from = x([1, 2, 4, 6], [1, 3, 4, 6]).map(i => { const o = spans[i].q; return [800 + o.offsetLeft, 270 + o.offsetTop - 60] })
    chips.forEach((c, i) => { const a = P0 + .12 + i * .06, f = k(t, a, .55, E.io3), ex = k(t, 37.9 + i * .03, .35, E.in3), tx = 800 + (i % 2) * 520, ty = 420 + Math.floor(i / 2) * 240, p = spring(t, a + .3, 2.2, .4)
      set(c, { x: lerp(from[i][0], tx, f), y: lerp(from[i][1], ty, f) + ex * 60, s: lerp(.62, 1, f) + .03 * (p - 1) * (f >= 1 ? 1 : 0), o: k(t, a, .12) * (1 - ex) }) })
    if (slide > 0) plan.draw(t, [36.55, 37.15, 99, 99])
  }
}
