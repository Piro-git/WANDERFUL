// One page, two films, two languages: ?film=f1|f2&lang=de|en. window.seek(t) draws any moment.
const J = u => fetch(u).then(r => r.json())
const q = new URLSearchParams(location.search), film = q.get('film') ?? 'f1', de = q.get('lang') !== 'en'
const [timing, kit, map, icons, contours, checks] = await Promise.all([J(`timing/${film}.${de ? 'de' : 'en'}.json`), J('/assets/kit.json'), J('/assets/ilsenburg.json'), J('/assets/icons.json'), fetch('/assets/contours.txt').then(r => r.text()), J('/assets/checks.json')])
document.documentElement.lang = de ? 'de' : 'en'
document.getElementById('kit').innerHTML = kit.defs + `<svg width="0" height="0"><defs>${Object.entries(kit.wide).map(([k, v]) => `<g id="w-${k}">${v}</g>`).join('')}</defs></svg>`
const P = timing.phrases, num = (v, d = 1) => v.toLocaleString(de ? 'de-DE' : 'en-US', { minimumFractionDigits: d, maximumFractionDigits: d })
const D = { de, x: (en, ger) => de ? ger : en, num, kit, map, icons, checks, contours: contours + '" transform="translate(-60 -34) scale(1.0625)', P, end: timing.end, env: timing.env ?? [],
  at: id => P[id].t, off: id => P[id].e, w: (...ids) => ids.flatMap(i => P[i].words.map(w => w[1])), scale: +(q.get('scale') ?? 1) }
await Promise.all(['900 40px Nunito', '700 40px Nunito', '800 30px AppRounded', '700 20px AppRounded'].map(f => document.fonts.load(f).catch(() => {})))
const { default: make } = await import(`./${film}.js`)
const draws = await make(document.getElementById('stage'), D)
window.seek = async t => { for (const d of draws) await d(t) }
await window.seek(0); await Promise.all([...document.images].map(i => i.decode().catch(() => {}))); window.READY = true
