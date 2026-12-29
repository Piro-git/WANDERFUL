import {fetchBoundedJson} from '../llmPlanning/adapters/providerHttp.js';
import {ACCESS_LIMITS} from './access.js';
import {pathProfile} from './wishCoverage.js';

const SAMPLES=24,SURROUNDINGS_SAMPLES=1000;
export const STRETCHES=Object.freeze({gapMeters:150,minimumMeters:400,perKind:3});

// The centre of a distance interval is a map query location only, never a via point.
export function pointAt({points,along},meters) {
  const end=along.findIndex(d=>d>=meters);
  const a=points[end-1],b=points[end],fraction=(meters-along[end-1])/(along[end]-along[end-1]);
  const delta=((b.longitude-a.longitude+540)%360)-180;
  return {latitude:a.latitude+(b.latitude-a.latitude)*fraction,
    longitude:((a.longitude+delta*fraction+540)%360)-180};
}

function samples(path,every) {
  const profile=pathProfile(path?.points?.coordinates),length=profile?.along.at(-1);
  if(!(length>0))return null;
  const count=every?Math.ceil(length/every):SAMPLES;
  return Array.from({length:count},(_,i)=>{
    const point=pointAt(profile,length*(i+0.5)/count);
    return point.latitude.toFixed(4)+','+point.longitude.toFixed(4);
  });
}

// is_in returns closed ways and derived areas. Count a point once even when
// overlapping polygons describe the same wood. Never infer absence of trees.
function query(keys) {
  return '[out:json][timeout:4][maxsize:16777216];'+keys.map(key=>
    'is_in('+key+')->.a;('+['way','area'].map(type=>
      type+'.a["landuse"="forest"]["area"!="no"];'+type+'.a["natural"="wood"]["area"!="no"];').join('')+');out count;').join('');
}

// The longest unbroken parts of a route inside sampled woods or beside sampled
// water, in the order they are walked. A clearing or a bridge of up to
// `gapMeters` does not end one. Shorter parts are left out, never lengthened.
export function longestStretches(marks,length) {
  const step=length/marks.length,runs=[];
  for(const [i,mark] of marks.entries()) {
    if(!mark)continue;
    const last=runs.at(-1);
    if(last&&(i-last.to)*step<=STRETCHES.gapMeters)last.to=i+1;
    else runs.push({from:i,to:i+1});
  }
  return runs.filter(r=>(r.to-r.from)*step>=STRETCHES.minimumMeters)
    .sort((a,b)=>(b.to-b.from)-(a.to-a.from)).slice(0,STRETCHES.perKind).sort((a,b)=>a.from-b.from)
    .map(r=>({fromMeters:Math.round(r.from*step),toMeters:Math.round(r.to*step)}));
}

// Shares of a measured route in mapped woodland and beside mapped water, for the
// user to read. Published tiles only, so the samples can be close together. Each
// share is null when its map cannot answer for the whole route.
export function createSurroundingsLookup({woods,water,now=Date.now}) {
  if(!woods&&!water)return undefined;
  return async(path,{signal}={})=>{
    const group=samples(path,50);
    if(!group||group.length>SURROUNDINGS_SAMPLES)return null;
    const answers=await Promise.all([woods,water].map(read=>read?.([group],now,signal,{marks:true}).catch(()=>null)));
    signal?.throwIfAborted();
    const [forest,waterside]=answers.map(a=>a?.[0]??null),length=pathProfile(path.points.coordinates).along.at(-1);
    const share=marks=>marks&&marks.filter(Boolean).length/marks.length;
    return {forest:share(forest),water:share(waterside),
      stretches:[['forest',forest],['water',waterside]].flatMap(([kind,marks])=>marks?longestStretches(marks,length).map(s=>({kind,...s})):[])
        .sort((a,b)=>a.fromMeters-b.fromMeters)};
  };
}

export function createForestLookup({fetchImpl,userAgent,now=Date.now,snapshots=[]}) {
  return async(paths,{signal,localOnly=false}={})=>{
    if(!Array.isArray(paths)||!paths.length||paths.length>2)return null;
    const groups=paths.map(path=>samples(path));
    if(groups.includes(null))return null;
    for(const snapshot of snapshots) {
      try {
        const shares=await snapshot(groups,now,signal);
        signal?.throwIfAborted();
        if(shares)return shares;
      } catch {signal?.throwIfAborted();}
    }
    if(localOnly)return null;
    // Do not send an ordered track, endpoint labels, prompt or identifiers.
    const keys=[...new Set(groups.flat())].sort();
    const payload=await fetchBoundedJson({url:new URL('https://overpass-api.de/api/interpreter'),fetchImpl,signal,
      init:{method:'POST',headers:{Accept:'application/json','Content-Type':'application/x-www-form-urlencoded','User-Agent':userAgent},
        body:new URLSearchParams({data:query(keys)}).toString()},
      deadlineMs:5000,maximumAttempts:1,maximumResponseBytes:32768,maximumErrorResponseBytes:8192,
      setTimeoutImpl:setTimeout,clearTimeoutImpl:clearTimeout});
    const rows=payload?.elements,meta=payload?.osm3s,at=now();
    const fresh=value=>{
      const age=at-Date.parse(value);
      return age>=-300000&&age<=ACCESS_LIMITS.snapshotAgeMs;
    };
    if(payload?.remark||!fresh(meta?.timestamp_osm_base)||(meta.timestamp_areas_base!==undefined&&!fresh(meta.timestamp_areas_base))||
      !Array.isArray(rows)||rows.length!==keys.length)return null;
    const hits=new Set();
    for(const [i,row] of rows.entries()) {
      if(row?.type!=='count'||typeof row.tags?.total!=='string'||!/^\d{1,8}$/.test(row.tags.total))return null;
      if(Number(row.tags.total)>0)hits.add(keys[i]);
    }
    return groups.map(group=>group.filter(key=>hits.has(key)).length/SAMPLES);
  };
}
