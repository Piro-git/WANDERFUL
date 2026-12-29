import {fetchBoundedJson} from '../llmPlanning/adapters/providerHttp.js';
import {distanceMeters,parseNamedPlace,safeLabel,validCoordinate} from './places.js';
import {sacScale,walkGraph} from './walkingLoops.js';

// Known sights along a trip. The bundled worldwide index (see
// scripts/build-known-highlights.js) counts the Wikipedia languages that
// describe a mapped place. It only proposes places: each proposal is read again
// from OpenStreetMap and needs a walkable path beside it before it is offered.
export const KNOWN_HIGHLIGHT_LIMITS=Object.freeze({candidates:24,enough:8,pathMeters:95,waysPerPlace:25,movedMeters:500,namedLookups:4,unratedSummitMeters:2500,
  requestMs:8000,responseBytes:262144});
const TYPES={n:'node',w:'way',r:'relation'};
const invalid=()=>{throw Object.assign(new TypeError('invalid_place_evidence'),{code:'invalid_place_evidence'});};

export function parseKnownHighlights(text) {
  const places=[];
  for(const line of text.split('\n')) {
    const fields=line.split('|');
    if(fields.length<7||!TYPES[fields[0][0]])continue;
    const [id,kind,latitude,longitude,languages,item]=fields;
    places.push({type:TYPES[id[0]],id:Number(id.slice(1)),kind,coordinate:{latitude:Number(latitude),longitude:Number(longitude)},
      languages:Number(languages),item,name:fields.slice(6).join('|')});
  }
  return places;
}
let bundled;
const loadBundled=()=>bundled??=import('./knownHighlightsData.js').then(module=>parseKnownHighlights(module.default));

// How well known a place is. Doubling the languages adds one step, so a famous
// mountain outweighs a minor one without hiding every other place. Encyclopedias
// list many ordinary summits, so a peak starts one step lower than a cave or a
// waterfall. Castles and towers count for less than nature on a hike.
const SUMMIT=new Set(['p','h','peak']),BUILT=new Set(['b','t','castle']);
export const fameScore=(languages,kind)=>languages>0
  ?SUMMIT.has(kind)?Math.max(0.3,Math.log2(1+languages)-1):(BUILT.has(kind)?0.7:1)*Math.log2(1+languages):0;
export function knownLanguages(place) {
  const value=code=>place?.facts?.find(f=>f?.code===code)?.value;
  const languages=value('wikipedia_languages');
  if(Number.isInteger(languages)&&languages>0)return languages;
  // Wikidata's own link count includes sister projects and bot-written editions.
  const links=value('wikipedia_sitelinks');
  return Number.isInteger(links)?Math.max(0,links-5):0;
}
export const placeFame=place=>fameScore(knownLanguages(place),place?.category);

// `reachMeters` bounds start - place - end in straight lines.
export function nearbyKnownHighlights(places,{from,to,reachMeters},limit=2*KNOWN_HIGHLIGHT_LIMITS.candidates) {
  if(!validCoordinate(from)||!validCoordinate(to)||!Number.isFinite(reachMeters)||reachMeters<=0||reachMeters>400000)invalid();
  const degrees=reachMeters/111000,found=[];
  for(const p of places) {
    if(Math.abs(p.coordinate.latitude-from.latitude)>degrees)continue;
    const a=distanceMeters(from,p.coordinate),b=distanceMeters(p.coordinate,to);
    if(a+b>reachMeters||Math.min(a,b)<100)continue;
    found.push({...p,score:fameScore(p.languages,p.kind),around:a+b});
  }
  return found.sort((x,y)=>y.score-x.score||x.around-y.around||x.id-y.id).slice(0,limit);
}

const WALKABLE='path|footway|track|steps|bridleway|pedestrian|living_street|residential|service|unclassified|cycleway';
const SAC=['hiking','mountain_hiking','demanding_mountain_hiking','alpine_hiking','demanding_alpine_hiking','difficult_alpine_hiking'];
export function buildKnownHighlightQuery(candidates) {
  if(!Array.isArray(candidates)||!candidates.length||candidates.length>KNOWN_HIGHLIGHT_LIMITS.candidates||
    candidates.some(p=>!Object.values(TYPES).includes(p.type)||!Number.isSafeInteger(p.id)||p.id<=0))invalid();
  // One element, then the ways beside it. The output order links the two.
  return '[out:json][timeout:10][maxsize:33554432];'+candidates.map(p=>`${p.type}(${p.id});out meta center;`+
    `way(around:${KNOWN_HIGHLIGHT_LIMITS.pathMeters})["highway"~"^(${WALKABLE})$"];out tags ${KNOWN_HIGHLIGHT_LIMITS.waysPerPlace};`).join('');
}
const mappedHeight=place=>place.facts.find(f=>f.code==='mapped_elevation')?.value;
// On high mountains a path without a rating can be a climb. Only a rated path counts there.
const highSummit=(place,kind)=>(SUMMIT.has(kind)||kind==='v')&&!(mappedHeight(place)<KNOWN_HIGHLIGHT_LIMITS.unratedSummitMeters);
function walkable(tags,maximumSac) {
  const foot=tags?.foot??tags?.access;
  if(!new RegExp(`^(?:${WALKABLE})$`).test(tags?.highway??'')||['no','private','customers'].includes(foot)||tags['access:conditional']||tags['foot:conditional'])return false;
  // Ski lines, tunnels, viewing platforms and invisible or iced lines are no
  // sign that a hiking path leads here.
  if(tags['piste:type']||tags.via_ferrata_scale||['yes','building_passage'].includes(tags.tunnel)||
    /^(?:ice|snow|metal|metal_grid)$/.test(tags.surface??'')||['no','horrible'].includes(tags.trail_visibility))return false;
  // No rating is common on ordinary paths. A harder one is not automatic planning.
  return tags.sac_scale===undefined||SAC.indexOf(tags.sac_scale)>=0&&SAC.indexOf(tags.sac_scale)<maximumSac;
}
const withFame=(place,languages)=>({...place,facts:[...place.facts,{code:'wikipedia_languages',value:languages}]});

// Records in the usual form, best known first. A changed identity, a missing
// path or a stale snapshot removes a proposal and never fails the search.
export function parseKnownHighlightRecords(payload,candidates,maximumSac,now) {
  if(!Array.isArray(payload?.elements)||payload.remark)throw Object.assign(new TypeError('invalid_response'),{code:'invalid_response'});
  const wanted=new Map(candidates.map(p=>[`${p.type}:${p.id}`,p])),result=[],seen=new Set();
  let current=null;
  const finish=()=>{
    if(!current?.path)return;
    const {element,candidate}=current,name=safeLabel(element.tags?.name);
    if(!name||element.tags.wikidata!==candidate.item||seen.has(candidate.item))return;
    const found=parseNamedPlace({osm3s:payload.osm3s,elements:[element]},
      {anchor:candidate.coordinate,radiusMeters:KNOWN_HIGHLIGHT_LIMITS.movedMeters,name},now);
    if(found.state!=='resolved'||!current.rated&&highSummit(found.place,candidate.kind))return;
    seen.add(candidate.item);result.push({...withFame(found.place,candidate.languages),score:candidate.score});
  };
  for(const element of payload.elements) {
    const candidate=wanted.get(`${element?.type}:${element?.id}`);
    if(candidate&&element.version){finish();current={element,candidate,path:false,rated:false};}
    else if(current&&element?.type==='way'&&walkable(element.tags,maximumSac)){current.path=true;current.rated||=element.tags.sac_scale!==undefined;}
  }
  finish();
  return result.sort((a,b)=>b.score-a.score).map(({score,...place})=>place);
}

// The published map tiles hold the same records and the walking network. They
// answer without the public map service, which is often busy. A tile that is
// missing or too old confirms nothing.
const metersToEdge=(point,a,b)=>{
  const scale=Math.cos(point.latitude*Math.PI/180),xy=c=>[(c.longitude-point.longitude)*scale*111195,(c.latitude-point.latitude)*111195];
  const [ax,ay]=xy(a),[bx,by]=xy(b),dx=bx-ax,dy=by-ay,length=dx*dx+dy*dy;
  const t=length?Math.max(0,Math.min(1,-(ax*dx+ay*dy)/length)):0;
  return Math.hypot(ax+t*dx,ay+t*dy);
};
export function createArchivedSights({places,walks}={}) {
  if(!places||!walks)return undefined;
  const {pathMeters}=KNOWN_HIGHLIGHT_LIMITS;
  const confirm=async(batch,{maximumSac,signal,now})=>{
    const wanted=new Map(batch.map(p=>[`${p.type}:${p.id}`,p])),anchors=batch.map(p=>p.coordinate);
    const [records,tiles]=await Promise.all([places({anchors,radius:KNOWN_HIGHLIGHT_LIMITS.movedMeters,signal,
      assess:({elements})=>elements.filter(e=>wanted.has(`${e.type}:${e.id}`))}),walks({anchors,radius:pathMeters+50,signal})]);
    const graph=walkGraph(tiles);
    if(!graph)return [];
    const elements=records.elements.flatMap(element=>{
      const at=element.type==='node'?element:element.center;
      const point={latitude:at?.lat,longitude:at?.lon};
      if(!validCoordinate(point))return [];
      // Connections are stored without their bends. Take the straight line only.
      const kinds=new Set(graph.edges.filter(({a,b})=>metersToEdge(point,graph.nodes[a].coordinate,graph.nodes[b].coordinate)<=pathMeters).map(e=>e.kind));
      return [element,...[...kinds].map(kind=>({type:'way',id:0,tags:{highway:'path',...(sacScale(kind)?{sac_scale:SAC[sacScale(kind)-1]}:{})}}))];
    });
    return parseKnownHighlightRecords({osm3s:records.osm3s,elements},batch,maximumSac,now);
  };
  return async(candidates,options)=>{
    const batches=[];
    for(let i=0;i<candidates.length;i+=4)batches.push(candidates.slice(i,i+4));
    const found=await Promise.all(batches.map(batch=>confirm(batch,options).catch(()=>[])));
    options.signal?.throwIfAborted();
    const rank=new Map(candidates.map((p,i)=>[`osm:${p.type}:${p.id}`,i]));
    return found.flat().sort((a,b)=>rank.get(a.id)-rank.get(b.id));
  };
}

export function createKnownHighlightSearch({fetchImpl=globalThis.fetch,userAgent,now=Date.now,load=loadBundled,archived}={}) {
  const nearby=async request=>nearbyKnownHighlights(await load(),request);
  const confirm=async(candidates,request,signal)=>{
    if(!candidates.length)return [];
    signal?.throwIfAborted();
    const payload=await fetchBoundedJson({url:new URL('https://overpass-api.de/api/interpreter'),fetchImpl,signal,
        init:{method:'POST',headers:{Accept:'application/json','Content-Type':'application/x-www-form-urlencoded','User-Agent':userAgent},
          body:new URLSearchParams({data:buildKnownHighlightQuery(candidates)}).toString()},
        deadlineMs:KNOWN_HIGHLIGHT_LIMITS.requestMs,maximumAttempts:1,maximumResponseBytes:KNOWN_HIGHLIGHT_LIMITS.responseBytes,
        maximumErrorResponseBytes:8192,setTimeoutImpl:setTimeout,clearTimeoutImpl:clearTimeout});
    return parseKnownHighlightRecords(payload,candidates,request.maximumSac,now());
  };
  return {
    async search(request,{signal}={}) {
      const candidates=await nearby(request),size=KNOWN_HIGHLIGHT_LIMITS.candidates;
      const local=archived?await archived(candidates.slice(0,size),{maximumSac:request.maximumSac,signal,now:now()}):[];
      if(local.length>=KNOWN_HIGHLIGHT_LIMITS.enough)return local;
      if(local.length) {
        // The rest may lie outside the tiles, or be a summit whose path needs a closer look.
        const open=candidates.slice(0,size).filter(p=>!local.some(q=>q.id===`osm:${p.type}:${p.id}`));
        const more=await confirm(open,request,signal).catch(error=>{if(signal?.aborted)throw error;return [];});
        return [...local,...more];
      }
      const found=await confirm(candidates.slice(0,size),request,signal);
      // Around high mountains most famous summits have no hiking path. Look once more.
      if(found.length>=KNOWN_HIGHLIGHT_LIMITS.enough)return found;
      return [...found,...await confirm(candidates.slice(size),request,signal).catch(error=>{if(signal?.aborted)throw error;return [];})];
    },
    // Without the public map service, look the best-known names up elsewhere. The
    // identity must still be the same mapped element. Its path stays unknown, so
    // a summit also needs a mapped height that hikers usually reach.
    async named(request,resolve) {
      const candidates=(await nearby(request)).slice(0,KNOWN_HIGHLIGHT_LIMITS.namedLookups);
      const answers=await Promise.all(candidates.map(async candidate=>{
        try {
          const found=await resolve({anchor:candidate.coordinate,radiusMeters:KNOWN_HIGHLIGHT_LIMITS.movedMeters,name:candidate.name});
          if(found?.state!=='resolved'||found.place.id!==`osm:${candidate.type}:${candidate.id}`)return null;
          if(highSummit(found.place,candidate.kind))return null;
          return withFame(found.place,candidate.languages);
        } catch {return null;}
      }));
      return answers.filter(Boolean);
    }
  };
}
