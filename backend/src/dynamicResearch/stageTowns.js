import {distanceMeters,safeLabel,validCoordinate} from './places.js';
import {fetchBoundedJson} from '../llmPlanning/adapters/providerHttp.js';
import {pathProfile,profileApproach} from './wishCoverage.js';
import {pointAt} from './forestAreas.js';

// Where a day of a longer hike can end: a village near the route, close to an
// even share of the effort, with mapped places to sleep. Where no village is
// mapped, a named lodging right beside the route. Never a promise that one is
// open, free or suitable. The app splits the route at these villages and
// keeps its even split for a day without one.
export const STAGE_LIMITS=Object.freeze({days:14,window:0.35,offsetMeters:1500,lodgingMeters:1000,besideMeters:500,
  spacingMeters:2500,points:60,requestMs:4000,responseBytes:262144,lodgings:1000,named:80});
const LODGING='^(hotel|guest_house|hostel|motel|alpine_hut)$',TOWN='^(city|town|village|hamlet|suburb)$';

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

// Only the stretches where a day could end, rounded to about 100 m.
export function buildStageQuery({profile,effort,unit},days) {
  const windows=[];
  for(let day=1;day<days;day++) {
    const [from,to]=[-1,1].map(side=>between(effort,profile.along,unit*(day+side*STAGE_LIMITS.window)));
    const steps=Math.max(1,Math.min(Math.floor(STAGE_LIMITS.points/(days-1)),Math.ceil((to-from)/STAGE_LIMITS.spacingMeters)));
    windows.push(Array.from({length:steps+1},(_,i)=>{
      const p=pointAt(profile,Math.max(1,from+(to-from)*i/steps));
      return p.latitude.toFixed(3)+','+p.longitude.toFixed(3);
    }).join(','));
  }
  const near=(filter,meters)=>'('+windows.map(line=>`${filter}(around:${meters},${line});`).join('')+')';
  // The rounded line can leave a bend of the route by up to half a step.
  const reach=STAGE_LIMITS.offsetMeters+STAGE_LIMITS.spacingMeters/2;
  // Most lodgings come back as bare positions, which keeps the answer small.
  return `[out:json][timeout:8];${near(`node["place"~"${TOWN}"]["name"]`,reach)};out body;`+
    `${near(`nwr["tourism"~"${LODGING}"]["name"]`,STAGE_LIMITS.besideMeters)};out tags center ${STAGE_LIMITS.named};`+
    `${near(`nwr["tourism"~"${LODGING}"]`,reach+STAGE_LIMITS.lodgingMeters)};out ids center ${STAGE_LIMITS.lodgings};`;
}

export function selectStageTowns(payload,{profile,effort,unit},days,now=Date.now()) {
  if(!Array.isArray(payload?.elements)||payload.remark)throw new TypeError('invalid_response');
  const snapshotAt=payload.osm3s?.timestamp_osm_base,age=now-Date.parse(snapshotAt);
  if(!(age>=-300000&&age<=7*86400000))throw new TypeError('invalid_response');
  const ends=[],beds=[];
  for(const e of payload.elements) {
    const coordinate={latitude:e?.lat??e?.center?.lat,longitude:e?.lon??e?.center?.lon},tags=e?.tags??{};
    if(!validCoordinate(coordinate))continue;
    if(!e.tags){beds.push(coordinate);continue;}
    const kind=e.type==='node'&&new RegExp(TOWN).test(tags.place??'')?'place':new RegExp(LODGING).test(tags.tourism??'')?'lodging':null;
    // A name in another script helps few readers when an English one is mapped.
    const name=safeLabel(/\p{Script=Latin}/u.test(tags.name??'')?tags.name:tags['name:en']??tags.name);
    if(kind&&name&&['node','way','relation'].includes(e.type)&&Number.isSafeInteger(e.id)&&e.id>0)
      ends.push({id:`osm:${e.type}:${e.id}`,name,kind,coordinate});
  }
  const candidates=[];
  for(const end of ends) {
    const at=profileApproach(profile,end.coordinate),place=end.kind==='place';
    if(!at||at.distance>(place?STAGE_LIMITS.offsetMeters:STAGE_LIMITS.besideMeters))continue;
    const lodgings=beds.filter(b=>distanceMeters(b,end.coordinate)<=STAGE_LIMITS.lodgingMeters).length;
    const share=between(profile.along,effort,at.along)/unit,day=Math.round(share),delta=Math.abs(share-day);
    if(!lodgings||day<1||day>=days||delta>STAGE_LIMITS.window)continue;
    // A village first. Then an even day, a short way off the route and some choice there.
    candidates.push({...end,day,lodgings,along:at.along,offsetMeters:Math.round(at.distance),cost:(place?0:1)+delta+at.distance/STAGE_LIMITS.offsetMeters*0.1+(lodgings<3?0.08:0)});
  }
  candidates.sort((a,b)=>a.cost-b.cost||a.id.localeCompare(b.id));
  const chosen=[];
  for(const c of candidates)if(!chosen.some(p=>p.day===c.day||p.id===c.id||(p.day<c.day)!==(p.along<c.along)))chosen.push(c);
  if(!chosen.length)return null;
  return {days,snapshotAt,towns:chosen.sort((a,b)=>a.day-b.day).
    map(({day,id,name,kind,coordinate,lodgings,offsetMeters})=>({day,id,name,kind,coordinate,lodgings,offsetMeters}))};
}

export function createStageTownLookup({fetchImpl=globalThis.fetch,userAgent,now=Date.now}={}) {
  return async({coordinates,days},{signal}={})=>{
    const stages=effortProfile(coordinates,days);
    if(!stages)return null;
    const payload=await fetchBoundedJson({url:new URL('https://overpass-api.de/api/interpreter'),fetchImpl,signal,
      init:{method:'POST',headers:{Accept:'application/json','Content-Type':'application/x-www-form-urlencoded','User-Agent':userAgent},
        body:new URLSearchParams({data:buildStageQuery(stages,days)}).toString()},
      deadlineMs:STAGE_LIMITS.requestMs,maximumAttempts:1,maximumResponseBytes:STAGE_LIMITS.responseBytes,
      maximumErrorResponseBytes:8192,setTimeoutImpl:setTimeout,clearTimeoutImpl:clearTimeout});
    return selectStageTowns(payload,stages,days,now());
  };
}
