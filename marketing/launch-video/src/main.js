import * as L from './lib.js'
const J = u => fetch(u).then(r => r.json())
const [maps, timing, icons, guide, contours] = await Promise.all([J('/assets/maps.json'), J('timing.json'), J('/assets/icons.json'), J('/assets/guide.json'), fetch('/assets/contours.txt').then(r => r.text()).then(d => d + '" transform="translate(-60 -34) scale(1.0625)')]) // overscan hides the clipped contour ends
const clean = w => w.toLowerCase().replace(/[^a-z0-9’'.]/g, '').replace(/\.$/, '')
const V = (w, n = 0) => { const hit = timing.words.filter(x => clean(x[0]) === clean(w))[n]; if (!hit) throw new Error(`no word ${w} #${n}`); return hit[1] }
const q = new URLSearchParams(location.search)
const D = { maps, timing, icons, guide, contours, V, variant: q.get('end') ?? 'soon', only: q.get('only') }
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
