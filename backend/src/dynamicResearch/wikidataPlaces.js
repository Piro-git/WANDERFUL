import {fetchBoundedJson} from '../llmPlanning/adapters/providerHttp.js';
import {distanceMeters,safeLabel,validCoordinate,sameNameSpelling} from './places.js';
import {mentionsName} from './sourceDocuments.js';
import {validateWebResearchEnvelope} from './webResearch.js';

export const WIKIDATA_PLACE_LIMITS=Object.freeze({candidates:5,resolutions:3,requestMs:4000,resolutionMs:9000,responseBytes:262144,maximumCoordinatePrecisionMeters:100});
export const WIKIDATA_USER_AGENT='Wanderful/1.0 (+https://github.com/Piro-git/WANDERFUL)';
const QID=/^Q[1-9][0-9]{0,15}$/;
const fail=()=>{throw Object.assign(new TypeError('invalid_place_evidence'),{code:'invalid_place_evidence'});};
const normalize=s=>s.normalize('NFC').toLocaleLowerCase('en').replace(/\s+/g,' ').trim();
// New Action API reads are serial, including across factories in this process.
// Durable owner admission already limits the private planning request to one.
let readTail=Promise.resolve();
async function boundedWork(signal,ms,work){
 const controller=new AbortController(),abort=()=>controller.abort();
 signal?.addEventListener('abort',abort,{once:true});if(signal?.aborted)abort();
 const timer=setTimeout(abort,ms);let stop;
 const cancelled=new Promise((_,reject)=>{stop=()=>reject(Object.assign(new Error('source_cancelled_or_timed_out'),{code:signal?.aborted?'cancelled':'timed_out'}));controller.signal.addEventListener('abort',stop,{once:true});if(controller.signal.aborted)stop();});
 try{return await Promise.race([Promise.resolve().then(()=>{controller.signal.throwIfAborted();return work(controller.signal);}),cancelled]);}
 finally{clearTimeout(timer);signal?.removeEventListener('abort',abort);controller.signal.removeEventListener('abort',stop);controller.abort();}
}
function apiRead(fetchImpl,parameters,signal){
 const run=readTail.then(async()=>{
  signal?.throwIfAborted();
  const url=new URL('https://www.wikidata.org/w/api.php');
  // Read-only interactive lookups: maxlag is meant for bots and made every read
  // fail while the replicas lag, so it is not sent.
  url.search=new URLSearchParams({...parameters,format:'json',maxage:'0'}).toString();
  const payload=await fetchBoundedJson({url,fetchImpl,signal,init:{method:'GET',credentials:'omit',headers:{Accept:'application/json','User-Agent':WIKIDATA_USER_AGENT}},
   deadlineMs:WIKIDATA_PLACE_LIMITS.requestMs,maximumAttempts:1,maximumResponseBytes:WIKIDATA_PLACE_LIMITS.responseBytes,maximumErrorResponseBytes:1024,setTimeoutImpl:setTimeout,clearTimeoutImpl:clearTimeout});
  if(!payload||payload.error||payload.warnings||payload.redirects)fail();return payload;
 });
 readTail=run.catch(()=>{});return run;
}
export function isWikidataPlaceAPI(url,init={}){
 if(url.origin!=='https://www.wikidata.org'||url.pathname!=='/w/api.php'||url.port||url.username||url.password||url.hash||(init.method??'GET')!=='GET')return false;
 const action=url.searchParams.get('action'),common=['action','format','maxlag','maxage'];
 const fields=action==='wbsearchentities'?[...common,'search','language','uselang','type','limit']:action==='wbgetentities'?[...common,'ids','props']:[];
 if(!fields.length||[...url.searchParams.keys()].some(k=>!fields.includes(k)||url.searchParams.getAll(k).length!==1)||url.searchParams.get('format')!=='json'||!['5',null].includes(url.searchParams.get('maxlag'))||url.searchParams.get('maxage')!=='0')return false;
 return action==='wbsearchentities'?safeLabel(url.searchParams.get('search'))!==null&&['en','de'].includes(url.searchParams.get('language'))&&url.searchParams.get('uselang')===url.searchParams.get('language')&&url.searchParams.get('type')==='item'&&url.searchParams.get('limit')===String(WIKIDATA_PLACE_LIMITS.candidates):
  url.searchParams.get('props')==='info|labels|aliases|claims'&&url.searchParams.get('ids')?.split('|').length<=WIKIDATA_PLACE_LIMITS.candidates&&url.searchParams.get('ids').split('|').every(id=>QID.test(id));
}
export function groundedPlaceName(web,name){
 try{validateWebResearchEnvelope(web);}catch{return false;}
 return web.blocks.some(block=>block.citations.some(c=>web.retrievedSourceURLs.includes(c.url)&&mentionsName(c.scope==='source'?block.text:block.text.slice(c.startIndex,c.endIndex),name)));
}
function groundedEntityIDs(web,name){
 const ids=new Set();
 for(const block of web.blocks)for(const c of block.citations){
  if(!web.retrievedSourceURLs.includes(c.url)||!mentionsName(c.scope==='source'?block.text:block.text.slice(c.startIndex,c.endIndex),name))continue;
  const u=new URL(c.url),id=u.pathname.match(/^\/(?:wiki|entity)\/(Q[1-9][0-9]{0,15})$/)?.[1];
  if(id&&['www.wikidata.org','wikidata.org'].includes(u.hostname)&&!u.search&&!u.hash)ids.add(id);
 }
 return ids;
}
const names=entity=>[...Object.values(entity.labels??{}).map(x=>x?.value),...Object.values(entity.aliases??{}).flatMap(xs=>Array.isArray(xs)?xs.map(x=>x?.value):[])].filter(x=>safeLabel(x));
export function wikidataBestRankClaims(entity,property){
 const all=Array.isArray(entity?.claims?.[property])?entity.claims[property]:[];
 const preferred=all.filter(c=>c?.rank==='preferred');
 return preferred.length?preferred:all.filter(c=>c?.rank==='normal');
}
function entityPlace(entity,request,now){
 if(!entity||!QID.test(entity.id??'')||entity.type!=='item'||entity.missing!==undefined||entity.redirects!==undefined||!Number.isSafeInteger(entity.lastrevid)||entity.lastrevid<1)fail();
 // Spelling variants (Roßtrappe/Rosstrappe) name the same entity; other labels do not.
 if(!names(entity).some(name=>normalize(name)===normalize(request.name)||sameNameSpelling(name,request.name)))return null;
 const all=wikidataBestRankClaims(entity,'P625');
 // Best rank is preferred if present, otherwise normal. Never select the first
 // of several best-rank coordinates or fall back from an invalid preferred value.
 if(all.length!==1||all[0].mainsnak?.snaktype!=='value')fail();
 const value=all[0].mainsnak.datavalue?.value;
 if(value?.globe!=='http://www.wikidata.org/entity/Q2'||!validCoordinate(value)||!Number.isFinite(value.precision)||value.precision<=0)fail();
 // Published angular precision is a resolution, not an accuracy guarantee.
 // Its conservative two-axis scale must fit the existing 100m point admission.
 const precisionMeters=Math.ceil(value.precision*111320*Math.hypot(1,Math.cos(value.latitude*Math.PI/180)));
 if(precisionMeters>WIKIDATA_PLACE_LIMITS.maximumCoordinatePrecisionMeters)fail();
 const coordinate={latitude:value.latitude,longitude:value.longitude};
 if(distanceMeters(request.anchor,coordinate)>request.radiusMeters)return null;
 const modified=Date.parse(entity.modified);
 if(!Number.isFinite(modified)||modified>now+300000)fail();
 return {id:`wikidata:${entity.id}`,name:request.name,category:'named_place',coordinate,coordinateKind:'entity_coordinate',
  coordinatePrecisionDegrees:value.precision,coordinatePrecisionMeters:precisionMeters,wikidataId:entity.id,commonsFile:null,
  source:{provider:'wikidata',url:`https://www.wikidata.org/wiki/${entity.id}`,license:'CC0',attribution:'Wikidata contributors',revision:entity.lastrevid,
   updatedAt:new Date(modified).toISOString(),retrievedAt:new Date(now).toISOString()},
  facts:[{code:'sourced_name',value:request.name}],limitations:['Wikidata identifies this named place and its published coordinate resolution; current access, scenery and safety are not verified.']};
}
export function assertWikidataPlace(place,{now=Date.now(),requireFresh=true}={}){
 const id=place?.id?.match(/^wikidata:(Q[1-9][0-9]{0,15})$/)?.[1],s=place?.source;
 if(!id||place.wikidataId!==id||place.coordinateKind!=='entity_coordinate'||!validCoordinate(place.coordinate)||s?.provider!=='wikidata'||s.url!==`https://www.wikidata.org/wiki/${id}`||s.license!=='CC0'||s.attribution!=='Wikidata contributors'||
  !Number.isSafeInteger(s.revision)||s.revision<1||Object.hasOwn(s,'snapshotAt')||Object.hasOwn(s,'version')||
  !Number.isFinite(Date.parse(s.updatedAt))||!Number.isFinite(Date.parse(s.retrievedAt))||Date.parse(s.updatedAt)>Date.parse(s.retrievedAt)+300000||
  !Number.isFinite(place.coordinatePrecisionDegrees)||place.coordinatePrecisionDegrees<=0||!Number.isInteger(place.coordinatePrecisionMeters)||place.coordinatePrecisionMeters<1||place.coordinatePrecisionMeters>100||
  place.coordinatePrecisionMeters!==Math.ceil(place.coordinatePrecisionDegrees*111320*Math.hypot(1,Math.cos(place.coordinate.latitude*Math.PI/180)))||
  requireFresh&&(!Number.isFinite(now)||Date.parse(s.retrievedAt)>now+300000||now-Date.parse(s.retrievedAt)>86400000))fail();
 return true;
}
export function createWikidataNamedPlaceResolver({fetchImpl=globalThis.fetch,now=Date.now}={}){
 let resolutions=0;const cache=new Map();
 const search=async(request,signal)=>{
  const payload=await apiRead(fetchImpl,{action:'wbsearchentities',search:request.name,language:request.language??'en',uselang:request.language??'en',type:'item',limit:String(WIKIDATA_PLACE_LIMITS.candidates)},signal);
  if(!Array.isArray(payload.search)||payload.search.length>WIKIDATA_PLACE_LIMITS.candidates||payload.search.some(x=>!QID.test(x?.id??''))||new Set(payload.search.map(x=>x.id)).size!==payload.search.length)fail();
  return payload;
 };
 const entities=async(ids,signal)=>{
  const payload=await apiRead(fetchImpl,{action:'wbgetentities',ids:ids.join('|'),props:'info|labels|aliases|claims'},signal);
  if(!payload.entities||Array.isArray(payload.entities)||Object.keys(payload.entities).length!==ids.length||ids.some(id=>payload.entities[id]?.id!==id))fail();return payload.entities;
 };
 return {
  async resolve(request,{signal,webResearch}={}){
   if(!validCoordinate(request?.anchor)||!safeLabel(request.name)||!request.name.isWellFormed()||request.name!==request.name.trim()||!Number.isInteger(request.radiusMeters)||request.radiusMeters<250||request.radiusMeters>20000||request.language!==undefined&&!['de','en'].includes(request.language))fail();
   if(!groundedPlaceName(webResearch,request.name))return {state:'no_match_in_region'};
   const key=JSON.stringify([request.name,request.anchor,request.radiusMeters,request.language??'en']);
   if(cache.has(key))return structuredClone(cache.get(key));
   if(resolutions++>=WIKIDATA_PLACE_LIMITS.resolutions)throw Object.assign(new Error('research_budget_exhausted'),{code:'research_budget_exhausted'});
   const result=await boundedWork(signal,WIKIDATA_PLACE_LIMITS.resolutionMs,async child=>{
    const hits=await search(request,child);
    if(hits['search-continue']!==undefined||hits.continue!==undefined||hits.search.length===WIKIDATA_PLACE_LIMITS.candidates)return {state:'ambiguous'};
    if(!hits.search.length)return {state:'no_match_in_region'};
    const bound=groundedEntityIDs(webResearch,request.name);
    const candidates=bound.size?hits.search.filter(hit=>bound.has(hit.id)):hits.search;
    if(!candidates.length)return {state:'no_match_in_region'};
    const records=await entities(candidates.map(x=>x.id),child),found=[];
    try{for(const hit of candidates){const p=entityPlace(records[hit.id],request,now());if(p)found.push(p);}}
    catch{return {state:'ambiguous'};}
    return found.length===1?{state:'resolved',place:found[0]}:{state:found.length?'ambiguous':'no_match_in_region'};
   });
   cache.set(key,structuredClone(result));return result;
  },
  // Fixed public non-user probe of the same search/read/parser, not a route or
  // a geographic default. Expected ID prevents a probe from adopting a namesake.
  async readiness({signal}={}){
   return boundedWork(signal,WIKIDATA_PLACE_LIMITS.resolutionMs,async child=>{
    const request={name:'Mount Everest',language:'en',anchor:{latitude:27.9881,longitude:86.925},radiusMeters:1000};
    const hits=await search(request,child);if(!hits.search.some(x=>x.id==='Q513'))fail();
    const record=(await entities(['Q513'],child)).Q513;
    const place=entityPlace(record,request,now());if(!place||place.id!=='wikidata:Q513')fail();assertWikidataPlace(place,{now:now()});return true;
   });
  }
 };
}
