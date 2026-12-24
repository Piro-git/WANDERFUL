import { C, E, k, keys, spring, pulse, lerp, clamp, el, svg, $, $$, set, show, typo, icon, blinkAt, walk, buddy } from './lib.js'
import { device, detailScreen } from './phone.js'
import { makeTerrain } from './terrain.js'
import { PH } from './s3.js'

export const PR = { x: 1262, y: 59, s: 1.1 } // phone on the right

export async function scene5(root, D) {
  const { V, de, x, say, num } = D
  const s = el(`<div class="scene" style="background:${C.mint}"><svg class="full" viewBox="0 0 1920 1080"><path d="${D.contours}" fill="none" stroke="#2f6e4c" stroke-opacity=".10" stroke-width="2"/></svg></div>`, root)
  const dev = device(s), det = detailScreen(dev, D)
  const w = el(`<div class="scene" style="background:linear-gradient(#bfe6da,#e2f3ea 62%)"><svg class="full sky" viewBox="0 0 1920 1080"><g class="sun"><circle r="74" fill="#ffd66b" stroke="#1f2b25" stroke-width="7"/></g><g class="c1"><path d="M0 60q0-34 40-34 12-24 47-20 34-5 45 24 25 5 25 30Z" fill="#fff" stroke="#1f2b25" stroke-width="5.5" stroke-linejoin="round"/></g><g class="c2"><path d="M0 60q0-34 40-34 12-24 47-20 34-5 45 24 25 5 25 30Z" fill="#fff" stroke="#1f2b25" stroke-width="6" stroke-linejoin="round" transform="scale(.8)"/></g></svg><canvas class="abs" style="width:1920px;height:1080px"></canvas><svg class="full ov" viewBox="0 0 1920 1080"><g class="pin"></g></svg></div>`, root)
  const edge = el(`<div class="abs" style="border:5px solid ${C.ink};pointer-events:none"></div>`, root)
  const canvas = $(w, 'canvas'), scale = +(new URLSearchParams(location.search).get('scale') ?? 1)
  const T = await makeTerrain(canvas, { w: 1920, h: 1080, dpr: scale }); canvas.style.width = '1920px'; canvas.style.height = '1080px'
  const bd = buddy($(w, '.pin'))
  const lakeTag = el(`<div class="tag" style="color:#2d6f9c">Eibsee</div>`, w), topTag = el(`<div class="tag"><svg width="24" height="24" viewBox="0 0 24 24"><path d="M12 4 22 20H2Z" fill="#8a7358" stroke="#1f2b25" stroke-width="2.4" stroke-linejoin="round"/></svg>Zugspitze <span style="color:${C.ink2};font-weight:800">${num(2962, 0)} m</span></div>`, w)
  const c1 = typo(w, x('A real routing engine\ndraws the line.', 'Eine echte Routing-Engine\nzeichnet die Linie.'), { cls: 'ot', style: 'left:90px;top:70px;font-size:118px', times: de ? say('Eine echte Routing-Engine zeichnet die Linie.', 38.4) : [V('a', 1), V('real', 1), V('routing'), V('engine'), V('draws'), V('the', 2), V('line.')] })
  const c2 = typo(w, x('On paths that actually exist.', 'Auf Wegen, die es wirklich gibt.'), { cls: 'ot', style: `left:80px;top:${x(896, 878)}px;font-size:108px`, times: de ? say('Auf Wegen, die es wirklich gibt.', 41) : [V('On', 1), V('paths'), V('that', 1), V('actually'), V('exist.')] })
  const attr = el(`<div class="foot" style="right:28px;bottom:18px;font-size:20px;color:${C.ink};background:rgba(255,255,255,.72);padding:5px 14px;border-radius:12px">${x('© OpenStreetMap contributors · Terrain: Austria DGM, EU-DEM · example route', '© OpenStreetMap-Mitwirkende · Gelände: DGM Österreich, EU-DEM · Beispielroute')}</div>`, w)
  // stats
  const h = typo(s, x('Right *inside* what\nyou asked for.', '*Genau* das,\nwas du wolltest.'), { style: 'left:120px;top:764px;font-size:112px', times: de ? say('Genau das, was du wolltest.', 47.2) : [V('Right'), V('inside'), V('what', 1), V('you', 7), V('asked'), V('for.', 1)] })
  const meter = (top, big, lo, hi, a, b, val, ask, unit) => { const X = v => (v - lo) / (hi - lo) * 1000
    const n = el(`<div class="abs" style="left:120px;top:${top}px;width:1040px"><div class="num" style="font-weight:900;font-size:172px;letter-spacing:-.04em;line-height:1;white-space:nowrap"><span class="v">0</span><span style="font-size:84px;letter-spacing:-.02em"> ${unit}</span></div>
      <svg width="1000" height="96" viewBox="0 0 1000 96" style="margin-top:16px"><rect x="0" y="30" width="1000" height="26" rx="13" fill="#fff" stroke="${C.ink}" stroke-width="4"/><g class="bd"><rect x="${X(a)}" y="30" width="${X(b) - X(a)}" height="26" rx="${a <= lo ? 13 : 5}" fill="${C.meadow}" stroke="${C.ink}" stroke-width="4"/></g><text x="${X((a + b) / 2)}" y="102" text-anchor="middle" font-size="30" font-weight="800" fill="${C.leaf}">${ask}</text><g class="mk"><circle r="25" fill="${C.sun}" stroke="${C.ink}" stroke-width="5"/><path class="ck" pathLength="1" d="M-10 1 -3 8 11 -8" fill="none" stroke="${C.ink}" stroke-width="6.5" stroke-linecap="round" stroke-linejoin="round"/></g></svg></div>`, s)
    return { n, draw(t, at, d, fmt) { const f = k(t, at, d, E.io2), a0 = spring(t, at - .12, 2, .62); set(n, { y: (1 - a0) * 70, o: k(t, at - .12, .15) }); set($(n, '.v'), { text: fmt(val * f) }); const p = k(t, at + .05, d, E.io3), m = k(t, at + d, .3, E.io2)
      set($(n, '.mk'), { at: { transform: `translate(${X(lerp(lo, val, p)).toFixed(1)} 43) scale(${(1 + .35 * pulse(t, at + d, .35)).toFixed(3)})` } }); set($(n, '.ck'), { at: { 'stroke-dasharray': '1 1.2', 'stroke-dashoffset': 1 - m, visibility: m > 0 ? 'visible' : 'hidden' } }) } } }
  const m1 = meter(76, '', 5, 11, 7, 9, 7.3, x('you asked for 7–9 km', 'dein Wunsch: 7–9 km'), 'km'), m2 = meter(400, '', 0, 220, 0, 150, 99, x('you asked for less than 150 m', 'dein Wunsch: unter 150 m'), 'm')
  const loop = el(`<div class="pill" style="font-size:46px;padding:12px 34px 15px;background:${C.sun};transform-origin:0 50%">${icon(D.icons, 'loop', 50)}${x('Loop', 'Rundtour')}</div>`, s)
  // camera: high over the lake, then down and around it until the Zugspitze stands behind
  const lk = D.lk = T.meta.places.find(p => p.t === 'Eibsee'), LP = [(lk.x - .5) * T.M, 0, (lk.y - .5) * T.M]
  const cam = t => { const f = clamp((t - 38) / 6), e = E.io2(f), az = lerp(-58, -4, e) * Math.PI / 180, r = keys(t, [[38, 4.5], [40.6, 3.4], [44, 4.45]]), y = keys(t, [[38, 4.3], [40.9, 1.75], [44, 1.62]])
    return { pos: [LP[0] + Math.sin(az) * r, y, LP[2] - Math.cos(az) * r], look: [LP[0] + .16, keys(t, [[38, 0], [41, .45], [44, .70]]), LP[2] + keys(t, [[38, .05], [41, .55], [44, .7]])], fov: keys(t, [[38, 36], [44, 41]]) } }
  const card = { l: PH.x + 20 * 1.1, t: PH.y + 140 * 1.1, w: 362 * 1.1, h: 180 * 1.1, r: 28 }
  const hero = { l: PR.x, t: PR.y, w: 402 * PR.s, h: 452 * PR.s, r: 60 }
  const LINE = V('draws') - .1
  return t => {
    show(w, t > 37.78 && t < 44.35); show(edge, t > 37.78 && t < 44.35); show(s, t > 42.9 && t < 50.4); if (t <= 37.78 || t >= 50.4) return
    if (t < 44.35) {
      const g = k(t, 37.98, .85, E.io4), b = k(t, 43.0, .64, E.io4), R = q => { const A = g < 1 ? card : hero, m = g < 1 ? g : 1 - b; return lerp(A[q], { l: 0, t: 0, w: 1920, h: 1080, r: 0 }[q], m) }
      const l = R('l'), tp = R('t'), ww = R('w'), hh = R('h')
      set(w, { o: k(t, 37.8, .18, E.lin) * (1 - k(t, 43.78, .3, E.lin)), css: { 'clip-path': `inset(${tp.toFixed(1)}px ${(1920 - l - ww).toFixed(1)}px ${(1080 - tp - hh).toFixed(1)}px ${l.toFixed(1)}px round ${b > 0 ? `${R('r').toFixed(1)}px ${R('r').toFixed(1)}px 0 0` : R('r').toFixed(1) + 'px'})` } })
      set(edge, { x: l - 5, y: tp - 5, o: k(t, 37.8, .18, E.lin) * (1 - b * 3), css: { width: ww + 10 + 'px', height: hh + 10 + 'px', 'border-radius': R('r') + 5 + 'px' } })
      const zoom = Math.max(ww / 1920, hh / 1080) * lerp(1, 1.06, b), zx = l + ww / 2 - 960 * zoom, zy = tp + hh / 2 - 540 * zoom
      const net = k(t, 38.55, .5), prog = keys(t, [[LINE, 0], [LINE + 2.15, 1, E.io2]])
      set(canvas, { x: g < 1 ? 0 : zx, y: g < 1 ? 0 : zy, s: g < 1 ? 1 : zoom, css: { 'transform-origin': '0 0' } })
      T.render({ ...cam(t), net: net * (1 - .45 * k(t, 41.6, .8)), netR: 6.5 * k(t, 38.6, 2.3, E.io2), prog, width: 1 + .15 * k(t, 41, 1), trees: k(t, 38.3, 1.5, E.out2) })
      const on = b <= 0 ? 1 : 1 - k(t, 42.92, .14)
      const p = T.project(T.P(lk.x + .006, lk.y - .002, .02)), z = T.project(T.P(.5676, .6803, .06)), l1 = spring(t, 39.05, 2.2, .55), l2 = spring(t, 41.0, 2.2, .55)
      set(lakeTag, { pre: 'translate(-50%,-100%) ', x: p.x, y: p.y, s: l1, o: l1 > .01 ? on : 0 }); set(topTag, { pre: 'translate(-50%,-100%) ', x: clamp(z.x, 240, 1690), y: Math.max(z.y - 14, 96), s: l2, o: l2 > .01 ? on * (z.y > -60 ? 1 : 0) : 0 })
      const q = T.smooth.getPointAt(clamp(prog, .0001, .9999)), bp = T.project(q), bs = spring(t, LINE - .5, 2.2, .5), dst = Math.hypot(...['x', 'y', 'z'].map((a, i) => q[a] - cam(t).pos[i]))
      bd.pose({ x: bp.x, y: bp.y + 3, s: bs * 2.9 / dst * .72, ...walk(t * 15, prog > 0 && prog < 1 ? 1 : 0), blink: blinkAt(t), mouth: prog >= 1 ? 'open' : 'smile', happy: prog >= 1 }); set($(w, '.pin'), { o: on })
      c1.draw(t, V('On', 1) - .33); c2.draw(t, 42.84, { fast: true }); set(attr, { o: k(t, 39, .4) * (1 - k(t, 42.9, .2)) })
      const sk = cam(t), az = Math.atan2(sk.pos[0] - LP[0], -(sk.pos[2] - LP[2])); set($(w, '.sun'), { at: { transform: `translate(${1560 + az * 420} ${keys(t, [[38, -260], [41.2, 190], [44, 170]])})` } }); set($(w, '.c1'), { at: { transform: `translate(${470 + az * 520} ${keys(t, [[38, -300], [41.2, 60], [44, 60]])})` } }); set($(w, '.c2'), { at: { transform: `translate(${300 + az * 480} ${keys(t, [[38, -300], [41.2, 210], [44, 190]])})` } })
      set($(w, '.sky'), { o: on })
    }
    if (t > 42.9) {
      const a = k(t, 43.0, .66, E.io4), S1 = V('7') - .02, S2 = V('99') - .05, S3 = V('Right')
      const out = k(t, 49.3, .8, E.in3)
      dev.place(PR.x + (1 - a) * 420, PR.y + (1 - a) * 160, PR.s * lerp(1.35, 1, a), { o: k(t, 43.05, .3) }); show(det.s, true)
      det.draw(t, { f: 1, stats: [spring(t, 43.55, 2.2, .55), spring(t, 43.7, 2.2, .55), spring(t, 43.85, 2.2, .55)], km: 7.3 * k(t, S1, .95, E.io2), up: 99 * k(t, S2, .8, E.io2), scroll: 232 * k(t, 47.5, 1.1, E.io3), press: 0 })
      m1.draw(t, S1, .95, v => num(v)); m2.draw(t, S2, .8, v => Math.round(v).toString()); h.draw(t, 60)
      const lp = spring(t, S3 + .75, 2.3, .5); set(loop, { x: 850, y: 120, s: lp, o: lp > .01 ? 1 : 0, r: 3 })
      void out
    }
  }
}
