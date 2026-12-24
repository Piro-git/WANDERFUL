import { C, E, k, keys, spring, pulse, lerp, clamp, el, svg, $, $$, set, show, typo, icon, blinkAt, walk, buddy, treeSVG, pathD, polyline, drawn } from './lib.js'
import { hill } from './s2.js'

// The measured elevation profile of the Seebensee loop, drawn as a landscape you can look along.
export function scene7(root, D) {
  const { V, de, x, say, num } = D, m = D.maps.loop_run, N = m.prof.length, lo = Math.min(...m.prof), hi = Math.max(...m.prof)
  const X = km => 130 + km / m.km * 1660, Y = e => 905 - (e - lo) / (hi - lo) * 345, at = km => { const i = clamp(km / m.km * (N - 1), 0, N - 1), a = Math.floor(i); return lerp(m.prof[a], m.prof[Math.min(N - 1, a + 1)], i - a) }
  const P = m.prof.map((e, i) => [X(i / (N - 1) * m.km), Y(e)]), line = pathD([[-60, P[0][1] + 6], ...P, [1980, P.at(-1)[1] + 6]]), pl = polyline(P)
  const s = el(`<div class="scene" style="background:linear-gradient(#c4e8db,#e8f5ee 70%)"><svg class="full" viewBox="0 0 1920 1080"><defs><linearGradient id="pg" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#5c9e7b"/><stop offset="1" stop-color="#2c6849"/></linearGradient></defs>
    <g class="sun"><circle cx="1690" cy="330" r="70" fill="#ffd66b" stroke="#1f2b25" stroke-width="6.5"/></g>
    <g class="c1"><path d="M0 60q0-34 40-34 12-24 47-20 34-5 45 24 25 5 25 30Z" fill="#fff" stroke="#1f2b25" stroke-width="5.5" stroke-linejoin="round" transform="translate(1330 330)"/></g>
    <g class="f2" fill="#c7e6d7" stroke="#1f2b25" stroke-width="5" stroke-linejoin="round"><path d="M-80 960 160 640 330 800 560 520 800 790 960 640 1180 860 1420 560 1640 800 1800 660 2020 900V1100H-80Z"/><path d="m560 520-52 60 34-9 24 25 26-30 30 14Z" fill="#fff"/><path d="m1420 560-44 54 32-8 22 22 24-27 24 10Z" fill="#fff"/></g>
    <g class="land">${[[2.3, .9], [2.75, .72], [3.6, 1.0], [8.6, .95], [9.15, .74], [10.2, .9], [11.6, .7]].map(([q, z]) => `<g class="tr" data-x="${X(q)}" data-y="${Y(at(q))}" data-s="${z}">${treeSVG(-20, -76, 1)}</g>`).join('')}
      <path d="${line}V1140H-60Z" fill="url(#pg)"/><path d="${line}" fill="none" stroke="#1f2b25" stroke-width="7.5" stroke-linejoin="round"/>
      <path class="y0" pathLength="1" d="${pathD(P)}" fill="none" stroke="#1f2b25" stroke-width="21" stroke-linecap="round" stroke-linejoin="round"/><path class="y1" pathLength="1" d="${pathD(P)}" fill="none" stroke="#ffd66b" stroke-width="11" stroke-linecap="round" stroke-linejoin="round"/>
      <g class="lake"><path d="M-72 0q72 46 144 0Z" fill="#8fcbe6" stroke="#1f2b25" stroke-width="6" stroke-linejoin="round"/><path d="M-34 12h28M4 18h24" stroke="#fff" stroke-width="5" stroke-linecap="round"/></g>
      <g class="hut" stroke="#1f2b25" stroke-width="5.5" stroke-linejoin="round"><path d="M-40 0V-44H40V0Z" fill="#8a5a3b"/><path d="M-54-40 0-82 54-40Z" fill="#c0643c"/><path d="M-10 0V-28H10V0Z" fill="#ffd66b"/></g>
      <g class="head"><circle r="17" fill="#fff" stroke="#1f2b25" stroke-width="7"/></g><g class="bud"></g></g>
    <g font-weight="800" font-size="27" fill="#fff" class="ax">${[0, 3, 6, 9, 12].map(q => `<path d="M${X(q)} 1008v14" stroke="#fff" stroke-width="4" stroke-linecap="round"/><text x="${X(q)}" y="1056" text-anchor="middle">${q ? q + ' km' : 'Start'}</text>`).join('')}</g></svg></div>`, root)
  const wipe = hill(s, root), bd = buddy($(s, '.bud'))
  const h = typo(s, x('See the *lake,* the *hut* and the *climb*\nbefore you take a step.', 'Sieh den *See,* die *Hütte* und den *Anstieg,*\nbevor du losgehst.'), { style: `left:120px;top:78px;font-size:${x(104, 86)}px`, times: de ? say('Sieh den See, die Hütte und den Anstieg, bevor du losgehst.', 49.4) : [V('See'), V('the', 3), V('lake,'), V('the', 4), V('hut,'), V('and'), V('the', 5), V('climb', 1), V('before'), V('you', 8), V('take'), V('a', 2), V('step.')] })
  const tag = (html, x, y) => ({ n: el(`<div class="tag" style="font-size:36px;padding:7px 24px 10px">${html}</div>`, s), x, y })
  const lakeT = tag(`<svg width="34" height="34" viewBox="0 0 24 24"><path d="M2 9q3-3 6 0t6 0 8 0M2 15q3-3 6 0t6 0 8 0" fill="none" stroke="#2d8fc0" stroke-width="3" stroke-linecap="round"/></svg>Seebensee <span style="color:${C.ink2};font-weight:800">km ${num(4.8)}</span>`, X(4.8), Y(at(4.8)) - 74)
  const hutT = tag(`<svg width="34" height="34" viewBox="0 0 24 24"><path d="M3 12 12 4l9 8M5.5 10.5V20h13v-9.5" fill="#c0643c" stroke="#1f2b25" stroke-width="2.4" stroke-linejoin="round" stroke-linecap="round"/></svg>Coburger Hütte <span style="color:${C.ink2};font-weight:800">km ${num(6.1)}</span>`, X(6.15) + 10, Y(hi) - 116)
  const upT = tag(`${icon(D.icons, 'ascent', 38)}${x('621 m of climb', '621 Höhenmeter')}`, X(8.35) + 30, Y(1790))
  const name = el(`<div class="abs" style="left:1500px;top:470px;text-align:center"></div>`, s)
  const info = el(`<div class="pill" style="font-size:33px;padding:10px 30px 13px;left:120px;top:330px;transform-origin:0 50%">${icon(D.icons, 'loop', 36)}${x('Seebensee Loop', 'Seebensee-Runde')} <span style="color:${C.ink2};font-weight:800">${num(12.6)} km</span></div>`, s); name.remove()
  const T0 = 49.16
  return t => {
    show(s, t > T0 && t < 55.75); if (t <= T0 || t >= 55.75) return
    wipe(t, T0 + .02, .7); h.draw(t, 60); const dr = t - T0
    set($(s, '.f2'), { at: { transform: `translate(${-dr * 9} ${40 - 40 * k(t, T0, 1.2)})` } }); set($(s, '.c1'), { at: { transform: `translate(${-dr * 16} 0)` } }); set($(s, '.sun'), { at: { transform: `translate(0 ${120 * (1 - k(t, T0 + .1, 1.1))})` } })
    const L = V('lake,'), H = V('hut,'), K = V('climb', 1)
    const km = keys(t, [[49.62, 0], [L + .05, 4.8, E.io2], [H + .02, 6.15, E.io2], [H + .5, 6.15], [52.7, 12.6, E.io2]]), f = polyKm(km), hp = pl.at(f)
    drawn($(s, '.y0'), f); drawn($(s, '.y1'), f); set($(s, '.head'), { at: { transform: `translate(${hp[0]} ${hp[1]})`, visibility: km > 0 && km < 12.55 ? 'visible' : 'hidden' } })
    $$(s, '.tr').forEach((n, i) => { const p = spring(t, T0 + .35 + i * .05, 2.2, .5); set(n, { at: { transform: `translate(${n.dataset.x} ${+n.dataset.y + 8}) scale(${(p * 1.5 * n.dataset.s).toFixed(3)})` } }) })
    const lp = spring(t, L, 2.3, .45), hu = spring(t, H, 2.3, .45), kp = spring(t, K, 2.3, .5)
    set($(s, '.lake'), { at: { transform: `translate(${X(4.8)} ${Y(at(4.8)) - 3}) scale(${lp.toFixed(3)})`, visibility: lp > .01 ? 'visible' : 'hidden' } }); set($(s, '.hut'), { at: { transform: `translate(${X(6.15)} ${Y(hi) + 4}) scale(${(hu * 1.05).toFixed(3)})`, visibility: hu > .01 ? 'visible' : 'hidden' } })
    for (const [q, p] of [[lakeT, lp], [hutT, hu], [upT, kp]]) set(q.n, { pre: 'translate(-50%,-100%) ', x: q.x, y: q.y, s: p, o: p > .01 ? 1 : 0 })
    const ip = spring(t, 49.75, 2.2, .55); set(info, { s: ip, o: ip > .01 ? 1 : 0 }); set($(s, '.ax'), { o: k(t, 49.7, .4) })
    // Buddy waits at the start, looks along the line, and only then takes the first step
    const st = V('take') - .05, go = k(t, st, 1.1, E.io2), bx = lerp(X(0) - 14, X(.72), go), kk = clamp((bx - X(0)) / 1660 * m.km, 0, 12)
    bd.pose({ x: bx, y: Y(at(kk)) + 3, s: .98 * spring(t, 49.45, 2, .55), ...walk((t - st) * 13, t > st && go < 1 ? 1 : 0), look: [6, km > 4 && t < st ? -5 : 0], mouth: t > st ? 'open' : 'smile', blink: blinkAt(t + .7) })
  }
  function polyKm(km) { const i = clamp(km / m.km * (N - 1), 0, N - 1), a = Math.floor(i); let d = 0; for (let j = 0; j < a; j++) d += Math.hypot(P[j + 1][0] - P[j][0], P[j + 1][1] - P[j][1]); if (a < N - 1) d += (i - a) * Math.hypot(P[a + 1][0] - P[a][0], P[a + 1][1] - P[a][1]); return d / pl.T }
}
