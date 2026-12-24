import { C, E, k, keys, spring, pulse, lerp, clamp, el, svg, $, $$, set, show, typo, icon, blinkAt, walk, buddy, treeSVG, drawn, polyline, pathD } from './lib.js'
import { hill } from './s2.js'

const FAR = `<path d="M-60 1000 210 640 400 830 660 500 900 790 1090 630 1340 850 1590 560 1800 800 1990 690V1120H-60Z" fill="#a6d3bd" stroke="#1f2b25" stroke-width="6.5" stroke-linejoin="round"/><path d="m660 500-54 64 36-10 25 27 28-33 32 13Z" fill="#fff" stroke="#1f2b25" stroke-width="5.5" stroke-linejoin="round"/><path d="m1590 560-46 56 33-9 23 24 25-29 28 12Z" fill="#fff" stroke="#1f2b25" stroke-width="5.5" stroke-linejoin="round"/>`

export function scene10(root, D) {
  const { V, de, x, say } = D, I = D.icons
  const s = el(`<div class="scene" style="background:${C.cream}"><svg class="full" viewBox="0 0 1920 1080"><path d="${D.contours}" fill="none" stroke="#1f2b25" stroke-opacity=".06" stroke-width="2"/><g class="far" opacity=".9">${FAR}</g><g class="gr"><path d="M-60 960Q960 820 1980 960V1200H-60Z" fill="#5c9e7b" stroke="#1f2b25" stroke-width="7"/>${treeSVG(60, 812, 1.8)}${treeSVG(1740, 806, 1.9)}${treeSVG(1826, 838, 1.4)}<g class="bud"></g></g></svg></div>`, root)
  const wipe = hill(s, root), bd = buddy($(s, '.bud'))
  const h1 = typo(s, x('And when\nWanderful can’t\nconfirm something?', 'Und wenn Wanderful\netwas nicht\nbestätigen kann?'), { style: `left:110px;top:140px;font-size:${x(88, 78)}px`, times: de ? say('Und wenn Wanderful etwas nicht bestätigen kann?', 60.4) : [V('And', 1), V('when'), V('Wanderful', 1), V('can\'t'), V('confirm'), V('something,')] })
  const h2 = typo(s, x('It *says* *so.*', 'Dann *sagt*\n*es* *das.*'), { style: `left:110px;top:${x(190, 130)}px;font-size:${x(166, 156)}px`, times: de ? say('Dann sagt es das.', 62.9) : [V('it', 5), V('says', 1), V('so.', 2)] })
  const row = (ic, a, b) => `<div style="display:flex;gap:24px;align-items:center;padding:24px 0;border-top:3px solid #e6ece8"><div style="width:76px;height:76px;flex:none;border-radius:50%;background:${C.cream};border:4px solid ${C.ink};display:grid;place-items:center">${ic}</div><div><div style="font-size:36px;font-weight:900;letter-spacing:-.01em">${a}</div>${b}</div></div>`
  const q = '<svg width="40" height="40" viewBox="0 0 24 24"><path d="M8.6 9a3.5 3.5 0 1 1 5 3.2c-1.1.6-1.6 1.2-1.6 2.5" fill="none" stroke="#1f2b25" stroke-width="2.8" stroke-linecap="round"/><circle cx="12" cy="18.6" r="1.8" fill="#1f2b25"/></svg>'
  const card = el(`<div class="stk" style="left:1000px;top:112px;width:810px;border-radius:44px;padding:30px 42px 34px;transform-origin:50% 100%"><div style="display:flex;align-items:center;gap:20px;font-size:50px;font-weight:900;letter-spacing:-.02em;margin-bottom:22px">${icon(I, 'shield', 58)}${x('What to check', 'Was du prüfen solltest')}</div>
    ${row(q, x('Quiet paths', 'Ruhige Wege'), `<span class="chip" style="position:relative;display:inline-block;margin-top:8px;font-size:29px;font-weight:900;color:#7a5a26;background:#fbf3e0;border:3.5px dashed #c9a25a;border-radius:99px;padding:5px 24px 8px">${x('Requested · not verified', 'Angefragt · nicht bestätigt')}</span>`)}
    ${row(q, x('Trail conditions', 'Wegzustand'), `<div style="font-size:29px;font-weight:700;color:#56645c;margin-top:3px">${x('Current trail conditions weren’t available.', 'Aktuelle Wegbedingungen waren nicht verfügbar.')}</div>`)}
    <div style="border-top:3px solid #e6ece8;padding-top:20px;font-size:25.5px;line-height:1.35;font-weight:700;color:#56645c">${x('Missing information is kept visible instead of being treated as a positive route claim.', 'Fehlende Informationen bleiben sichtbar und werden nicht als positive Aussage über die Route behandelt.')}</div>
    <svg class="abs mk" style="left:${x(112, 102)}px;top:184px" width="${x(440, 500)}" height="120" viewBox="0 0 440 120" preserveAspectRatio="none"><path pathLength="1" d="M60 28C140 2 330 0 398 34 446 62 380 104 220 108 90 111 14 92 22 58 28 34 96 16 214 14" fill="none" stroke="${C.orange}" stroke-width="9" stroke-linecap="round"/></svg></div>`, s)
  const h3 = typo(s, x('Because out there,', 'Denn draußen ist'), { cls: 'ctr', style: `top:104px;font-size:96px;color:${C.ink2}`, times: de ? say('Denn draußen ist', 64) : [V('Because'), V('out', 1), V('there,')] })
  const h4 = typo(s, x('*honest* beats perfect.', '*ehrlich* besser als perfekt.'), { cls: 'ctr', style: `top:${x(222, 236)}px;font-size:${x(166, 128)}px`, times: de ? say('ehrlich besser als perfekt.', 65) : [V('honest'), V('beats'), V('perfect.', 1)] })
  const facts = [['map', x('Mapped OpenStreetMap paths', 'Kartierte OpenStreetMap-Wege')], ['ascent', x('Stats from the mapped route', 'Berechnete Routenwerte')], ['shield', x('Sources you can open', 'Quellen zum Nachlesen')]].map(([i, l]) => el(`<div class="pill" style="font-size:34px;padding:11px 30px 14px 20px">${icon(I, i, 46)}${l}</div>`, s))
  let wd = null
  return t => {
    show(s, t > 59.7 && t < 68.9); if (t <= 59.7 || t >= 68.9) return
    wipe(t, 59.75, .8); wd ??= facts.map(n => n.offsetWidth)
    const SW = V('Because') - .12, out = k(t, SW - .05, .5, E.io3)
    h1.draw(t, V('it', 5) - x(.3, .1), { fast: de }); h2.draw(t, SW - x(.22, .06), { hlDelay: 0, fast: de }); h3.draw(t, 70); h4.draw(t, 70)
    const cp = spring(t, 60.95, 1.7, .62); set(card, { y: (1 - cp) * 1120 + out * -900, r: 1.2 * cp - out * 5 })
    drawn($(card, '.mk path'), k(t, V('says', 1) - .05, .55, E.io2))
    const cam = k(t, SW, 1.6, E.io3); set($(s, '.far'), { at: { transform: `translate(${-(t - 59.7) * 5} ${lerp(130, 112, cam)})` } })
    const bx = lerp(470, 960, k(t, SW + .1, 1.35, E.io2)), wk = t > SW + .1 && t < SW + 1.45, by = 957 - 4 * 136 * 0 - 68 * (1 - ((bx - 960) / 1020) ** 2)
    const shr = t > V('confirm') && t < V('it', 5) ? 1 : 0, sh = k(t, V('confirm'), .3) * (1 - k(t, V('it', 5), .3))
    bd.pose({ x: bx, y: by, s: lerp(1.75, 1.28, k(t, SW + .1, 1.35, E.io2)), ...(wk ? walk((t - SW) * 14) : { aL: 26 * sh + (t > 66.1 && t < 67.6 ? 28 + 22 * Math.sin(t * 15) : 0), aR: -6 * sh, lean: Math.sin(t * 2) * 1.5 - 5 * sh }), look: t < SW ? [6, -4] : [0, 0], mouth: shr ? 'flat' : t > 65.2 ? 'open' : 'smile', blink: blinkAt(t) })
    const GAP = 28, tot = wd.reduce((a, b) => a + b, 0) + GAP * 2; let fx = 960 - tot / 2
    facts.forEach((n, i) => { const p = spring(t, (D.timing.facts ?? 66.12) + i * .16, 2.2, .52); set(n, { x: fx, y: 476 + (1 - p) * 40, s: p, o: p > .01 ? 1 : 0 }); fx += wd[i] + GAP })
  }
}

export function scene11(root, D) {
  const { V, de, x, say } = D, now = D.variant === 'launch'
  const s = el(`<div class="scene" style="background:linear-gradient(#c4e8db,#e8f5ee 78%)"><svg class="full" viewBox="0 0 1920 1080">
    <g class="sun"><circle cx="1772" cy="216" r="78" fill="#ffd66b" stroke="#1f2b25" stroke-width="7"/></g><g class="c1"><path d="M0 60q0-34 40-34 12-24 47-20 34-5 45 24 25 5 25 30Z" fill="#fff" stroke="#1f2b25" stroke-width="5.5" stroke-linejoin="round" transform="translate(${x(1290, 1450)} ${x(170, 120)}) scale(1.1)"/></g>
    <g class="mt" stroke="#1f2b25" stroke-width="6.5" stroke-linejoin="round"><path d="M1130 1060 1352 742 1432 828 1610 440 1796 760 1886 664 2030 860V1120H1130Z" fill="#a6d3bd"/><path d="m1610 440-42 90 36-15 28 32 26-37 5 0Z" fill="#fff" stroke-width="5.5"/><path d="m1352 742-38 54 30-9 24 25 17-32Z" fill="#fff" stroke-width="5.5"/></g>
    <g class="gr"><path d="M-60 976Q1000 836 1980 960V1200H-60Z" fill="#5c9e7b" stroke="#1f2b25" stroke-width="7"/><path class="tr" pathLength="1" d="M-40 1022Q640 975 1180 968T1762 958" fill="none" stroke="#e9d3a6" stroke-width="34" stroke-linecap="round"/><path class="ln0" pathLength="1" d="M-40 1022Q640 975 1180 968T1762 958" fill="none" stroke="#1f2b25" stroke-width="19" stroke-linecap="round"/><path class="ln1" pathLength="1" d="M-40 1022Q640 975 1180 968T1762 958" fill="none" stroke="#ffd66b" stroke-width="10" stroke-linecap="round"/>
    <g class="t0"></g><g class="t1"></g><g class="t2"></g><g class="flag"><path d="M0 0V-120" stroke="#1f2b25" stroke-width="8" stroke-linecap="round"/><path class="fl" d="M2-118H78l-18 22 18 22H2Z" fill="#e0703f" stroke="#1f2b25" stroke-width="6" stroke-linejoin="round"/></g><g class="bud"></g></g></svg></div>`, root)
  const wipe = hill(s, root), bd = buddy($(s, '.bud')); $$(s, '.t0,.t1,.t2').forEach(n => n.innerHTML = treeSVG(-20, -76, 1))
  const ic = el(`<img class="abs" src="/assets/app-icon.svg" style="width:112px;height:112px;border-radius:26px;box-shadow:0 0 0 4px ${C.ink},0 9px 0 3px ${C.ink}">`, s)
  const wm = el(`<div class="p" style="left:256px;top:84px;font-size:74px;font-weight:900;letter-spacing:.075em">${[...'WANDERFUL'].map(c => `<span style="display:inline-block">${c}</span>`).join('')}</div>`, s), L = $$(wm, 'span')
  const h = typo(s, x('Your perfect day\noutside. *Planned*\nfor you.', 'Dein perfekter Tag\nin der Natur.\nFür dich *geplant.*'), { style: `left:112px;top:230px;font-size:${x(142, 136)}px`, times: de ? say('Dein perfekter Tag in der Natur. Für dich geplant.', 69.4) : [V('Your'), V('perfect', 2), V('day', 1), V('outside.'), V('Planned'), V('for', 2), V('you', 9)] })
  const cta = el(`<div class="pill" style="left:116px;top:710px;font-size:52px;padding:16px 44px 20px;${now ? `background:${C.sun};` : ''}transform-origin:0 50%">${now ? x('Now on iPhone', 'Jetzt im App Store') : x('Coming soon to iPhone', 'Bald im App Store')}</div>`, s)
  const url = el(`<div class="p" style="top:737px;font-size:47px;font-weight:900;letter-spacing:-.01em;color:${C.leaf}">getwanderful.app</div>`, s)
  const free = el(`<div class="p" style="left:120px;top:832px;font-size:32px;font-weight:800;color:${C.ink}">${x('The first route you open is free, including Route Guidance.', 'Deine erste Route ist kostenlos, einschließlich Routenführung.')}</div>`, s)
  const cr = el(`<div class="p" style="left:0;width:1920px;text-align:center;top:1042px;font-size:20px;font-weight:700;color:#eaf5ee">${x('App screens redrawn for this film. Example routes, review before you go. © OpenStreetMap contributors · Terrain: Austria DGM, EU-DEM, SRTM', 'App-Ansichten für diesen Film nachgezeichnet. Beispielrouten, vor dem Start prüfen. © OpenStreetMap-Mitwirkende · Gelände: DGM Österreich, EU-DEM, SRTM')}</div>`, s)
  const T0 = 67.95, HIT = 74.49; let uw
  return t => {
    show(s, t > T0); if (t <= T0) return
    wipe(t, T0 + .02, .72); const d = t - T0
    set($(s, '.mt'), { at: { transform: `translate(${-d * 2.2} ${150 * (1 - spring(t, T0 + .2, 1.3, .7))})` } }); set($(s, '.sun'), { at: { transform: `translate(0 ${230 * (1 - spring(t, T0 + .25, 1.2, .62)) - 10 * d * .3}) ` } }); set($(s, '.c1'), { at: { transform: `translate(${-d * 9} 0)` } })
    ;[[1262, 930, 1.5], [1322, 934, 1.05], [1892, 966, 1.7]].forEach(([x, y, z], i) => { const p = spring(t, T0 + .6 + i * .08, 2, .5); set($(s, '.t' + i), { at: { transform: `translate(${x} ${y}) scale(${(p * z).toFixed(3)}) rotate(${(Math.sin(t * 1.3 + i) * 1).toFixed(2)})` } }) })
    const W0 = V('Wanderful', 2) - .1, ip = spring(t, W0 - .08, 2, .5); set(ic, { x: 118, y: 86, s: ip, r: (1 - ip) * -30, o: ip > .01 ? 1 : 0 })
    L.forEach((n, i) => { const p = spring(t, W0 + i * .035, 2.2, .5); set(n, { y: (1 - p) * 90, r: (1 - p) * 12, o: k(t, W0 + i * .035, .08) }) }); h.draw(t, 99)
    const c = spring(t, 72.32, 2, .5), u = spring(t, 72.62, 2, .6), hp = 1 + .05 * pulse(t, HIT, .5); uw ??= cta.offsetWidth; set(cta, { s: c * hp, o: c > .01 ? 1 : 0 }); set(url, { x: 116 + uw + 44, y: (1 - u) * 40, o: k(t, 72.6, .2) }); set(free, { y: (1 - k(t, 73.1, .5)) * 26, o: k(t, 73.1, .3) }); set(cr, { o: k(t, 73.4, .5) })
    // the line reaches the flag on the last note
    const f = keys(t, [[70.2, 0], [HIT - .05, 1, E.io2]]); drawn($(s, '.ln0'), f); drawn($(s, '.ln1'), f)
    const fp = spring(t, HIT - .06, 2.2, .4); set($(s, '.flag'), { at: { transform: `translate(1762 958) scale(${(fp * 1.25).toFixed(3)})`, visibility: fp > .01 ? 'visible' : 'hidden' } }); set($(s, '.fl'), { at: { transform: `skewY(${(Math.sin(t * 6) * 3).toFixed(2)})` } })
    const J = T0 + .75, j = t - J, up = j < 0 ? -420 : j < .6 ? -420 * (1 - E.out2(clamp(j / .4))) + (j > .2 ? 130 * Math.sin(Math.PI * clamp((j - .2) / .4)) : 0) : t > HIT && t < HIT + .62 ? 120 * Math.sin(Math.PI * (t - HIT) / .62) : 0
    const wv = clamp(keys(t, [[69.3, 0], [69.6, 1], [71.4, 1], [71.8, 0], [72.7, 0], [73, 1], [77.6, 1]])), sq = (j > .6 && j < 1.4 ? .3 * Math.exp(-(j - .6) * 9) * Math.cos((j - .6) * 22) : 0) + (t > HIT + .62 ? .3 * Math.exp(-(t - HIT - .62) * 9) * Math.cos((t - HIT - .62) * 22) : 0)
    set($(s, '.bud'), { at: { 'clip-path': 'none' } }); bd.pose({ x: 1540, y: 976, s: 1.95, up, sq, mouth: wv > .4 ? 'open' : 'smile', happy: t > HIT + .05 && t < HIT + 1.5, aL: wv * (26 + 24 * Math.sin(t * 14)), aR: t > HIT && t < HIT + .8 ? -18 : 0, lean: Math.sin(t * 2.1) * 1.6, blink: blinkAt(t), bob: Math.sin(t * 3.2) * 1.4 })
  }
}
