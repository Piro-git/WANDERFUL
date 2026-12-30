import {createHash} from 'node:crypto';
import {open} from 'node:fs/promises';
import {basename,dirname,isAbsolute,join} from 'node:path';
import {gunzipSync} from 'node:zlib';
import {ACCESS_LIMITS} from './access.js';

const MiB=1024*1024;
const hash=/^[a-f0-9]{64}$/;
const unavailable=()=>{throw new Error('junction_archive_unavailable');};
const junctions={index:'current.json',schema:1,scale:20,caches:new WeakMap()};
const names={index:'places.json',schema:2,scale:8,caches:new WeakMap()};
// Decoded tiles are returned as they are, without an OSM record assessment.
// Nearby ranges may be joined, since a route crosses several small tiles.
const woods={index:'woods.json',schema:3,scale:20,caches:new WeakMap(),gap:65536,decode:(raw,id)=>({id,raw})};
// Points beside rivers, streams, canals, lakes and the coast, in the same bitmap.
const waterside={index:'water.json',schema:7,scale:20,caches:new WeakMap(),gap:65536,decode:(raw,id)=>({id,raw})};
// Schema 6 adds how much of each connection runs beside water, schema 8 how much
// beside a road with traffic.
const walks={index:'walks.json',schema:[5,6,8],scale:20,caches:new WeakMap(),gap:65536,decode:raw=>walkTile(raw)};
const catalogs=new WeakMap();

// Columns written by graph_tiles in scripts/osm-junctions/build_terrain.py.
function walkTile(raw) {
  const nodes=raw.length<8?0:raw.readUInt32LE(0),edges=raw.length<8?0:raw.readUInt32LE(4);
  // Newer tiles end with the waterside share, then the roadside share.
  const shares=[0,1,2].find(k=>raw.length===8+nodes*16+edges*(15+k));
  if(shares===undefined)unavailable();
  let at=8;
  const column=(count,size,read)=>{
    const start=at;
    at+=count*size;
    return i=>raw[read](start+i*size);
  };
  const table=(count,columns)=>Array.from({length:count},(_,i)=>columns.map(c=>c(i)));
  const node=[column(nodes,8,'readDoubleLE'),column(nodes,4,'readUInt32LE'),column(nodes,4,'readUInt32LE')];
  const edge=[column(edges,4,'readUInt32LE'),column(edges,4,'readUInt32LE'),column(edges,2,'readUInt16LE'),
    column(edges,1,'readUInt8'),column(edges,2,'readUInt16LE'),column(edges,2,'readUInt16LE'),...Array.from({length:shares},()=>column(edges,1,'readUInt8'))];
  return {nodes:table(nodes,node),edges:table(edges,edge).map(([a,b,meters,way,...rest])=>[a,b,meters,Math.floor(way/10),way%10,...rest])};
}

// Immutable public map chunks only. Never cache requests, routes or user locations.
function cacheFor(transport,base,cacheByTransport) {
  if(!cacheByTransport.has(transport))cacheByTransport.set(transport,new Map());
  const bases=cacheByTransport.get(transport),cache=bases.get(base)??{tiles:new Map(),bytes:0};
  // Keep the few regions used last. A region can hold 8 MiB of compressed tiles.
  bases.delete(base);
  bases.set(base,cache);
  if(bases.size>6)bases.delete(bases.keys().next().value);
  return cache;
}
function remember(cache,key,chunk) {
  if(cache.tiles.has(key))return;
  cache.tiles.set(key,Buffer.from(chunk));
  cache.bytes+=chunk.length;
  while(cache.bytes>8*MiB||cache.tiles.size>256) {
    const oldest=cache.tiles.keys().next().value;
    cache.bytes-=cache.tiles.get(oldest).length;
    cache.tiles.delete(oldest);
  }
}

async function readFile(file,range,limit) {
  const handle=await open(file,'r');
  try {
    const stat=await handle.stat();
    const length=range?.length??stat.size;
    if(!stat.isFile()||length<1||length>limit||(range&&stat.size!==range.total))unavailable();
    const buffer=Buffer.alloc(length);
    const {bytesRead}=await handle.read(buffer,0,length,range?.offset??0);
    if(bytesRead!==length)unavailable();
    return buffer;
  } finally {await handle.close();}
}

async function readRemote(url,range,limit,fetchImpl,signal) {
  const headers={'Accept-Encoding':'identity'};
  const span=range&&`${range.offset}-${range.offset+range.length-1}`;
  if(range)headers.Range='bytes='+span;
  const response=await fetchImpl(url,{method:'GET',headers,credentials:'omit',redirect:'error',signal});
  // A static host must honor byte ranges. Never download the entire region
  // because an intermediary silently removed the Range header.
  if(response.status!==(range?206:200)||!response.body||
     (range&&response.headers.get('content-range')!==`bytes ${span}/${range.total}`)||
     Number(response.headers.get('content-length'))>limit) {
    void response.body?.cancel().catch(()=>{});
    unavailable();
  }
  const chunks=[];
  let size=0;
  for await(const chunk of response.body) {
    signal.throwIfAborted();
    size+=chunk.length;
    if(size>limit)unavailable();
    chunks.push(chunk);
  }
  if(range&&size!==range.length)unavailable();
  return Buffer.concat(chunks,size);
}

function parseIndex(raw,format) {
  const {schema,snapshot,generation,tiles}=JSON.parse(raw);
  if(![format.schema].flat().includes(schema)||typeof snapshot!=='string'||typeof generation!=='string'||!hash.test(generation)||
    !Array.isArray(tiles)||!tiles.length||tiles.length>48000)unavailable();
  const cells=new Map();
  let total=0,last=-1;
  for(const [id,length,checksum] of tiles) {
    if(!Number.isSafeInteger(id)||id<=last||id>=180*360*format.scale**2||!Number.isSafeInteger(length)||length<1||
      length>2*MiB||typeof checksum!=='string'||!hash.test(checksum))unavailable();
    cells.set(id,{id,offset:total,length,checksum});
    total+=length;
    last=id;
  }
  return {snapshot,generation,cells,total};
}

// A conservative spherical bounding box, including tiles across the date line.
// The access assessor applies the exact distance and topology tests afterwards.
function nearbyCells(index,anchor,radius,scale) {
  const columns=360*scale;
  const rad=Math.PI/180,delta=radius/6371000;
  const y=anchor.latitude*rad;
  if(Math.abs(y)+delta>=Math.PI/2)unavailable();
  const width=Math.asin(Math.sin(delta)/Math.cos(y))/rad;
  const first=Math.floor((anchor.longitude-width)*scale)+180*scale;
  const last=Math.floor((anchor.longitude+width)*scale)+180*scale;
  const south=Math.floor((anchor.latitude-delta/rad)*scale)+90*scale;
  const north=Math.floor((anchor.latitude+delta/rad)*scale)+90*scale;
  if((last-first+1)*(north-south+1)>40)unavailable();
  const found=[];
  for(let row=south;row<=north;row++)for(let col=first;col<=last;col++) {
    const cell=index.cells.get(row*columns+(col+columns)%columns);
    if(cell)found.push(cell);
  }
  return found;
}

export const junctionArchive=options=>archive(junctions,options);
export const placeArchive=options=>archive(names,options);
export const woodlandArchive=options=>archive(woods,options);
export const watersideArchive=options=>archive(waterside,options);
export const walkArchive=options=>archive(walks,options);

// A directory URL, or null for anything a request must not be sent to.
function directory(base) {
  let url;
  try{url=new URL(base);}catch{return null;}
  if(url.protocol!=='https:'||url.username||url.password||url.search||url.hash)return null;
  return url.href.replace(/\/+$/,'')+'/';
}

function parseCatalog(raw) {
  const {schema,regions}=JSON.parse(raw);
  if(schema!==1||!Array.isArray(regions)||!regions.length||regions.length>1000)unavailable();
  for(const {path,cells} of regions) {
    if(typeof path!=='string'||!/^[a-z0-9-]+(\/[a-z0-9-]+){0,4}$/.test(path)||!Array.isArray(cells)||
      !cells.length||cells.some(id=>!Number.isSafeInteger(id)||id<0||id>=180*360))unavailable();
  }
  return regions.map(({path,cells})=>({path,cells:new Map(cells.map(id=>[id,id]))}));
}

// One archive, or a catalog of regions that are refreshed independently. Near
// a border every overlapping region is asked. One stale region cannot hide the
// others, and an area outside all regions fails like any missing archive.
function archive(format,options={}) {
  const {base,fetchImpl=globalThis.fetch,now=Date.now}=options;
  if(!base||!/\/regions\.json$/.test(base))return tileArchive(format,options);
  const local=isAbsolute(base),root=local?dirname(base):directory(base.slice(0,-basename(base).length));
  if(!root)return undefined;
  if(!catalogs.has(fetchImpl))catalogs.set(fetchImpl,new Map());
  const cache=catalogs.get(fetchImpl);
  return async request=>{
    const timeout=AbortSignal.timeout(2500);
    const signal=request.signal?AbortSignal.any([request.signal,timeout]):timeout;
    signal.throwIfAborted();
    const at=now();
    let entry=cache.get(root);
    if(local||!entry||at<entry.at||at-entry.at>=300000) {
      try {
        const raw=local?await readFile(base,undefined,MiB):await readRemote(new URL('regions.json',root),undefined,MiB,fetchImpl,signal);
        entry={at,regions:parseCatalog(raw)};
        cache.clear();
        cache.set(root,entry);
      } catch(error) {
        if(local||signal.aborted||!entry)throw error;
      }
    }
    const near=entry.regions.filter(cells=>request.anchors.some(anchor=>nearbyCells(cells,anchor,request.radius,1).length));
    if(!near.length||near.length>4)unavailable();
    const results=await Promise.allSettled(near.map(({path})=>tileArchive(format,{...options,
      base:local?join(root,path):root+path})({...request,signal})));
    signal.throwIfAborted();
    const found=results.filter(r=>r.status==='fulfilled').map(r=>r.value);
    if(!found.length)throw results[0].reason;
    if(format!==names)return found.flat();
    // The oldest source date speaks for a combined answer. Adjacent extracts
    // both contain the places on their common border.
    const elements=new Map(found.flatMap(f=>f.elements).map(e=>[e.type+e.id,e]));
    return {osm3s:{timestamp_osm_base:found.map(f=>f.osm3s.timestamp_osm_base).sort((a,b)=>Date.parse(a)-Date.parse(b))[0]},
      elements:[...elements.values()]};
  };
}

function tileArchive(format,{base,fetchImpl=globalThis.fetch,now=Date.now}={}) {
  if(!base)return undefined;
  const local=isAbsolute(base);
  if(!local) {
    base=directory(base);
    if(!base)return undefined;
  }
  const cache=cacheFor(fetchImpl,base,format.caches);
  return async({anchors,radius,assess,signal})=>{
    const timeout=AbortSignal.timeout(2500);
    const stop=signal?AbortSignal.any([signal,timeout]):timeout;
    const read=(name,range)=>{
      stop.throwIfAborted();
      const limit=range?.length??4*MiB;
      return local?readFile(join(base,name),range,limit):readRemote(new URL(name,base),range,limit,fetchImpl,stop);
    };
    const at=now();
    const fresh=index=>{
      const age=at-Date.parse(index?.snapshot);
      return Number.isFinite(age)&&age>=-300000&&age<=ACCESS_LIMITS.snapshotAgeMs;
    };
    let index=cache.index;
    if(local||!fresh(index)||at<cache.checked||at-cache.checked>=300000) {
      try {
        const next=parseIndex(await read(format.index),format);
        if(!fresh(next))unavailable();
        index=next;
        if(!local){cache.index=index;cache.checked=at;}
      } catch(error) {
        // A temporary manifest outage must not invalidate previously checked
        // public tiles. The original source age still expires after seven days.
        if(local||stop.aborted||!fresh(index))throw error;
      }
    }
    const cells=[...new Set(anchors.flatMap(anchor=>nearbyCells(index,anchor,radius,format.scale)))].sort((a,b)=>a.offset-b.offset);
    if(cells.length>40||cells.reduce((sum,c)=>sum+c.length,0)>2*MiB)unavailable();
    // Merge consecutive byte ranges, normally one per latitude band.
    const groups=[];
    const chunks=new Map();
    for(const cell of cells) {
      const hit=cache.tiles.get(cell.checksum);
      if(hit&&hit.length===cell.length){chunks.set(cell.id,hit);continue;}
      let group=groups.at(-1);
      if(!group||cell.offset-group.offset-group.length>(format.gap??0)) {
        group={offset:cell.offset,length:0,total:index.total};
        groups.push(group);
      }
      group.length=cell.offset+cell.length-group.offset;
    }
    if(groups.length>8)unavailable();
    const blocks=await Promise.all(groups.map(group=>read(index.generation+'.bin',group)));
    const targets=[];
    let expanded=0;
    for(const cell of cells) {
      stop.throwIfAborted();
      let bytes=chunks.get(cell.id);
      if(!bytes) {
        const i=groups.findIndex(g=>g.offset<=cell.offset&&cell.offset<g.offset+g.length);
        if(i<0)unavailable();
        const start=cell.offset-groups[i].offset;
        bytes=blocks[i].subarray(start,start+cell.length);
        if(createHash('sha256').update(bytes).digest('hex')!==cell.checksum)unavailable();
        remember(cache,cell.checksum,bytes);
      }
      const raw=gunzipSync(bytes,{maxOutputLength:2*MiB});
      expanded+=raw.length;
      if(expanded>12*MiB)unavailable();
      if(format.decode){targets.push(format.decode(raw,cell.id));continue;}
      const elements=JSON.parse(raw);
      const matches=assess({osm3s:{timestamp_osm_base:index.snapshot},elements},at);
      if(targets.length+matches.length>6000)unavailable();
      targets.push(...matches);
    }
    stop.throwIfAborted();
    return format===names?{osm3s:{timestamp_osm_base:index.snapshot},elements:targets}:targets;
  };
}
