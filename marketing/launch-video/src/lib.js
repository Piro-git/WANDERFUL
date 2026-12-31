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

// Trail Buddy, second generation, as a poseable rig (geometry from docs/design/mascot/svg/buddy-wave.svg).
export function buddy(parent, { bike = false, shadow = true } = {}) {
  const boot = '<path d="M-9 -13H8.5C9 -9.5 10 -7.6 13 -6.6 19 -4.8 23 -1.5 23 5H-9.5Z" fill="#c0643c" stroke="#1f2b25" stroke-width="3.2" stroke-linecap="round" stroke-linejoin="round"/><path d="M-10 4.5H22.8C25.4 4.5 25.8 11 22 11H-8.5C-12.4 11 -12.6 4.5 -10 4.5Z" fill="#f4f1e6" stroke="#1f2b25" stroke-width="3.2" stroke-linecap="round" stroke-linejoin="round"/><path d="M-10 -19.5H9.5C13 -19.5 13 -12.5 9.5 -12.5H-10C-13.4 -12.5 -13.4 -19.5 -10 -19.5Z" fill="#f4f1e6" stroke="#1f2b25" stroke-width="3.2" stroke-linecap="round" stroke-linejoin="round"/><path d="M2.5 -7l4-1.4M5.5 -2l4.5-2" fill="none" stroke="#f4f1e6" stroke-width="2.3" stroke-linecap="round" stroke-linejoin="round"/>'
  const g = svg(`<g class="buddy"><g class="all">
    ${shadow ? '<ellipse class="sh" cx="98" cy="200" rx="66" ry="7.5" fill="#000" fill-opacity=".13"/>' : ''}
    ${bike ? `<g class="bike" fill="none" stroke="#1f2b25" stroke-width="7" stroke-linecap="round" stroke-linejoin="round"><g class="wh"><circle cx="28" cy="188" r="33" fill="#fff" fill-opacity=".35"/><path d="M28 155v66M-5 188h66" stroke-width="2.4"/></g><g class="wh"><circle cx="176" cy="188" r="33" fill="#fff" fill-opacity=".35"/><path d="M176 155v66M143 188h66" stroke-width="2.4"/></g><path d="M28 188 62 150h84l30 38M62 150l36 40 48-40M28 188h70" stroke="#c0643c" stroke-width="8"/><path d="M146 152l14-26h24"/></g>` : ''}
    <g class="lL"><path d="M78 164V182" fill="none" stroke="#1f2b25" stroke-width="19.4" stroke-linecap="round" stroke-linejoin="round"/><path d="M78 164V182" fill="none" stroke="#7dbb6a" class="c1" stroke-width="13" stroke-linecap="round" stroke-linejoin="round"/><g class="bL">${boot}</g></g>
    <g class="lR"><path d="M122 164V182" fill="none" stroke="#1f2b25" stroke-width="19.4" stroke-linecap="round" stroke-linejoin="round"/><path d="M122 164V182" fill="none" stroke="#7dbb6a" class="c1" stroke-width="13" stroke-linecap="round" stroke-linejoin="round"/><g transform="translate(123 189)">${boot}</g></g>
    <g class="bd"><g class="aL"><path d="M42 143C24 139 11 122 9.5 103" fill="none" stroke="#1f2b25" stroke-width="19.4" stroke-linecap="round" stroke-linejoin="round"/><path d="M42 143C24 139 11 122 9.5 103" fill="none" stroke="#7dbb6a" class="c1" stroke-width="13" stroke-linecap="round" stroke-linejoin="round"/><g transform="translate(8.56 91.04) rotate(-4.51) scale(1 1)"><path d="M-8.1 13C-8.1 9.6 -11.8 6 -12.4 -0.6 -13.2 -9.6 -7.2 -15.4 0.2 -14.8 6.4 -14.2 9.4 -9.4 9.6 -3.4 11.6 -6.4 15.4 -6.8 17.2 -4 19.4 0 13.4 5.6 9.6 8 8.4 9 8.1 11 8.1 13" fill="#7dbb6a" class="c0" stroke="#1f2b25" stroke-width="3.2" stroke-linecap="round" stroke-linejoin="round"/></g></g><g class="uR"><path d="M160 146C171 146 178 139 182 130" fill="none" stroke="#1f2b25" stroke-width="19.4" stroke-linecap="round" stroke-linejoin="round"/><path d="M160 146C171 146 178 139 182 130" fill="none" stroke="#7dbb6a" class="c1" stroke-width="13" stroke-linecap="round" stroke-linejoin="round"/></g>
    <g transform="translate(0 -7) rotate(-2.5 100 176)"><path d="M100 176C70 176 46 175 36 166C24 154 28 124 40 95C51 68 68 40 91 20C98 13.5 108 11.5 114 16C119.5 20.5 118.5 28 122 37C128 52 149 72 159 96C171 125 176 154 164 166C154 175 130 176 100 176Z" fill="#7dbb6a" class="c0"/><path d="M149.36 78C153.01 83.71 156.38 89.72 159 96C171 125 176 154 164 166C154 175 130 176 100 176C82 176 66 175.6 55 173.6 96 173 134 168 146 152 156 138 156 116 149.36 78Z" fill="#6aa95b" class="c2"/><path d="M100 176C70 176 46 175 36 166C24 154 28 124 40 95C51 68 68 40 91 20C98 13.5 108 11.5 114 16C119.5 20.5 118.5 28 122 37C128 52 149 72 159 96C171 125 176 154 164 166C154 175 130 176 100 176Z" fill="none" stroke="#1f2b25" stroke-width="3.2" stroke-linecap="round" stroke-linejoin="round"/><path d="M57.72 60C66.89 45.19 77.99 31.32 91 20C98 13.5 108 11.5 114 16C119.5 20.5 118.5 28 122 37C125.39 45.47 133.55 55.53 141.82 67C138 76 127.5 76 124.5 66.5 121 79 104.5 80.5 100.5 67.5 95.5 76 83 75.5 79.5 65.5 74 71.5 63 69.5 57.72 60Z" fill="#fff"/><path d="M114 16C119.5 20.5 118.5 28 122 37C125.39 45.47 133.55 55.53 141.82 67C138 76 127.5 76 124.5 66.5 123.4 70.4 121 73.2 118 74.8 121 58 113 42 111 30 110.2 24.6 111.6 19.8 114 16Z" fill="#d9eee6"/><path d="M57.72 60C66.89 45.19 77.99 31.32 91 20C98 13.5 108 11.5 114 16C119.5 20.5 118.5 28 122 37C125.39 45.47 133.55 55.53 141.82 67C138 76 127.5 76 124.5 66.5 121 79 104.5 80.5 100.5 67.5 95.5 76 83 75.5 79.5 65.5 74 71.5 63 69.5 57.72 60Z" fill="none" stroke="#1f2b25" stroke-width="3.2" stroke-linecap="round" stroke-linejoin="round"/>
    <g class="fc"><ellipse cx="59.5" cy="106.5" rx="8.6" ry="5.8" fill="#f3a488"/><ellipse cx="138.5" cy="106.5" rx="8.6" ry="5.8" fill="#f3a488"/><g class="ey"><ellipse cx="77" cy="93" rx="8.2" ry="10.6" fill="#1f2b25"/><circle cx="79.6" cy="89" r="3.5" fill="#fff"/><circle cx="74.4" cy="97.4" r="1.6" fill="#fff"/><ellipse cx="121" cy="93" rx="8.2" ry="10.6" fill="#1f2b25"/><circle cx="123.6" cy="89" r="3.5" fill="#fff"/><circle cx="118.4" cy="97.4" r="1.6" fill="#fff"/></g>
    <g class="eh" fill="none" stroke="#1f2b25" stroke-width="4.2" stroke-linecap="round"><path d="M69 95q8-12 16 0M113 95q8-12 16 0"/></g>
    <path class="m1" d="M89 104.5q10 9.5 20 0" fill="none" stroke="#1f2b25" stroke-width="3.6" stroke-linecap="round"/><g class="m2"><path d="M88 103Q99 106.6 110 103 109.6 117.4 99 117.4 88.4 117.4 88 103Z" fill="#1f2b25" stroke="#1f2b25" stroke-width="3" stroke-linecap="round" stroke-linejoin="round"/><path d="M92.2 112.6Q99 107.4 105.8 112.6 103.4 116.4 99 116.4 94.6 116.4 92.2 112.6Z" fill="#ff8f86"/></g><path class="m3" d="M91 109h16" fill="none" stroke="#1f2b25" stroke-width="3.6" stroke-linecap="round"/></g>
    <path d="M95 144C88 150 83.5 156 81 165.5 87 164 92 165 96.5 169 100.5 162 101.5 154 101 145Z" fill="#c0643c" stroke="#1f2b25" stroke-width="3.2" stroke-linecap="round" stroke-linejoin="round"/><path d="M102 144C110 149 116.5 155 119.6 163.4 113.5 162.8 108.5 164.4 104.5 168.2 100.5 161 99.4 154 99.6 145Z" fill="#c0643c" stroke="#1f2b25" stroke-width="3.2" stroke-linecap="round" stroke-linejoin="round"/><path d="M35.4 105C53 119 73 130.5 95 136.5V147C69 142.5 45 131.5 28.6 117.6 29.6 112.6 32 108 35.4 105Z" fill="#c0643c" stroke="#1f2b25" stroke-width="3.2" stroke-linecap="round" stroke-linejoin="round"/><path d="M163.8 105C147 119 127 130.5 105 136.5V147C131 142.5 155 131.5 171.2 117.6 170 112.6 167.4 108 163.8 105Z" fill="#c0643c" stroke="#1f2b25" stroke-width="3.2" stroke-linecap="round" stroke-linejoin="round"/><path d="M43 119.4C57 129 71 135.6 86 140M156.4 119.4C143 129 129 135.6 114 140" fill="none" stroke="#a34f2c" stroke-width="2.4" stroke-linecap="round" stroke-linejoin="round"/><path d="M91.5 142.4C91.5 136.8 95 134 100.2 134S109 136.8 109 142.4 105.6 151 100.2 151 91.5 148 91.5 142.4Z" fill="#e9d3a6" stroke="#1f2b25" stroke-width="3.2" stroke-linecap="round" stroke-linejoin="round"/></g>
    <g class="aR">${bike ? '' : '<g class="stk"><path d="M185 60L180 197" fill="none" stroke="#1f2b25" stroke-width="11.2" stroke-linecap="round" stroke-linejoin="round"/><path d="M185 60L180 197" fill="none" stroke="#8a5a3b" stroke-width="6" stroke-linecap="round" stroke-linejoin="round"/><g class="bi"><g transform="translate(185.5 49) scale(0.86 0.86) rotate(0)"><path d="M8 3L18.5 -3 17.5 5.5Z" fill="#f0b548" stroke="#1f2b25" stroke-width="2.6" stroke-linecap="round" stroke-linejoin="round"/><path d="M-10 -5.6L-18.5 -1.6 -10.2 2.2Z" fill="#e8863f" stroke="#1f2b25" stroke-width="2.4" stroke-linecap="round" stroke-linejoin="round"/><path d="M-11 0C-11 -8 -5 -12.5 1 -12.5 8 -12.5 12.5 -7 12.5 0 12.5 7 7 10.5 0 10.5S-11 7 -11 0Z" fill="#ffd66b" stroke="#1f2b25" stroke-width="2.8" stroke-linecap="round" stroke-linejoin="round"/><path d="M1 0C4 -3 9 -2.4 11 0 9 5 3.6 5.6 1 0Z" fill="#f0b548" stroke="#1f2b25" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"/><circle cx="-4.4" cy="-4.4" r="1.9" fill="#1f2b25"/></g></g></g>'}<g transform="translate(182.4 127) rotate(2) scale(1 1)"><path d="M-10 1C-11 -6 -6.5 -10 0 -10S11 -6.5 11 0 7 10 0 10 -9.2 7 -10 1Z" fill="#7dbb6a" class="c0" stroke="#1f2b25" stroke-width="3.2" stroke-linecap="round" stroke-linejoin="round"/><path d="M10.4 -2.6H3.4M10.4 3.2H4" fill="none" stroke="#1f2b25" stroke-width="2.6" stroke-linecap="round" stroke-linejoin="round"/></g></g></g></g></g>`, parent)
  const q = s => g.querySelector(s), P = { sh: q('.sh'), lL: q('.lL'), lR: q('.lR'), bL: q('.bL'), bd: q('.bd'), aL: q('.aL'), uR: q('.uR'), aR: q('.aR'), stk: q('.stk'), bi: q('.bi'), fc: q('.fc'), ey: q('.ey'), eh: q('.eh'), m1: q('.m1'), m2: q('.m2'), m3: q('.m3'), wh: [...g.querySelectorAll('.wh')] }
  const rot = (n, a, x, y, dx = 0, dy = 0) => set(n, { at: { transform: `translate(${dx.toFixed(2)} ${dy.toFixed(2)}) rotate(${a.toFixed(2)} ${x} ${y})` } }), vis = (n, on) => n && set(n, { at: { visibility: on ? 'visible' : 'hidden' } })
  return { g, tint(c) {
    const dark = '#' + [1, 3, 5].map((i, n) => Math.round(parseInt(c.slice(i, i + 2), 16) * .87 + [31, 43, 37][n] * .13).toString(16).padStart(2, '0')).join('')
    g.querySelectorAll('.c0').forEach(n => n.setAttribute('fill', c)); g.querySelectorAll('.c1').forEach(n => n.setAttribute('stroke', c)); g.querySelectorAll('.c2').forEach(n => n.setAttribute('fill', dark)) }, pose(p) {
    const { x = 0, y = 0, s = 1, r = 0, lL = 0, lR = 0, fL = 0, fR = 0, aL = 0, aR = 0, bob = 0, lean = 0, sq = 0, up = 0, look = [0, 0], blink = 0, mouth = 'smile', flip = 1, wheel = 0, happy = false, stick = true, go = false } = p
    set(g, { at: { transform: `translate(${(+x).toFixed(2)} ${(+y).toFixed(2)}) rotate(${(+r).toFixed(2)}) scale(${(s * flip).toFixed(4)} ${s.toFixed(4)}) translate(-100 -198)` } })
    vis(P.stk, stick)
    if (P.sh) set(P.sh, { at: { transform: `translate(98 200) scale(${(1 - Math.min(.6, up / 260)).toFixed(3)}) translate(-98 -200)`, opacity: up < -4 ? 0 : 1 - Math.min(.7, up / 200) } })
    const sx = 1 + sq * .5, sy = 1 - sq * .5
    rot(P.lL, lL, 78, 164, 0, -up - fL); rot(P.lR, lR, 122, 164, 0, -up - fR)
    // Standing, the left boot points outwards; walking, both point ahead.
    set(P.bL, { at: { transform: go || bike ? 'translate(77 189)' : 'translate(75 189) scale(-1 1) rotate(-10)' } })
    set(P.bd, { at: { transform: `translate(100 ${(172 - up - bob).toFixed(2)}) rotate(${lean.toFixed(2)}) scale(${sx.toFixed(3)} ${sy.toFixed(3)}) translate(-100 -172)` } })
    // The raised mitten sits close to the head, so waving in takes a smaller turn than waving out.
    rot(P.aL, aL > 0 ? aL * .5 : aL * .9, 42, 143); rot(P.uR, aR, 160, 146); rot(P.aR, aR, 160, 146)
    if (P.bi) set(P.bi, { at: { transform: `translate(0 ${(-Math.min(26, up * .3)).toFixed(2)})` } })
    set(P.fc, { at: { transform: `translate(${(look[0] * .8).toFixed(2)} ${look[1].toFixed(2)})` } })
    set(P.ey, { at: { transform: `translate(0 ${(93 * blink * .92).toFixed(2)}) scale(1 ${(1 - blink * .92).toFixed(3)})` } }); vis(P.ey, !happy); vis(P.eh, happy)
    vis(P.m1, mouth === 'smile'); vis(P.m2, mouth === 'open'); vis(P.m3, mouth === 'flat')
    P.wh.forEach((w, i) => rot(w, wheel, i ? 176 : 28, 188))
  } }
}
export const walk = (ph, a = 1) => ({ go: a > 0, lL: Math.sin(ph) * 24 * a, lR: -Math.sin(ph) * 24 * a, fL: Math.max(0, Math.cos(ph)) * 9 * a, fR: Math.max(0, -Math.cos(ph)) * 9 * a, bob: Math.abs(Math.sin(ph)) * -3 * a + 5 * a * Math.abs(Math.cos(ph)), lean: Math.sin(ph) * 1.6 * a, aL: -Math.sin(ph) * 16 * a, aR: Math.sin(ph) * 9 * a })
export const blinkAt = t => { const c = t % 2.9; return c < .16 ? Math.sin(c / .16 * Math.PI) : 0 }

// Polyline helpers
export const pathD = p => p.map(([x, y], i) => `${i ? 'L' : 'M'}${(+x).toFixed(1)} ${(+y).toFixed(1)}`).join('')
export function polyline(p) { const L = [0]; for (let i = 1; i < p.length; i++) L.push(L[i - 1] + Math.hypot(p[i][0] - p[i - 1][0], p[i][1] - p[i - 1][1])); const T = L.at(-1)
  return { p, T, at(f) { const d = clamp(f) * T; let a = 0, b = L.length - 1; while (b - a > 1) { const m = (a + b) >> 1; L[m] <= d ? a = m : b = m } const q = (d - L[a]) / Math.max(1e-6, L[b] - L[a]); return [lerp(p[a][0], p[b][0], q), lerp(p[a][1], p[b][1], q), Math.atan2(p[b][1] - p[a][1], p[b][0] - p[a][0])] } } }
export const drawn = (n, f, extra = 0) => set(n, { at: { 'stroke-dasharray': '1 1.2', 'stroke-dashoffset': (1 - clamp(f)).toFixed(4), visibility: f <= 0 ? 'hidden' : 'visible' } })
