import {loopNetworks,loopConnectors} from './loopTopology.js';
import {trailNetworkBuilder} from './trailNetwork.js';
import {markSights,walkGraph,walkGraphs} from './walkingLoops.js';
import {fetchBoundedJson} from '../llmPlanning/adapters/providerHttp.js';
import {distanceMeters,validCoordinate,safeLabel} from './places.js';
import {WATERFALL_APPROACH_MAX_METERS} from './waterfallApproach.js';

export const ACCESS_LIMITS=Object.freeze({places:80,elements:6000,responseBytes:262144,timeoutMs:8000,snapshotAgeMs:7*86400000});
const osmID=/^osm:(node|way|relation):([1-9][0-9]{0,15})$/;
const denied=new Set(['no','private']);
const allowed=new Set(['yes','designated','permissive']);
const idOf=e=>`osm:${e.type}:${e.id}`;
const fail=()=>{throw new TypeError('invalid_access_evidence');};
export function unknownAccess(place,reason='connection_not_documented',now=Date.now()) {
  return {schemaVersion:1,placeId:place.id,state:'unknown',reason,checkedAt:new Date(now).toISOString(),evidence:[],target:null};
}
// Spatial proximity is deliberately absent: topology comes from shared OSM node IDs.
export function buildAccessQuery(places) {
  if(!Array.isArray(places)||!places.length||places.length>ACCESS_LIMITS.places||places.some(p=>!osmID.test(p.id)))fail();
  const ids={node:[],way:[],relation:[]};
  for(const p of places){const [,type,id]=p.id.match(osmID);ids[type].push(id);}
  const select=Object.entries(ids).filter(([,v])=>v.length).map(([t,v])=>`${t}(id:${v.join(',')});`).join('');
  return `[out:json][timeout:7][maxsize:16777216];(${select})->.pois;(.pois;node(w.pois);)->.targets;way(bn.targets)[highway]->.paths;node(w.paths)->.junctions;way(bn.junctions)[highway]->.connections;node(w.connections)->.continuations;way(bn.continuations)[highway]->.extensions;node(w.extensions)->.routingnodes;(.pois;.targets;.paths;.junctions;.connections;.continuations;.extensions;.routingnodes;);out meta geom ${ACCESS_LIMITS.elements};`;
}
function permission(tags={},activity) {
  const key=activity==='biking'?'bicycle':'foot';
  if(tags[`${key}:conditional`]||tags['access:conditional']||tags.highway==='construction'||tags.highway==='proposed')return 'unknown';
  const value=tags[key]??tags.access;
  if(denied.has(value))return 'excluded';
  if(tags.barrier&&!allowed.has(tags[key]))return 'unknown';
  return allowed.has(value)?'documented':'unknown';
}
// Validated OSM records of one Overpass answer. Every element must carry the
// version and timestamp that pin the evidence a routing target cites.
function accessRecords(payload,now,elementLimit) {
  const snapshot=Date.parse(payload?.osm3s?.timestamp_osm_base);
  if(!Number.isFinite(snapshot)||snapshot>now+300000||now-snapshot>ACCESS_LIMITS.snapshotAgeMs||payload?.remark||
    !Array.isArray(payload?.elements)||payload.elements.length>=elementLimit)fail();
  const records=new Map();
  for(const e of payload.elements) {
    if(!['node','way','relation'].includes(e?.type)||!Number.isSafeInteger(e.id)||e.id<=0||!Number.isSafeInteger(e.version)||e.version<1||
      !Number.isFinite(Date.parse(e.timestamp))||Date.parse(e.timestamp)>snapshot+300000)fail();
    if(e.type==='way'&&e.nodes!==undefined&&(!Array.isArray(e.nodes)||e.nodes.length>elementLimit||e.nodes.some(id=>!Number.isSafeInteger(id)||id<=0)))fail();
    if(records.has(idOf(e)))fail();records.set(idOf(e),e);
  }
  const ways=[...records.values()].filter(e=>e.type==='way'&&e.tags?.highway&&Array.isArray(e.nodes)&&e.nodes.length>=2);
  return {records,ways,snapshot};
}
const evidenceOf=({snapshot},now,activityType)=>e=>({id:idOf(e),url:`https://www.openstreetmap.org/${e.type}/${e.id}`,version:e.version,
  updatedAt:e.timestamp,snapshotAt:new Date(snapshot).toISOString(),retrievedAt:new Date(now).toISOString(),
  nodeIds:e.type==='way'&&Array.isArray(e.nodes)&&e.nodes.length<=500?e.nodes:null,access:e.tags?.access??null,activityAccess:e.tags?.[activityType==='biking'?'bicycle':'foot']??null});
// A shaping target is an actual shared node on two explicitly permitted ways,
// never an interpolated coordinate. These are routing evidence, not additional
// attractions or legal guarantees.
const trailHighways = new Set(['path','track','bridleway']);
function isTrailWay(way) {
  const tags = way.tags;
  return trailHighways.has(tags.highway) && tags.footway !== 'sidewalk' && tags.footway !== 'crossing';
}
// Most paths and forest tracks carry no explicit foot tag, and the walking
// profile already routes over them. For hikes and trail runs a junction of two
// such trails is an optional shaping hint as well, unless a tag restricts walking.
// It is marked by its own relationship and never reported as documented access.
export function impliedTrailWay(tags={},activityType) {
  if(activityType==='biking'||!isTrailWay({tags})||tags.highway==='construction')return false;
  if(tags['foot:conditional']||tags['access:conditional']||tags.barrier)return false;
  const value=tags.foot??tags.access;
  return value===undefined||allowed.has(value);
}
// Optional display geometry from the same validated snapshot as the access check.
// Missing nodes split a way. Never draw a straight connection across missing data.
export function collectTrailLines(parsed,lines,activityType) {
  if(!lines||activityType!=='hiking')return;
  for(const way of parsed.ways) {
    if(lines.size>=120)break;
    if(!impliedTrailWay(way.tags,activityType)||way.tags?.['disused:highway'])continue;
    let points=[],start=0;
    const flush=()=>{
      if(points.length>=2&&lines.size<120) {
        const id=way.id+'.'+start;
        lines.set(id,{id,version:way.version,snapshotAt:new Date(parsed.snapshot).toISOString(),points});
      }
      points=[];
    };
    for(const [index,id] of way.nodes.entries()) {
      const node=parsed.records.get('osm:node:'+id);
      if(!node||!validCoordinate({latitude:node.lat,longitude:node.lon})||node.tags?.barrier||
         node.tags?.['foot:conditional']||node.tags?.['access:conditional']||permission(node.tags,'hiking')==='excluded') {
        flush();continue;
      }
      if(!points.length)start=index;
      points.push([node.lon,node.lat]);
      if(points.length===100){flush();start=index;points=[[node.lon,node.lat]];}
    }
    flush();
  }
}

// Send only lines near the selected route. This is a partial map layer,
// independent of the router's path and access validation.
export function nearbyTrailLines(lines,path) {
  if(!Array.isArray(path)||path.length<2)return [];
  const samples=path.filter((_,i)=>i%Math.ceil(path.length/100)===0);
  samples.push(path.at(-1));
  const result=[];
  let remaining=800;
  for(const line of lines.values()) {
    if(line.points.length>remaining||!line.points.some(([lon,lat])=>samples.some(([x,y])=>
      Math.abs(y-lat)<0.01&&distanceMeters({latitude:y,longitude:x},{latitude:lat,longitude:lon})<=800)))continue;
    result.push(line);remaining-=line.points.length;
    if(result.length>=48||remaining<2)break;
  }
  return result;
}

function documentedJunctions({records,ways},evidence,activityType) {
  const blockedNode=id=>{const n=records.get(`osm:node:${id}`);return n&&
    (permission(n.tags,activityType)==='excluded'||(n.tags?.barrier&&permission(n.tags,activityType)!=='documented'));};
  const usable=ways.filter(w=>w.nodes.length<=500&&(permission(w.tags,activityType)==='documented'||impliedTrailWay(w.tags,activityType))&&
    !w.nodes.some(blockedNode));
  const shared=new Map();
  for(const w of usable)for(const id of new Set(w.nodes)){
    const adjacent=shared.get(id)??[];adjacent.push(w);shared.set(id,adjacent);
  }
  return [...shared].flatMap(([id,adjacent])=>{
    const n=records.get(`osm:node:${id}`),coordinate={latitude:n?.lat,longitude:n?.lon};
    if(adjacent.length<2||!validCoordinate(coordinate)||permission(n.tags,activityType)==='excluded'||
      n.tags?.['access:conditional']||n.tags?.[`${activityType==='biking'?'bicycle':'foot'}:conditional`]||
      (n.tags?.barrier&&permission(n.tags,activityType)!=='documented'))return [];
    const documented=adjacent.filter(w=>permission(w.tags,activityType)==='documented');
    // Keep the actual ways that justify preferring this optional junction.
    const trailWays = documented.filter(isTrailWay);
    const trailJunction = activityType !== 'biking' && trailWays.length >= 2;
    if(documented.length>=2)return [{...(trailJunction ? {trailJunction:true} : {}),osmId:idOf(n),coordinate,activityType,relationship:'shared_node_on_documented_paths',
      evidence:[{...evidence(n),coordinate},...(trailJunction ? trailWays : documented).slice(0,2).map(evidence)]}];
    const trails=adjacent.filter(w=>isTrailWay(w)&&permission(w.tags,activityType)!=='excluded');
    if(activityType==='biking'||trails.length<2)return [];
    return [{trailJunction:true,osmId:idOf(n),coordinate,activityType,relationship:'shared_node_on_trail_paths',
      evidence:[{...evidence(n),coordinate},...trails.slice(0,2).map(w=>({...evidence(w),highway:w.tags.highway}))]}];
  });
}
export function assessAccess(places,payload,{activityType='hiking',now=Date.now(),trailLines}={}) {
  buildAccessQuery(places);
  const parsed=accessRecords(payload,now,ACCESS_LIMITS.elements),{records,ways}=parsed;
  collectTrailLines(parsed,trailLines,activityType);
  const evidence=evidenceOf(parsed,now,activityType);
  // Reuse the already fetched topology for loop shaping targets.
  const junctions=documentedJunctions(parsed,evidence,activityType);
  return places.map(place=>{
    const result={...unknownAccess(place,undefined,now),routingTargets:junctions
      .sort((a,b)=>distanceMeters(place.coordinate,a.coordinate)-distanceMeters(place.coordinate,b.coordinate)||a.osmId.localeCompare(b.osmId))
      .slice(0,12)},poi=records.get(place.id);
    if(!poi)return result;
    result.evidence=[evidence(poi)];
    if(place.source?.version&&poi.version!==place.source.version)return {...result,reason:'source_identity_changed'};
    if(permission(poi.tags,activityType)==='excluded')return {...result,state:'excluded',reason:'explicit_access_restriction'};
    if(poi.tags?.['access:conditional']||poi.tags?.[`${activityType==='biking'?'bicycle':'foot'}:conditional`])return {...result,reason:'conditional_access'};
    const targets=poi.type==='node'?[poi]:poi.type==='way'&&Array.isArray(poi.nodes)&&poi.nodes.length>=4&&poi.nodes[0]===poi.nodes.at(-1)&&poi.nodes.length<=500
      ?poi.nodes.map(id=>records.get(`osm:node:${id}`)).filter(e=>e&&e.tags?.entrance&&e.tags.entrance!=='no'):[];
    let restricted=false;
    for(const target of targets) {
      const point={latitude:target.lat,longitude:target.lon};
      if(!validCoordinate(point))continue;
      if(permission(target.tags,activityType)==='excluded'){restricted=true;continue;}
      // Entrance permission must itself be documented. A POI node on a way inherits no implied legal right;
      // the way below must explicitly carry the activity/access grant.
      if(poi.type==='node'&&target.tags?.barrier&&permission(target.tags,activityType)!=='documented')continue;
      if(idOf(target)!==idOf(poi)&&permission(target.tags,activityType)!=='documented')continue;
      const adjacent=ways.filter(w=>w.nodes.includes(target.id));
      if(adjacent.length&&adjacent.every(w=>permission(w.tags,activityType)==='excluded'))restricted=true;
      for(const path of adjacent.filter(w=>permission(w.tags,activityType)==='documented')) {
        const join=ways.find(w=>w.id!==path.id&&permission(w.tags,activityType)==='documented'&&
          w.nodes.some(n=>n!==target.id&&path.nodes.includes(n)));
        if(!join)continue;
        const blocked=path.nodes.map(id=>records.get(`osm:node:${id}`)).some(n=>n&&
          (permission(n.tags,activityType)==='excluded'||(n.tags?.barrier&&permission(n.tags,activityType)!=='documented')));
        if(blocked)continue;
        const entrance=idOf(target)!==idOf(poi);
        return {...result,state:'documented',reason:entrance?'mapped_entrance_connected':'mapped_point_connected',
          evidence:[...new Map([poi,target,path,join].map(e=>[idOf(e),evidence(e)])).values()],
          target:{kind:entrance?'entrance':'poi',osmId:idOf(target),coordinate:point,
            relationship:entrance?'entrance_node_on_poi_boundary':'same_osm_node',
            straightLineOffsetMeters:Math.round(distanceMeters(place.coordinate,point)),remainingWalkMeters:null,poiVisitConfirmed:false}};
      }
    }
    // Missing alternative entrances never prove that the entire attraction is inaccessible.
    return {...result,state:restricted&&poi.type==='node'?'excluded':'unknown',reason:restricted?'mapped_connection_restricted':'connection_not_documented'};
  });
}
// A mapped place that is not part of any path (many summits and viewpoints are a
// single OSM node) has no topology for loop shaping. This second, bounded lookup
// reads the paths around its coordinate instead and returns documented junctions
// spread around it. They are routing hints only: GraphHopper still has to connect
// them, and they never change the place's own access state.
// The answer must fit the shared 256 KB provider limit, so the query keeps only
// ways that explicitly permit foot or general access within a small radius. An
// answer that is still too large fails the lookup, which changes nothing.
// Validated public Overpass answers kept in this server instance for a few hours,
// keyed by the exact query. Only OSM map data is stored, never the request. A hit
// is assessed with its original fetch time, so evidence keeps its real
// retrieval time and the snapshot-age check still applies.
export const OVERPASS_CACHE_LIMITS=Object.freeze({ttlMs:6*3600000,entries:64});
// The caller owns the cache (a Map); without one every lookup reads the source.
export const createOverpassCache=()=>new Map();
async function cachedAssessment(query,{cache,now,read,assess}) {
  const at=now();
  if(!(cache instanceof Map))return assess(await read(),at);
  const overpassCache=cache,hit=overpassCache.get(query);
  // The map snapshot must still be young enough now, not only when it was fetched.
  const snapshotFresh=entry=>{const snapshot=Date.parse(entry.payload?.osm3s?.timestamp_osm_base);
    return Number.isFinite(snapshot)&&at-snapshot<=ACCESS_LIMITS.snapshotAgeMs;};
  if(hit&&(!snapshotFresh(hit)||at-hit.fetchedAt<0||at-hit.fetchedAt>=OVERPASS_CACHE_LIMITS.ttlMs))overpassCache.delete(query);
  else if(hit) {
    overpassCache.delete(query);overpassCache.set(query,hit);
    try{return assess(hit.payload,hit.fetchedAt);}catch{overpassCache.delete(query);}
  }
  const payload=await read();
  const result=assess(payload,at);
  overpassCache.set(query,{payload,fetchedAt:at});
  while(overpassCache.size>OVERPASS_CACHE_LIMITS.entries)overpassCache.delete(overpassCache.keys().next().value);
  return result;
}
export const NEARBY_ACCESS_LIMITS=Object.freeze({places:3,radiusMeters:300,maximumTargetMeters:800,minimumTargetMeters:100,
  targets:12,sectors:8,elements:6000,responseBytes:262144,timeoutMs:5000});
// Cyclists look for ways that permit bicycles: a footway marked foot=designated is no
// shaping point for a bike ride, a cycleway with bicycle=designated is.
export function buildNearbyAccessQuery(places,{activityType='hiking'}={}) {
  if(!Array.isArray(places)||!places.length||places.length>NEARBY_ACCESS_LIMITS.places||places.some(p=>!validCoordinate(p?.coordinate)))fail();
  const key=activityType==='biking'?'bicycle':'foot';
  // Hikes and trail runs also read untagged trails; the assessment drops restricted ones.
  const trails=activityType==='hiking'||activityType==='trailRunning';
  const around=places.map(({coordinate:c,category})=>{
    const radius=trails&&category==='waterfall'?WATERFALL_APPROACH_MAX_METERS:NEARBY_ACCESS_LIMITS.radiusMeters;
    const area=`(around:${radius},${c.latitude.toFixed(7)},${c.longitude.toFixed(7)})`;
    return `way${area}[highway][~"^(${key}|access)$"~"^(yes|designated|permissive)$"];${trails?`way${area}[highway~"^(path|track|bridleway)$"];`:''}`;
  }).join('');
  // Only nodes that can become a target (within the target radius) are read; the
  // way records keep their full node lists, so shared nodes are still found.
  const near=places.map(({coordinate:c})=>`node.all(around:${NEARBY_ACCESS_LIMITS.maximumTargetMeters},${c.latitude.toFixed(7)},${c.longitude.toFixed(7)});`).join('');
  return `[out:json][timeout:7][maxsize:33554432];(${around})->.paths;node(w.paths)->.all;(${near})->.nodes;(.paths;.nodes;);out meta ${NEARBY_ACCESS_LIMITS.elements};`;
}
// Round-robin over compass sectors so the targets surround the place instead of
// clustering on one side; nearest first within each sector.
function spreadTargets(place,junctions) {
  const sectors=Array.from({length:NEARBY_ACCESS_LIMITS.sectors},()=>[]);
  for(const j of junctions) {
    const meters=distanceMeters(place.coordinate,j.coordinate);
    if(meters<NEARBY_ACCESS_LIMITS.minimumTargetMeters||meters>NEARBY_ACCESS_LIMITS.maximumTargetMeters)continue;
    const east=(j.coordinate.longitude-place.coordinate.longitude)*Math.cos(place.coordinate.latitude*Math.PI/180),north=j.coordinate.latitude-place.coordinate.latitude;
    const bearing=(Math.atan2(east,north)+2*Math.PI)%(2*Math.PI);
    sectors[Math.floor(bearing/(2*Math.PI)*NEARBY_ACCESS_LIMITS.sectors)%NEARBY_ACCESS_LIMITS.sectors].push({j,meters});
  }
  for(const list of sectors)list.sort((a,b)=>a.meters-b.meters||a.j.osmId.localeCompare(b.j.osmId));
  const out=[];
  for(let round=0;out.length<NEARBY_ACCESS_LIMITS.targets&&sectors.some(list=>list.length>round);round++)
    for(const list of sectors)if(list[round]&&out.length<NEARBY_ACCESS_LIMITS.targets)out.push(list[round].j);
  return out;
}
export function assessNearbyTargets(places,payload,{activityType='hiking',now=Date.now(),trailLines}={}) {
  buildNearbyAccessQuery(places,{activityType});
  const parsed=accessRecords(payload,now,NEARBY_ACCESS_LIMITS.elements);
  collectTrailLines(parsed,trailLines,activityType);
  const junctions=documentedJunctions(parsed,evidenceOf(parsed,now,activityType),activityType);
  // Marked so loop shaping can keep a plain attempt when only such hints exist.
  return places.map(place=>({placeId:place.id,routingTargets:spreadTargets(place,junctions).map(t=>({...t,origin:'nearby_paths'}))}));
}
export function createNearbyAccessLookup({fetchImpl=globalThis.fetch,userAgent,now=Date.now,cache}={}) {
  if(!safeLabel(userAgent,200))throw new TypeError('research_configuration_missing');
  return async({places,activityType},{signal,trailLines}={})=>{
    const query=buildNearbyAccessQuery(places,{activityType});
    return cachedAssessment(query,{cache,now,
      read:()=>fetchBoundedJson({url:new URL('https://overpass-api.de/api/interpreter'),fetchImpl,signal,
        init:{method:'POST',headers:{Accept:'application/json','Content-Type':'application/x-www-form-urlencoded','User-Agent':userAgent},body:new URLSearchParams({data:query}).toString()},
        deadlineMs:NEARBY_ACCESS_LIMITS.timeoutMs,maximumAttempts:1,maximumResponseBytes:NEARBY_ACCESS_LIMITS.responseBytes,maximumErrorResponseBytes:8192,
        setTimeoutImpl:setTimeout,clearTimeoutImpl:clearTimeout}),
      assess:(payload,at)=>assessNearbyTargets(places,payload,{activityType,now:at,trailLines})});
  };
}
export function createAccessLookup({fetchImpl=globalThis.fetch,userAgent,now=Date.now,cache}={}) {
  if(!safeLabel(userAgent,200))throw new TypeError('research_configuration_missing');
  return async({places,activityType},{signal,trailLines}={})=>{
    const query=buildAccessQuery(places);
    return cachedAssessment(query,{cache,now,
      read:()=>fetchBoundedJson({url:new URL('https://overpass-api.de/api/interpreter'),fetchImpl,signal,
        init:{method:'POST',headers:{Accept:'application/json','Content-Type':'application/x-www-form-urlencoded','User-Agent':userAgent},body:new URLSearchParams({data:query}).toString()},
        deadlineMs:ACCESS_LIMITS.timeoutMs,maximumAttempts:1,maximumResponseBytes:ACCESS_LIMITS.responseBytes,maximumErrorResponseBytes:8192,
        setTimeoutImpl:setTimeout,clearTimeoutImpl:clearTimeout}),
      assess:(payload,at)=>assessAccess(places,payload,{activityType,now:at,trailLines})});
  };
}

function trailForks(payload,at,builder) {
  const parsed=accessRecords(payload,at,ACCESS_LIMITS.elements);
  builder?.connectors?.(parsed.ways);
  parsed.ways=parsed.ways.filter(w=>impliedTrailWay(w.tags,'hiking'));
  builder?.collect(parsed);
  // Two ways meeting end to end may just be a change of surface.
  // Count distinct neighbouring node IDs, including both sides of a
  // through way. Prefer nodes where walking can actually branch.
  const arms=new Map();
  for(const way of parsed.ways)for(const [i,id] of way.nodes.entries()) {
    if(!parsed.records.has('osm:node:'+id))continue;
    if(!arms.has(id))arms.set(id,new Set());
    for(const next of [way.nodes[i-1],way.nodes[i+1]])if(next&&next!==id)arms.get(id).add(next);
  }
  return documentedJunctions(parsed,evidenceOf(parsed,at,'hiking'),'hiking')
    .filter(t=>t.trailJunction&&arms.get(Number(t.osmId.split(':').at(-1)))?.size>=3);
}

// Optional shaping hints for isolated, already selected highlights. The
// archive never establishes access to a place or changes its resolved location.
export function archivedNearbyTargets(archive) {
  return async(places,{signal,corridor=false})=>{
    const builder=corridor?trailNetworkBuilder():null;
    const anchors=places.map(p=>p.coordinate);
    const forks=await archive({anchors,radius:NEARBY_ACCESS_LIMITS.maximumTargetMeters,assess:(tile,at)=>trailForks(tile,at,builder),signal});
    const groups=places.map(p=>spreadTargets(p,forks).map(t=>({...t,origin:'nearby_paths'})));
    return builder?{groups,network:builder.finish()}:groups;
  };
}

// Every checked trail fork near the given points, for shaping only.
export function archivedForks(archive) {
  return async(anchors,{signal,radius})=>(await archive({anchors,radius,assess:(tile,at)=>trailForks(tile,at),signal}))
    .map(t=>({...t,origin:'nearby_paths'}));
}

// Search the walking area around the start, independently of any attraction.
// Only shared nodes and potential access restrictions need individual records.
// Keep the existing per-read size, timeout and snapshot limits.
export function createLoopJunctionLookup({fetchImpl=globalThis.fetch,userAgent,now=Date.now,cache,snapshot,archive,walks,sights}={}) {
  if(!safeLabel(userAgent,200))throw new TypeError('research_configuration_missing');
  return async({anchor,targetDistanceKm},{signal,usable=targets=>targets.length>=2}={})=>{
    if(!validCoordinate(anchor)||!Number.isFinite(targetDistanceKm)||targetDistanceKm<2||targetDistanceKm>20)fail();
    // Optional ranking hints, read beside the junctions and never required.
    const passing=sights?.({anchor,radius:targetDistanceKm*450,signal}).catch(()=>[]);
    const walking=walks?.({anchors:[anchor],radius:targetDistanceKm*450,signal}).then(walkGraph).then(async graph=>{
      if(graph&&passing)markSights(graph,await passing);
      return graph;
    }).catch(()=>null);
    // Build the same optional graph for archive tiles, local snapshots
    // and live responses. Never combine records from separate sources.
    const assessment=(fromArchive=false)=>{
      const links=new Map();
      let linkRefs=0;
      function connectors(ways) {
        if(!fromArchive||linkRefs>200000)return;
        for(const w of ways) {
          const t=w.tags,m=w.connectorOffsets;
          if(!['steps','footway'].includes(t.highway)||!Array.isArray(m)||m.length!==w.nodes.length||
            m[0]!==0||m.at(-1)>120||m.some((v,i)=>!Number.isFinite(v)||(i&&v<m[i-1]))||
            w.nodes.length>500||t.barrier||t['disused:highway']||t['foot:conditional']||t['access:conditional']||
            ['sidewalk','crossing'].includes(t.footway)||!allowed.has(t.foot??t.access??'yes'))continue;
          if(!links.has(w.id))linkRefs+=w.nodes.length;
          if(linkRefs>200000){links.clear();return;}
          links.set(w.id,w);
        }
      }
      let builder=trailNetworkBuilder();
      const collect=parsed=>{
        try{builder?.collect(parsed);}catch{builder=null;}
      };
      return {
        assess:(tile,at)=>trailForks(tile,at,{collect,connectors}).filter(t=>distanceMeters(anchor,t.coordinate)<=targetDistanceKm*360),
        finish(targets) {
          if(builder&&targets.length) {
            const network=builder.finish();
            if(links.size)loopConnectors.set(network,links);
            for(const target of targets)loopNetworks.set(target,network);
          }
          return targets;
        }
      };
    };
    const assess=(payload,at)=>{
      const batch=assessment();
      return batch.finish(batch.assess(payload,at));
    };
    if(archive) {
      try {
        const batch=assessment(true);
        const targets=batch.finish(await archive({anchors:[anchor],radius:targetDistanceKm*360,signal,assess:batch.assess}));
        const graph=await walking;
        if(graph)for(const target of targets)walkGraphs.set(target,graph);
        signal?.throwIfAborted();
        if(usable(targets))return targets;
      } catch {
        signal?.throwIfAborted();
      }
    }
    if(snapshot) {
      try {
        const payload=await snapshot({signal});
        if(payload) {
          const targets=assess(payload,now());
          if(usable(targets))return targets;
        }
      } catch {
        signal?.throwIfAborted();
      }
    }
    const radius=Math.min(6000,Math.ceil(targetDistanceKm*360)+80);
    const query=`[out:json][timeout:5][maxsize:33554432];way(around:${radius},${anchor.latitude.toFixed(3)},${anchor.longitude.toFixed(3)})`+
      '[highway~"^(path|track|bridleway)$"]->.paths;(.paths;node(way_cnt.paths:2-);node(w.paths)[~"^(barrier|foot|access|foot:conditional|access:conditional)$"~"."];);'+
      `out meta ${ACCESS_LIMITS.elements};`;
    return cachedAssessment(query,{cache,now,
      read:()=>fetchBoundedJson({url:new URL('https://overpass-api.de/api/interpreter'),fetchImpl,signal,
        init:{method:'POST',headers:{Accept:'application/json','Content-Type':'application/x-www-form-urlencoded','User-Agent':userAgent},body:new URLSearchParams({data:query}).toString()},
        deadlineMs:NEARBY_ACCESS_LIMITS.timeoutMs,maximumAttempts:1,maximumResponseBytes:ACCESS_LIMITS.responseBytes,maximumErrorResponseBytes:8192,
        setTimeoutImpl:setTimeout,clearTimeoutImpl:clearTimeout}),
      assess});
  };
}
