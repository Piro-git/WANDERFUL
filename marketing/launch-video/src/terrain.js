// Real terrain around Eibsee and the Zugspitze, drawn in the Wanderful illustration style.
import * as THREE from 'three'
THREE.ColorManagement.enabled = false

const KM = 1.22                                  // vertical exaggeration
const BASE = 973                                 // lake level, metres

export async function makeTerrain(canvas, { w, h, dpr = 1 }) {
  const [meta, buf, net] = await Promise.all([
    fetch('/assets/terrain.json').then(r => r.json()),
    fetch('/assets/terrain.u16').then(r => r.arrayBuffer()),
    fetch('/assets/network.json').then(r => r.json())])
  const n = meta.n, M = meta.metres / 1000
  const raw = new Uint16Array(buf), H = new Float32Array(n * n)
  for (let i = 0; i < raw.length; i++) H[i] = raw[i] / meta.scale + meta.base
  const hAt = (u, v) => {
    const x = Math.min(n - 1.001, Math.max(0, u * n - .5)), y = Math.min(n - 1.001, Math.max(0, v * n - .5))
    const x0 = x | 0, y0 = y | 0, fx = x - x0, fy = y - y0, i = y0 * n + x0
    return (H[i] * (1 - fx) + H[i + 1] * fx) * (1 - fy) + (H[i + n] * (1 - fx) + H[i + n + 1] * fx) * fy
  }
  const P = (u, v, lift = 0) => new THREE.Vector3((u - .5) * M, (hAt(u, v) - BASE) / 1000 * KM + lift, (v - .5) * M)

  const renderer = new THREE.WebGLRenderer({ canvas, alpha: true, antialias: false, preserveDrawingBuffer: true, premultipliedAlpha: true })
  renderer.setPixelRatio(dpr); renderer.setSize(w, h, false)
  renderer.outputColorSpace = THREE.LinearSRGBColorSpace
  const scene = new THREE.Scene()
  const cam = new THREE.PerspectiveCamera(34, w / h, .05, 40)

  const loadTex = src => new Promise(ok => new THREE.TextureLoader().load(src, t => { t.anisotropy = 16; t.colorSpace = THREE.NoColorSpace; ok(t) }))
  const map = await loadTex('/assets/terrain.jpg')
  const hTex = new THREE.DataTexture(H, n, n, THREE.RedFormat, THREE.FloatType)
  hTex.minFilter = hTex.magFilter = THREE.LinearFilter; hTex.needsUpdate = true

  // Every mapped path around the lake, painted once and revealed from the start point outwards.
  const [ru0, rv0] = [meta.route[0][0], meta.route[0][1]]
  const lake = meta.places.find(p => p.t === 'Eibsee')
  const win = .32, nx0 = lake.x - win / 2, ny0 = lake.y - win / 2
  const nc = document.createElement('canvas'); nc.width = nc.height = 4096
  const g = nc.getContext('2d'); g.fillStyle = '#000'; g.fillRect(0, 0, 4096, 4096); g.lineCap = g.lineJoin = 'round'
  for (const [k, l] of net) {
    g.strokeStyle = k === 1 ? '#fff' : '#999'; g.lineWidth = k === 1 ? 7 : 8
    g.beginPath(); l.forEach(([x, y], i) => g[i ? 'lineTo' : 'moveTo']((x - nx0) / win * 4096, (y - ny0) / win * 4096)); g.stroke()
  }
  const nTex = new THREE.CanvasTexture(nc); nTex.flipY = false; nTex.anisotropy = 16; nTex.colorSpace = THREE.NoColorSpace

  const geo = new THREE.PlaneGeometry(M, M, n - 1, n - 1); geo.rotateX(-Math.PI / 2)
  const pos = geo.attributes.position
  for (let j = 0, i = 0; j < n; j++) for (let k = 0; k < n; k++, i++) pos.setY(i, (hAt((k) / (n - 1), j / (n - 1)) - BASE) / 1000 * KM)
  const U = {
    map: { value: map }, hTex: { value: hTex }, nTex: { value: nTex }, net: { value: 0 }, netR: { value: 0 },
    start: { value: new THREE.Vector2(ru0, rv0) }, win: { value: new THREE.Vector3(nx0, ny0, win) },
    fogC: { value: new THREE.Color('#dff1e7') }, dim: { value: 0 }, M: { value: M }, detail: { value: 1 },
  }
  const terrain = new THREE.Mesh(geo, new THREE.ShaderMaterial({
    uniforms: U,
    vertexShader: `varying vec2 vU; varying vec3 vW; void main(){ vU = vec2(uv.x, 1.-uv.y); vW = position; gl_Position = projectionMatrix*modelViewMatrix*vec4(position,1.); }`,
    fragmentShader: `
      uniform sampler2D map,hTex,nTex; uniform float net,netR,dim,M,detail; uniform vec2 start; uniform vec3 win,fogC; varying vec2 vU; varying vec3 vW;
      float ht(vec2 p){ return texture2D(hTex,p).r; }
      void main(){
        float e = 1.5/512., m = M*1000.*2.*e;
        float h = ht(vU);
        vec3 nrm = normalize(vec3((ht(vU-vec2(e,0.))-ht(vU+vec2(e,0.)))/m*1.35, 1., (ht(vU-vec2(0.,e))-ht(vU+vec2(0.,e)))/m*1.35));
        vec3 base = texture2D(map, vec2(vU.x,1.-vU.y)).rgb;
        bool water = base.b > base.r + .14;
        vec3 forest = vec3(.36,.62,.48), mint = vec3(.655,.835,.745), snow = vec3(1.), meadow = vec3(.80,.90,.78);
        float g = dot(base, vec3(.33));
        vec3 col = mix(base, base*vec3(.78,.93,.84), .75);
        col = mix(col, mint*(.72+.36*g), smoothstep(1250.,1750.,h)*.92);
        float sn = smoothstep(2080.,2140., h + 150.*(nrm.y-.75) + 46.*sin(vU.x*143.+2.*sin(vU.y*91.)) + 30.*sin(vU.x*331.+vU.y*207.));
        col = mix(col, snow, sn);
        vec3 L = normalize(vec3(-.62,.62,-.30));
        float d = dot(nrm, L);
        float s = smoothstep(.18,.34,d)*.55 + smoothstep(.52,.70,d)*.45;
        vec3 shade = mix(vec3(.55,.74,.67), vec3(1.05,1.05,1.0), s);
        if(!water){
          col *= mix(vec3(1.), shade, .95);
          float c = abs(fract(h/100.-.5)-.5)/max(fwidth(h/100.),1e-4);
          col = mix(col, vec3(.12,.17,.145), (1.-smoothstep(.3,1.1,c))*.13*detail);
        } else {
          col = mix(vec3(.60,.83,.90), vec3(.74,.91,.94), smoothstep(-.2,.9,sin(vU.y*900.+sin(vU.x*300.)*1.6))*.35);
        }
        vec2 q = (vU-win.xy)/win.z;
        if(net>0. && q.x>0. && q.y>0. && q.x<1. && q.y<1.){
          float r = distance(vU,start)*M;
          float rv = 1.-smoothstep(netR-.35, netR, r);
          float ring = exp(-pow((r-netR+.12)/.10,2.))*step(.01,netR);
          float p = texture2D(nTex,q).r;
          float ed = smoothstep(0.,.10,min(min(q.x,1.-q.x),min(q.y,1.-q.y)));
          col = mix(col, vec3(1.,1.,.97), p*rv*net*ed);
          col = mix(col, vec3(1.,.90,.58), ring*.30*net*ed);
        }
        col = mix(col, col*vec3(.52,.68,.62), dim);
        float dist = length(vW-cameraPosition);
        col = mix(col, fogC, smoothstep(5.5,12.5,dist)*.85);
        gl_FragColor = vec4(col,1.);
      }`,
  }))
  scene.add(terrain)

  // Route: a yellow ribbon with an ink outline, revealed by arc length.
  const rp = meta.route.map(([u, v]) => P(u, v, .016))
  const curve = new THREE.CatmullRomCurve3(rp, false, 'centripetal')
  const pts = curve.getSpacedPoints(900)
  // smooth the vertical a little so the tube doesn't jitter on DEM noise
  for (let k = 0; k < 3; k++) for (let i = 1; i < pts.length - 1; i++) pts[i].y = Math.max(pts[i].y, (pts[i - 1].y + pts[i + 1].y) / 2)
  const smooth = new THREE.CatmullRomCurve3(pts)
  const prog = { value: 0 }, width = { value: 1 }
  // `lift` slides the ribbon towards the camera along the view ray, so its own ink outline never cuts across it at bends.
  const tubeMat = (color, side, grow, lift = 0) => new THREE.ShaderMaterial({
    side, uniforms: { prog, width, color: { value: new THREE.Color(color) } },
    vertexShader: `varying float vS; uniform float width; void main(){ vS=uv.x; vec3 p=position+normal*(width*${grow.toFixed(4)}); vec4 mv=modelViewMatrix*vec4(p,1.); mv.xyz*=1.-${lift.toFixed(4)}/length(mv.xyz); gl_Position=projectionMatrix*mv; }`,
    fragmentShader: `varying float vS; uniform float prog; uniform vec3 color; void main(){ if(vS>prog) discard; gl_FragColor=vec4(color,1.); }`,
  })
  const tube = new THREE.TubeGeometry(smooth, 1400, .001, 8, false)
  const outline = new THREE.Mesh(tube, tubeMat('#1f2b25', THREE.BackSide, .0235)), line = new THREE.Mesh(tube, tubeMat('#ffd66b', THREE.FrontSide, .0145, .06))
  scene.add(outline, line)

  // Illustrated trees on mapped woodland, kept off the lake, the paths and the route.
  const tc = document.createElement('canvas'); tc.width = 160; tc.height = 320
  const tg = tc.getContext('2d'); tg.scale(4, 4); tg.lineJoin = 'round'; tg.strokeStyle = '#1f2b25'
  tg.fillStyle = '#6b4630'; tg.lineWidth = 2.2; tg.fillRect(17, 58, 6, 18); tg.strokeRect(17, 58, 6, 18)
  const tp = new Path2D('M20 4 36 40l-8-2 10 24H2l10-24 -8 2Z'); tg.fillStyle = '#2f6e4c'; tg.fill(tp); tg.lineWidth = 2.6; tg.stroke(tp)
  const tTex = new THREE.CanvasTexture(tc); tTex.colorSpace = THREE.NoColorSpace; tTex.anisotropy = 8
  const mc = document.createElement('canvas'); mc.width = mc.height = 1024
  const mg = mc.getContext('2d', { willReadFrequently: true }); mg.drawImage(map.image, 0, 0, 1024, 1024)
  const mp = mg.getImageData(0, 0, 1024, 1024).data
  let seed = 7; const rnd = () => (seed = (seed * 16807) % 2147483647) / 2147483647
  const spots = []
  while (spots.length < 900) {
    const a = rnd() * Math.PI * 2, r = .012 + Math.sqrt(rnd()) * .21, u = lake.x + Math.cos(a) * r, v = lake.y + Math.sin(a) * r
    const i = ((v * 1024 | 0) * 1024 + (u * 1024 | 0)) * 4
    if (!(mp[i + 1] > mp[i] + 14 && mp[i + 1] > mp[i + 2] + 10)) { if (rnd() < .002) spots.push(null); continue }
    if (hAt(u, v) > 1500) { if (rnd() < .01) spots.push(null); continue }
    if (meta.route.some(q => Math.hypot(q[0] - u, q[1] - v) < .0062)) continue
    if (spots.some(s => s && Math.hypot(s.u - u, s.v - v) < .0055)) { if (rnd() < .03) spots.push(null); continue }
    spots.push({ u, v, s: .75 + rnd() * .55, d: Math.hypot(u - ru0, v - rv0) })
  }
  const trees = spots.filter(Boolean).map(s => ({ ...s, p: P(s.u, s.v) }))
  const tGeo = new THREE.InstancedBufferGeometry(); const q = new THREE.PlaneGeometry(1, 2); q.translate(0, .95, 0)
  tGeo.index = q.index; tGeo.attributes.position = q.attributes.position; tGeo.attributes.uv = q.attributes.uv
  tGeo.setAttribute('off', new THREE.InstancedBufferAttribute(new Float32Array(trees.flatMap(t => [t.p.x, t.p.y, t.p.z])), 3))
  tGeo.setAttribute('sz', new THREE.InstancedBufferAttribute(new Float32Array(trees.flatMap(t => [t.s * .042, t.d])), 2))
  tGeo.instanceCount = trees.length
  const grow = { value: 1 }
  const tMat = new THREE.ShaderMaterial({
    uniforms: { t: { value: tTex }, grow, dim: U.dim }, transparent: false, side: THREE.DoubleSide,
    vertexShader: `attribute vec3 off; attribute vec2 sz; varying vec2 vU; uniform float grow; void main(){ vU=uv;
      float k=clamp((grow*.30-sz.y)/.03,0.,1.); k=k*(1.+.35*sin(k*3.14159));
      vec3 right=normalize(vec3(viewMatrix[0][0],0.,viewMatrix[2][0]));
      vec3 p=off+right*position.x*sz.x+vec3(0.,position.y*sz.x*k,0.);
      gl_Position=projectionMatrix*viewMatrix*vec4(p,1.); if(k<=0.) gl_Position=vec4(2.,2.,2.,1.); }`,
    fragmentShader: `uniform sampler2D t; uniform float dim; varying vec2 vU; void main(){ vec4 c=texture2D(t,vU); if(c.a<.5) discard; gl_FragColor=vec4(mix(c.rgb,c.rgb*vec3(.52,.68,.62),dim),1.); }`,
  })
  const treeMesh = new THREE.Mesh(tGeo, tMat); treeMesh.frustumCulled = false; scene.add(treeMesh)

  // Ink the ridgelines: depth discontinuities become outlines, sky stays transparent.
  const rt = new THREE.WebGLRenderTarget(w * dpr, h * dpr, { samples: 4, depthTexture: new THREE.DepthTexture(w * dpr, h * dpr, THREE.FloatType) })
  const post = new THREE.Scene(), pc = new THREE.OrthographicCamera(-1, 1, 1, -1, 0, 1)
  post.add(new THREE.Mesh(new THREE.PlaneGeometry(2, 2), new THREE.ShaderMaterial({
    uniforms: { c: { value: rt.texture }, d: { value: rt.depthTexture }, px: { value: new THREE.Vector2(1 / (w * dpr), 1 / (h * dpr)) }, k: { value: dpr } }, transparent: true,
    vertexShader: `varying vec2 v; void main(){ v=uv; gl_Position=vec4(position.xy,0.,1.); }`,
    fragmentShader: `uniform sampler2D c,d; uniform vec2 px; uniform float k; varying vec2 v;
      float z(vec2 o){ float q=texture2D(d,v+o*px*k).r; return (.05*40.)/(40.-q*(40.-.05)); }
      void main(){ vec4 col=texture2D(c,v); float a=z(vec2(0.)); float r=1.5;
        float mx=0.;
        for(int i=0;i<8;i++){ float an=float(i)*.7853982; float b=z(vec2(cos(an),sin(an))*r); mx=max(mx,(b-a)/a); }
        float edge=smoothstep(.09,.17,mx); float sky=step(39.,a);
        vec3 ink=vec3(.122,.169,.145);
        float al=sky>.5?0.:1.; vec3 o=mix(col.rgb,ink,edge*.92*al);
        gl_FragColor=vec4(o*al,al); }`,
  })))

  const v3 = new THREE.Vector3()
  return {
    M, P, hAt, meta, smooth,
    project(p) { v3.copy(p).project(cam); return { x: (v3.x + 1) / 2 * w, y: (1 - v3.y) / 2 * h, z: v3.z } },
    render(s) {
      cam.position.set(...s.pos); cam.up.set(0, 1, 0); if (s.up) cam.up.set(...s.up); cam.fov = s.fov ?? 34; cam.updateProjectionMatrix(); cam.lookAt(...s.look)
      cam.updateMatrixWorld()
      U.net.value = s.net ?? 0; U.netR.value = s.netR ?? 0; U.dim.value = s.dim ?? 0; prog.value = s.prog ?? 0; width.value = s.width ?? 1; grow.value = s.trees ?? 1
      renderer.setRenderTarget(rt); renderer.setClearColor(0xdff1e7, 1); renderer.clear(); renderer.render(scene, cam)
      renderer.setRenderTarget(null); renderer.setClearColor(0, 0); renderer.clear(); renderer.render(post, pc)
    },
  }
}
