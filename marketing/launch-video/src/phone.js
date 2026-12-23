// The Wanderful iPhone screens, redrawn as vectors from the shipping SwiftUI layouts (402 x 874 pt).
import { C, E, k, keys, spring, pulse, lerp, clamp, rand, el, svg, $, $$, set, show, icon, treeSVG, buddy, pathD, polyline, drawn, blinkAt } from './lib.js'

const SB = `<svg viewBox="0 0 54 12"><g fill="currentColor"><rect x="0" y="7" width="3" height="4" rx=".8"/><rect x="4.6" y="5.2" width="3" height="5.8" rx=".8"/><rect x="9.2" y="3.4" width="3" height="7.6" rx=".8"/><rect x="13.8" y="1.4" width="3" height="9.6" rx=".8"/><path d="M27 10.4l-2.4-2.4a3.4 3.4 0 0 1 4.8 0Z"/><path d="M22.4 5.8a6.5 6.5 0 0 1 9.2 0l-1.2 1.2a4.8 4.8 0 0 0-6.8 0Z"/><rect x="36" y="2" width="14.5" height="8" rx="2.4"/><rect x="51.2" y="4.4" width="1.6" height="3.2" rx=".8"/></g></svg>`

export function device(parent) {
  const d = el(`<div class="dev"><div class="bez"></div><div class="scr"><div class="scrs"></div><div class="chrome"><div class="isl"></div><div class="sb"><span>9:41</span>${SB}</div><div class="hb"></div></div></div></div>`, parent)
  const bez = $(d, '.bez'), scr = $(d, '.scr'), chrome = $(d, '.chrome')
  return { d, scrs: $(d, '.scrs'), scr, chrome,
    // f: 0 = the screen is the whole frame, 1 = it sits in the phone
    place(x, y, s, { r = 0, f = 1, open = [-40, -160, 0, -160], o = 1 } = {}) {
      const I = open.map(v => lerp(v, 0, f)), rad = lerp(0, 55, f)
      set(d, { x, y, s, r, o }); set(scr, { css: { 'clip-path': `inset(${I.map(v => v.toFixed(2) + 'px').join(' ')} round ${rad.toFixed(1)}px)` } })
      set(bez, { css: { left: I[3] - 11 + 'px', top: I[0] - 11 + 'px', width: 402 - I[3] - I[1] + 22 + 'px', height: 874 - I[0] - I[2] + 22 + 'px', 'border-radius': rad + 11 + 'px' } })
    } }
}

const tabs = I => `<div class="tab"><div style="left:40px">${icon(I, 'saved', 25)}Saved</div><div class="plan"><i>${icon(I, 'plan', 38)}</i></div><div style="left:161px;top:46px;color:#2f6e4c">Plan</div><div style="left:283px">${icon(I, 'profile', 25)}Profile</div></div>`

export function homeScreen(dev, D) {
  const I = D.icons, W = 'WANDERFUL'
  const s = el(`<div class="scr"><div class="abs" style="left:-220px;top:-60px;width:860px;height:480px;background:linear-gradient(#c4e8db 10%,#e2f3ea 85%)"></div>
  <svg class="abs" width="402" height="874" viewBox="0 0 402 874"><defs><linearGradient id="vg" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#5c9e7b"/><stop offset=".35" stop-color="#2c6849"/><stop offset="1" stop-color="#2c6849"/></linearGradient></defs>
    <g transform="translate(0 -5) scale(1.031)" stroke-linejoin="round">
      <g class="cl1"><path d="M215 122q0-14 16-14 5-10 19-8 14-2 18 10 10 2 10 12Z" fill="#fff" stroke="#1f2b25" stroke-width="1.8"/></g><g class="cl2"><path d="M215 122q0-14 16-14 5-10 19-8 14-2 18 10 10 2 10 12Z" fill="#fff" stroke="#1f2b25" stroke-width="1.8" transform="translate(-318 -18) scale(1.15)"/></g><g class="cl3"><path d="M215 122q0-14 16-14 5-10 19-8 14-2 18 10 10 2 10 12Z" fill="#fff" stroke="#1f2b25" stroke-width="1.8" transform="translate(230 8) scale(.9)"/></g>
      <g class="sun"><circle cx="336" cy="140" r="22" fill="#ffd66b" stroke="#1f2b25" stroke-width="2"/></g></g>
    <g class="let" font-family="Nunito" font-weight="900" text-anchor="middle"></g>
    <g transform="translate(0 -5) scale(1.031)" stroke-linejoin="round" stroke="#1f2b25" stroke-width="2">
      <g class="m0"><path d="M-280 340 -176 212 -132 252 -72 176 -6 262 60 340Z" fill="#b9dfcd"/><path d="m-72 176-12 15 10-3 8 8 8-10Z" fill="#fff" stroke-width="1.8"/><path d="M350 340 408 228 462 172 520 236 566 204 680 340Z" fill="#b9dfcd"/><path d="m462 172-13 13 11-2 7 8 8-9Z" fill="#fff" stroke-width="1.8"/></g>
      <g class="m1"><path d="M-46 311 70 172l50 52 70-82 80 88 50-44 116 107v40H-46Z" fill="#a6d3bd"/><path d="m190 142-18 22 12-4 8 10 10-12 10 8Z" fill="#fff" stroke-width="1.8"/><path d="m70 172-12 15 10-3 8 8 8-10Z" fill="#fff" stroke-width="1.8"/></g>
      <g class="t0">${treeSVG(0, 0, 1)}</g><g class="t1">${treeSVG(0, 0, 1)}</g><g class="t2">${treeSVG(0, 0, 1)}</g><g class="t3">${treeSVG(0, 0, 1)}</g><g class="t4">${treeSVG(0, 0, 1)}</g><g class="t5">${treeSVG(0, 0, 1)}</g><g class="t6">${treeSVG(0, 0, 1)}</g>
      <g class="gd"><path d="M-300 332Q195 232 690 332V930H-300Z" fill="url(#vg)"/><path d="M40 340q90-36 230-44" stroke="#e9d3a6" stroke-width="14" fill="none" stroke-linecap="round"/></g></g>
    <g class="bud"></g></svg>
  <div class="p hic" style="left:23px;top:67px">${icon(I, 'plan', 25)}</div>
  <div class="hcard"><div class="p" style="left:14px;top:12px;font-size:21px;font-weight:900;letter-spacing:-.01em">Hi! Where should we go?</div><div class="p" style="left:14px;top:41px;font-size:15.5px;font-weight:600;color:#56645c">Just say it like you’d tell a friend.</div>
    <div class="fld"><span class="ph">e.g. 15 km loop around Ilsenburg</span><span class="tr"></span><div class="rg abs" style="left:285px;top:3px;width:42px;height:42px"></div><div class="mic">${icon(I, 'mic', 25)}</div></div>
    <div class="low abs" style="width:362px"><div class="sub" style="left:14px;top:134px;width:334px;height:56px"><div class="p" style="left:10px;top:8px;width:40px;height:40px;border-radius:50%;background:#ffd66b;border:2px solid #1f2b25;display:grid;place-items:center"><svg width="19" height="19" viewBox="0 0 24 24"><path d="M21 3 3.5 10.6l7.3 2.6 2.6 7.3Z" fill="#1f2b25"/></svg></div><div class="p" style="left:62px;top:7px;font-size:16px;font-weight:900">Start from here</div><div class="p" style="left:62px;top:29px;font-size:13px;font-weight:600;color:#56645c">Loops from your location</div><svg class="p" style="right:12px;top:19px" width="18" height="18" viewBox="0 0 24 24"><path d="m9 5 7 7-7 7" fill="none" stroke="#1f2b25" stroke-width="3" stroke-linecap="round" stroke-linejoin="round"/></svg></div>
      ${[['loop', 'Loop'], ['pointToPoint', 'A to B'], ['calendar', 'Multi-day']].map(([i, l], n) => `<div class="sub" style="left:${14 + n * 114}px;top:200px;width:106px;height:58px;text-align:center;font-size:13.5px;font-weight:800;padding-top:7px">${icon(I, i, 24, 'style="margin:0 auto 1px"')}${l}</div>`).join('')}
      <div class="p" style="left:16px;top:266px;font-size:12.2px;font-weight:600;color:#56645c">Without a choice, Wanderful reads it from your words.</div>
      <div class="p" style="left:16px;top:295px;display:flex;gap:10px;font-size:15.5px;font-weight:800;align-items:center">${icon(I, 'calendar', 22)}Plan for a date</div><div class="p" style="right:16px;top:293px;width:58px;height:28px;border-radius:14px;background:#c4cbc7;border:2px solid #b6bfba"><i class="abs" style="left:1px;top:1px;width:32px;height:22px;border-radius:12px;background:#fff"></i></div></div></div>
  <div class="und abs" style="top:0;width:402px;color:#fff"><div class="p" style="left:24px;top:658px;display:flex;gap:10px;align-items:center;font-size:13.5px;font-weight:700">${icon(I, 'shield', 20)}Real routes on mapped paths · review before you go</div><div class="p" style="left:24px;top:696px;font-size:18px;font-weight:900">Try asking</div><div class="p" style="left:18px;top:730px;width:366px;height:70px;border-radius:24px;background:rgba(255,255,255,.13);border:1.5px solid rgba(255,255,255,.2);padding:14px 60px;font-size:16px;font-weight:800">15 km loop with quiet paths</div></div>
  <div class="tb abs" style="width:402px;height:874px">${tabs(I)}</div></div>`, dev.scrs)
  const g = c => $(s, c), bd = buddy(g('.bud'))
  // brand letters: measured once, then each letter is its own actor
  const cx = document.createElement('canvas').getContext('2d'); const meas = (size, ls) => { cx.font = `900 ${size}px Nunito`; let x = 0; const out = [...W].map(c => { const w = cx.measureText(c).width, m = x + w / 2; x += w + ls; return m }); return { m: out, w: x - ls } }
  const big = meas(90, -.4), small = meas(17.5, 2.1)
  const let0 = g('.let'), L = [...W].map(c => svg(`<g><text class="b" fill="#1f2b25" stroke="#1f2b25" stroke-linejoin="round">${c}</text><text class="f" stroke="#1f2b25" stroke-linejoin="round" paint-order="stroke">${c}</text></g>`, let0))
  const T = [[14, 212, .95], [46, 236, .7], [302, 224, .75], [-128, 214, 1.05], [-88, 238, .72], [452, 216, 1.0], [496, 240, .7]]
  const parts = { m0: g('.m0'), m1: g('.m1'), gd: g('.gd'), sun: g('.sun'), cl: [g('.cl1'), g('.cl2'), g('.cl3')], tr: T.map((_, i) => g('.t' + i)), hic: g('.hic'), card: g('.hcard'), fld: g('.fld'), ph: g('.ph'), trs: g('.tr'), mic: g('.mic'), rg: g('.rg'), low: g('.low'), und: g('.und'), tb: g('.tb') }
  const rings = [0, 1, 2].map(() => el('<i style="position:absolute;inset:0;border-radius:50%;border:3px solid #e0703f"></i>', parts.rg))
  return { s, bd, L, parts,
    // f: zoom into phone, up: UI card entrance, rise(i): letter entrance 0..1
    draw(t, { f = 1, ui = 1, rise = () => 1, land = () => 1, pose = {}, sunPos, listen = 0, words = '', level = 0, tap = 0 } = {}) {
      set(parts.m0, { at: { transform: `translate(0 ${(1 - land(0)) * 190})` } }); set(parts.m1, { at: { transform: `translate(0 ${(1 - land(1)) * 230})` } }); set(parts.gd, { at: { transform: `translate(0 ${(1 - land(2)) * 160})` } })
      T.forEach(([x, y, sc], i) => { const p = land(3 + i); set(parts.tr[i], { at: { transform: `translate(${x + 20 * sc} ${y + 76 * sc}) scale(${(p * sc).toFixed(3)}) rotate(${(Math.sin(t * 1.3 + i) * 1.2).toFixed(2)}) translate(-20 -76)`, visibility: p > .02 ? 'visible' : 'hidden' } }) })
      parts.cl.forEach((c, i) => set(c, { at: { transform: `translate(${(Math.sin(t * .35 + i * 2) * 7).toFixed(2)} ${(1 - land(10 + i)) * -90 - (1 - E.io3(clamp(f))) * [44, 30, 26][i]})` } }))
      set(parts.sun, { at: { transform: sunPos ? `translate(${sunPos[0]} ${sunPos[1]}) translate(336 140) scale(${sunPos[2]}) translate(-336 -140)` : '' } })
      const F = E.io3(clamp(f))
      L.forEach((n, i) => { const p = rise(i), size = lerp(90, 17.5, F), X = lerp(201 + big.m[i] - big.w / 2, 55 + small.m[i], F), Y = lerp(136, 88, F) + (1 - p) * 150, st = lerp(5.8, 0, F)
        const [b, fr] = n.children; for (const q of [b, fr]) set(q, { at: { 'font-size': size.toFixed(2), x: X.toFixed(2), y: (Y + (q === b ? lerp(4.4, 0, F) : 0)).toFixed(2), 'stroke-width': st.toFixed(2) } })
        const mix = clamp((F - .45) / .4), col = [31, 43, 37].map(v => Math.round(lerp(255, v, mix))); set(fr, { at: { fill: `rgb(${col})` } }); set(n, { at: { visibility: p > .001 ? 'visible' : 'hidden' } }) })
      set(parts.hic, { o: clamp((f - .75) * 4) }); set(dev.chrome, { o: clamp((f - .6) * 2.6) })
      set(parts.card, { y: (1 - ui) * 560 }); set(parts.und, { y: (1 - ui) * 460, o: clamp(ui * 1.4 - .4) }); set(parts.tb, { y: (1 - ui) * 240 })
      const gr = listen * 40; set(parts.card, { css: { height: 338 + gr + 'px' } }); set(parts.fld, { css: { height: 52 + gr + 'px', 'border-color': listen > .02 ? `rgba(79,154,91,${listen})` : 'transparent', background: listen > .5 ? '#fff' : '#eef3ef' } }); set(parts.low, { y: gr }); set(parts.und, { css: { top: gr + 'px' } })
      set(parts.ph, { o: 1 - clamp(listen * 3) }); set(parts.trs, { text: words, o: clamp(listen * 2 - .6) })
      set(parts.mic, { s: 1 - .16 * tap + .10 * level * listen, css: { background: listen > .5 ? C.orange : C.meadow } })
      rings.forEach((n, i) => { const c = (t * 1.1 + i / 3) % 1; set(n, { s: 1 + c * (.9 + level * .7), o: listen * (1 - c) * .8 }) })
      bd.pose({ x: 211, y: 305, s: .67, ...pose })
    } }
}

export function planningScreen(dev, D) {
  const I = D.icons
  const s = el(`<div class="scr" style="background:linear-gradient(#5c9e7b,#2c6849 80%)"><div class="p" style="right:20px;top:70px;background:#fff;border-radius:99px;padding:11px 20px 12px;font-weight:800;font-size:16.5px">Cancel</div>
    <div class="msc abs" style="left:20px;top:140px;width:362px;height:180px;border-radius:26px;background:#c4e8db;overflow:hidden"><svg width="362" height="180" viewBox="0 0 362 180"><ellipse cx="230" cy="166" rx="68" ry="12" fill="#a6d3bd"/><g class="mp"><rect x="0" y="0" width="122" height="88" rx="14" fill="#fff" stroke="#9db0a5" stroke-width="1.5"/><g transform="translate(35 20) scale(2.1)">${I.map}</g></g><g class="bud"></g><g class="think"><rect x="118" y="6" width="54" height="32" rx="16" fill="#fff"/><circle cx="133" cy="22" r="3.4" fill="#8d9b93"/><circle cx="145" cy="22" r="4" fill="#8d9b93"/><circle cx="158" cy="22" r="4.6" fill="#8d9b93"/></g></svg></div>
    <div class="wc" style="top:338px;height:128px;text-align:center"><i class="abs" style="left:174px;top:-7px;width:16px;height:16px;background:#fff;transform:rotate(45deg)"></i><div style="font-size:22px;font-weight:900;margin-top:15px">Planning your route</div><div class="now" style="font-size:15px;font-weight:800;color:#56645c;margin-top:2px"></div><div style="font-size:14.5px;font-weight:600;color:#56645c;margin-top:7px;line-height:1.25">“A 7–9 km loop around Eibsee with<br>less than 150 m of climbing”</div></div>
    <div class="wc" style="top:484px;height:252px">${['Understanding your route request', 'Finding the start and destination', 'Calculating the outdoor route', 'Preparing the map and route details'].map((l, i) => `<div class="stp" style="top:${10 + i * 50}px;${i === 3 ? 'border:0' : ''}"><span class="dt"><i style="border:2.5px solid #9aa8a0"></i><svg class="sp" viewBox="0 0 24 24" style="border-radius:0">${I.spark}</svg><svg class="ok" viewBox="0 0 22 22"><circle cx="11" cy="11" r="11" fill="#2f6e4c"/><path d="m6.5 11.3 3 3 6-6.3" fill="none" stroke="#fff" stroke-width="2.4" stroke-linecap="round" stroke-linejoin="round"/></svg></span><span class="lb">${l}</span></div>`).join('')}<div class="p" style="left:0;right:0;bottom:12px;text-align:center;font-size:12.5px;font-weight:600;color:#56645c">Calculating a mapped route</div></div>${tabs(I)}</div>`, dev.scrs)
  const bd = buddy($(s, '.bud')), steps = $$(s, '.stp'), names = steps.map(n => $(n, '.lb').textContent)
  return { s, draw(t, at) { // at: times when step i completes
    const cur = at.filter(a => t >= a).length; set($(s, '.now'), { text: names[Math.min(3, cur)] })
    steps.forEach((n, i) => { const ok = spring(t, at[i] ?? 1e9, 2.6, .5), act = i === cur; set($(n, '.ok'), { s: ok, o: ok > .01 ? 1 : 0 }); set($(n, '.sp'), { o: act ? 1 : 0, r: t * 160, s: 1 + .12 * Math.sin(t * 9) }); set($(n, '.dt i'), { o: act || ok > .5 ? 0 : 1 }); set(n, { css: { color: act ? C.ink : i < cur ? '#33423a' : '#7f8d85', 'font-weight': act ? 900 : 700 } }) })
    set($(s, '.mp'), { at: { transform: `translate(${64 + Math.sin(t * 2) * 2} ${80 + Math.sin(t * 2.6) * 2}) rotate(-12)` } })
    bd.pose({ x: 222, y: 164, s: .68, lean: Math.sin(t * 2.4) * 2.4, look: [-5 + Math.sin(t * 1.6) * 2, 3], blink: blinkAt(t + 1), aL: -8 + Math.sin(t * 5) * 6 })
    $$(s, '.think circle').forEach((c, i) => set(c, { at: { opacity: (.35 + .65 * Math.max(0, Math.sin(t * 6 - i * .9))).toFixed(2) } }))
  } }
}

const FLAG = '<path d="M6.6 21V4" stroke="#fff" stroke-width="2.1" stroke-linecap="round"/><path d="M6.6 4.6h11.6v8.2H6.6Z" fill="#fff"/>'
export function mapSVG(m, { stroke = C.route, w = 6, labels = 6, days } = {}) {
  return `<svg class="abs ov" width="402" height="450" viewBox="0 0 402 450" fill="none" stroke-linecap="round" stroke-linejoin="round">${m.paths.map((p, i) => `<path class="o" pathLength="1" d="${pathD(p)}" stroke="#fff" stroke-width="${w + 3.4}"/>`).join('')}${m.paths.map((p, i) => `<path class="r" pathLength="1" d="${pathD(p)}" stroke="${days?.[i] ?? stroke}" stroke-width="${w}"/>`).join('')}
  ${m.labels.filter(l => l.x > 34 && l.x < 352).slice(0, labels).map(l => `<g transform="translate(${l.x} ${l.y - (Math.hypot(l.x - m.paths[0][0][0], l.y - m.paths[0][0][1]) < 24 ? 22 : 0)})">${l.k === 'peak' ? '<path d="M0 -17 5.5 -8.5H-5.5Z" fill="#8a7358"/>' : ''}<text class="lab" style="stroke-width:3.4px;${l.k === 'water' ? 'fill:#3a73a8;font-style:italic' : l.k === 'peak' ? 'fill:#6e5c47' : ''}" font-size="${{ town: 14, vil: 12.5, water: 13, peak: 11.5 }[l.k]}" y="4">${l.t}${l.e ? ` ${l.e}` : ''}</text></g>`).join('')}
  <g class="mk" transform="translate(${m.paths[0][0][0]} ${m.paths[0][0][1]})"><circle r="11" fill="#e0703f" stroke="#fff" stroke-width="2.6"/><circle r="12.6" stroke="#1f2b25" stroke-width="1.4"/><path d="M-3 6V-6L6 -2.6-3 .8" stroke="#fff" stroke-width="1.9" fill="#fff"/></g></svg>`
}

export function profileSVG(D, v, km, id = 'p') {
  const W = 366, H = 150, top = 34, bot = 22, n = v.length, lo = Math.min(...v), hi = Math.max(...v), span = Math.max(hi - lo, 1), u = H - top - bot
  const pt = i => [W * i / (n - 1), H - bot - u * (.15 + .85 * (v[i] - lo) / span * Math.min(1, span / 60))], line = pathD(v.map((_, i) => pt(i))), si = v.indexOf(hi), [sx, sy] = pt(si)
  return `<svg width="366" height="153" viewBox="0 0 366 153"><defs><linearGradient id="sky${id}" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#e2f3ea"/><stop offset="1" stop-color="#cde9d8"/></linearGradient><clipPath id="cl${id}"><rect width="366" height="150" rx="22"/></clipPath></defs><rect y="3" width="366" height="150" rx="22" fill="#1f2b25"/><g clip-path="url(#cl${id})"><rect width="366" height="150" fill="url(#sky${id})"/><circle cx="332" cy="28" r="13" fill="#ffd66b" stroke="#1f2b25" stroke-width="2"/><path d="${line}L366 150H0Z" fill="#a6d3bd"/><path d="${line}" fill="none" stroke="#1f2b25" stroke-width="2.2" stroke-linejoin="round"/>
  ${treeSVG(160, 104, .4)}${treeSVG(286, 110, .33)}<path d="M-4 140Q91 130 183 136Q274 142 376 138V154H-4Z" fill="#5c9e7b" stroke="#1f2b25" stroke-width="2"/><g transform="translate(${sx - 1} ${sy - 26})"><path d="M1 26V0" stroke="#1f2b25" stroke-width="2"/><path d="M1 1h17l-4 5 4 5H1Z" fill="#e0703f" stroke="#1f2b25" stroke-width="1.5"/></g></g><rect width="366" height="150" rx="22" fill="none" stroke="#1f2b25" stroke-width="2"/></svg>`
}

export function detailScreen(dev, D, key = 'loop_hike', o = { name: 'Eibsee Loop', place: 'Grainau, Germany', time: '2:00 h' }) {
  const m = D.maps[key], I = D.icons
  const s = el(`<div class="scr" style="background:#2c6849"><div class="scl abs" style="width:402px"><div class="hero" style="position:relative;height:450px;overflow:hidden;background:#dfeede"><img class="abs" src="/assets/${key}.jpg" width="402" height="450">${mapSVG(m)}<div class="p" style="left:12px;bottom:44px;font-size:9.5px;font-weight:700;color:#5a5f63;background:rgba(255,255,255,.65);padding:2px 5px;border-radius:5px">© OpenStreetMap</div>
    <svg class="abs" style="top:395px" width="402" height="56" viewBox="0 0 402 56"><path d="M-5 36.4 57.8 18.2 100.5 30.8 170.9 7 231.2 26.6 273.9 16.8 336.7 32.2 386.9 21 412 26.6V60H-8Z" fill="#5c9e7b"/><path d="M-5 36.4 57.8 18.2 100.5 30.8 170.9 7 231.2 26.6 273.9 16.8 336.7 32.2 386.9 21 412 26.6" fill="none" stroke="#1f2b25" stroke-width="2.4" stroke-linejoin="round"/>${treeSVG(25.5, 10.1, .336)}${treeSVG(356, 10.7, .294)}</svg></div>
    <div style="position:relative;height:640px;background:linear-gradient(#5c9e7b,#2c6849 160px);color:#fff"><div class="p" style="left:18px;top:4px;font-size:34px;font-weight:900;letter-spacing:-.01em">${o.name}</div><div class="p" style="left:18px;top:56px;display:flex;gap:8px;align-items:center"><span class="pl">${icon(I, 'loop', 16)}Loop</span><span class="pl">${icon(I, 'hike', 16)}Hiking</span><span style="font-size:15px;font-weight:800;opacity:.92">${o.place}</span></div>
    <div class="abs" style="left:18px;top:104px;width:366px;display:grid;grid-template-columns:repeat(3,1fr);gap:8px">${[['hike', 'Distance'], ['clock', 'Time'], ['ascent', 'Climb']].map(([i, l]) => `<div class="stt"><span class="disc">${icon(I, i, 23)}</span><b></b><small>${l}</small></div>`).join('')}</div>
    <div class="p" style="left:18px;top:238px;font-size:20px;font-weight:900">The trail in profile</div><div class="p" style="right:18px;top:242px;font-size:15px;font-weight:800;opacity:.88">Details</div><div class="abs" style="left:18px;top:276px">${profileSVG(D, m.prof, m.km)}</div><div class="p" style="left:18px;top:446px;width:366px;white-space:normal;font-size:13.5px;line-height:1.35;font-weight:600;opacity:.85">Planning aid: check weather, local rules, trail conditions and water availability before starting.</div></div></div>
    <div class="abs act" style="top:740px;width:402px;height:134px;padding:36px 18px 0;background:linear-gradient(rgba(44,104,73,0),#2c6849 36%);display:grid;grid-template-columns:1fr 58px;gap:12px"><div class="btn st"><svg width="18" height="18" viewBox="0 0 24 24"><path d="M12 3 19 20l-7-3.6L5 20Z" fill="currentColor"/></svg>Start Route</div><div class="btn" style="background:#f4f1e6"><svg width="22" height="22" viewBox="0 0 24 24"><path d="M12 14V3.5M8.2 7.2 12 3.4l3.8 3.8M8 10H6.5v10.5h11V10H16" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"/></svg></div></div>
    <div class="gls" style="left:16px;top:58px;width:44px"><svg width="22" height="22" viewBox="0 0 24 24"><path d="M14.5 5.5 8 12l6.5 6.5" fill="none" stroke="#1f2b25" stroke-width="2.6" stroke-linecap="round" stroke-linejoin="round"/></svg></div><div class="gls" style="right:16px;top:58px;padding:0 14px;gap:7px;font-weight:900;font-size:15px"><svg width="20" height="20" viewBox="0 0 24 24"><path d="M12 3 20 7.5v9L12 21l-8-4.5v-9ZM4 7.5l8 4.5 8-4.5M12 12v9" fill="none" stroke="#1f2b25" stroke-width="2" stroke-linejoin="round"/></svg>3D preview</div></div>`, dev.scrs)
  const vals = $$(s, '.stt b'), st = $$(s, '.stt')
  return { s, m, draw(t, { f = 1, stats = [1, 1, 1], km = m.km, up = m.up, scroll = 0, press = 0, map = 1 } = {}) {
    $$(s, '.ov .o').forEach(n => drawn(n, f)); $$(s, '.ov .r').forEach(n => drawn(n, f)); set($(s, '.ov'), { o: map })
    set(vals[0], { text: km.toFixed(1) + ' km' }); set(vals[1], { text: o.time }); set(vals[2], { text: Math.round(up).toLocaleString('en-US') + ' m' }); st.forEach((n, i) => set(n, { s: .8 + .2 * stats[i], o: stats[i] }))
    set($(s, '.scl'), { y: -scroll }); set($(s, '.st'), { y: press * 4, css: { 'box-shadow': `0 ${4 - press * 4}px 0 #1f2b25` } })
  } }
}

export function guidanceChrome(dev, D) {
  const s = el(`<div class="scr"><div class="p" style="left:14px;top:70px;width:374px;height:54px;border-radius:27px;background:rgba(255,255,255,.93);box-shadow:0 3px 12px rgba(0,0,0,.14);font-weight:800;font-size:16px"><svg class="abs" style="left:20px;top:18px" width="18" height="18" viewBox="0 0 24 24"><circle cx="12" cy="12" r="12" fill="#1f2b25"/><path d="M12 5 17 17l-5-2.4L7 17Z" fill="#fff"/></svg><span class="p" style="left:50px;top:15px">Route Guidance</span><span class="p" style="right:12px;top:10px;display:flex;align-items:center;gap:8px;font-size:14px;color:#2f6e4c;background:#fff;border-radius:99px;padding:7px 14px;box-shadow:0 1px 6px rgba(0,0,0,.12)"><svg width="15" height="15" viewBox="0 0 22 22"><circle cx="11" cy="11" r="11" fill="#2f6e4c"/><path d="m6.5 11.3 3 3 6-6.3" fill="none" stroke="#fff" stroke-width="2.6" stroke-linecap="round" stroke-linejoin="round"/></svg>On route</span></div>
    <div class="p" style="left:14px;top:136px;width:374px;height:82px;border-radius:24px;background:#1b5a3c;color:#fff"><svg class="abs arr" style="left:22px;top:20px" width="42" height="42" viewBox="0 0 24 24"><path class="a1" d="M12 21V4M5.5 10.5 12 4l6.5 6.5" fill="none" stroke="#fff" stroke-width="3" stroke-linecap="round" stroke-linejoin="round"/></svg><div class="p" style="left:80px;top:15px;font-size:17.5px;font-weight:900">Continue on the mapped trail</div><div class="p" style="left:80px;top:42px;font-size:15px;font-weight:700;opacity:.92">Mapped route</div></div>
    <div class="abs sh" style="top:588px;width:402px;height:290px;background:#fff;border-radius:30px 30px 0 0;box-shadow:0 -6px 20px rgba(0,0,0,.10)"><i class="abs" style="left:182px;top:9px;width:38px;height:5px;border-radius:3px;background:#c9d1cc"></i>
      <div class="abs" style="left:18px;top:56px;width:366px;height:8px;border-radius:4px;background:#e9eeea"><i class="abs br" style="height:8px;border-radius:4px;background:#4f9a5b"></i></div><svg class="abs bb" style="top:36px" width="46" height="46" viewBox="0 0 46 46"><circle cx="23" cy="23" r="22" fill="#fff" stroke="#dfe6e1" stroke-width="1.5"/><g class="bud"></g></svg>
      ${[['5.6 km', 'Remaining'], ['1:32 h', 'Est. time'], ['23%', 'Progress']].map(([a, b], i) => `<div class="p" style="left:${18 + i * 125}px;top:92px"><div class="v num" style="font-size:18.5px;font-weight:900">${a}</div><div style="font-size:13.5px;font-weight:700;color:#56645c">${b}</div></div>`).join('')}
      <div class="p" style="left:18px;top:150px;font-size:12.6px;line-height:1.35;font-weight:600;color:#56645c;white-space:normal;width:366px">Route Guidance is an orientation aid. Conditions can change. Watch signs, weather, trail conditions and local rules.</div>
      ${[['Pause', '#12382a', '#fff'], ['Center', '#dfe8c9', '#1f2b25'], ['End', '#fbdedd', '#c8372d']].map(([a, b, c], i) => `<div class="p" style="left:${18 + i * 125}px;top:198px;width:116px;height:50px;border-radius:18px;background:${b};color:${c};font-size:16.5px;font-weight:900;display:grid;place-items:center">${a}</div>`).join('')}</div></div>`, dev.scrs)
  const bd = buddy($(s, '.bud'), { shadow: false }), v = $$(s, '.v')
  return { s, draw(t, { p = .23, km = 7.3 } = {}) { set($(s, '.br'), { css: { width: 366 * p + 'px' } }); set($(s, '.bb'), { x: 18 + 366 * p - 23, y: 0 }); set(v[0], { text: (km * (1 - p)).toFixed(1) + ' km' }); const mn = Math.round(120 * (1 - p)); set(v[1], { text: `${Math.floor(mn / 60)}:${String(mn % 60).padStart(2, '0')} h` }); set(v[2], { text: Math.round(p * 100) + '%' })
    bd.pose({ x: 23, y: 40, s: .175, lean: Math.sin(t * 8) * 3 }) } }
}
