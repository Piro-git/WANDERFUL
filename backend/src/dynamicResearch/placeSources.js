import {createDynamicPlaceSearch,createNamedPlaceResolver,buildPlaceSearch,buildNamedPlaceSearch,validCoordinate,PLACE_LIMITS} from './places.js';
import {createWikidataNamedPlaceResolver} from './wikidataPlaces.js';
import {assertOverpassSourceReady} from '../ownerAccess/overpassSourceFetch.js';
import {createGeoapifyPlaceSource} from './geoapifyPlaces.js';
import {createWikidataAreaSearch} from './wikidataAreaPlaces.js';
import {placeCoverage} from './placeCoverage.js';
import {ALL_PLACE_KINDS,STAY_PLACE_KINDS,mergePlaceRecords} from './worldwidePlaces.js';

export const MAP_SOURCE_SLOT_MS=3000;
async function mapSlot(work,signal){
 const controller=new AbortController(),abort=()=>controller.abort();
 signal?.addEventListener('abort',abort,{once:true});if(signal?.aborted)abort();
 let expired=false,stop;const timer=setTimeout(()=>{expired=true;controller.abort();},MAP_SOURCE_SLOT_MS);
 const cancelled=new Promise((_,reject)=>{stop=()=>reject(Object.assign(new Error('map_source_stopped'),{code:signal?.aborted?'cancelled':expired?'timed_out':'cancelled'}));controller.signal.addEventListener('abort',stop,{once:true});if(controller.signal.aborted)stop();});
 try{return await Promise.race([Promise.resolve().then(()=>{controller.signal.throwIfAborted();return work(controller.signal);}),cancelled]);}
 finally{clearTimeout(timer);signal?.removeEventListener('abort',abort);controller.signal.removeEventListener('abort',stop);controller.abort();}
}
// The public Overpass gateway also refuses shared cloud egress (403/406) while
// overloaded. The query is built from fixed predicates only, so a refusal is a
// source outage, not a planner error.
const outage=error=>['provider_unavailable','timed_out','rate_limited','provider_rejected','configuration_missing'].includes(error?.code);
const invalidSearch=()=>{throw Object.assign(new TypeError('invalid_place_evidence'),{code:'invalid_place_evidence'});};
const stayKinds=new Set(STAY_PLACE_KINDS);
// The Supabase copy answers only the kinds that places.js maps to OSM tags.
const mappedKind=kind=>{try{buildPlaceSearch({anchor:{latitude:0,longitude:0},radiusMeters:1000,kinds:[kind]});return true;}catch{return false;}};
function validWorldwideSearch(request){
 if(!validCoordinate(request?.anchor)||!Number.isInteger(request.radiusMeters)||request.radiusMeters<250||request.radiusMeters>PLACE_LIMITS.maximumRadiusMeters||
  !Array.isArray(request.kinds)||request.kinds.length<1||request.kinds.length>6||new Set(request.kinds).size!==request.kinds.length||
  request.kinds.some(k=>!ALL_PLACE_KINDS.includes(k))||request.language!==undefined&&!['de','en'].includes(request.language))invalidSearch();
}
// A category outage is not evidence that no places exist. Only a separately
// source-verified named record can populate the planner after that outage.
// With a Geoapify key, the Supabase copy stays the source inside its coverage
// (placeCoverage.js); elsewhere Geoapify's OSM records and Wikidata items are
// searched in parallel and merged. Without the key nothing changes.
export function createPlaceSources({fetchImpl=globalThis.fetch,userAgent,now=Date.now,selfHosted=null,geoapify=null}={}){
 const search=createDynamicPlaceSearch({fetchImpl,userAgent,now,selfHosted});
 const resolve=createNamedPlaceResolver({fetchImpl,userAgent,now,selfHosted});
 const wikidata=createWikidataNamedPlaceResolver({fetchImpl,now});
 const world=geoapify?{osm:createGeoapifyPlaceSource({fetchImpl,apiKey:geoapify.apiKey,now}),items:createWikidataAreaSearch({fetchImpl,now})}:null;
 let mapUnavailable=false,discoveryUnavailable=false;
 const mapped=(request,options)=>mapSlot(signal=>search(request,{...options,signal}),options?.signal)
  .catch(error=>{if(options?.signal?.aborted||!outage(error))throw error;mapUnavailable=true;return null;});
 const coverage=request=>selfHosted&&!mapUnavailable?placeCoverage(request):'outside';
 const worldwide=async(request,kinds,options)=>{
  const perKind=Math.floor(PLACE_LIMITS.maximumPlaces/request.kinds.length);
  const input={anchor:request.anchor,radiusMeters:request.radiusMeters,kinds,perKind,language:request.language};
  const [osm,items]=await Promise.all([world.osm.search(input,options),world.items.search(input,options)]);
  return {attempted:osm.attempted||items.attempted,answered:osm.answered||items.answered,groups:[osm.records,items.records]};
 };
 async function worldwideSearch(request,options){
  validWorldwideSearch(request);
  const area=coverage(request);
  const copyKinds=area==='outside'?[]:request.kinds.filter(mappedKind);
  // Inside the copy only kinds it cannot answer go elsewhere; across its border
  // every highlight kind is also searched outside. Stays need OSM versions.
  const elsewhere=fallback=>request.kinds.filter(k=>!stayKinds.has(k)&&(fallback||area!=='inside'||!copyKinds.includes(k)));
  const [copy,other]=await Promise.all([copyKinds.length?mapped({...request,kinds:copyKinds},options):null,
   elsewhere(false).length?worldwide(request,elsewhere(false),options):null]);
  let groups=[copy??[],...(other?.groups??[])],attempted=copyKinds.length>0||!!other?.attempted,answered=copy!==null&&copyKinds.length>0||!!other?.answered;
  if(copyKinds.length&&copy===null&&area==='inside') {
   // Supabase outage inside its own area: the worldwide sources cover it too.
   const missing=elsewhere(true).filter(k=>copyKinds.includes(k));
   if(missing.length){const late=await worldwide(request,missing,options);groups=[...groups,...late.groups];attempted||=late.attempted;answered||=late.answered;}
  }
  if(!attempted) {
   // No source here holds these kinds (stays outside the copy). That is not an
   // empty area; the caller reports the lookup as unavailable.
   if(request.kinds.every(k=>stayKinds.has(k)))throw Object.assign(new Error('place_kinds_not_covered'),{code:'coverage_unavailable'});
   return [];
  }
  discoveryUnavailable=!answered;
  return answered?mergePlaceRecords(request,groups):[];
 }
 async function worldwideResolve(request,options){
  const area=coverage(request);
  if(area!=='outside') {
   const found=await mapSlot(signal=>resolve(request,{...options,signal}),options?.signal)
    .catch(error=>{if(options?.signal?.aborted||!outage(error))throw error;mapUnavailable=true;return null;});
   if(found&&(area==='inside'||found.state!=='no_match_in_region'))return found;
  }
  const osm=await world.osm.resolve(request,options);
  if(osm&&osm.state!=='no_match_in_region')return osm;
  return wikidata.resolve(request,options);
 }
 return {
  state:()=>(world?discoveryUnavailable:mapUnavailable)?'named_fallback':'mapped_discovery',
  async search(request,options){
   if(world)return worldwideSearch(request,options);
   buildPlaceSearch(request);if(mapUnavailable)return [];
   try{return await mapSlot(signal=>search(request,{...options,signal}),options?.signal);}
   catch(error){if(options?.signal?.aborted||!outage(error))throw error;mapUnavailable=true;return [];}
  },
  async resolve(request,options){
   buildNamedPlaceSearch(request);
   if(world)return worldwideResolve(request,options);
   if(!mapUnavailable){
    try{return await mapSlot(signal=>resolve(request,{...options,signal}),options?.signal);}
    catch(error){if(options?.signal?.aborted||!outage(error))throw error;mapUnavailable=true;}
   }
   return wikidata.resolve(request,options);
  },
  async readiness({signal,onPrivateHealth}={}){
   const controller=new AbortController(),abort=()=>controller.abort();
   signal?.addEventListener('abort',abort,{once:true});if(signal?.aborted)abort();
   const timer=setTimeout(abort,20000);
   try{
    try{await mapSlot(signal=>assertOverpassSourceReady({fetchImpl,signal,userAgent,now,onPrivateHealth}),controller.signal);return {source:'openstreetmap'};}
    catch(error){if(controller.signal.aborted||!outage(error))throw error;mapUnavailable=true;}
    await wikidata.readiness({signal:controller.signal});return {source:'wikidata'};
   }finally{clearTimeout(timer);signal?.removeEventListener('abort',abort);controller.abort();}
  }
 };
}
