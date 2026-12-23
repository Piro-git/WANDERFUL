import {fetchBoundedJson} from '../llmPlanning/adapters/providerHttp.js';
import {validCoordinate,distanceMeters} from './places.js';
import {junctionArchive} from './junctionArchive.js';
import {archivedNearbyTargets} from './access.js';

const label=s=>typeof s==='string'&&/^[\p{L}][\p{L}\p{M} .’'()-]{1,74}$/u.test(s.trim())?s.trim():null;
const fold=s=>label(s)?.normalize('NFC').toLowerCase();
const coordinate=p=>({latitude:p.lat,longitude:p.lon});

// For an open woodland loop only. Locate the proposed area, then compare
// named public meeting points near it. A nearby fork is a ranking signal,
// never proof of a connection, tree cover, access rights or bus service.
export async function mappedHikingStart(intent,env,{fetchImpl=globalThis.fetch,signal}={}) {
  const area=label(intent.regionQuery);
  if(!area||intent.activityType!=='hiking'||intent.routeType!=='loop'||intent.durationDays||
    !intent.desiredFeatures.includes('forest')||!intent.startSuggestion||
    (intent.startLocationQuery&&fold(intent.startLocationQuery)!==fold(area))||
    intent.understanding?.companions?.some(x=>['wheelchair','stroller'].includes(x))||
    !env.GEOAPIFY_API_KEY||!env.DYNAMIC_HIKING_JUNCTIONS_ARCHIVE)return null;
  const [name,locality,...extra]=intent.startSuggestion.startLocationQuery.split(',');
  if(extra.length||!label(name)||fold(locality)!==fold(area))return null;
  const stop=AbortSignal.timeout(3500);
  const bounded=signal?AbortSignal.any([signal,stop]):stop;
  const read=(url,body)=>fetchBoundedJson({url,fetchImpl,signal:bounded,deadlineMs:3500,
    init:{method:body?'POST':'GET',credentials:'omit',headers:{Accept:'application/json','x-api-key':env.GEOAPIFY_API_KEY,
      ...(body?{'Content-Type':'application/json'}:{})},...(body?{body:JSON.stringify(body)}:{})},
    maximumAttempts:1,maximumResponseBytes:262144,maximumErrorResponseBytes:4096,setTimeoutImpl:setTimeout,clearTimeoutImpl:clearTimeout});
  try {
    const archive=junctionArchive({base:env.DYNAMIC_HIKING_JUNCTIONS_ARCHIVE,fetchImpl});
    if(!archive)return null;
    const url=new URL('https://api.geoapify.com/v1/geocode/search');
    url.search=new URLSearchParams({text:name+', '+area,limit:5});
    const geo=await read(url);
    const matches=geo.features.map(f=>f.properties).filter(p=>fold(p.city)===fold(area)&&
      [p.name,p.street,p.suburb].some(value=>fold(value)?.includes(fold(name)))&&
      p.rank?.confidence>=0.8&&validCoordinate(coordinate(p))&&
      ['amenity','street','suburb','locality'].includes(p.result_type));
    const first=matches[0];
    if(!first||matches.some(p=>distanceMeters(coordinate(p),coordinate(first))>1200))return null;
    const center=coordinate(first);
    const found=await read(new URL('https://api.geoapify.com/v2/places'),{
      categories:['public_transport'],conditions:['named'],limit:50,
      filter:{type:'circle',lon:first.lon,lat:first.lat,radius:1500},
      bias:{type:'proximity',lon:first.lon,lat:first.lat}});
    const candidates=[];
    for(const {properties:p} of found.features) {
      const raw=p.datasource?.raw;
      if(!label(p.name)||fold(p.city)!==fold(area)||!raw||!validCoordinate(coordinate(p))||
        (raw.highway!=='bus_stop'&&raw.public_transport!=='platform'&&raw.railway!=='station')||
        [raw.access,raw.foot].some(v=>v!==undefined&&!['yes','permissive','designated'].includes(v))||
        raw['access:conditional']||raw['foot:conditional']||raw.barrier)continue;
      const distance=distanceMeters(coordinate(p),center);
      if(distance<=1500&&!candidates.some(c=>fold(c.name)===fold(p.name)))
        candidates.push({name:p.name,coordinate:coordinate(p),distance});
    }
    const shortlist=candidates.sort((a,b)=>a.distance-b.distance).slice(0,3);
    if(!shortlist.length)return null;
    const groups=await archivedNearbyTargets(archive)(shortlist,{signal:bounded});
    const scored=shortlist.flatMap((p,i)=>{
      const forks=groups[i].filter(t=>t.trailJunction).map(t=>distanceMeters(p.coordinate,t.coordinate));
      const closest=Math.min(...forks);
      return closest<=600?[{...p,cost:p.distance+2*closest}]:[];
    }).sort((a,b)=>a.cost-b.cost);
    if(!scored.length)return null;
    return {...intent,startSuggestion:{...intent.startSuggestion,startLocationQuery:scored[0].name+', '+area}};
  } catch(error) {
    if(signal?.aborted)throw error;
    return null;
  }
}
