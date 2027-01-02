import { C, E, k, keys, spring, pulse, lerp, clamp, rand, el, svg, $, $$, set, show, typo, treeSVG, pathD, polyline, drawn } from './lib.js'

// A hill rises from the bottom of the frame and carries the next scene with it.
export function hill(scene, parent, stroke = C.ink) {
  const edge = el(`<svg class="full" viewBox="0 0 1920 1080" style="pointer-events:none"><ellipse cx="960" rx="2300" ry="1400" fill="none" stroke="${stroke}" stroke-width="14"/></svg>`, parent)
  return (t, at, d = .75) => { const f = k(t, at, d, E.io3), cy = lerp(2510, 1225, f)
    set(scene, { css: { 'clip-path': f >= 1 ? 'none' : `ellipse(2300px 1400px at 960px ${cy.toFixed(1)}px)` } }); set(edge.firstElementChild, { at: { cy: cy.toFixed(1) } }); show(edge, f > 0 && f < 1); return f }
}

export function scene2(root, D) {
  const { V, de, x, say, num } = D, m = x(D.maps.edale, D.maps.schandau), KM = x(15.4, 19.4)
  const s = el(`<div class="scene" style="background:${C.cream}"><svg class="full" viewBox="0 0 1920 1080"><path d="${D.contours}" fill="none" stroke="#1f2b25" stroke-opacity=".06" stroke-width="2"/></svg></div>`, root)
  const wipe = hill(s, root)
  const h1 = typo(s, x('So you ask an AI chatbot.', 'Also fragst du einen KI-Chatbot.'), { cls: 'ctr', style: 'top:70px;font-size:96px', times: de ? say('Also fragst du einen KI-Chatbot.', 8.9) : [V('So'), V('you', 2), V('ask'), V('an'), V('AI'), V('chatbot.')] })
  const prompt = x('Plan me a circular walk from Edale railway station, about 12 km long with no more than 450 m of ascent …', 'Plane mir eine Rundwanderung ab dem Bahnhof Bad Schandau, etwa 12 km lang und mit höchstens 400 Höhenmetern im Aufstieg …')
  const chat = el(`<div class="chat"><div class="top"><i><svg width="24" height="24" viewBox="0 0 24 24"><circle cx="7" cy="12" r="2" fill="#fff"/><circle cx="12" cy="12" r="2" fill="#fff"/><circle cx="17" cy="12" r="2" fill="#fff"/></svg></i>${x('AI chatbot', 'KI-Chatbot')}</div>
    <div class="bub q"${x('', ' style="width:800px"')}><span class="tx"></span><span class="gh" style="visibility:hidden"></span></div>
    <div class="bub a"><div class="dots" style="position:absolute;left:30px;top:26px;display:flex;gap:12px">${'<i style="width:18px;height:18px;border-radius:50%;background:#9db0a5"></i>'.repeat(3)}</div><div class="body">${x('Loop via Grindslow Knoll, Edale Cross, Jacob’s Ladder and Upper Booth:', 'Rundwanderung: Bad Schandau – Kirnitzschtal – Lichtenhainer Wasserfall – Ostrauer Scheibe')}<div class="chips"><span>${x('about 12 km', 'ca. 12 km')}</span><span>${x('about 440 m of ascent', 'ca. 300–350 Hm')}</span></div></div></div></div>`, s)
  const tx = $(chat, '.tx'), gh = $(chat, '.gh'), ans = $(chat, '.bub.a'), chips = $$(chat, '.chips span')
  const perf = el(`<div class="pill" style="font-size:54px;padding:16px 42px 20px;background:${C.sun};left:1240px;top:752px;transform-origin:20% 0">${x('Sounds perfect!', 'Klingt perfekt!')} <svg width="58" height="58" viewBox="0 0 24 24"><path d="M7 11v9H4v-9Zm0 0 4-7.5c1.6 0 2.4 1 2.1 2.6L12.6 9H18c1.5 0 2.4 1.2 2 2.6l-1.7 6.6c-.3 1.1-1.1 1.8-2.3 1.8H7" fill="#fff" stroke="#1f2b25" stroke-width="1.8" stroke-linejoin="round"/></svg></div>`, s)
  const src1 = el(`<div class="foot ctr" style="top:986px;font-size:25px">${x('Real prompt and answer from our December 2026 test, shortened.', 'Echte Anfrage und Antwort aus unserem Test vom Dezember 2026, gekürzt.')}</div>`, s)
  // map
  const route = polyline(m.paths[0]), f12 = 12 / KM
  const card = el(`<div class="mapcard"><img src="/assets/${x('edale', 'schandau')}.jpg"><svg class="abs" width="1180" height="900" viewBox="0 0 1180 900" fill="none" stroke-linecap="round" stroke-linejoin="round">
    ${m.labels.map(l => `<g transform="translate(${l.x} ${l.y})">${l.k === 'peak' ? `<path d="M0 -26 9 -12H-9Z" fill="#8a7358"/>` : ''}<text class="lab" font-size="${l.k === 'peak' ? 21 : 26}" y="6">${l.t}</text></g>`).join('')}
    <path class="o" pathLength="1" d="${pathD(route.p)}" stroke="#fff" stroke-width="17"/><path class="g" pathLength="1" d="${pathD(route.p)}" stroke="${C.leaf}" stroke-width="9.5"/><path class="r" pathLength="1" d="${pathD(route.p)}" stroke="${C.orange}" stroke-width="9.5"/>
    <g class="home"><circle r="25" fill="#fff" stroke="#1f2b25" stroke-width="5"/><path d="M-12 1 0 -11 12 1M-8 -1V10H8V-1" stroke="#1f2b25" stroke-width="4.5"/></g>
    <g class="tip"><circle r="17" fill="#fff" stroke="#1f2b25" stroke-width="6"/></g></svg>
    <span style="position:absolute;left:18px;bottom:14px;font-size:17px;font-weight:700;color:#4d5a52;background:rgba(255,255,255,.75);padding:3px 9px;border-radius:8px">© ${x('OpenStreetMap contributors', 'OpenStreetMap-Mitwirkende')}</span></div>`, s)
  const tip = $(card, '.tip'), home = $(card, '.home'), P0 = route.at(0), P12 = route.at(f12)
  const M = { x: 762, y: 122, s: .93 } // map placement
  const frame = el(`<div class="abs" style="border:5px solid ${C.ink};box-shadow:0 14px 0 ${C.ink};border-radius:44px;transform-origin:0 0"></div>`, s); s.insertBefore(frame, card)
  const b12 = el(`<div class="pill num" style="font-size:38px;padding:9px 26px 12px;transform-origin:70% 0">${x('12 km. Still 3.4 km to go.', '12 km. Noch 7,4 km.')}</div>`, s)
  const bub = el(`<div class="pill num" style="font-size:44px;padding:8px 26px 12px;transform-origin:50% 100%">${num(0)} km</div>`, s)
  const h2 = typo(s, x('Then you put it\non a *real* *map.*', 'Dann schaust du auf\neine *echte* *Karte.*'), { style: `left:92px;top:92px;font-size:${x(74, 66)}px`, times: de ? say('Dann schaust du auf eine echte Karte.', 14.3) : [V('Then'), V('you', 3), V('put'), V('it', 1), V('on'), V('a', 0), V('real'), V('map.')] })
  const said = el(`<div class="abs" style="left:92px;top:690px;width:640px"><div class="num" style="font-weight:900;font-size:196px;letter-spacing:-.04em;line-height:1;color:${C.orange};white-space:nowrap"><span class="v">${num(12)}</span><span style="font-size:90px;letter-spacing:-.02em"> km</span></div><div class="cl" style="font-weight:800;font-size:37px;margin-top:14px;white-space:nowrap">${x('and 564 m of climb. Limit: 450 m.', 'und 610 Höhenmeter. Limit: 400.')}</div></div>`, s)
  // the 24
  const checks = D.maps.checks, me = Math.max(0, checks.findIndex(c => c.id.includes(x('edale', 'schandau-loop')) && c.id.endsWith('.claude'))), S = 186, G = 20, X0 = 146, Y0 = 322
  const grid = el('<div class="abs"></div>', s)
  const tiles = checks.map((c, i) => { const b = [Math.min(...c.line.map(p => p[0])), Math.max(...c.line.map(p => p[0])), Math.min(...c.line.map(p => p[1])), Math.max(...c.line.map(p => p[1]))], sc = 118 / Math.max(b[1] - b[0], b[3] - b[2])
    const d = pathD(c.line.map(([x, y]) => [89 + (x - (b[0] + b[1]) / 2) * sc, 89 + (y - (b[2] + b[3]) / 2) * sc]))
    const n = el(`<div class="tile"><svg viewBox="0 0 178 178" fill="none"><path pathLength="1" d="${d}" stroke="${C.leaf}" stroke-width="7" stroke-linecap="round" stroke-linejoin="round"/></svg><svg class="x" viewBox="0 0 178 178" style="overflow:visible"><circle cx="164" cy="14" r="27" fill="#fff" stroke="#1f2b25" stroke-width="4"/><path d="M154 4l20 20M174 4l-20 20" stroke="${C.orange}" stroke-width="8" stroke-linecap="round"/></svg></div>`, grid)
    return { n, p: $(n, 'path'), x: $(n, '.x'), c: i % 8, r: Math.floor(i / 8), miss: c.verdict === 'misses', i } })
  const misses = tiles.filter(q => q.miss)
  const h3 = typo(s, x('We checked *24* AI hikes.', 'Wir haben *24* KI-Touren geprüft.'), { cls: 'ctr', style: `top:${x(112, 124)}px;font-size:${x(132, 104)}px`, times: de ? say('Wir haben 24 KI-Touren geprüft.', 18.2) : [V('We'), V('checked'), V('24'), V('AI', 1), V('hikes')] })
  const h4 = typo(s, x('*6* missed the request.', '*6* verfehlten den Wunsch.'), { cls: 'ctr', style: `top:${x(112, 118)}px;font-size:${x(132, 118)}px`, times: de ? say('6 verfehlten den Wunsch.', 21.1) : [V('6'), V('missed'), V('the', 0), V('request.')] })
  $$(h4.root, '.u').forEach(n => { n.style.background = C.orange });
  const foot = el(`<div class="foot ctr" style="top:968px;font-size:25px">${x('24 answers from two AI assistants, recalculated on OpenStreetMap paths, December 2026. 5 more fit but stated a wrong figure.<br>A small sample, not a ranking. Method: getwanderful.app/guides/check-ai-hiking-route', '24 Antworten von zwei KI-Assistenten, auf OpenStreetMap-Wegen nachgerechnet, Dezember 2026. 5 weitere passten, nannten aber eine falsche Angabe.<br>Kleine Stichprobe, keine Rangliste. Methode: getwanderful.app/ratgeber/ki-wanderroute-pruefen')}</div>`, s)
  const T2 = V('Then') - .1, T3 = V('We') - .2, T4 = 22.72
  return t => {
    show(s, t > 8.4 && t < 24); if (t <= 8.4 || t >= 24) return
    wipe(t, 8.5, .8); h1.draw(t, T2 - .38)
    // chat
    const nCh = Math.floor(k(t, 9.3, 1.1, E.lin) * prompt.length), out = k(t, T2, .75, E.io4), gone = k(t, T3 - .1, .5, E.in3), cs = spring(t, 8.95, 1.7, .62)
    set(tx, { text: prompt.slice(0, nCh) }); set(gh, { text: prompt.slice(nCh) })
    set(chat, { x: lerp(460, 92, out) - gone * 900, y: lerp(222, 288, out) + (1 - cs) * 700, s: lerp(1, .6, out) })
    const a0 = 10.55, aIn = k(t, a0, .35), body = k(t, 11.15, .25); set(ans, { o: aIn, y: (1 - aIn) * 30 }); set($(ans, '.dots'), { o: aIn * (1 - body) }); $$(ans, '.dots i').forEach((n, i) => set(n, { y: -8 * Math.max(0, Math.sin(t * 9 - i * .8)) }))
    set($(ans, '.body'), { o: body }); chips.forEach((n, i) => { const p = spring(t, [V('12') - .08, V('says') - .05][i], 2.4, .5); set(n, { s: p, o: p > .01 ? 1 : 0 }) })
    const ps = spring(t, V('Sounds') - .04, 2.4, .45); set(perf, { s: ps, r: -5, o: ps > .01 ? 1 - k(t, T2 - .05, .2) : 0, y: -40 * out }); set(src1, { o: k(t, 9.6, .5) * (1 - k(t, T2, .25)) })
    // map card, then it becomes one tile of the grid
    const inn = spring(t, T2 + .05, 1.35, .72), z = k(t, T3 - .1, .85, E.io4)
    const tx0 = X0 + tiles[me].c * (S + G), ty0 = Y0 + tiles[me].r * (S + G), sc = lerp(M.s, S / 1180, z), hgt = lerp(900, 1180, z), x = lerp(M.x, tx0, z) + (1 - inn) * 1300, y = lerp(M.y, ty0, z)
    set(card, { x, y, s: sc, o: 1 - k(t, T3 + .5, .22) }); set(frame, { x: x - 5, y: y - 5, o: 1 - k(t, T3 + .5, .22), css: { width: 1180 * sc + 10 + 'px', height: 900 * sc + 10 + 'px', 'border-radius': 44 * sc + 5 + 'px' } }); show(card, t > T2); show(frame, t > T2)
    const km = keys(t, [[15.0, 0], [16.3, 12, E.io2], [16.62, 12], [17.62, KM, E.io2]]), f = km / KM, tp = route.at(f)
    drawn($(card, '.o'), f); drawn($(card, '.g'), Math.min(f, f12)); set($(card, '.r'), { at: { 'stroke-dasharray': `${Math.max(0, f - f12).toFixed(4)} 2`, 'stroke-dashoffset': (-f12).toFixed(4), visibility: f > f12 ? 'visible' : 'hidden' } })
    set(tip, { at: { transform: `translate(${tp[0]} ${tp[1]})`, visibility: f > 0 ? 'visible' : 'hidden' } }); const hs = spring(t, 14.95, 2.4, .5); set(home, { at: { transform: `translate(${P0[0]} ${P0[1]}) scale(${hs})` } })
    const px = q => [x + q[0] * sc, y + q[1] * sc], [bx, by] = px(tp), over = f > f12 + .002, bs = spring(t, 15.0, 2.4, .55)
    set(bub, { pre: 'translate(-50%,-100%) ', x: clamp(bx, 850, 1780), y: by - 26, s: bs, o: bs > .01 ? 1 - z * 4 : 0, text: num(km) + ' km', css: { background: over ? C.orange : '#fff', color: over ? '#fff' : C.ink } })
    const q12 = px(P12), s12 = spring(t, 16.32, 2.4, .5); set(b12, { x: q12[0] - 330, y: q12[1] + 44, s: s12, o: s12 > .01 ? 1 - z * 4 : 0 })
    h2.draw(t, T3 - .16, { fast: true }); const sv = spring(t, 16.66, 2, .6), sx = k(t, T3 - .1, .4, E.in3); set(said, { x: -sx * 900, y: (1 - sv) * 80, o: k(t, 16.66, .15) }); set($(said, '.v'), { text: num(Math.max(12, km)) }); set($(said, '.cl'), { o: k(t, 17.35, .3), y: (1 - k(t, 17.35, .4)) * 24 })
    // grid of 24
    const gOn = t > T3 - .1; show(grid, gOn); show(h3.root, gOn); show(h4.root, gOn); show(foot, gOn)
    if (gOn) {
      h3.draw(t, V('6') - .24, { fast: true }); h4.draw(t, T4 - .05)
      tiles.forEach(q => { const o = q.i === me ? { a: T3 + .45, s: 1 } : { a: T3 + .35 + .035 * (q.c + q.r * 1.6) + rand(q.i) * .06 }, p = q.i === me ? k(t, o.a, .15) : spring(t, o.a, 2.2, .55)
        const mi = misses.indexOf(q), mt = V('6') + .1 + mi * .13, on = q.miss ? k(t, mt, .12) : 0, pop = q.miss ? spring(t, mt, 2.6, .4) : 0, dim = q.miss ? 0 : k(t, V('6') + .1, .5)
        const c = k(t, T4 + rand(q.i + 5) * .22, .62, E.in3), hx = X0 + q.c * (S + G), hy = Y0 + q.r * (S + G)
        set(q.n, { x: lerp(hx, 960 - S / 2, c), y: lerp(hy, 600 - S / 2, c), s: (q.i === me ? 1 : p) * (1 + (q.miss ? .1 * pop * (1 - c) : 0)) * (1 - c * .93), r: (q.miss ? -4 * pop : 0) + c * (rand(q.i) - .5) * 260, o: q.i === me ? p : p > .01 ? 1 : 0, css: { background: on > .5 ? C.orange : '#fff', 'z-index': q.miss ? 2 : 1 } })
        set(q.p, { at: { stroke: on > .5 ? '#fff' : dim > .01 ? `rgba(47,110,76,${1 - dim * .55})` : C.leaf } }); drawn(q.p, q.i === me ? 1 : k(t, o.a + .1, .7, E.io3)); set(q.x, { s: pop, o: pop > .01 ? 1 : 0, css: { 'transform-origin': '164px 14px' } }) })
      set(foot, { o: k(t, T3 + 1.2, .5) * (1 - k(t, T4, .2)) })
    }
    // iris: the page closes into one small dot of light
    const ir = k(t, T4 + .1, .95, E.io4); if (ir > 0) set(s, { css: { 'clip-path': `circle(${lerp(1160, 0, ir).toFixed(1)}px at 960px 600px)` } })
  }
}
