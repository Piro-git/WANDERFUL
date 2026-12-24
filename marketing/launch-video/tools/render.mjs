// Deterministic renderer: serves this folder, seeks the page frame by frame, pipes frames to ffmpeg.
//   node tools/render.mjs still <outDir> <t1,t2,...> [page]
//   node tools/render.mjs video <out.mp4> [--from 0 --to 77.6 --fps 60 --workers 3 --scale 1 --query end=launch]
import http from 'node:http'; import fs from 'node:fs'; import path from 'node:path'; import { spawn } from 'node:child_process'; import os from 'node:os'
import puppeteer from 'puppeteer-core'
const ROOT = path.resolve(import.meta.dirname, '..'); const [mode, out, ...rest] = process.argv.slice(2)
const arg = (k, d) => { const i = rest.indexOf('--' + k); return i < 0 ? d : rest[i + 1] }
const TYPES = { '.html': 'text/html', '.js': 'text/javascript', '.mjs': 'text/javascript', '.json': 'application/json', '.svg': 'image/svg+xml', '.jpg': 'image/jpeg', '.png': 'image/png', '.woff2': 'font/woff2', '.txt': 'text/plain', '.css': 'text/css' }
const server = http.createServer((q, r) => {
  const p = path.normalize(path.join(ROOT, decodeURIComponent(q.url.split('?')[0])))
  if (!p.startsWith(ROOT) || !fs.existsSync(p) || fs.statSync(p).isDirectory()) { r.writeHead(404); return r.end() }
  r.writeHead(200, { 'content-type': TYPES[path.extname(p)] ?? 'application/octet-stream', 'cache-control': 'no-store' }); fs.createReadStream(p).pipe(r)
}).listen(0, '127.0.0.1')
await new Promise(ok => server.once('listening', ok)); const port = server.address().port
const scale = +arg('scale', 1), fps = +arg('fps', 60)
async function open(page = 'index.html') {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'wf-video-'))
  const b = await puppeteer.launch({ executablePath: '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome', headless: true, userDataDir: dir,
    args: ['--use-angle=metal', '--enable-gpu', '--ignore-gpu-blocklist', '--hide-scrollbars', '--force-color-profile=srgb', '--no-first-run', '--disable-extensions', '--disable-background-networking'] })
  const pg = await b.newPage(); await pg.setViewport({ width: 1920, height: 1080, deviceScaleFactor: scale })
  pg.on('console', m => ['error', 'warn'].includes(m.type()) && console.error('[page]', m.text().slice(0, 400))); pg.on('pageerror', e => console.error('[pageerror]', e.message, e.stack?.split('\n')[1]))
  await pg.goto(`http://127.0.0.1:${port}/src/${page}?scale=${scale}&${arg('query', '')}`); await pg.waitForFunction('window.READY===true', { timeout: 90000 })
  return { b, pg, close: async () => { const pr = b.process(); await Promise.race([b.close(), new Promise(ok => setTimeout(ok, 10000))]); pr?.kill('SIGKILL'); fs.rmSync(dir, { recursive: true, force: true, maxRetries: 5, retryDelay: 200 }) } } // Chrome sometimes never confirms its exit
}
if (mode === 'still') {
  const times = rest[0].split(',').map(Number); fs.mkdirSync(out, { recursive: true }); const { pg, close } = await open(rest[1]?.startsWith('--') ? undefined : rest[1])
  for (const t of times) { await pg.evaluate(t => window.seek(t), t); await pg.screenshot({ path: path.join(out, `t${t.toFixed(2).padStart(6, '0')}.jpg`), type: 'jpeg', quality: 88 }) }
  await close()
} else {
  const from = +arg('from', 0), to = +arg('to', 77.6), N = Math.round((to - from) * fps), W = +arg('workers', 3); const t0 = Date.now(); let done = 0
  const parts = Array.from({ length: W }, (_, i) => [Math.floor(N * i / W), Math.floor(N * (i + 1) / W)]); const files = parts.map((_, i) => out.replace(/\.mp4$/, `.part${i}.mkv`))
  const tick = setInterval(() => console.log(`${done}/${N} frames, ${((Date.now() - t0) / 1000).toFixed(0)}s`), 30000)
  await Promise.all(parts.map(async ([a, z], i) => {
    const { pg, close } = await open(); const cdp = await pg.createCDPSession()
    const ff = spawn('ffmpeg', ['-v', 'error', '-y', '-f', 'image2pipe', '-c:v', 'mjpeg', '-framerate', String(fps), '-i', '-', '-c:v', 'libx264', '-preset', 'veryfast', '-qp', '8', '-pix_fmt', 'yuv444p', files[i]], { stdio: ['pipe', 'inherit', 'inherit'] })
    const end = new Promise((ok, no) => ff.on('close', c => c ? no(new Error('ffmpeg ' + c)) : ok()))
    for (let f = a; f < z; f++) {
      await pg.evaluate(t => window.seek(t), from + f / fps)
      const { data } = await cdp.send('Page.captureScreenshot', { format: 'jpeg', quality: 97, optimizeForSpeed: true })
      if (!ff.stdin.write(Buffer.from(data, 'base64'))) await new Promise(ok => ff.stdin.once('drain', ok)); done++
    }
    ff.stdin.end(); await end; await close()
  }))
  clearInterval(tick); const list = out + '.txt'; fs.writeFileSync(list, files.map(f => `file '${path.resolve(f)}'`).join('\n'))
  await new Promise((ok, no) => spawn('ffmpeg', ['-v', 'error', '-y', '-f', 'concat', '-safe', '0', '-i', list, '-c', 'copy', out.replace(/\.mp4$/, '.mkv')], { stdio: 'inherit' }).on('close', c => c ? no(new Error('concat')) : ok()))
  files.forEach(f => fs.rmSync(f)); fs.rmSync(list); console.log(`done ${N} frames in ${((Date.now() - t0) / 1000).toFixed(0)}s`)
}
server.close(); process.exit(0)
