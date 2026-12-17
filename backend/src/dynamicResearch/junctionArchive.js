import {createHash} from 'node:crypto';
import {open} from 'node:fs/promises';
import {isAbsolute,join} from 'node:path';
import {gunzipSync} from 'node:zlib';
import {ACCESS_LIMITS} from './access.js';

const MiB=1024*1024;
const hash=/^[a-f0-9]{64}$/;
const unavailable=()=>{throw new Error('junction_archive_unavailable');};
const junctions={index:'current.json',schema:1,scale:20,caches:new WeakMap()};
const names={index:'places.json',schema:2,scale:8,caches:new WeakMap()};

// Immutable public map chunks only. Never cache requests, routes or user locations.
function cacheFor(transport,base,cacheByTransport) {
  let cache=cacheByTransport.get(transport);
  if(cache?.base!==base) {
    cache={base,tiles:new Map(),bytes:0};
    cacheByTransport.set(transport,cache);
  }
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
  if(schema!==format.schema||typeof snapshot!=='string'||typeof generation!=='string'||!hash.test(generation)||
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

export const junctionArchive=options=>tileArchive(junctions,options);
export const placeArchive=options=>tileArchive(names,options);

function tileArchive(format,{base,fetchImpl=globalThis.fetch,now=Date.now}={}) {
  if(!base)return undefined;
  const local=isAbsolute(base);
  if(!local) {
    let url;
    try{url=new URL(base);}catch{return undefined;}
    if(url.protocol!=='https:'||url.username||url.password||url.search||url.hash)return undefined;
    base=url.href.replace(/\/+$/,'')+'/';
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
      if(!group||group.offset+group.length!==cell.offset) {
        group={offset:cell.offset,length:0,total:index.total};
        groups.push(group);
      }
      group.length+=cell.length;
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
      const elements=JSON.parse(raw);
      const matches=assess({osm3s:{timestamp_osm_base:index.snapshot},elements},at);
      if(targets.length+matches.length>6000)unavailable();
      targets.push(...matches);
    }
    stop.throwIfAborted();
    return format===names?{osm3s:{timestamp_osm_base:index.snapshot},elements:targets}:targets;
  };
}
