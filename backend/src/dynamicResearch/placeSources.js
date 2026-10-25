import {createDynamicPlaceSearch,createNamedPlaceResolver,buildPlaceSearch,buildNamedPlaceSearch} from './places.js';
import {createWikidataNamedPlaceResolver} from './wikidataPlaces.js';
import {assertOverpassSourceReady} from '../ownerAccess/overpassSourceFetch.js';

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
// A category outage is not evidence that no places exist. Only a separately
// source-verified named record can populate the planner after that outage.
export function createPlaceSources({fetchImpl=globalThis.fetch,userAgent,now=Date.now,selfHosted=null}={}){
 const search=createDynamicPlaceSearch({fetchImpl,userAgent,now,selfHosted});
 const resolve=createNamedPlaceResolver({fetchImpl,userAgent,now,selfHosted});
 const wikidata=createWikidataNamedPlaceResolver({fetchImpl,now});
 let mapUnavailable=false;
 return {
  state:()=>mapUnavailable?'named_fallback':'mapped_discovery',
  async search(request,options){
   buildPlaceSearch(request);if(mapUnavailable)return [];
   try{return await mapSlot(signal=>search(request,{...options,signal}),options?.signal);}
   catch(error){if(options?.signal?.aborted||!outage(error))throw error;mapUnavailable=true;return [];}
  },
  async resolve(request,options){
   buildNamedPlaceSearch(request);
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
