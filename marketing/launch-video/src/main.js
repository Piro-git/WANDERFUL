const J = u => fetch(u).then(r => r.json())
const q = new URLSearchParams(location.search), de = q.get('lang') === 'de' // ?lang=de plays the German film
const [maps, timing, icons, guide, contours, more] = await Promise.all([J('/assets/maps.json'), J(de ? 'timing.de.json' : 'timing.json'), J('/assets/icons.json'), J('/assets/guide.json'), fetch('/assets/contours.txt').then(r => r.text()).then(d => d + '" transform="translate(-60 -34) scale(1.0625)'), de ? J('/assets/maps.de.json') : {}]) // overscan hides the clipped contour ends
const clean = w => w.toLowerCase().replace(/[^a-z0-9’'.]/g, '').replace(/\.$/, '')
// start of the nth English word; the German film maps the same cues to its own voice
const V = (w, n = 0) => { if (de) { const c = timing.cues[clean(w)]?.[n]; if (c == null) throw new Error(`no cue ${w} #${n}`); return c } const hit = timing.words.filter(x => clean(x[0]) === clean(w))[n]; if (!hit) throw new Error(`no word ${w} #${n}`); return hit[1] }
// start times for a German line, read off the voice from second `from` onwards
const word = w => w.toLowerCase().replace(/[^a-zäöüß0-9]/g, '')
const say = (text, from) => { let i = timing.words.findIndex(x => x[1] >= from - .12); return text.split(/\s+/).map(tk => { const parts = tk.split('-').map(word).filter(Boolean); let at; for (const p of parts) { while (i < timing.words.length && word(timing.words[i][0]) !== p) i++; if (i >= timing.words.length) throw new Error(`not spoken: ${tk}`); at ??= timing.words[i++][1] } return at }) }
const num = (v, d = 1) => v.toLocaleString(de ? 'de-DE' : 'en-US', { minimumFractionDigits: d, maximumFractionDigits: d })
document.documentElement.lang = de ? 'de' : 'en'
const D = { de, x: (en, ger) => de ? ger : en, say, num, maps: { ...maps, ...more }, timing, icons, guide, contours, V, variant: q.get('end') ?? 'soon', only: q.get('only') }
const stage = document.getElementById('stage')
await document.fonts.load('900 40px Nunito'); await document.fonts.load('700 40px Nunito')
const mods = ['s1', 's2', 's3', 's5', 's7', 's8', 's10']
const names = { s1: ['scene1'], s2: ['scene2'], s3: ['scene3'], s5: ['scene5'], s7: ['scene7'], s8: ['scene8', 'scene9'], s10: ['scene10', 'scene11'] }
const draws = []
for (const m of mods) { let mod; try { mod = await import(`./${m}.js`) } catch (e) { console.error(m, e.message); continue } for (const n of names[m]) if (mod[n]) draws.push(await mod[n](stage, D)) }
window.seek = async t => { for (const d of draws) d(t) }
await window.seek(0)
await Promise.all([...document.images].map(i => i.decode().catch(() => {})))
window.READY = true
