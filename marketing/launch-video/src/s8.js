import { C, E, k, keys, spring, pulse, lerp, clamp, el, svg, $, $$, set, show, typo, icon, blinkAt, walk, buddy, treeSVG, pathD, polyline, drawn } from './lib.js'
import { device, mapSVG, guidanceChrome } from './phone.js'

export function scene8(root, D) {
  const { V, de, x, say, num } = D
  const cols = [['loop_hike', x('Hike it.', 'Wandern.'), C.valley, '#fff', x('Eibsee Loop', 'Eibsee-Runde'), x('7.3 km · 99 m climb', '7,3 km · 99 Hm'), V('Hike', 1)], ['ab_run', x('Run it.', 'Laufen.'), C.sun, C.ink, x('Ehrwald to Eibsee', 'Ehrwald – Eibsee'), x('11.0 km · 498 m climb', '11,0 km · 498 Hm'), V('Run')], ['loop_ride', x('Ride it.', 'Radfahren.'), C.orange, '#fff', x('Eibsee Ride', 'Eibsee-Radtour'), x('22.3 km · 341 m climb', '22,3 km · 341 Hm'), V('Ride')]]
  const s = el('<div class="scene"></div>', root)
  const Cn = cols.map(([key, word, bg, fg, name, st], i) => { const n = el(`<div class="abs" style="left:${i * 640}px;width:641px;height:1080px;background:${bg};color:${fg};overflow:hidden;${i ? `border-left:7px solid ${C.ink}` : ''}"><svg class="abs" width="640" height="1080" viewBox="${i * 640} 0 640 1080"><path d="${D.contours}" fill="none" stroke="${fg}" stroke-opacity=".13" stroke-width="2"/></svg>
      <div class="wd p" style="left:0;width:640px;text-align:center;top:${x(64, 78)}px;font-weight:900;font-size:${x(134, 108)}px;letter-spacing:-.03em">${word}</div>
      <div class="mc abs" style="left:98px;top:262px;width:444px;height:497px;border:5px solid ${C.ink};border-radius:44px;overflow:hidden;box-shadow:0 12px 0 ${C.ink};background:#dfeede"><div style="transform:scale(1.086);transform-origin:0 0;width:402px;height:450px;position:relative"><img class="abs" src="/assets/${key}.jpg" width="402" height="450">${mapSVG(D.maps[key], { w: 8, labels: key === 'loop_hike' ? 1 : 5 })}</div></div>
      <div class="p nm" style="left:0;width:640px;text-align:center;top:884px;font-weight:900;font-size:50px;letter-spacing:-.02em">${name}</div><div class="p nm num" style="left:0;width:640px;text-align:center;top:948px;font-weight:800;font-size:36px;opacity:.92">${st}</div><svg class="abs" width="640" height="1080" viewBox="0 0 640 1080"><g class="bud"></g></svg></div>`, s); return { n, bd: buddy($(n, '.bud'), { bike: i === 2 }), at: cols[i][6] - .1, i } })
  // one hour -> three days
  const b = el(`<div class="scene" style="background:${C.mint}"><svg class="full" viewBox="0 0 1920 1080"><path d="${D.contours}" fill="none" stroke="#2f6e4c" stroke-opacity=".10" stroke-width="2"/></svg></div>`, root); root.insertBefore(b, s)
  const days = [C.leaf, C.orange, '#733d68'], stages = [['Ehrwald', 'Coburger Hütte', 10.8, 1010], ['Coburger Hütte', 'Knorrhütte', 13.6, 809], ['Knorrhütte', 'Garmisch', 17.6, 121]].map(([a, b, d, u]) => [`${a} ${x('to', '–')} ${b}`, `${num(d)} km · +${num(u, 0)} m`])
  const mc = el(`<div class="abs" style="width:814px;height:910px;border:5px solid ${C.ink};border-radius:56px;overflow:hidden;box-shadow:0 14px 0 ${C.ink};background:#dfeede"><div style="transform:scale(2);transform-origin:0 0;width:402px;height:450px;position:relative"><img class="abs" src="/assets/multi_hike.jpg" width="402" height="450">${mapSVG(D.maps.multi_hike, { w: 4.6, labels: 9, days })}</div></div>`, b)
  const h = typo(b, x('*One* *hour*\nor *three* *days.*', '*Eine* *Stunde*\noder *drei* *Tage.*'), { style: `left:110px;top:${x(86, 100)}px;font-size:${x(136, 122)}px`, times: de ? say('Eine Stunde oder drei Tage.', 55.5) : [V('One', 1), V('hour'), V('or'), V('three'), V('days.')] })
  const sl = el(`<svg class="abs" width="800" height="130" viewBox="0 0 800 130" style="left:110px;top:436px"><rect x="10" y="30" width="760" height="24" rx="12" fill="#fff" stroke="${C.ink}" stroke-width="4.5"/><rect class="fl" x="10" y="30" height="24" rx="12" fill="${C.meadow}" stroke="${C.ink}" stroke-width="4.5"/><g font-size="31" font-weight="800" fill="${C.ink2}"><text x="10" y="106">${x('1 hour', '1 Stunde')}</text><text x="770" y="106" text-anchor="end">${x('3 days', '3 Tage')}</text></g><circle class="kn" cy="42" r="31" fill="${C.sun}" stroke="${C.ink}" stroke-width="5.5"/></svg>`, b)
  const rows = stages.map(([a, c], i) => el(`<div class="stk" style="left:110px;top:${596 + i * 126}px;width:770px;height:106px;border-radius:30px"><div class="p" style="left:22px;top:20px;width:58px;height:58px;border-radius:50%;background:${days[i]};color:#fff;font-weight:900;font-size:33px;display:grid;place-items:center;border:4px solid ${C.ink}">${i + 1}</div><div class="p" style="left:102px;top:11px;font-weight:900;font-size:34px;letter-spacing:-.01em">${a}</div><div class="p num" style="left:102px;top:54px;font-weight:700;font-size:28px;color:${C.ink2}">${c}</div></div>`, b))
  const Z = V('One', 1) - .22, OUT = 57.4
  return t => {
    show(s, t > 53.5 && t < Z + .6); show(b, t > Z - .05 && t < 58.3)
    if (t > 53.5 && t < Z + .6) for (const c of Cn) { const a = k(t, c.at, .34, E.out5), o = k(t, Z + c.i * .05, .42, E.in4), q = t - c.at, on = t > c.at; show(c.n, on); if (!on) continue
      set(c.n, { y: (1 - a) * (c.i === 1 ? -1090 : 1090) + o * (c.i === 1 ? 1100 : -1100) }); const p = spring(t, c.at + .08, 2.1, .5)
      set($(c.n, '.wd'), { s: .7 + .3 * p }); set($(c.n, '.mc'), { s: .8 + .2 * p, r: [-2.5, 2, -1.5][c.i] * p }); $$(c.n, '.r,.o').forEach(n => drawn(n, k(t, c.at + .12, .9, E.io2)))
      const go = lerp([90, 60, 60][c.i], [190, 330, 420][c.i], clamp(q / 2.4)) + (c.i === 0 ? 0 : 0), ph = q * [11, 19, 8][c.i]
      c.bd.pose({ x: go, y: 862, s: [.98, .98, .86][c.i] * p, ...walk(ph, c.i === 2 ? .35 : c.i === 1 ? 1.25 : 1), up: c.i === 1 ? Math.abs(Math.sin(ph)) * 22 : 0, r: c.i === 1 ? 5 : 0, wheel: q * 520, mouth: c.i ? 'open' : 'smile', stick: c.i === 0, blink: blinkAt(t + c.i) }) }
    if (t > Z - .05 && t < 58.3) {
      const zo = k(t, OUT, .9, E.in3) * .35, p = spring(t, Z + .08, 1.8, .6), T3 = V('three') - .06
      set(mc, { x: 1000 + (1 - p) * 300 - zo * 500, y: 72, s: 1 + zo * 2.6, r: 1.4 * p * (1 - zo), css: { 'transform-origin': '45% 55%' } }); h.draw(t, OUT - .02)
      const R = $$(mc, '.r'), O = $$(mc, '.o'); R.forEach((n, i) => { const f = k(t, T3 + i * .2, .3, E.io2); drawn(n, f); drawn(O[i], f) }); set($(mc, '.mk'), { o: k(t, Z + .3, .2) })
      const f = k(t, T3 - .1, .62, E.io3), out = k(t, OUT, .35, E.in3); set($(sl, '.kn'), { at: { cx: 41 + 698 * f } }); set($(sl, '.fl'), { at: { width: (31 + 698 * f).toFixed(1) } }); const sp = spring(t, Z + .12, 2, .6); set(sl, { x: 0, y: (1 - sp) * 60, o: k(t, Z + .12, .15) * (1 - out) })
      rows.forEach((n, i) => { const q = spring(t, T3 + .06 + i * .2, 2.2, .55); set(n, { x: (1 - q) * -200 - out * 900, o: q > .02 ? 1 : 0 }) })
    }
  }
}

export function scene9(root, D) {
  const { V, de, x, say } = D, g = D.guide, sm = polyline(g.path.slice(184, 236)), walked = f => (polyline(g.path.slice(0, 185)).T + f * sm.T) / polyline(g.path).T, W = 402, H = 874
  const PX = { x: 1240, y: 59, s: 1.1 }
  const s = el(`<div class="scene" style="background:#cfe5cb"></div>`, root)
  const layer = (parent, dark) => { const w = el(`<div class="abs" style="width:0;height:0"><div class="abs rot" style="transform-origin:0 0"><img src="/assets/guide.jpg" class="abs" width="${g.size}" height="${g.size}" style="max-width:none"><svg class="abs" width="${g.size}" height="${g.size}" viewBox="0 0 ${g.size} ${g.size}" fill="none" stroke-linecap="round" stroke-linejoin="round"><path d="${pathD(g.path)}" stroke="${dark ? 'none' : '#fff'}" stroke-width="15"/><path d="${pathD(g.path)}" stroke="${dark ? 'none' : C.route}" stroke-width="9"/></svg></div></div>`, parent); return $(w, '.rot') }
  const bg = layer(s, true), shade = el(`<div class="scene" style="background:rgba(15,38,28,.62)"></div>`, s); s.insertBefore(shade, bg.parentNode.nextSibling)
  const lineBox = el('<div class="scene" style="-webkit-mask-image:linear-gradient(90deg,transparent 40%,#000 60%)"></div>', s)
  const line = el(`<div class="abs rot2" style="transform-origin:0 0"><svg class="abs" width="${g.size}" height="${g.size}" viewBox="0 0 ${g.size} ${g.size}" fill="none" stroke-linecap="round" stroke-linejoin="round"><path d="${pathD(g.path)}" stroke="${C.ink}" stroke-width="17"/><path d="${pathD(g.path)}" stroke="${C.sun}" stroke-width="10"/></svg></div>`, lineBox)
  const dev = device(s), scr = el('<div class="scr" style="background:#cfe5cb"></div>', dev.scrs), fg = layer(scr, false)
  const me = el(`<svg class="abs" width="120" height="120" viewBox="-60 -60 120 120"><circle class="h" r="34" fill="#0a84ff" fill-opacity=".18"/><path d="M0-34 14-10H-14Z" fill="#0a84ff" fill-opacity=".55"/><circle r="15" fill="#fff" stroke="rgba(0,0,0,.12)"/><circle r="10.5" fill="#0a84ff"/></svg>`, scr), ui = guidanceChrome(dev, D)
  const h = typo(s, x('Then just\nfollow\nthe *line.*', 'Dann folgst\ndu einfach\nder *Linie.*'), { style: `left:120px;top:${x(270, 280)}px;font-size:${x(176, 166)}px;color:#fff`, times: de ? say('Dann folgst du einfach der Linie.', 57.7) : [V('Then', 2), V('just', 1), V('follow'), V('the', 6), V('line.', 1)] }); $$(h.root, '.hl b').forEach(n => n.style.color = C.ink); $$(h.root, '.hl .u').forEach(n => { n.style.cssText += 'height:.86em;bottom:.02em;left:-.08em;right:-.08em;border-radius:.16em' })
  const T0 = 57.46, T1 = 60.6, ring = el(`<svg class="full" viewBox="0 0 1920 1080"><circle cx="1461" cy="499" fill="none" stroke="${C.ink}" stroke-width="15"/></svg>`, root)
  const head = f => { let sx = 0, sy = 0; for (let j = -6; j <= 6; j++) { const a = sm.at(clamp(f + j * .009 + .02)); sx += Math.cos(a[2]); sy += Math.sin(a[2]) } return Math.atan2(sy, sx) }
  return t => {
    const op = k(t, T0, .5, E.io2) * 1620; show(ring, t > T0 && op < 1620); set(ring.firstElementChild, { at: { r: op.toFixed(1) } }); set(s, { css: { 'clip-path': op >= 1620 ? 'none' : `circle(${op.toFixed(1)}px at 1461px 499px)` } }); show(s, t > T0 && t < T1); if (t <= T0 || t >= T1) return
    const f = .06 + (t - T0) * .185, p = sm.at(f), a = -head(f) - Math.PI / 2, deg = a * 180 / Math.PI, i = spring(t, T0 + .12, 1.7, .62)
    const place = (n, cx, cy, sc) => set(n, { css: { transform: `translate(${cx}px,${cy}px) rotate(${deg.toFixed(3)}deg) scale(${sc}) translate(${(-p[0]).toFixed(2)}px,${(-p[1]).toFixed(2)}px)` } })
    const py = 400, X = PX.x + (1 - i) * 260, Y = PX.y + (1 - i) * 700
    place(bg, PX.x + 201 * PX.s, PX.y + py * PX.s, PX.s); place(line, PX.x + 201 * PX.s, PX.y + py * PX.s, PX.s); place(fg, 201, py, 1)
    dev.place(X, Y, PX.s, {}); set(me, { x: 201 - 60, y: py - 60 }); set($(me, '.h'), { at: { r: (34 + 8 * Math.sin(t * 5)).toFixed(1) } }); ui.draw(t, { p: walked(f) }); h.draw(t, 62, { hlDelay: 0 })
  }
}
