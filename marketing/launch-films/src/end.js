// The last card, shared by both films.
import { el, $, set, show, k, E, spring, pulse, typo, buddy, blinkAt } from './lib.js'
export function endCard(stage, D, { scene, from, a, b, cta, legal }) {
  const { x, at, w } = D, s = el(`<div class="scene" style="background:#bfe9f7"><svg class="abs sc" width="402" height="874" viewBox="0 0 402 874" style="transform-origin:0 0"><use href="#w-${scene}"/></svg><div class="scene" style="background:linear-gradient(0deg,rgba(14,58,38,.88) 0,rgba(14,58,38,.72) 22%,rgba(14,58,38,0) 46%)"></div><svg class="full bb"></svg></div>`, stage), bd = buddy($(s, '.bb')), sc = $(s, '.sc')
  const icn = el('<img class="abs" src="/assets/app-icon.svg" style="left:120px;top:142px;width:150px;height:150px;border-radius:34px;box-shadow:0 10px 30px rgba(20,60,45,.25)">', s)
  const name = typo(s, 'Wanderful', { times: w('name'), style: 'left:304px;top:138px;font-size:150px' }), one = typo(s, a[1], { times: w(a[0]), style: 'left:120px;top:346px;font-size:112px' }), two = typo(s, b[1], { times: w(b[0]), style: 'left:120px;top:470px;font-size:112px' })
  const store = el(`<div class="pill" style="left:120px;top:644px;font-size:46px;padding:14px 38px 18px;background:#ffd66b">${x('Coming soon to iPhone', 'Bald im App Store')}</div>`, s), url = el('<div class="p" style="left:120px;top:764px;font-size:60px;font-weight:900;color:#fff;letter-spacing:-.01em">getwanderful.app</div>', s), free = el(`<div class="p" style="left:120px;top:846px;font-size:36px;font-weight:800;color:#fff">${x('Your first route is free, guidance included.', 'Deine erste Route ist kostenlos, inklusive Routenführung.')}</div>`, s)
  const lg = el(`<div class="foot" style="left:120px;bottom:32px;width:1680px;font-size:20px;color:rgba(255,255,255,.94)">${legal}</div>`, s)
  return (t, t0) => {
    const g = k(t, t0, .62, E.io3); show(s, t > t0); if (t <= t0) return
    set(s, { css: { 'clip-path': g >= 1 ? 'none' : `circle(${(g * 2150).toFixed(0)}px at ${from[0]}px ${from[1]}px)` } }); set(sc, { x: 975, y: -140 + 30 * (1 - k(t, t0, 1.6)), s: 2.4 })
    const B = at(b[0]), N = at('name'), j = pulse(t, N + .05, .5) + pulse(t, B + .12, .55)
    bd.pose({ x: 1476, y: 945, s: 2.75, blink: blinkAt(t), mouth: 'open', happy: t > B && t < B + .9, up: 60 * j, sq: .22 * (pulse(t, N + .5, .22) + pulse(t, B + .62, .22)), aL: Math.sin((t - N) * 9) * 22 * (t < B + 1.6 ? 1 : 1 - k(t, B + 1.6, .5)), look: [-4, 1] })
    set(icn, { s: spring(t, N - .12, 2.2, .55) }); name.draw(t); one.draw(t); two.draw(t)
    set(store, { s: spring(t, cta, 2.2, .55), o: k(t, cta, .1) }); set(url, { o: k(t, cta + .22, .3), y: 20 * (1 - k(t, cta + .22, .4)) }); set(free, { o: k(t, cta + .37, .3), y: 20 * (1 - k(t, cta + .37, .4)) }); set(lg, { o: k(t, t0 + 1.1, .5) })
  }
}
