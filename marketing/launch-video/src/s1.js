import { C, E, k, keys, spring, pulse, lerp, clamp, rand, el, svg, $, $$, set, show, typo, treeSVG, pathD, polyline, drawn } from './lib.js'

export const NIGHT_MOUNTAINS = `<path d="M-40 860 230 520 400 690 690 380 1010 720 1190 560 1460 800 1660 600 1980 880V1100H-40Z" fill="#234538" stroke="#0b1712" stroke-width="7" stroke-linejoin="round"/><path d="m690 380-58 62 38-10 26 28 30-34 34 14Z" fill="#b9d6c8" stroke="#0b1712" stroke-width="6" stroke-linejoin="round"/><path d="m230 520-40 50 30-8 24 22 24-26Z" fill="#b9d6c8" stroke="#0b1712" stroke-width="6" stroke-linejoin="round"/>`

export function night(root, D) {
  const s = el(`<div class="scene" style="background:linear-gradient(#0c1a14,#17342a 62%,#2a5445)"><svg class="full" viewBox="0 0 1920 1080">
    <path d="${D.contours}" fill="none" stroke="#fff" stroke-opacity=".045" stroke-width="2"/><g class="st"></g>
    <g class="moon"><circle cx="1690" cy="170" r="66" fill="#f4f1e6" stroke="#0b1712" stroke-width="7"/><circle cx="1668" cy="150" r="13" fill="#dcd7c2"/><circle cx="1712" cy="186" r="19" fill="#dcd7c2"/><circle cx="1700" cy="138" r="7" fill="#dcd7c2"/></g>
    <g class="mt">${NIGHT_MOUNTAINS}</g>
    <g class="gr"><path d="M-40 900Q900 740 1960 880V1200H-40Z" fill="#173026" stroke="#0b1712" stroke-width="7"/>${treeSVG(70, 690, 2.7, 'opacity=".9"')}${treeSVG(178, 760, 2.0, 'opacity=".9"')}${treeSVG(1760, 700, 2.5, 'opacity=".9"')}${treeSVG(1240, 742, 1.6, 'opacity=".9"')}
      <g class="cab" stroke="#0b1712" stroke-width="7" stroke-linejoin="round"><path d="M1400 860V730h260v134Z" fill="#6b4630"/><path d="M1400 770h260M1400 812h260" stroke-width="4" stroke-opacity=".5"/><path d="M1604 690v-68h38v96" fill="#8a5a3b"/><path d="M1368 740 1530 632l162 108Z" fill="#c0643c"/><circle class="glow" cx="1475" cy="800" r="120" fill="#ffd66b" stroke="none" opacity=".16"/><rect x="1440" y="768" width="70" height="62" rx="8" fill="#ffd66b"/><path d="M1475 768v62M1440 799h70" stroke-width="5"/><rect x="1560" y="766" width="58" height="98" rx="8" fill="#4a2f20"/></g>
      <g class="smk" fill="none" stroke="#dfeee6" stroke-width="7" stroke-linecap="round" opacity=".35"><path d="M1623 600q-16-22 0-44t0-44"/></g></g></svg></div>`, root)
  const st = $(s, '.st'); const stars = Array.from({ length: 70 }, (_, i) => svg(`<circle cx="${rand(i) * 1920}" cy="${rand(i + 99) ** 1.4 * 560}" r="${1.6 + rand(i + 7) * 2.6}" fill="#fff"/>`, st))
  return { s, stars, draw(t, z = 0) {
    stars.forEach((n, i) => set(n, { at: { opacity: (.35 + .45 * Math.sin(t * (1 + rand(i) * 2) + i) ** 2).toFixed(2) } }))
    set($(s, '.mt'), { at: { transform: `translate(${-z * 60} ${190 + z * 300}) scale(${1 + z * .06})` } }); set($(s, '.gr'), { at: { transform: `translate(${-z * 160} ${z * 330}) scale(${1 + z * .16})` } })
    set($(s, '.moon'), { at: { transform: `translate(${-z * 20} ${-t * 3 + z * 26})` } }); set($(s, '.glow'), { at: { r: 120 + 8 * Math.sin(t * 5) } })
    set($(s, '.smk'), { at: { transform: `translate(${Math.sin(t * 1.4) * 5} ${-((t * 18) % 30)})`, opacity: (.4 - ((t * 18) % 30) / 80).toFixed(2) } })
  } }
}

export function scene1(root, D) {
  const { V, de, x, say, num } = D; const s = el('<div class="scene"></div>', root); const N = night(s, D)
  const a = typo(s, x('It’s Friday\nnight.', 'Es ist\nFreitagabend.'), { style: `left:130px;top:${x(310, 262)}px;font-size:${x(158, 140)}px;color:#f4f1e6`, times: de ? say('Es ist Freitagabend.', 0) : [.36, .66, .96] })
  const b = typo(s, x('Tomorrow is\nfinally *free.*', 'Morgen hast du\nendlich *frei.*'), { style: `left:130px;top:${x(310, 262)}px;font-size:${x(158, 134)}px;color:#f4f1e6`, times: de ? say('Morgen hast du endlich frei.', 1.9) : [V('Tomorrow'), V('is'), V('finally'), V('free.')] })
  $$(b.root, '.hl b').forEach(n => n.style.color = '#1f2b25'); $$(b.root, '.hl .u').forEach(n => { n.style.cssText += 'height:1em;bottom:-.02em;left:-.1em;right:-.1em;border-radius:.16em' })
  const cal = el(`<div class="cal"><div class="pg base sat"><div class="hd">${x('SATURDAY', 'SAMSTAG')}</div><svg width="390" height="340" viewBox="0 0 390 340"><g class="ray" stroke="#1f2b25" stroke-width="8" stroke-linecap="round">${Array.from({ length: 12 }, (_, i) => `<path d="M195 ${132 - 92}v-20" transform="rotate(${i * 30} 195 132)"/>`).join('')}</g><circle cx="195" cy="132" r="66" fill="#ffd66b" stroke="#1f2b25" stroke-width="7"/><text x="195" y="300" text-anchor="middle" font-size="40" font-weight="900" fill="#2f6e4c">${x('nothing planned', 'nichts geplant')}</text></svg></div>
    <div class="pg fri"><div class="hd">${x('FRIDAY', 'FREITAG')}</div>${[['9:00', 'Stand-up'], ['11:00', x('Budget call', 'Budgetrunde')], ['14:00', x('Quarter review', 'Quartalszahlen')], ['16:30', x('“Quick sync”', '„Kurzer Call“')]].map(r => `<div class="rw"><em>${r[0]}</em>${r[1]}<i></i></div>`).join('')}<div style="margin:30px 34px 0;font-weight:900;font-size:36px;color:#1f2b25">${x('Done. Finally.', 'Feierabend!')}</div></div>
    <div class="rings"><i></i><i></i><i></i><i></i></div></div>`, s)
  const c = typo(s, x('You want\n*one* good hike.', 'Du willst\n*eine* gute Tour.'), { cls: 'ctr', style: `top:200px;font-size:${x(200, 190)}px;color:#f4f1e6`, times: de ? say('Du willst eine gute Tour.', 3.9) : [V('You'), V('want'), V('one'), V('good'), V('hike.')] })
  $$(c.root, '.hl b').forEach(n => n.style.color = '#1f2b25'); $$(c.root, '.hl .u').forEach(n => { n.style.cssText += 'height:.86em;bottom:.02em;left:-.1em;right:-.1em;border-radius:.16em' })
  // wall of trails
  const wallBox = el('<div class="abs" style="width:1920px;height:1080px;perspective:1700px;overflow:hidden"><div class="wall"></div></div>', s), wall = $(wallBox, '.wall')
  const who = de ? ['für Gipfelsammler', 'für Trailrunner', 'für Frühaufsteher', 'für große Hunde', 'für Camper', 'für Sommer 2019', 'für 12 Personen', 'für Eisbader', 'für Nachteulen', 'für Schnellgeher', 'für Drohnenpiloten', 'für Bergziegen'] : ['for peak baggers', 'for mountain goats', 'for trail runners', 'for early birds', 'for big dogs', 'for camper vans', 'for summer 2019', 'for a group of 12', 'for wild swimmers', 'for night owls', 'for speed hikers', 'for drone pilots']
  const cards = []; const COLS = 8, ROWS = 7
  for (let c = 0; c < COLS; c++) for (let r = 0; r < ROWS; r++) { const i = c * ROWS + r, line = D.maps.checks[(i * 7 + 3) % 24].line
    const n = el(`<div class="tc" style="background:${i % 5 ? '#fff' : '#f4f1e6'}"><div class="m"><svg width="322" height="138" viewBox="0 0 322 138"><path d="M${-20} ${60 + rand(i) * 40}Q${80 + rand(i + 3) * 80} ${rand(i + 4) * 100} 340 ${40 + rand(i + 5) * 60}" fill="none" stroke="#cbd8cf" stroke-width="${14 + rand(i) * 26}"/><path d="${pathD(line.map(([x, y]) => [60 + x * 2.0, 14 + y * 1.1]))}" fill="none" stroke="#7f958a" stroke-width="6" stroke-linejoin="round" stroke-linecap="round"/></svg></div><b>${x('Trail', 'Tour')} ${num(1204 + Math.floor(rand(i + 20) * 47000), 0)}</b><small>★ ${num(3.4 + rand(i + 31) * 1.5)} · ${num(4 + rand(i + 40) * 26)} km · ${Math.round(80 + rand(i + 50) * 1900)} m</small><span>${who[(i * 5) % who.length]}</span></div>`, wall)
    cards.push({ n, tag: $(n, 'span'), c, r, i }) }
  const shade = el('<div class="abs" style="width:1920px;height:1080px;background:linear-gradient(90deg,rgba(12,26,20,.96) 10%,rgba(12,26,20,.80) 46%,rgba(12,26,20,.0) 78%)"></div>', s)
  const d = typo(s, x('Thousands\nof trails.', 'Du bekommst\nTausende.'), { style: `left:130px;top:330px;font-size:${x(190, 164)}px;color:#fff`, times: de ? say('Du bekommst Tausende.', 5.6) : [V('thousands'), V('of'), V('trails')] })
  const e = typo(s, x('Picked for\n*somebody* *else.*', 'Ausgesucht für\n*jemand* *anderen.*'), { style: `left:130px;top:340px;font-size:${x(166, 138)}px;color:#fff`, times: de ? say('Ausgesucht für jemand anderen.', 7.1) : [V('picked'), V('for'), V('somebody'), V('else.')] })
  $$(e.root, '.hl .u').forEach(n => n.style.background = C.orange)
  return t => {
    show(s, t < 9.6); if (t >= 9.6) return
    const z = k(t, 3.7, 2.2, E.io3); N.draw(t, z * .8); show(N.s, t < 6.5)
    a.draw(t, 1.97, { fast: true }); b.draw(t, 3.78, { hlDelay: 0 }); c.draw(t, 5.5, { hlDelay: 0 })
    const cs = spring(t, .5, 1.7, .55), cx = k(t, 3.72, .5, E.in3), fl = k(t, 2.05, .62, E.io3)
    set(cal, { y: (1 - cs) * -760 - cx * 800, r: 4 + (1 - cs) * -10 + Math.sin(t * 1.7) * .7 + cx * 14, o: 1 })
    set($(cal, '.fri'), { css: { transform: `rotateX(${(fl * 178).toFixed(2)}deg)`, visibility: fl > .53 ? 'hidden' : 'visible', filter: `brightness(${1 - fl * .5})` } })
    $$(cal, '.rw i').forEach((n, i) => set(n, { sx: k(t, 1.0 + i * .16, .22, E.io2) })); set($(cal, '.ray'), { at: { transform: `rotate(${t * 14} 195 132)` } })
    // wall
    const w0 = 5.62, on = t > w0 - .1; show(wallBox, on); show(shade, on)
    if (on) {
      const f = k(t, w0, .7, E.out4), trav = 2600 * (1 - Math.exp(-(t - w0) * 1.05)) * 1.0 + (t - w0) * 60
      set(wall, { css: { transform: `translate3d(${(1 - f) * 900 + 240}px,${(1 - f) * 700}px,${-500 + (t - w0) * 60}px) rotateX(${34}deg) rotateZ(${-18 + (t - w0) * .8}deg)` } })
      for (const { n, tag, c, r, i } of cards) {
        const H = ROWS * 278, dir = c % 2 ? 1 : -1; let y = ((r * 278 + dir * trav * (.8 + c * .05)) % H + H) % H - H / 2
        set(n, { x: (c - COLS / 2) * 358, y }); const p = spring(t, V('picked') + rand(i + 9) * .75, 2.6, .5); set(tag, { s: p, o: p > .02 ? 1 : 0, r: -4 + 6 * rand(i) })
      }
      set(shade, { o: k(t, w0, .4) })
    }
    d.draw(t, 7.1, { fast: true }); e.draw(t, 9.4)
  }
}
