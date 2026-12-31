// Deterministic renderer: serves this folder, seeks the page frame by frame, pipes frames to ffmpeg.
//   node tools/render.mjs still <outDir> <t1,t2,...> [page]
//   node tools/render.mjs video <out.mp4> [--from 0 --to 46.5 --fps 60 --workers 3 --scale 1 --query "film=f1&lang=de"]
import http from 'node:http'; import fs from 'node:fs'; import path from 'node:path'; import { spawn } from 'node:child_process'; import os from 'node:os'
import puppeteer from 'puppeteer-core'
const ROOT = path.resolve(import.meta.dirname, '..'); const [mode, out, ...rest] = process.argv.slice(2)
const arg = (k, d) => { const i = rest.indexOf('--' + k); return i < 0 ? d : rest[i + 1] }
const SF = '/System/Library/Fonts/SFNSRounded.ttf'
const TYPES = { '.html': 'text/html', '.js': 'text/javascript', '.mjs': 'text/javascript', '.json': 'application/json', '.svg': 'image/svg+xml', '.jpg': 'image/jpeg', '.png': 'image/png', '.woff2': 'font/woff2', '.txt': 'text/plain', '.css': 'text/css' }
const server = http.createServer((q, r) => {
  const u = decodeURIComponent(q.url.split('?')[0])
  if (u === '/system/rounded.ttf' && fs.existsSync(SF)) { r.writeHead(200, { 'content-type': 'font/ttf' }); return fs.createReadStream(SF).pipe(r) } // the app's own typeface, read from macOS, not part of the repository
  const p = path.normalize(path.join(ROOT, u))
  if (!p.startsWith(ROOT) || !fs.existsSync(p) || fs.statSync(p).isDirectory()) { r.writeHead(404); return r.end() }
  r.writeHead(200, { 'content-type': TYPES[path.extname(p)] ?? 'application/octet-stream', 'cache-control': 'no-store' }); fs.createReadStream(p).pipe(r)
}).listen(0, '127.0.0.1')
await new Promise(ok => server.once('listening', ok)); const port = server.address().port
const scale = +arg('scale', 1), fps = +arg('fps', 60)
async function open(page = 'index.html') {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'wf-video-'))
  const b = await puppeteer.launch({ executablePath: '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome', headless: true, userDataDir: dir, timeout: 180000, protocolTimeout: 600000,
    args: ['--use-angle=metal', '--enable-gpu', '--ignore-gpu-blocklist', '--hide-scrollbars', '--force-color-profile=srgb', '--no-first-run', '--disable-extensions', '--disable-background-networking'] })
  const pg = await b.newPage(); await pg.setViewport({ width: 1920, height: 1080, deviceScaleFactor: scale })
  pg.on('console', m => ['error', 'warn'].includes(m.type()) && console.error('[page]', m.text().slice(0, 400))); pg.on('pageerror', e => console.error('[pageerror]', e.message, e.stack?.split('\n')[1]))
  await pg.goto(`http://127.0.0.1:${port}/src/${page}?scale=${scale}&${arg('query', '')}`); await pg.waitForFunction('window.READY===true', { timeout: 90000 })
  return { b, pg, close: async () => { const pr = b.process(); await Promise.race([b.close(), new Promise(ok => setTimeout(ok, 10000))]); pr?.kill('SIGKILL'); fs.rmSync(dir, { recursive: true, force: true, maxRetries: 5, retryDelay: 200 }) } } // Chrome sometimes never confirms its exit
}
if (mode === 'bench') { // milliseconds for drawing and for the screenshot, per moment
  const { pg, close } = await open(); const cdp = await pg.createCDPSession()
  for (const t of out.split(',').map(Number)) { let a = 0, b = 0; for (let i = 0; i < 8; i++) { const t0 = performance.now(); await pg.evaluate(t => window.seek(t), t + i / 60); const t1 = performance.now(); await cdp.send('Page.captureScreenshot', { format: 'jpeg', quality: 97, optimizeForSpeed: true }); a += t1 - t0; b += performance.now() - t1 } console.log(t, 'seek', (a / 8).toFixed(0), 'shot', (b / 8).toFixed(0)) }
  await close()
} else if (mode === 'still') {
  const times = rest[0].split(',').map(Number); fs.mkdirSync(out, { recursive: true }); const { pg, close } = await open(rest[1]?.startsWith('--') ? undefined : rest[1])
  for (const t of times) { await pg.evaluate(t => window.seek(t), t); await pg.screenshot({ path: path.join(out, `t${t.toFixed(2).padStart(6, '0')}.jpg`), type: 'jpeg', quality: 88 }) }
  await close()
} else {
  // The film is drawn in pieces of five seconds. Finished pieces stay, so a stopped run continues where it was.
  const from = +arg('from', 0), to = +arg('to', 46.5), N = Math.round((to - from) * fps), W = +arg('workers', 1), S = 300, base = out.replace(/\.mp4$/, ''); const t0 = Date.now(); let done = 0
  const parts = Array.from({ length: Math.ceil(N / S) }, (_, i) => ({ a: i * S, z: Math.min(N, (i + 1) * S), f: `${base}.part${String(i).padStart(2, '0')}.mkv` })), todo = parts.filter(p => !fs.existsSync(p.f)), M = todo.reduce((n, p) => n + p.z - p.a, 0)
  const tick = setInterval(() => console.log(`${done}/${M} frames, ${((Date.now() - t0) / 1000).toFixed(0)}s`), 30000)
  await Promise.all(Array.from({ length: Math.min(W, todo.length) }, async () => {
    const { pg, close } = await open(); const cdp = await pg.createCDPSession()
    for (let p; (p = todo.shift());) {
      const tmp = p.f.replace(/mkv$/, 'tmp.mkv'), ff = spawn('ffmpeg', ['-v', 'error', '-y', '-f', 'image2pipe', '-c:v', 'mjpeg', '-framerate', String(fps), '-i', '-', '-c:v', 'libx264', '-preset', 'veryfast', '-threads', '3', '-qp', '8', '-pix_fmt', 'yuv444p', tmp], { stdio: ['pipe', 'inherit', 'inherit'] })
      const end = new Promise((ok, no) => ff.on('close', c => c ? no(new Error('ffmpeg ' + c)) : ok()))
      for (let f = p.a; f < p.z; f++) {
        await pg.evaluate(t => window.seek(t), from + f / fps)
        const { data } = await cdp.send('Page.captureScreenshot', { format: 'jpeg', quality: 97, optimizeForSpeed: true })
        if (!ff.stdin.write(Buffer.from(data, 'base64'))) await new Promise(ok => ff.stdin.once('drain', ok)); done++
      }
      ff.stdin.end(); await end; fs.renameSync(tmp, p.f)
    }
    await close()
  }))
  clearInterval(tick); const list = base + '.txt'; fs.writeFileSync(list, parts.map(p => `file '${path.resolve(p.f).replaceAll("'", "'\\''")}'`).join('\n'))
  await new Promise((ok, no) => spawn('ffmpeg', ['-v', 'error', '-y', '-f', 'concat', '-safe', '0', '-i', list, '-c', 'copy', base + '.mkv'], { stdio: 'inherit' }).on('close', c => c ? no(new Error('concat ' + c)) : ok()))
  parts.forEach(p => fs.rmSync(p.f)); fs.rmSync(list); console.log(`done ${N} frames in ${((Date.now() - t0) / 1000).toFixed(0)}s`)
}
server.close(); process.exit(0)
