// The phone, its screens and the map world. Everything is placed from outside, frame by frame.
import { el, svg, $, $$, set, show, E, k, spring, lerp, clamp, polyline } from './lib.js'
const ic = (d, s = 22, x = '') => `<svg class="i" width="${s}" height="${s}" viewBox="0 0 24 24" ${x}>${d}</svg>`
export const I = { mic: '<rect x="9" y="3" width="6" height="11" rx="3" fill="currentColor"/><path d="M5.5 11.5a6.5 6.5 0 0 0 13 0M12 18v3"/>', back: '<path d="m15 4-8 8 8 8"/>', close: '<path d="M6 6l12 12M18 6 6 18"/>', pen: '<path d="m4 20 1-5L16 4l4 4L9 19Z"/>',
  undo: '<path d="M8 5 4 9l4 4M4 9h10a6 6 0 0 1 0 12h-3"/>', redo: '<path d="m16 5 4 4-4 4M20 9H10a6 6 0 0 0 0 12h3"/>', nav: '<path d="M20.5 3.5 3.5 10.8l7.2 2.5 2.5 7.2Z" fill="currentColor"/>', pin: '<path d="M12 21s7-6.5 7-11.5a7 7 0 0 0-14 0C5 14.5 12 21 12 21Z"/><circle cx="12" cy="9.5" r="2.4"/>',
  map: '<path d="m3 6 6-2 6 2 6-2v14l-6 2-6-2-6 2Z" fill="currentColor"/>', bag: '<path d="M6 10a6 6 0 0 1 12 0v9a2 2 0 0 1-2 2H8a2 2 0 0 1-2-2ZM9.5 4V2.5h5V4" fill="currentColor"/>', me: '<circle cx="12" cy="8" r="4" fill="currentColor"/><path d="M4.5 20.5a7.5 7.5 0 0 1 15 0Z" fill="currentColor"/>', next: '<path d="m9 5 7 7-7 7"/>', ok: '<path d="m5 12.5 4.5 4.5L19 7"/>',
  short: '<path d="M4 12h16M8 8l-4 4 4 4M16 8l4 4-4 4"/>', flat: '<path d="M3 17c4 0 5-5 9-5s5 5 9 5"/>', wood: '<path d="M12 3 6 11h3l-4 6h14l-4-6h3ZM12 17v4"/>', turn: '<path d="M4 8h14l-4-4M20 16H6l4 4"/>', loop: '<path d="M20 12a8 8 0 1 1-2.6-5.9M20 3v5h-5"/>', spark: '<path d="M12 3l2 7 7 2-7 2-2 7-2-7-7-2 7-2Z"/>', q: '<path d="M8.6 9a3.5 3.5 0 1 1 5 3.2c-1.1.6-1.6 1.2-1.6 2.5"/><circle cx="12" cy="18.6" r="1" fill="currentColor"/>' }
export { ic }
const art = (K, n) => `<svg class="it" viewBox="0 0 48 48">${K.art[n]}</svg>`

export function phone(parent, K, between = () => {}) {
  const bez = el('<div class="bez"></div>', parent), mid = between(parent)
  const ui = el(`<div class="ui"><div class="scr"></div><div class="st"><span>9:41</span><i></i>${K.stat}</div><div class="hm"></div></div>`, parent), scr = $(ui, '.scr'); let pos = { x: 0, y: 0, s: 1 }
  return { bez, ui, scr, mid, get pos() { return pos }, st: $(ui, '.st'), hm: $(ui, '.hm'),
    place(x, y, s, o = 1) { pos = { x, y, s }; set(bez, { x: x - 12 * s, y: y - 12 * s, s, o }); set(ui, { x, y, s, o }) },
    // clip a full-frame layer: f = 0 is the phone screen, f = 1 the whole film frame
    clip(n, f) { const { x, y, s } = pos, a = v => v.toFixed(2); set(n, { css: { 'clip-path': f >= 1 ? 'none' : `inset(${a(lerp(y, 0, f))}px ${a(lerp(1920 - x - 402 * s, 0, f))}px ${a(lerp(1080 - y - 874 * s, 0, f))}px ${a(lerp(x, 0, f))}px round ${a(lerp(55 * s, 0, f))}px)` } }) },
    to(px, py) { return [pos.x + px * pos.s, pos.y + py * pos.s] } }
}
const land = (kind, dy = 0) => `<svg class="fl" style="top:${dy}px" viewBox="0 0 402 874"><use href="#w-${kind}"/></svg>`
const bud = (id, x, y, w, c = '') => `<svg class="bd ${c}" style="position:absolute;left:${x}px;top:${y}px;width:${w}px;height:${w * 1.05}px;transform-origin:50% 94%" viewBox="-8 -12 214 224.7"><use href="#${id}"/></svg>`
export const idle = (n, t, a = 1) => set(n, { sx: 1 + .012 * a * Math.sin(t * 2.4), sy: 1 - .016 * a * Math.sin(t * 2.4) })

export function home(ph, { x, kit }) {
  const n = el(`<div class="s">${land('morning')}<div class="say" style="left:62px;right:62px;top:112px"><div class="t1" style="font-size:29px">${x('Hi! Where to?', 'Hi! Wohin geht’s?')}</div></div>${bud('b-wave', 70, 196, 262)}
    <div class="panel"><div class="ask"><span>${x('Describe your tour', 'Beschreib deine Tour')}</span><div class="mic">${ic(I.mic, 26)}</div></div><div class="pair"><div class="chip on">${ic(I.nav, 18)}${x('From here', 'Von hier')}</div><div class="chip">${ic(I.pin, 18)}${x('Another place', 'Anderer Ort')}</div></div></div>
    <div class="idea" style="top:688px;font-size:19px">${x('Ideas', 'Ideen')}</div>
    <div class="tb gl"><div class="on">${ic(I.map, 25)}${x('Plan', 'Planen')}</div><div>${ic(I.bag, 25)}${x('Trips', 'Ausflüge')}</div><div>${ic(I.me, 25)}${x('Profile', 'Profil')}</div></div></div>`, ph.scr)
  return { n, b: $(n, '.bd'), mic: $(n, '.mic') }
}

export function plan(ph, { x, kit }, { consent = false } = {}) {
  const T = (id, w, c = '') => `<span class="tok ${c}" data-t="${id}">${w}</span>`
  const n = el(`<div class="s">${land('morning', -300)}${bud('b-map', 222, 58, 166)}<div class="bar"><div class="rb gl">${ic(I.close, 20)}</div></div>
    <div class="form"><div class="sent">${x('A', 'Eine')} ${T('kind', x('loop', 'Runde'))} ${T('act', x('on foot', 'zu Fuß'))},<br>${T('km', '15 km', 'act')} ${x('from', 'ab')} ${T('from', x('here', 'hier'))}<br>${x('on', 'am')} ${T('day', x('Saturday', 'Samstag'))}<br>${x('with', 'mit')} ${T('water', x('water', 'Wasser'))}<br>${x('and', 'und')} ${T('view', x('views', 'Aussicht'))}</div>
    <div class="dial"><div class="v num"><span class="km">15</span><small>km</small></div><div class="e sub">${x('about 3¾ h', 'etwa 3¾ Std.')}</div><svg class="tk"></svg></div>
    ${consent ? `<div class="cons" style="margin-top:12px;font-size:12.6px;line-height:1.36;text-align:center;color:#4c5a52">${x('To plan, Wanderful shares parts of your request, places and profile details with Google Gemini, research services and a routing service (GraphHopper, openrouteservice by HeiGIT or Geoapify). Wikimedia receives rounded route points for photos.', 'Zur Planung teilt Wanderful Teile deiner Anfrage, Orte und Profilangaben mit Google Gemini, Recherche-Diensten und einem Routendienst (GraphHopper, openrouteservice von HeiGIT oder Geoapify). Für Fotos erhält Wikimedia gerundete Routenpunkte.')}</div>` : ''}</div>
    <div class="ft"><div class="mic">${ic(I.mic, 26)}</div><div class="btn sunb">${consent ? x('Allow & plan route', 'Erlauben & Route planen') : x('Plan route', 'Route planen')}</div></div></div>`, ph.scr)
  const tk = $(n, '.tk'); let last
  const tok = Object.fromEntries($$(n, '.tok').map(t => [t.dataset.t, t]))
  const at = e => { let X = e.offsetWidth / 2, Y = e.offsetHeight / 2; for (let q = e; q && q !== ph.ui; q = q.offsetParent) { X += q.offsetLeft; Y += q.offsetTop } return [X, Y] }
  return { n, tok, at, b: $(n, '.bd'), btn: $(n, '.btn'), km: $(n, '.km'), cons: $(n, '.cons'), form: $(n, '.form'),
    dial(v) { if (last === v) return; last = v; let s = ''; for (let i = 0; i <= 60; i++) { const q = i * .5, X = 181 + (q - v) * 20; if (X > -5 && X < 367) s += `<rect x="${(X - 1.2).toFixed(1)}" y="${q % 5 === 0 ? 12 : q % 1 === 0 ? 24 : 32}" width="2.4" height="40" rx="1.2" fill="${q % 5 === 0 ? '#7d9485' : '#b9cabd'}"/>` } tk.innerHTML = s; set(this.km, { text: String(Math.round(v)) }) } }
}

export function wait(ph, { x, kit }) {
  const L = kit.layers, ly = q => `<div class="ly ${q}" style="top:${L[q][0]}px"><svg width="1608" height="420">${L[q][1]}</svg></div>`
  const n = el(`<div class="s load">${ly('a')}${ly('b')}<div class="gnd"><i></i></div>${ly('c')}<div class="say" style="left:44px;right:44px;top:150px"><div class="t2">${x('I’ll walk ahead!', 'Ich lauf schon mal vor!')}</div></div>${bud('b-walk', 70, 334, 262)}
    <div class="prog"><div class="t3">${x('Planning your route', 'Deine Route entsteht')}</div><div class="br"><i></i></div></div></div>`, ph.scr)
  const q = s => $(n, s)
  return { n, draw(t, f) { set(q('.a'), { x: -(t * 26) % 804 }); set(q('.b'), { x: -(t * 90) % 804 }); set(q('.c'), { x: -(t * 190) % 804 }); const s = Math.sin(t * 11); set(q('.bd'), { y: -4.5 + 4.5 * s, r: 3 * s }); set(q('.br i'), { css: { width: `${(6 + 94 * f).toFixed(1)}%` } }) } }
}

// ---- the map: one drawn world that can fill the phone or the whole frame
export function world(parent, { map, x }, { credit = true } = {}) {
  const [bx, by, bw, bh] = map.box
  const root = el(`<div class="abs wd" style="width:1920px;height:1080px;background:#cde2c1;overflow:hidden"><div class="abs cam" style="transform-origin:0 0;width:1px;height:1px"><img class="abs" src="/assets/ilsenburg.jpg" style="left:${bx}px;top:${by}px;width:${bw}px;height:${bh}px"><div class="abs dk" style="left:${bx}px;top:${by}px;width:${bw}px;height:${bh}px;background:#123f2b;opacity:0"></div><canvas class="abs" width="${bw * 3}" height="${bh * 3}" style="left:${bx}px;top:${by}px;width:${bw}px;height:${bh}px"></canvas>
    <svg class="abs" width="1" height="1" viewBox="0 0 1 1" style="overflow:visible"><g class="ro"></g><g class="pi"></g></svg></div></div>`, parent)
  const cam = $(root, '.cam'), net = $(root, 'canvas'), g = net.getContext('2d'); g.scale(3, 3); g.translate(-bx, -by); g.lineCap = g.lineJoin = 'round'
  for (const [w, c, a] of [[5.2, '#1f5c3c', .0], [2.3, '#ffffff', 1]]) { if (!a) continue; g.strokeStyle = c; g.lineWidth = w; for (const [kind, l] of map.net) { g.globalAlpha = kind === 1 ? a : a * .55; g.beginPath(); l.forEach(([X, Y], i) => g[i ? 'lineTo' : 'moveTo'](X, Y)); g.stroke() } }
  const pts = d => d.split(/[ML]/).slice(1).map(q => q.split(' ').map(Number)), R = Object.fromEntries(Object.entries(map.d).map(([k, d]) => [k, polyline(pts(d))]))
  const near = (r, p) => { let b = [1e9, 0]; for (let i = 0; i <= 600; i++) { const q = r.at(i / 600), d = Math.hypot(q[0] - p[0], q[1] - p[1]); if (d < b[0]) b = [d, i / 600] } return b[1] }
  const ro = $(root, '.ro'), pi = $(root, '.pi')
  const line = (d, c, w, dash = '') => svg(`<path class="rl" ${dash ? `stroke-dasharray="${dash}"` : 'pathLength="1"'} d="${d}" stroke="${c}" stroke-width="${w}"/>`, ro)
  const pin = (p, icn, name, o = {}) => svg(`<g><g class="pp"><circle class="halo" r="26" fill="#d9673a" opacity="0"/><circle class="c" r="${o.r ?? 14}" fill="#fff" stroke="${o.c ?? '#2f6e4c'}" stroke-width="${o.r ? 4 : 2.6}"/><g transform="scale(${o.r ? .86 : .66}) translate(-12 -12)" fill="none" stroke="${o.c ?? '#2f6e4c'}" stroke-width="2.5" stroke-linecap="round" stroke-linejoin="round">${map.ic[icn]}</g></g>${name ? `<text class="lab" x="${o.dx ?? 0}" y="${o.dy ?? 29}">${name}</text>` : ''}</g>`, pi)
  const put = (n, p, s = 1, o = 1) => { set(n, { at: { transform: `translate(${p[0].toFixed(2)} ${p[1].toFixed(2)}) scale(${Math.max(0, s).toFixed(3)})`, opacity: o.toFixed(3), visibility: s <= .01 || o <= .01 ? 'hidden' : 'visible' } }) }
  const homePin = svg(`<g><path d="M-7 14 0 25 7 14Z" fill="#fff"/><circle r="20" fill="#fff"/><svg x="-18" y="-18" width="36" height="36" viewBox="4 -4 192 192"><use href="#b-head"/></svg></g>`, pi)
  const M = { root, R, near, line, pin, put, homePin, map, pi, ro, z: 1, X: 0, Y: 0,
    camera(z, X, Y) { M.z = z; M.X = X; M.Y = Y; set(cam, { x: X, y: Y, s: z }) }, px: p => [M.X + p[0] * M.z, M.Y + p[1] * M.z],
    // f = 0: exactly the phone's map (402 points wide from design unit 207/50), f = 1: full frame
    view(ph, f, { z1 = 2.25, at = [388, 366], to = [1120, 560], mz = 1, mc = [408, 300], off = [0, 0] } = {}) {
      const { x: px, y: py, s } = ph.pos, z0 = s * mz, c0 = [px + s * (off[0] + (at[0] - 207 - (mc[0] - 207)) * mz + mc[0] - 207), py + s * (off[1] + (at[1] - 50 - (mc[1] - 50)) * mz + mc[1] - 50)]
      const z = Math.exp(lerp(Math.log(z0), Math.log(z1), f)), sx = lerp(c0[0], to[0], f), sy = lerp(c0[1], to[1], f); M.camera(z, sx - at[0] * z, sy - at[1] * z) },
    paths(r, o = 1) { const [X, Y] = [map.st[0] - bx, map.st[1] - by]; show(net, r > 0 && o > .01); set($(root, '.dk'), { o: .46 * o * clamp(r / 260) }); if (r > 0) { const m = `radial-gradient(circle at ${X}px ${Y}px, #000 ${Math.max(0, r - 60).toFixed(1)}px, transparent ${r.toFixed(1)}px)`; set(net, { o, css: { '-webkit-mask-image': m, 'mask-image': m } }) } } }
  return M
}
export const drawTo = (n, f, from = 0) => set(n, { at: { 'stroke-dasharray': `${Math.max(0, clamp(f) - from).toFixed(4)} 2`, 'stroke-dashoffset': (-from).toFixed(4), visibility: f <= from ? 'hidden' : 'visible' } })

const nums3 = x => `<div class="nums num"><div><b class="n0"></b><small class="d0"></small></div><div><b class="n1"></b><small class="d1"></small></div><div><b class="n2"></b><small class="d2"></small></div></div>`
export const hm = m => `${Math.floor(m / 60)}:${String(Math.round(m % 60)).padStart(2, '0')}`
export function compare(ph, { x, num, map }) {
  const mini = (k, on) => { const [a, b, w, h] = { a: [173, 151, 430, 430], c: [359, 158, 305, 305] }[k]; return `<svg viewBox="${a} ${b} ${w} ${h}"><path class="rl" d="${map.d[k]}" stroke="${on ? '#2f6e4c' : '#8aa394'}" stroke-width="${w / 13}"/></svg>` }
  const n = el(`<div class="abs" style="width:402px;height:874px"><div class="bar"><div class="rb gl">${ic(I.back)}</div><div class="req gl">15 km, ${x('Water, Views', 'Wasser, Aussicht')}${ic(I.pen, 16, 'style="opacity:.7"')}</div></div>
    <div class="sheet"><i class="grab"></i><div class="t2">${x('Ilsefälle and Karlsklippe', 'Ilsefälle und Karlsklippe')}</div><div class="sub" style="margin-top:5px;white-space:nowrap">${x('3 stops, 60% in the woods, 46% by the water', '3 Stopps, 60 % im Wald, 46 % am Wasser')}</div>${nums3(x)}
    <div class="opts"><div class="opt on">${mini('a', 1)}<span><b>${num(14.5)} km</b><small>${x('Best match', 'Passt am besten')}</small></span></div><div class="opt">${mini('c', 0)}<span><b>${num(12.1)} km</b><small>${x('Shorter', 'Kürzer')}</small></span></div></div>
    <div class="go"><div class="btn whb">${x('Adjust', 'Anpassen')}</div><div class="btn sunb">${x('Take it', 'Nehmen')}</div></div></div></div>`, ph.scr)
  const L = [x('Length', 'Länge'), x('Time', 'Gehzeit'), x('Climb', 'Anstieg')]; L.forEach((l, i) => set($(n, '.d' + i), { text: l }))
  return { n, bar: $(n, '.bar'), sheet: $(n, '.sheet'), adj: $(n, '.whb'), take: $(n, '.go .sunb'), nums(f) { set($(n, '.n0'), { text: `${num(14.5 * f)} km` }); set($(n, '.n1'), { text: `${hm(293 * f)} h` }); set($(n, '.n2'), { text: `${Math.round(473 * f)} m ↑` }) } }
}
export function editor(ph, { x, num, kit }) {
  const n = el(`<div class="abs" style="width:402px;height:874px"><div class="bar"><div class="rb gl">${ic(I.close, 20)}</div><div class="gl" style="display:flex;border-radius:24px"><div class="rb un">${ic(I.undo)}</div><div class="rb" style="opacity:.32">${ic(I.redo)}</div></div><div class="done">${x('Done', 'Fertig')}</div></div>
    ${bud('b-wave', 292, 452, 104, 'b1')}${bud('b-jump', 292, 452, 104, 'b2')}
    <div class="sheet" style="padding-top:22px"><div class="t2 ttl" style="white-space:nowrap"></div>${nums3(x)}<div class="fast"><div class="sh">${ic(I.short, 24)}${x('Shorter', 'Kürzer')}</div><div>${ic(I.flat, 24)}${x('Flatter', 'Flacher')}</div><div>${ic(I.wood, 24)}${x('More woods', 'Mehr Wald')}</div><div>${ic(I.turn, 24)}${x('Turn around', 'Umdrehen')}</div></div>
    <div class="talk"><span class="tx">${x('Say what should be different', 'Sag, was anders sein soll')}</span><div class="mic">${ic(I.mic)}</div></div></div></div>`, ph.scr)
  const R = { a: [14.5, 293, 473], b: [14.3, 289, 463], c: [12.1, 260, 492] }, T = { a: x('Ilsefälle and Karlsklippe', 'Ilsefälle und Karlsklippe'), b: x('Ilsefälle and Paternosterklippe', 'Ilsefälle und Paternosterklippe'), c: 'Bäumlersklippe' }, sg = (v, u, d = 0) => `${v < 0 ? '−' : '+'}${num(Math.abs(v), d)} ${u}`
  return { n, bar: $(n, '.bar'), sheet: $(n, '.sheet'), b1: $(n, '.b1'), b2: $(n, '.b2'), sh: $(n, '.sh'), tx: $(n, '.tx'), talk: $(n, '.talk'), un: $(n, '.un'),
    state(from, to, f) { const a = R[from], b = R[to], v = i => lerp(a[i], b[i], f), base = to !== 'a' && f > .5
      set($(n, '.ttl'), { text: T[f > .3 ? to : from], css: { 'font-size': (f > .3 ? to : from) === 'b' ? '21.5px' : '25px' } }); set($(n, '.n0'), { text: `${num(v(0))} km` }); set($(n, '.n1'), { text: `${hm(v(1))} h` }); set($(n, '.n2'), { text: `${Math.round(v(2))} m ↑` })
      const d = i => R[to][i] - R.a[i], on = [to === 'b' ? sg(-140, 'm') : sg(d(0), 'km', 1), sg(d(1), x('min', 'Min.')), sg(d(2), 'm')], off = [x('Length', 'Länge'), x('Time', 'Gehzeit'), x('Climb', 'Anstieg')]
      for (let i = 0; i < 3; i++) { const e = $(n, '.d' + i); set(e, { text: base ? on[i] : off[i] }); e.classList.toggle('dl', base) } } }
}
export function ready(ph, { x, kit }) {
  const row = (a, t, s) => `<div class="rw">${art(kit, a)}<span><b>${t}</b><small>${s}</small></span><div class="ck"><em>${ic(I.ok, 18)}</em></div></div>`
  const X = h => (h - 7) / 12 * 362, L = 260 / 60
  const n = el(`<div class="abs" style="width:402px;height:874px"><div class="bar"><div class="rb gl">${ic(I.back)}</div><div class="req gl" style="flex:none;padding:0 20px">${x('Saturday', 'Samstag')}</div><span style="width:48px"></span></div>
    <div class="say" style="left:42px;right:42px;top:122px;padding:13px 18px"><div class="t3">${x('Rain is forecast from 1 PM.<br>Bring a rain jacket!', 'Ab 13 Uhr soll es regnen.<br>Regenjacke mit!')}</div></div>
    <div class="card"><div class="when"><b class="num">${x('10:00 to 2:20', '10:00 bis 14:20')}</b><span>${x('Rain from 1 PM', 'Regen ab 13 Uhr')}</span></div>
    <div class="track"><i class="wet" style="left:${X(13)}px;width:${X(18) - X(13)}px"></i><div class="tour" style="left:${X(10)}px;width:${L / 12 * 362}px"><svg width="40" height="40" viewBox="4 -4 192 192" style="background:#fff;border-radius:20px;overflow:hidden"><use href="#b-head"/></svg>${ic('<path d="M9 7v10M15 7v10"/>', 18)}</div></div><div class="hrs">${x(['8', '10', '12', '2', '4', '6'], ['8', '10', '12', '14', '16', '18']).map(h => `<i>${h}</i>`).join('')}</div>
    <div class="pk"><div class="t2" style="font-size:21px">${x('Into the pack', 'In den Rucksack')}</div><span class="cnt"></span></div>
    ${row('coat', x('Rain jacket and sweater', 'Regenjacke und Pulli'), x('Rain from kilometer 8', 'Regen ab Kilometer 8'))}${row('bottle', x('2 liters of water', '2 Liter Wasser'), x('for a good 4 hours', 'für gut 4 Stunden'))}${row('boot', x('Hiking boots', 'Wanderschuhe'), x('492 m of climbing', '492 m Anstieg'))}</div>
    <div class="ft"><div class="btn sunb">${x('Start route', 'Route starten')}</div></div></div>`, ph.scr)
  return { n, bar: $(n, '.bar'), say: $(n, '.say'), card: $(n, '.card'), ft: $(n, '.ft'), ck: $$(n, '.ck em'), cnt: $(n, '.cnt'), btn: $(n, '.ft .btn') }
}
export function touch(parent) { const n = el('<div class="abs" style="width:0;height:0"><div class="touch"></div></div>', parent), d = n.firstElementChild; return (x, y, o, press = 0) => { set(n, { x, y, o }); set(d, { s: 1 - .22 * press }) } }
// frame-exact clip player on a canvas
export function clip(parent, name, count) {
  const c = el(`<canvas class="abs" width="1920" height="1080" style="transform-origin:50% 50%"></canvas>`, parent), g = c.getContext('2d'); let last = -1
  return { c, async frame(i) { i = clamp(Math.round(i), 0, count - 1); if (i === last) return; last = i; const b = await createImageBitmap(await (await fetch(`/out/frames/${name}/${String(i + 1).padStart(4, '0')}.jpg`)).blob()); g.drawImage(b, 0, 0, 1920, 1080); b.close() } }
}
// What the app does not know, and who receives the data: both screens use the app's own words.
export function honest(ph, { x, num }) {
  const L = x(['Current closure information wasn’t verified.', 'Water availability wasn’t verified.', 'Current trail visibility wasn’t verified.'], ['Aktuelle Informationen zu Sperrungen wurden nicht geprüft.', 'Die Wasserverfügbarkeit wurde nicht geprüft.', 'Die aktuelle Erkennbarkeit des Wegs wurde nicht geprüft.'])
  const n = el(`<div class="abs" style="width:402px;height:874px"><div class="bar"><div class="rb gl">${ic(I.back)}</div></div><div class="sheet" style="padding-bottom:18px"><i class="grab"></i><div class="t2">${x('What to check', 'Was du prüfen solltest')}</div><div class="sub" style="margin:7px 0 14px">${x('Missing information is kept visible instead of being treated as a positive route claim.', 'Fehlende Informationen bleiben sichtbar und werden nicht als positive Aussage über die Route behandelt.')}</div>${L.map(t => `<div class="hn"><i>${ic(I.q, 19)}</i><span>${t}</span></div>`).join('')}</div></div>`, ph.scr)
  return { n, sheet: $(n, '.sheet'), bar: $(n, '.bar'), rows: $$(n, '.hn') }
}
export function consent(ph, { x }) {
  const S = x([['Google Gemini', 'understands your request and plans the route.'], ['Research services', 'look for matching places such as viewpoints or lakes.'], ['GraphHopper, openrouteservice (HeiGIT) or Geoapify', 'calculates the real path from coordinates.']], [['Google Gemini', 'versteht deinen Wunsch und plant die Route.'], ['Recherche-Dienste', 'suchen passende Orte wie Aussichten oder Seen.'], ['GraphHopper, openrouteservice (HeiGIT) oder Geoapify', 'berechnet den echten Weg aus Koordinaten.']])
  const n = el(`<div class="s">${land('morning', -300)}${bud('b-scout', 149, 108, 104)}<div class="form" style="top:206px;padding:26px 20px 0"><div class="t2" style="text-align:center">${x('Allow once,<br>then just plan.', 'Einmal erlauben,<br>dann einfach planen.')}</div><div class="sub" style="text-align:center;margin:10px 4px 14px">${x('To turn your words into a real route, three services work together.', 'Damit aus deinen Worten eine echte Route wird, arbeiten drei Dienste zusammen.')}</div>${S.map(([a, b], i) => `<div class="step"><i>${i + 1}</i><span><b>${a}</b><small>${b}</small></span></div>`).join('')}<div class="sub" style="font-size:13.5px;text-align:center;margin:14px 6px 0">${x('By allowing, you confirm you’re 18 or older. Permission covers future routes. Turn it off in Profile.', 'Mit deiner Zustimmung bestätigst du, mindestens 18 zu sein. Sie gilt auch für spätere Routen. Im Profil widerrufbar.')}</div></div>
    <div class="ft"><div class="btn sunb">${x('Allow online planning', 'Online-Planung erlauben')}</div></div></div>`, ph.scr)
  return { n, b: $(n, '.bd'), rows: $$(n, '.step'), btn: $(n, '.ft .btn') }
}
