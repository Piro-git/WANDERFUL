import {createDynamicPlaceSearch,createNamedPlaceResolver,buildPlaceSearch,buildNamedPlaceSearch,PLACE_LIMITS} from './places.js';
import {createWikidataNamedPlaceResolver,WIKIDATA_PLACE_LIMITS} from './wikidataPlaces.js';
import {assertOverpassSourceReady} from '../ownerAccess/overpassSourceFetch.js';
import {createGeoapifyPlaceSource} from './geoapifyPlaces.js';
import {createWikidataAreaSearch} from './wikidataAreaPlaces.js';
import {placeCoverage} from './placeCoverage.js';
import {STAY_PLACE_KINDS,mergePlaceRecords,withKnownHighlights} from './worldwidePlaces.js';
import {createKnownHighlightSearch} from './knownHighlights.js';

export const MAP_SOURCE_SLOT_MS=3000;
export const OVERPASS_PLACE_SLOT_MS=8000;
async function mapSlot(work,signal,slotMs=MAP_SOURCE_SLOT_MS){
 const controller=new AbortController(),abort=()=>controller.abort();
 signal?.addEventListener('abort',abort,{once:true});if(signal?.aborted)abort();
 let expired=false,stop;const timer=setTimeout(()=>{expired=true;controller.abort();},slotMs);
 const cancelled=new Promise((_,reject)=>{stop=()=>reject(Object.assign(new Error('map_source_stopped'),{code:signal?.aborted?'cancelled':expired?'timed_out':'cancelled'}));controller.signal.addEventListener('abort',stop,{once:true});if(controller.signal.aborted)stop();});
 try{return await Promise.race([Promise.resolve().then(()=>{controller.signal.throwIfAborted();return work(controller.signal);}),cancelled]);}
 finally{clearTimeout(timer);signal?.removeEventListener('abort',abort);controller.signal.removeEventListener('abort',stop);controller.abort();}
}
const outage=error=>['provider_unavailable','timed_out','rate_limited','provider_rejected','configuration_missing',
 'invalid_response','invalid_content_type','redirect_rejected','response_too_large'].includes(error?.code)||
 error?.code==='invalid_place_evidence'&&['planner_search_response','planner_resolve_response'].includes(error.privateResearchStage);
const stayKinds=new Set(STAY_PLACE_KINDS);

export function createPlaceSources({fetchImpl=globalThis.fetch,userAgent,now=Date.now,selfHosted=null,geoapify=null,archivedSights}={}){
 const options={fetchImpl,userAgent,now};
 const regional={search:createDynamicPlaceSearch({...options,selfHosted}),resolve:createNamedPlaceResolver({...options,selfHosted})};
 const overpass={search:createDynamicPlaceSearch(options),resolve:createNamedPlaceResolver(options)};
 const waterfallOverpass={search:overpass.search};
 const osm=geoapify?createGeoapifyPlaceSource({fetchImpl,apiKey:geoapify.apiKey,now}):null;
 const items=createWikidataAreaSearch({fetchImpl,now});
 const wikidata=createWikidataNamedPlaceResolver({fetchImpl,now});
 const known=createKnownHighlightSearch({...options,archived:archivedSights});
 const down=new Set();
 let unavailableKinds=[],discoveryUnavailable=false,focusedWaterfall=null;
 // Source failures are scoped to this request and never suppress a different source.
 const read=async(source,method,request,options,slotMs=MAP_SOURCE_SLOT_MS)=>{
  if(down.has(source))return null;
  try{return await mapSlot(signal=>source[method](request,{...options,signal}),options?.signal,slotMs);}
  catch(error){
   if(options?.signal?.aborted||!(outage(error)||source===wikidata&&error?.code==='invalid_place_evidence'))throw error;
   down.add(source);return null;
  }
 };
 const coverage=request=>selfHosted?placeCoverage(request):'outside';
 async function search(request,options){
  buildPlaceSearch(request);
  if(request.language!==undefined&&!['de','en'].includes(request.language))
   throw Object.assign(new TypeError('invalid_place_evidence'),{code:'invalid_place_evidence'});
  options?.signal?.throwIfAborted();
  const area=coverage(request);
  const copyKinds=area==='outside'?[]:request.kinds;
  const highlightKinds=request.kinds.filter(k=>!stayKinds.has(k));
  if(!highlightKinds.length&&(selfHosted||osm)&&area==='outside')
   throw Object.assign(new Error('place_kinds_not_covered'),{code:'coverage_unavailable'});
  const perKind=Math.floor(PLACE_LIMITS.maximumPlaces/request.kinds.length);
  const worldwide=async kinds=>{
   if(!kinds.length)return {groups:[],answeredKinds:[]};
   const input={...request,kinds,perKind};
   // Start a matching, small OSM category query independently of other providers.
   // A broad Overpass timeout must not prevent this one bounded waterfall read.
   let focused=null;
   if(options?.focusWaterfall&&kinds.includes('waterfall')) {
    const target={...request,kinds:['waterfall']};
    const key=JSON.stringify([target.anchor,target.radiusMeters,target.corridor??null,target.language??null]);
    if(!focusedWaterfall)focusedWaterfall={key,answer:read(waterfallOverpass,'search',target,options,OVERPASS_PLACE_SLOT_MS)};
    if(focusedWaterfall.key===key)focused=focusedWaterfall.answer;
   }
   const generalKinds=focused?kinds.filter(kind=>kind!=='waterfall'):kinds;
   const general=async()=>{
    const [distributed,entities,publicOsm]=await Promise.all([
     osm?.search(input,options),items.search(input,options),
     osm||!generalKinds.length?null:read(overpass,'search',{...request,kinds:generalKinds},options,OVERPASS_PLACE_SLOT_MS)
    ]);
    if(!osm)return {groups:[publicOsm??[],entities.records],
     answeredKinds:[...(publicOsm?generalKinds:[]),...entities.records.map(place=>place.category)]};
    // A Wikidata record cannot stand in for checking a separately mapped waterfall.
    const remaining=generalKinds.filter(kind=>!distributed.records.some(p=>p.category===kind)&&
     (kind==='waterfall'||!entities.records.some(p=>p.category===kind)));
    const mapped=remaining.length?await read(overpass,'search',{...request,kinds:remaining},options,OVERPASS_PLACE_SLOT_MS):null;
    return {groups:[distributed.records,mapped??[],entities.records],answeredKinds:[...(distributed.answeredKinds??[]),
     ...entities.records.map(place=>place.category),...(mapped?remaining:[])]};
   };
   const [other,waterfalls]=await Promise.all([general(),focused]);
   const waterfallKinds=waterfalls?['waterfall']:[];
   return {groups:[...other.groups,waterfalls??[]],answeredKinds:[...other.answeredKinds,...waterfallKinds]};
  };
  // Known sights along a longer trip, read beside the category search. They add
  // to its result and never decide whether a category counts as answered.
  const famous=async()=>{
   if(!request.known)return [];
   const mapped=await read(known,'search',request.known,options,OVERPASS_PLACE_SLOT_MS);
   if(mapped)return mapped;
   return osm?known.named(request.known,input=>osm.resolve({...input,language:request.language},options)):[];
  };
  // A healthy search wholly inside the imported region retains its exact order and results.
  const [highlights,copy,other]=await Promise.all([famous(),copyKinds.length?read(regional,'search',{...request,kinds:copyKinds},options):null,
   area==='inside'?null:worldwide(highlightKinds)]);
  const fallback=area==='inside'&&!copy?await worldwide(highlightKinds):null;
  const publicStays=!selfHosted&&!osm?request.kinds.filter(k=>stayKinds.has(k)):[];
  const stays=publicStays.length?await read(overpass,'search',{...request,kinds:publicStays},options,OVERPASS_PLACE_SLOT_MS):null;
  const answered=new Set([...(copy&&area==='inside'?copyKinds:[]),...(other?.answeredKinds??[]),
   ...(fallback?.answeredKinds??[]),...(stays?publicStays:[])]);
  unavailableKinds=request.kinds.filter(k=>!answered.has(k));
  discoveryUnavailable=unavailableKinds.length===request.kinds.length;
  const found=area==='inside'&&copy?copy:mergePlaceRecords(request,[copy,...(other?.groups??[]),...(fallback?.groups??[]),stays]);
  return withKnownHighlights(highlights,found);
 }
 async function resolve(request,options){
  buildNamedPlaceSearch(request);
  options?.signal?.throwIfAborted();
  const area=coverage(request);
  const copy=area==='outside'?null:await read(regional,'resolve',request,options);
  if(copy&&(area==='inside'||copy.state!=='no_match_in_region'))return copy;
  // A local exact match avoids loose prefix searches. A missing tile cannot
  // establish absence. Continue through the normal worldwide sources.
  if(options?.archivedPlaces){
   const archived=await options.archivedPlaces(request,options);
   if(archived)return archived;
  }
  const distributed=await osm?.resolve(request,options);
  if(distributed?.state==='resolved')return distributed;
  const mapped=await read(overpass,'resolve',request,options,OVERPASS_PLACE_SLOT_MS);
  if(mapped?.state==='ambiguous'||distributed?.state==='ambiguous')return {state:'ambiguous'};
  if(mapped?.state==='resolved')return mapped;
  const entity=await read(wikidata,'resolve',request,options,WIKIDATA_PLACE_LIMITS.resolutionMs);
  if(entity&&entity.state!=='no_match_in_region')return entity;
  if(mapped)return {state:'no_match_in_region'};
  return {state:'unavailable'};
 }
 return {
  state:()=>discoveryUnavailable?'named_fallback':'mapped_discovery',
  unavailableKinds:()=>[...unavailableKinds],
  isOutsideCopy:request=>coverage(request)==='outside',
  search,resolve,
  async readiness({signal,onPrivateHealth}={}){
   const controller=new AbortController(),abort=()=>controller.abort();
   signal?.addEventListener('abort',abort,{once:true});if(signal?.aborted)abort();
   const timer=setTimeout(abort,20000);
   try{
    try{await mapSlot(signal=>assertOverpassSourceReady({fetchImpl,signal,userAgent,now,onPrivateHealth}),controller.signal);return {source:'openstreetmap'};}
    catch(error){if(controller.signal.aborted||!outage(error))throw error;}
    await wikidata.readiness({signal:controller.signal});return {source:'wikidata'};
   }finally{clearTimeout(timer);signal?.removeEventListener('abort',abort);controller.abort();}
  }
 };
}
