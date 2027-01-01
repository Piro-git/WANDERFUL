import {distanceMeters,safeLabel,validCoordinate} from './places.js';
import {fetchBoundedJson} from '../llmPlanning/adapters/providerHttp.js';
import {pathProfile} from './wishCoverage.js';
import {boundsFor} from './localConditions.js';
import {pointAt} from './forestAreas.js';

// Where a day of a longer hike can end: a village near the route, close to an
// even share of the effort, with mapped places to sleep. Where no village is
// mapped, a named lodging right beside the route. Never a promise that one is
// open, free or suitable. The app splits the route at these villages and
// keeps its even split for a day without one.
export const STAGE_LIMITS=Object.freeze({days:14,window:0.35,offsetMeters:1500,lodgingMeters:1000,besideMeters:500,
  spacingMeters:2500,points:60,requestMs:4000,responseBytes:262144,lodgings:1000,named:80,
  nearMs:3000,nearBytes:262144,choices:7,places:42,options:4,optionMeters:1000,stays:8,optionStays:4,bridgeMeters:500,apartMeters:1000});
const LODGING='^(hotel|guest_house|hostel|motel|alpine_hut)$',TOWN='^(city|town|village|hamlet|suburb)$';
const STAY='^(hotel|guest_house|hostel|motel|alpine_hut|camp_site)$';

// The same measure as the app's HikingStage: 100 m of ascent count as one kilometre.
function effortProfile(coordinates,days) {
  const profile=pathProfile(coordinates);
  if(!profile||!Number.isInteger(days)||days<2||days>STAGE_LIMITS.days)return null;
  const heights=coordinates.every(p=>Number.isFinite(p[2])),effort=[0];
  for(let i=1;i<coordinates.length;i++)effort.push(effort[i-1]+profile.along[i]-profile.along[i-1]+
    (heights?10*Math.max(0,coordinates[i][2]-coordinates[i-1][2]):0));
  const unit=effort.at(-1)/days;
  return unit>=1000?{profile,effort,unit}:null;
}
const between=(from,to,at)=>{
  const end=Math.max(1,from.findIndex(v=>v>=at)),a=from[end-1],b=from[end];
  return b>a?to[end-1]+(to[end]-to[end-1])*(at-a)/(b-a):to[end];
};
// The stretch of the route on which a day may end.
const windowOf=({profile,effort,unit},day)=>[-1,1].map(side=>between(effort,profile.along,unit*(day+side*STAGE_LIMITS.window)));

const wrap=value=>((value+540)%360)-180;
// Metres east and north of an origin. Exact enough for the few kilometres around a village.
const flat=(origin,p)=>[wrap(p.longitude-origin.longitude)*Math.cos(origin.latitude*Math.PI/180)*111320,(p.latitude-origin.latitude)*110540];
// Where a stretch of the route comes closest to a place. A route can pass a village on two days.
function approachWithin({points,along},target,from,to) {
  let best=null;
  for(let i=0;i<points.length-1;i++) {
    if(along[i+1]<from||along[i]>to)continue;
    const [ax,ay]=flat(target,points[i]),[bx,by]=flat(target,points[i+1]),dx=bx-ax,dy=by-ay,length=dx*dx+dy*dy;
    const t=length>0?Math.max(0,Math.min(1,-(ax*dx+ay*dy)/length)):0,distance=Math.hypot(ax+t*dx,ay+t*dy);
    if(!best||distance<best.distance)best={distance,along:along[i]+t*(along[i+1]-along[i])};
  }
  return best;
}
const rounded=p=>p.latitude.toFixed(3)+','+p.longitude.toFixed(3);

// Only the stretches where a day could end, rounded to about 100 m.
export function buildStageQuery(stages,days,ends=[]) {
  const {profile}=stages,windows=[];
  for(let day=1;day<days;day++) {
    const [from,to]=windowOf(stages,day);
    const steps=Math.max(1,Math.min(Math.floor(STAGE_LIMITS.points/(days-1)),Math.ceil((to-from)/STAGE_LIMITS.spacingMeters)));
    windows.push(Array.from({length:steps+1},(_,i)=>rounded(pointAt(profile,Math.max(1,from+(to-from)*i/steps)))).join(','));
  }
  // The ends a person chose can lie elsewhere.
  for(const end of ends)windows.push(rounded(end.point));
  const near=(filter,meters)=>'('+windows.map(line=>`${filter}(around:${meters},${line});`).join('')+')';
  // The rounded line can leave a bend of the route by up to half a step.
  const reach=STAGE_LIMITS.offsetMeters+STAGE_LIMITS.spacingMeters/2;
  // Most lodgings come back as bare positions, which keeps the answer small.
  return `[out:json][timeout:8];${near(`node["place"~"${TOWN}"]["name"]`,reach)};out body;`+
    `${near(`nwr["tourism"~"${LODGING}"]["name"]`,STAGE_LIMITS.besideMeters)};out tags center ${STAGE_LIMITS.named};`+
    `${near(`nwr["tourism"~"${LODGING}"]`,reach+STAGE_LIMITS.lodgingMeters)};out ids center ${STAGE_LIMITS.lodgings};`;
}

// A name in another script helps few readers when an English one is mapped.
const nameOf=tags=>safeLabel(/\p{Script=Latin}/u.test(tags.name??'')?tags.name:tags['name:en']??tags.name);
const idOf=e=>['node','way','relation'].includes(e?.type)&&Number.isSafeInteger(e.id)&&e.id>0?`osm:${e.type}:${e.id}`:null;
const placeOf=e=>({latitude:e?.lat??e?.center?.lat,longitude:e?.lon??e?.center?.lon});
function snapshotOf(payload,now) {
  if(!Array.isArray(payload?.elements)||payload.remark)throw new TypeError('invalid_response');
  const snapshotAt=payload.osm3s?.timestamp_osm_base,age=now-Date.parse(snapshotAt);
  if(!(age>=-300000&&age<=7*86400000))throw new TypeError('invalid_response');
  return snapshotAt;
}

const byCost=(a,b)=>a.cost-b.cost||a.id.localeCompare(b.id);
// Every village and lodging that fits a day, best first.
export function stageCandidates(payload,stages,days,ends=[]) {
  const {profile,effort,unit}=stages,named=[],beds=[];
  for(const e of payload.elements) {
    const coordinate=placeOf(e),tags=e?.tags??{};
    if(!validCoordinate(coordinate))continue;
    if(!e.tags){beds.push(coordinate);continue;}
    const kind=e.type==='node'&&new RegExp(TOWN).test(tags.place??'')?'place':new RegExp(LODGING).test(tags.tourism??'')?'lodging':null;
    const name=nameOf(tags),id=idOf(e);
    if(kind&&name&&id)named.push({id,name,kind,coordinate,small:['hamlet','suburb'].includes(tags.place)});
  }
  const choices=Math.max(3,Math.min(STAGE_LIMITS.choices,Math.floor(STAGE_LIMITS.places/(days-1))));
  const places=named.map(p=>({...p,lodgings:beds.filter(b=>distanceMeters(b,p.coordinate)<=STAGE_LIMITS.lodgingMeters).length}));
  const byDay=Array.from({length:days-1},(_,i)=>{
    const day=i+1,[from,to]=windowOf(stages,day),rows=[];
    for(const place of places) {
      const at=approachWithin(profile,place.coordinate,from,to),isPlace=place.kind==='place';
      if(!at||!place.lodgings||at.distance>(isPlace?STAGE_LIMITS.offsetMeters:STAGE_LIMITS.besideMeters))continue;
      const delta=Math.abs(between(profile.along,effort,at.along)/unit-day);
      if(delta>STAGE_LIMITS.window+1e-6)continue;
      // A village first. Then an even day, a short way off the route, some choice there and a
      // name people know rather than one of its quarters.
      rows.push({...place,day,along:at.along,offsetMeters:Math.round(at.distance),
        cost:(isPlace?0:1)+delta+at.distance/STAGE_LIMITS.offsetMeters*0.15+(place.lodgings<3?0.08:0)+(place.small?0.08:0)});
    }
    // The best few, then others that lie somewhere else along the way.
    const kept=[];
    for(const row of rows.sort(byCost))if(kept.length<3||kept.every(k=>Math.abs(k.along-row.along)>=STAGE_LIMITS.optionMeters))kept.push(row);
    return kept.slice(0,choices);
  });
  // Around an end somebody chose the nearest name counts, with or without a place to sleep.
  const chosen=ends.map(end=>places.map(place=>({...place,day:end.day,along:end.along,offsetMeters:Math.round(distanceMeters(place.coordinate,end.point))}))
    .filter(p=>p.offsetMeters<=(p.kind==='place'?STAGE_LIMITS.offsetMeters:STAGE_LIMITS.besideMeters))
    .sort((a,b)=>Number(b.id===end.id)-Number(a.id===end.id)||Number(b.kind==='place')-Number(a.kind==='place')||a.offsetMeters-b.offsetMeters)
    .slice(0,3));
  return {byDay,chosen};
}

// What lies around the villages in question: rivers without a bridge close by, and the
// names of the places to sleep.
export function buildNearQuery(places) {
  const line=[...new Set(places.map(p=>rounded(p.coordinate)))].join(','),[west,south,east,north]=boundsFor(places.map(p=>p.coordinate),0.03);
  const reach=STAGE_LIMITS.offsetMeters+STAGE_LIMITS.bridgeMeters;
  return `[out:json][timeout:8];way["waterway"~"^(river|canal)$"]["tunnel"!~"."](around:${reach},${line})->.w;`+
    `.w out ids geom(${[south,west,north,east].map(v=>v.toFixed(3)).join(',')});`+
    `way["highway"]["highway"!~"^(motorway|trunk)(_link)?$"]["bridge"](around:${reach+STAGE_LIMITS.bridgeMeters},${line})(around.w:25);out ids center 400;`+
    `nwr["tourism"~"${STAY}"]["name"](around:${STAGE_LIMITS.lodgingMeters},${line});out tags center 400;`;
}
const webPage=value=>{
  const text=typeof value==='string'?value.split(';')[0].trim():'';
  if(!text||text.length>300||/\s/.test(text))return null;
  try {
    const url=new URL(/^[a-z][a-z0-9+.-]*:/i.test(text)?text:'https://'+text);
    return ['http:','https:'].includes(url.protocol)&&!url.username&&!url.password&&url.hostname.includes('.')&&url.href.length<=300?url.href:null;
  } catch {return null;}
};
const phoneNumber=value=>{
  const text=typeof value==='string'?value.split(/[;,]/)[0].trim():'';
  return /^\+?[0-9][0-9 ()\/.-]{4,38}$/.test(text)?text:null;
};
export function readSurroundings(payload) {
  const rivers=[],bridges=[],stays=[];
  for(const e of payload.elements) {
    if(Array.isArray(e?.geometry)) {
      let row=[];
      for(const p of [...e.geometry,null]) {
        const point=p&&{latitude:p.lat,longitude:p.lon};
        if(point&&validCoordinate(point)){row.push(point);continue;}
        if(row.length>1)rivers.push(row);
        row=[];
      }
      continue;
    }
    const coordinate=placeOf(e);
    if(!validCoordinate(coordinate))continue;
    if(!e.tags){bridges.push(coordinate);continue;}
    const name=nameOf(e.tags),id=idOf(e),kind=e.tags.tourism;
    if(!name||!id||!new RegExp(STAY).test(kind??''))continue;
    const website=webPage(e.tags.website??e.tags['contact:website']??e.tags.url),phone=phoneNumber(e.tags.phone??e.tags['contact:phone']??e.tags['contact:mobile']);
    stays.push({id,name,kind,coordinate,...(website?{website}:{}),...(phone?{phone}:{})});
  }
  return {rivers,bridges,stays};
}
// A river runs between both points and no bridge is close to where the straight line meets it.
// Ferries are left out: they do not run at every hour or season.
export function isCutOff(a,b,{rivers,bridges}) {
  const [bx,by]=flat(a,b);
  for(const river of rivers) {
    let p=flat(a,river[0]);
    for(let i=1;i<river.length;i++) {
      const q=flat(a,river[i]),dx=q[0]-p[0],dy=q[1]-p[1],across=bx*dy-by*dx;
      if(across!==0) {
        const t=(p[0]*dy-p[1]*dx)/across,s=(p[0]*by-p[1]*bx)/across;
        if(t>=0&&t<=1&&s>=0&&s<=1&&!bridges.some(bridge=>{const [x,y]=flat(a,bridge);return Math.hypot(x-t*bx,y-t*by)<=STAGE_LIMITS.bridgeMeters;}))return true;
      }
      p=q;
    }
  }
  return false;
}

const published=({day,id,name,kind,coordinate,lodgings,offsetMeters,along},stays)=>
  ({day,id,name,kind,coordinate,lodgings,offsetMeters,alongMeters:Math.round(along),...(stays?{stays}:{})});

// One village for each day, and a few others earlier or later on the way it could end at instead.
export function selectStageTowns({byDay,chosen},{profile},days,snapshotAt,around=null) {
  const end=c=>pointAt(profile,Math.max(1,Math.min(profile.along.at(-1),c.along)));
  const reachable=around?c=>!isCutOff(end(c),c.coordinate,around):()=>true;
  const rows=byDay.map(row=>row.filter(reachable)),towns=[];
  if(chosen.length)towns.push(...chosen.flatMap(row=>row.filter(reachable).slice(0,1)));
  else for(const c of rows.flat().sort(byCost))
    if(!towns.some(p=>p.day===c.day||(p.day<c.day?c.along-p.along:p.along-c.along)<STAGE_LIMITS.apartMeters))towns.push(c);
  if(!towns.length&&!chosen.length)return null;
  // Lodgings a river does not cut off, nearest to where the day ends first.
  const staysOf=(town,limit=STAGE_LIMITS.stays)=>around?.stays.map(stay=>({...stay,meters:Math.round(distanceMeters(stay.coordinate,end(town)))}))
    .filter(stay=>distanceMeters(stay.coordinate,town.coordinate)<=STAGE_LIMITS.lodgingMeters&&!isCutOff(town.coordinate,stay.coordinate,around))
    .sort((a,b)=>a.meters-b.meters||a.id.localeCompare(b.id)).slice(0,limit);
  const options=rows.flatMap((row,i)=>{
    const day=i+1,town=towns.find(t=>t.day===day);
    const before=towns.findLast(t=>t.day<day)?.along??0,after=towns.find(t=>t.day>day)?.along??profile.along.at(-1);
    const kept=[];
    for(const c of row)if(c.id!==town?.id&&c.along-before>=STAGE_LIMITS.apartMeters&&after-c.along>=STAGE_LIMITS.apartMeters&&
      [town,...kept].every(k=>!k||Math.abs(k.along-c.along)>=STAGE_LIMITS.optionMeters))kept.push(c);
    return kept.slice(0,STAGE_LIMITS.options).sort((a,b)=>a.along-b.along);
  });
  return {days,snapshotAt,towns:towns.sort((a,b)=>a.day-b.day).map(t=>published(t,staysOf(t))),options:options.map(o=>published(o,staysOf(o,STAGE_LIMITS.optionStays)))};
}

// One question to the public map service.
function asker({fetchImpl=globalThis.fetch,userAgent,retryMs=1500}) {
  const once=(data,signal,deadlineMs,maximumResponseBytes)=>fetchBoundedJson({url:new URL('https://overpass-api.de/api/interpreter'),fetchImpl,signal,
    init:{method:'POST',headers:{Accept:'application/json','Content-Type':'application/x-www-form-urlencoded','User-Agent':userAgent},
      body:new URLSearchParams({data}).toString()},
    deadlineMs,maximumAttempts:1,maximumResponseBytes,maximumErrorResponseBytes:8192,setTimeoutImpl:setTimeout,clearTimeoutImpl:clearTimeout});
  // The public service turns a caller away for a moment when it is busy. One more try.
  return async(data,signal,...limits)=>{
    try {return await once(data,signal,...limits);}
    catch(error) {
      if(signal?.aborted||!['rate_limited','provider_unavailable'].includes(error?.code))throw error;
      await new Promise(resolve=>setTimeout(resolve,retryMs));
      if(signal?.aborted)throw error;
      return once(data,signal,...limits);
    }
  };
}

// Villages and lodgings with a name somebody said, around a route. "Rathen" also finds "Kurort Rathen".
export function createDayEndSearch(options) {
  const ask=asker(options),now=options.now??Date.now;
  return async({name,points,radiusMeters},{signal}={})=>{
    const middle=points[Math.floor(points.length/2)],[west,south,east,north]=boundsFor(points,radiusMeters/111195/Math.max(0.2,Math.cos(middle.latitude*Math.PI/180)));
    // Escaped for the pattern first and for the quoted text around it second.
    const pattern=name.replace(/[\\^$.*+?()[\]{}|]/g,'\\$&').replace(/[\\"]/g,'\\$&');
    const filter=`["name"~"(^|[ /-])${pattern}($|[ /(,-])",i](${[south,west,north,east].map(v=>v.toFixed(3)).join(',')});`;
    const payload=await ask(`[out:json][timeout:8];(node["place"~"${TOWN}"]${filter}nwr["tourism"~"${STAY}"]${filter});out tags center 60;`,signal,STAGE_LIMITS.requestMs,STAGE_LIMITS.responseBytes);
    snapshotOf(payload,now());
    return payload.elements.flatMap(e=>{
      const coordinate=placeOf(e),label=nameOf(e?.tags??{}),id=idOf(e);
      return label&&id&&validCoordinate(coordinate)?[{id,name:label,kind:e.tags.place?'place':'lodging',coordinate}]:[];
    });
  };
}

// `ends` are the day ends of a route somebody changed: the day, its point of the line and the
// place known there before.
export function createStageTownLookup(options={}) {
  const ask=asker(options),now=options.now??Date.now;
  return async({coordinates,days,ends=[]},{signal}={})=>{
    const stages=effortProfile(coordinates,days);
    if(!stages)return null;
    const fixed=ends.map(({day,lineIndex,id})=>({day,id,along:stages.profile.along[lineIndex],point:stages.profile.points[lineIndex]}));
    const payload=await ask(buildStageQuery(stages,days,fixed),signal,STAGE_LIMITS.requestMs,STAGE_LIMITS.responseBytes);
    const snapshotAt=snapshotOf(payload,now()),found=stageCandidates(payload,stages,days,fixed);
    const places=[...found.byDay,...found.chosen].flat();
    if(!places.length)return ends.length?{days,snapshotAt,towns:[],options:[]}:null;
    // Optional: without it the villages stay, just without names of places to sleep.
    let around=null;
    try {
      const near=await ask(buildNearQuery(places),signal,STAGE_LIMITS.nearMs,STAGE_LIMITS.nearBytes);
      snapshotOf(near,now());
      around=readSurroundings(near);
    } catch(error) {if(signal?.aborted)throw error;}
    return selectStageTowns(found,stages,days,snapshotAt,around);
  };
}
