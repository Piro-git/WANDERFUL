// Small functional animation kit: everything is a pure function of time.
export const clamp = (x, a = 0, b = 1) => Math.min(b, Math.max(a, x))
export const lerp = (a, b, k) => a + (b - a) * k
export const E = {
  lin: x => x, in2: x => x * x, in3: x => x ** 3, in4: x => x ** 4, out2: x => 1 - (1 - x) ** 2, out3: x => 1 - (1 - x) ** 3, out4: x => 1 - (1 - x) ** 4, out5: x => 1 - (1 - x) ** 5,
  io2: x => x < .5 ? 2 * x * x : 1 - (2 - 2 * x) ** 2 / 2, io3: x => x < .5 ? 4 * x ** 3 : 1 - (2 - 2 * x) ** 3 / 2, io4: x => x < .5 ? 8 * x ** 4 : 1 - (2 - 2 * x) ** 4 / 2,
  back: x => 1 + 2.1 * (x - 1) ** 3 + 1.1 * (x - 1) ** 2,
}
export const k = (t, s, d = .5, e = E.out4) => e(clamp((t - s) / d))
export const spring = (t, s, f = 2.2, z = .5) => { const x = t - s; if (x <= 0) return 0; const w = 2 * Math.PI * f, wd = w * Math.sqrt(1 - z * z); return 1 - Math.exp(-z * w * x) * (Math.cos(wd * x) + z * w / wd * Math.sin(wd * x)) }
export const pulse = (t, s, d = .5) => { const x = (t - s) / d; return x <= 0 || x >= 1 ? 0 : Math.sin(Math.PI * x) }
// value over keyframes [[t,v],[t,v,ease]...]
export const keys = (t, ks) => { if (t <= ks[0][0]) return ks[0][1]; for (let i = 1; i < ks.length; i++) if (t < ks[i][0]) return lerp(ks[i - 1][1], ks[i][1], (ks[i][2] ?? E.io3)((t - ks[i - 1][0]) / (ks[i][0] - ks[i - 1][0]))); return ks.at(-1)[1] }
export const rand = s => { const x = Math.sin(s * 127.1 + 311.7) * 43758.5453; return x - Math.floor(x) }

export const C = { ink: '#1f2b25', ink2: '#56645c', meadow: '#4f9a5b', leaf: '#2f6e4c', mint: '#e2f3ea', mint2: '#cde9d8', sky: '#c4e8db', far: '#a6d3bd', valley: '#5c9e7b', deep: '#2c6849', sun: '#ffd66b', cream: '#f4f1e6', field: '#f0f5f1', sand: '#e9d3a6', terra: '#c0643c', orange: '#e0703f', night: '#13271f', route: '#12382a' }

const NS = 'http://www.w3.org/2000/svg'
export function el(html, parent) { const d = document.createElement('div'); d.innerHTML = html.trim(); const n = d.firstElementChild; parent?.appendChild(n); return n }
export function svg(html, parent) { const d = document.createElementNS(NS, 'svg'); d.innerHTML = html; const n = d.firstElementChild; parent?.appendChild(n); return n }
export const $ = (r, s) => r.querySelector(s)
export const $$ = (r, s) => [...r.querySelectorAll(s)]
const cache = new WeakMap()
const put = (n, p, v) => { let c = cache.get(n); if (!c) cache.set(n, c = {}); if (c[p] !== v) { c[p] = v; if (p[0] === '@') n.setAttribute(p.slice(1), v); else n.style.setProperty(p, v) } }
export function set(n, o) {
  if ('x' in o || 'y' in o || 's' in o || 'r' in o || 'sx' in o || 'sy' in o || 'skx' in o || 'pre' in o) {
    const f = v => +(v ?? 0).toFixed(3)
    put(n, 'transform', `${o.pre ?? ''}translate(${f(o.x)}px,${f(o.y)}px)${o.r ? ` rotate(${f(o.r)}deg)` : ''}${o.skx ? ` skewX(${f(o.skx)}deg)` : ''} scale(${f((o.s ?? 1) * (o.sx ?? 1))},${f((o.s ?? 1) * (o.sy ?? 1))})`)
  }
  if ('o' in o) { put(n, 'opacity', String(+clamp(o.o).toFixed(3))); put(n, 'visibility', o.o <= .002 ? 'hidden' : 'inherit') }
  if (o.css) for (const p in o.css) put(n, p, o.css[p])
  if (o.at) for (const p in o.at) put(n, '@' + p, String(o.at[p]))
  if ('text' in o) { let c = cache.get(n); if (!c) cache.set(n, c = {}); if (c.text !== o.text) { c.text = o.text; n.textContent = o.text } }
}
export const show = (n, on) => put(n, 'display', on ? '' : 'none')

// Words that arrive with the voice. times: array of start times, or a single start + stagger.
export function typo(parent, text, { cls = '', times, at = 0, step = .06, style = '' } = {}) {
  const lines = text.split('\n'); let n = 0
  const root = el(`<div class="ty ${cls}" style="${style}">${lines.map(l => `<div class="ln">${l.split(' ').map(w => { const m = w.startsWith('*'); if (m) w = w.replaceAll('*', ''); return `<span class="w${m ? ' hl' : ''}">${m ? '<i class="u"></i>' : ''}<b>${w}</b></span>` }).join(' ')}</div>`).join('')}</div>`, parent)
  const ws = $$(root, '.w'); const ts = ws.map((_, i) => (times?.[i] ?? (times ? times.at(-1) + (i - times.length + 1) * step : at + i * step)) - .05)
  return { root, ws, ts, draw(t, out = 1e9, { rise = 46, hlDelay = .18, fast = false } = {}) {
    ws.forEach((w, i) => { const s = spring(t, ts[i], 2.1, .62), o = k(t, ts[i], .12, E.lin), x = fast ? k(t, out, .15, E.in2) : k(t, out + i * .018, .32, E.in3)
      set(w, { y: (1 - s) * rise - x * 40, r: (1 - s) * 4, s: .86 + .14 * s, o: o * (1 - x) })
      const u = w.querySelector('.u'); if (u) set(u, { sx: k(t, ts[i] + hlDelay, .45, E.out4) }) })
    set(root, { css: { visibility: t < ts[0] || t > out + 1 ? 'hidden' : 'inherit' } }) } }
}

export const icon = (I, n, size = 24, extra = '') => `<svg class="ic" width="${size}" height="${size}" viewBox="0 0 24 24" ${extra}>${I[n]}</svg>`
export const treeSVG = (x, y, s, o = '') => `<g transform="translate(${x} ${y}) scale(${s})" ${o}><rect x="17" y="58" width="6" height="18" fill="#6b4630" stroke="#1f2b25" stroke-width="2.2"/><path d="M20 4 36 40l-8-2 10 24H2l10-24-8 2Z" fill="#2f6e4c" stroke="#1f2b25" stroke-width="2" stroke-linejoin="round"/></g>`

// Trail Buddy, the brand mascot, as a poseable rig (geometry from wf.mascot.svg).
export function buddy(parent, { bike = false, shadow = true } = {}) {
  const g = svg(`<g class="buddy"><g class="all">
    ${shadow ? '<ellipse class="sh" cx="100" cy="198" rx="62" ry="9" fill="#000" fill-opacity=".13"/>' : ''}
    ${bike ? `<g class="bike" fill="none" stroke="#1f2b25" stroke-width="7" stroke-linecap="round" stroke-linejoin="round"><g class="wh"><circle cx="28" cy="188" r="33" fill="#fff" fill-opacity=".35"/><path d="M28 155v66M-5 188h66" stroke-width="2.4"/></g><g class="wh"><circle cx="176" cy="188" r="33" fill="#fff" fill-opacity=".35"/><path d="M176 155v66M143 188h66" stroke-width="2.4"/></g><path d="M28 188 62 150h84l30 38M62 150l36 40 48-40M28 188h70" stroke="#c0643c" stroke-width="8"/><path d="M146 150l-6-22h18"/><path class="crank" d="M98 190h0"/></g>` : ''}
    <g class="lL"><path d="M76 160 72 190" stroke="#1f2b25" stroke-width="7.5" stroke-linecap="round"/><ellipse cx="66" cy="193" rx="16" ry="8" fill="#c0643c" stroke="#1f2b25" stroke-width="2.6"/></g>
    <g class="lR"><path d="M124 160l4 30" stroke="#1f2b25" stroke-width="7.5" stroke-linecap="round"/><ellipse cx="134" cy="193" rx="16" ry="8" fill="#c0643c" stroke="#1f2b25" stroke-width="2.6"/></g>
    <g class="bd"><g class="aL"><path d="M38 120Q20 110 18 92" stroke="#1f2b25" stroke-width="6.5" stroke-linecap="round" fill="none"/></g>
    <g class="aR"><path d="M162 118q20-12 24-34" stroke="#1f2b25" stroke-width="6.5" stroke-linecap="round" fill="none"/>${bike ? '' : '<path class="stk" d="M186 60 178 196" stroke="#8a5a3b" stroke-width="6" stroke-linecap="round"/>'}</g>
    <path d="M28 160Q30 70 100 22q70 48 72 138-72 16-144 0Z" fill="#7dbb6a" stroke="#1f2b25" stroke-width="3" stroke-linejoin="round"/>
    <path d="M64 62q36-48 72 0-12 10-22 0-10 14-22 0-12 12-28 0Z" fill="#fff" stroke="#1f2b25" stroke-width="2.6" stroke-linejoin="round"/>
    <g class="fc"><g class="ey"><ellipse cx="80" cy="104" rx="7" ry="10" fill="#1f2b25"/><ellipse cx="120" cy="104" rx="7" ry="10" fill="#1f2b25"/><circle cx="82.5" cy="100" r="3" fill="#fff"/><circle cx="122.5" cy="100" r="3" fill="#fff"/></g>
    <g class="eh" fill="none" stroke="#1f2b25" stroke-width="4" stroke-linecap="round"><path d="M72 106q8-10 16 0M112 106q8-10 16 0"/></g>
    <ellipse cx="66" cy="122" rx="9" ry="6" fill="#ff8f86" fill-opacity=".42"/><ellipse cx="134" cy="122" rx="9" ry="6" fill="#ff8f86" fill-opacity=".42"/>
    <path class="m1" d="M88 119q12 13 24 0" fill="none" stroke="#1f2b25" stroke-width="3.6" stroke-linecap="round"/>
    <path class="m2" d="M85 117q15 4 30 0-2 19-15 19t-15-19Z" fill="#7a2f26" stroke="#1f2b25" stroke-width="3" stroke-linejoin="round"/><path class="m3" d="M92 122h16" fill="none" stroke="#1f2b25" stroke-width="3.6" stroke-linecap="round"/></g></g></g></g>`, parent)
  const q = s => g.querySelector(s), P = { all: q('.all'), sh: q('.sh'), lL: q('.lL'), lR: q('.lR'), bd: q('.bd'), aL: q('.aL'), aR: q('.aR'), stk: q('.stk'), fc: q('.fc'), ey: q('.ey'), eh: q('.eh'), m1: q('.m1'), m2: q('.m2'), m3: q('.m3'), wh: [...g.querySelectorAll('.wh')] }
  const rot = (n, a, x, y, dx = 0, dy = 0) => set(n, { at: { transform: `translate(${dx.toFixed(2)} ${dy.toFixed(2)}) rotate(${a.toFixed(2)} ${x} ${y})` } })
  return { g, pose(p) {
    const { x = 0, y = 0, s = 1, r = 0, lL = 0, lR = 0, fL = 0, fR = 0, aL = 0, aR = 0, bob = 0, lean = 0, sq = 0, up = 0, look = [0, 0], blink = 0, mouth = 'smile', flip = 1, wheel = 0, happy = false, stick = true } = p
    set(g, { at: { transform: `translate(${(+x).toFixed(2)} ${(+y).toFixed(2)}) rotate(${(+r).toFixed(2)}) scale(${(s * flip).toFixed(4)} ${s.toFixed(4)}) translate(-100 -198)` } })
    if (P.stk) set(P.stk, { at: { visibility: stick ? 'visible' : 'hidden' } })
    if (P.sh) set(P.sh, { at: { transform: `translate(100 198) scale(${(1 - Math.min(.6, up / 260)).toFixed(3)}) translate(-100 -198)`, opacity: up < -4 ? 0 : 1 - Math.min(.7, up / 200) } })
    const sx = 1 + sq * .5, sy = 1 - sq * .5
    rot(P.lL, lL, 76, 160, 0, -up - fL); rot(P.lR, lR, 124, 160, 0, -up - fR)
    set(P.bd, { at: { transform: `translate(100 ${(172 - up - bob).toFixed(2)}) rotate(${lean.toFixed(2)}) scale(${sx.toFixed(3)} ${sy.toFixed(3)}) translate(-100 -172)` } })
    rot(P.aL, aL, 38, 120); rot(P.aR, aR, 162, 118)
    set(P.fc, { at: { transform: `translate(${look[0].toFixed(2)} ${look[1].toFixed(2)})` } })
    set(P.ey, { at: { transform: `translate(0 ${(104 * blink * .92).toFixed(2)}) scale(1 ${(1 - blink * .92).toFixed(3)})`, visibility: happy ? 'hidden' : 'visible' } }); set(P.eh, { at: { visibility: happy ? 'visible' : 'hidden' } })
    set(P.m1, { at: { visibility: mouth === 'smile' ? 'visible' : 'hidden' } }); set(P.m2, { at: { visibility: mouth === 'open' ? 'visible' : 'hidden' } }); set(P.m3, { at: { visibility: mouth === 'flat' ? 'visible' : 'hidden' } })
    P.wh.forEach((w, i) => rot(w, wheel, i ? 176 : 28, 188))
  } }
}
export const walk = (ph, a = 1) => ({ lL: Math.sin(ph) * 24 * a, lR: -Math.sin(ph) * 24 * a, fL: Math.max(0, Math.cos(ph)) * 9 * a, fR: Math.max(0, -Math.cos(ph)) * 9 * a, bob: Math.abs(Math.sin(ph)) * -3 * a + 5 * a * Math.abs(Math.cos(ph)), lean: Math.sin(ph) * 1.6 * a, aL: -Math.sin(ph) * 16 * a, aR: Math.sin(ph) * 9 * a })
export const blinkAt = t => { const c = t % 2.9; return c < .16 ? Math.sin(c / .16 * Math.PI) : 0 }

// Polyline helpers
export const pathD = p => p.map(([x, y], i) => `${i ? 'L' : 'M'}${(+x).toFixed(1)} ${(+y).toFixed(1)}`).join('')
export function polyline(p) { const L = [0]; for (let i = 1; i < p.length; i++) L.push(L[i - 1] + Math.hypot(p[i][0] - p[i - 1][0], p[i][1] - p[i - 1][1])); const T = L.at(-1)
  return { p, T, at(f) { const d = clamp(f) * T; let a = 0, b = L.length - 1; while (b - a > 1) { const m = (a + b) >> 1; L[m] <= d ? a = m : b = m } const q = (d - L[a]) / Math.max(1e-6, L[b] - L[a]); return [lerp(p[a][0], p[b][0], q), lerp(p[a][1], p[b][1], q), Math.atan2(p[b][1] - p[a][1], p[b][0] - p[a][0])] } } }
export const drawn = (n, f, extra = 0) => set(n, { at: { 'stroke-dasharray': '1 1.2', 'stroke-dashoffset': (1 - clamp(f)).toFixed(4), visibility: f <= 0 ? 'hidden' : 'visible' } })
