import {fetchBoundedJson} from '../llmPlanning/adapters/providerHttp.js';
import {distanceMeters,mappedElevationFact,safeLabel,validCoordinate,withinPlaceCorridor,sameNameSpelling,utilityEquipment} from './places.js';

// Geoapify Places serves OpenStreetMap records worldwide. Each feature carries
// the OSM element type, ID and tags in datasource.raw, so a record keeps the
// same osm:<type>:<id> identity as the Supabase copy. Geoapify does not publish
// the element version, edit time or data date; those fields stay absent rather
// than being estimated. Credits: one per 20 returned places.
export const GEOAPIFY_LIMITS=Object.freeze({fetchPerKind:100,namedCandidates:6,hikingCandidates:20,requestMs:4000,responseBytes:262144});
export const GEOAPIFY_ATTRIBUTION='Powered by Geoapify';
const ENDPOINT='https://api.geoapify.com/v2/places';
const QID=/^Q[1-9][0-9]{0,15}$/;
const nameKeys=Object.freeze(['name','name:en','name:de','official_name','short_name']);
const types=Object.freeze({n:'node',w:'way',r:'relation'});

// Shared kind strings. Categories only narrow the request; the raw OSM tags
// decide admission, so a category that Geoapify fills loosely cannot widen a kind.
export const GEOAPIFY_KINDS=Object.freeze({
  viewpoint:{categories:['tourism.attraction.viewpoint'],admits:t=>t.tourism==='viewpoint'},
  peak:{categories:['natural.mountain.peak'],admits:t=>t.natural==='peak'},
  lake:{categories:['natural.water'],admits:t=>t.natural==='water'&&t.water==='lake'},
  hut:{categories:['accommodation.hut'],admits:t=>t.tourism==='alpine_hut'},
  landmark:{categories:['tourism.sights.memorial.monument'],admits:t=>t.historic==='monument'},
  castle:{categories:['tourism.sights.castle','tourism.sights.ruines'],
    admits:t=>t.historic==='castle'||t.historic==='ruins'&&(t.ruins==='castle'||typeof t.castle_type==='string')},
  cave:{categories:['natural.mountain.cave_entrance'],admits:t=>t.natural==='cave_entrance'},
  rock:{categories:['natural.mountain.rock','natural.mountain.cliff'],admits:t=>['rock','cliff','stone'].includes(t.natural)},
  food:{categories:['catering.restaurant','catering.cafe','catering.biergarten'],admits:t=>['restaurant','cafe','biergarten'].includes(t.amenity)},
  spring:{categories:['natural.water.spring'],admits:t=>t.natural==='spring'}
});
const allCategories=[...new Set(Object.values(GEOAPIFY_KINDS).flatMap(k=>k.categories))];
const unavailable=new Set(['provider_unavailable','timed_out','rate_limited','provider_rejected','configuration_missing','invalid_response','invalid_content_type','redirect_rejected','response_too_large']);

export function geoapifyPlaceSource(env) {
  const key=env?.GEOAPIFY_API_KEY?.trim();
  if(!key)return null;
  if(!/^[A-Za-z0-9_-]{16,128}$/.test(key))throw new TypeError('research_configuration_missing');
  return Object.freeze({apiKey:key});
}

function commonsFile(value) {
  if(typeof value!=='string'||!value.startsWith('File:'))return null;
  const file=safeLabel(value.slice(5),240);
  return file&&!/[\\/]|\.\.|[|{}\[\]]/.test(file)?file:null;
}
const closed=t=>['no','private'].includes(t.access)||t.disused==='yes'||t.abandoned==='yes'||t.demolished==='yes';

function featureRecord(feature,request,now,kind) {
  const properties=feature?.properties,raw=properties?.datasource?.raw;
  if(feature?.type!=='Feature'||properties?.datasource?.sourcename!=='openstreetmap'||!raw||typeof raw!=='object'||Array.isArray(raw))return null;
  const type=types[raw.osm_type],osmId=raw.osm_id;
  if(!type||!Number.isSafeInteger(osmId)||osmId<=0||closed(raw))return null;
  const name=safeLabel(raw[`name:${request.language}`])??safeLabel(raw.name);
  const coordinate={latitude:properties.lat,longitude:properties.lon};
  if(!name||!validCoordinate(coordinate)||distanceMeters(request.anchor,coordinate)>request.radiusMeters||!withinPlaceCorridor(request,coordinate))return null;
  const category=kind??Object.keys(GEOAPIFY_KINDS).find(k=>GEOAPIFY_KINDS[k].admits(raw))??'named_place';
  if(kind&&!GEOAPIFY_KINDS[kind].admits(raw))return null;
  const id=`osm:${type}:${osmId}`;
  return {id,name,category,coordinate,coordinateKind:type==='node'?'mapped_point':'mapped_center',
    wikidataId:QID.test(raw.wikidata??'')?raw.wikidata:null,
    commonsFile:commonsFile(raw.wikimedia_commons)??commonsFile(raw.image),
    source:{provider:'openstreetmap',url:`https://www.openstreetmap.org/${type}/${osmId}`,license:'ODbL-1.0',
      attribution:'© OpenStreetMap contributors',distributor:'geoapify',distributorAttribution:GEOAPIFY_ATTRIBUTION,
      retrievedAt:new Date(now).toISOString()},
    facts:[category==='named_place'?{code:'mapped_name',value:name}:{code:'mapped_category',value:category},...mappedElevationFact(raw)],
    limitations:['Mapped identity and location delivered by Geoapify; its OSM version and data date are not published. Current access, visibility and safety are not verified.']};
}

function features(payload,maximum) {
  if(payload?.type!=='FeatureCollection'||!Array.isArray(payload.features)||payload.features.length>maximum)
    throw Object.assign(new TypeError('invalid_response'),{code:'invalid_response'});
  return payload.features;
}

// Notability first (an OSM wikidata link), then distance, then a stable identity order.
export function rankGeoapifyRecords(records,anchor) {
  return records.map(r=>({r,d:distanceMeters(anchor,r.coordinate)}))
    .sort((a,b)=>(b.r.wikidataId?1:0)-(a.r.wikidataId?1:0)||a.d-b.d||a.r.id.localeCompare(b.r.id)).map(x=>x.r);
}

export function parseGeoapifyPlaces(payload,request,kind,now=Date.now()) {
  const seen=new Set(),result=[];
  for(const feature of features(payload,GEOAPIFY_LIMITS.fetchPerKind)) {
    const record=featureRecord(feature,request,now,kind);
    if(record&&!seen.has(record.id)){seen.add(record.id);result.push(record);}
  }
  return rankGeoapifyRecords(result,request.anchor);
}

// Geoapify's name filter is loose (prefix and partial matches). Only an exact
// OSM name tag admits an identity, and a saturated or repeated answer is ambiguous.
export function parseGeoapifyNamedPlace(payload,request,now=Date.now(),limit=GEOAPIFY_LIMITS.namedCandidates) {
  const list=features(payload,limit);
  const records=new Map();
  for(const feature of list) {
    const raw=feature?.properties?.datasource?.raw;
    if(!raw||utilityEquipment(raw)||!nameKeys.some(key=>typeof raw[key]==='string'&&sameNameSpelling(raw[key],request.name)))continue;
    const record=featureRecord(feature,request,now,null);
    if(record)records.set(record.id,nameKeys.some(key=>raw[key]===request.name)?{...record,name:request.name}:{...record,
      nameMatch:{requestedName:request.name,kind:'spelling'},limitations:[...record.limitations,'Matched a spelling variant of the mapped name.']});
  }
  if(list.length===limit||records.size>1)return {state:'ambiguous'};
  return records.size===1?{state:'resolved',place:[...records.values()][0]}:{state:'no_match_in_region'};
}

export function createGeoapifyPlaceSource({fetchImpl=globalThis.fetch,apiKey,now=Date.now}={}) {
  if(typeof apiKey!=='string'||!apiKey)throw new TypeError('research_configuration_missing');
  let down=false;
  // POST keeps the key in a header, never in a URL that request logging could record.
  const read=(body,signal)=>fetchBoundedJson({url:new URL(ENDPOINT),fetchImpl,signal,
    init:{method:'POST',credentials:'omit',headers:{Accept:'application/json','Content-Type':'application/json','x-api-key':apiKey},body:JSON.stringify(body)},
    deadlineMs:GEOAPIFY_LIMITS.requestMs,maximumAttempts:1,maximumResponseBytes:GEOAPIFY_LIMITS.responseBytes,
    maximumErrorResponseBytes:4096,setTimeoutImpl:setTimeout,clearTimeoutImpl:clearTimeout});
  const area=({anchor,radiusMeters})=>({filter:{type:'circle',lon:anchor.longitude,lat:anchor.latitude,radius:radiusMeters},
    bias:{type:'proximity',lon:anchor.longitude,lat:anchor.latitude}});
  // A failed answer is a missing subset, never a planning failure. A limit or a
  // refused key/request opens this request's circuit; caller cancellation propagates.
  const guarded=async(signal,work)=>{
    if(down)return {failed:true};
    try{return {value:await work()};}
    catch(error){
      if(signal?.aborted)throw error;
      if(!unavailable.has(error?.code))throw error;
      if(['rate_limited','configuration_missing','provider_rejected'].includes(error.code))down=true;
      return {failed:true};
    }
  };
  return {
    supports:kind=>Object.hasOwn(GEOAPIFY_KINDS,kind),
    // One request per kind so plentiful peaks cannot crowd out viewpoints.
    async search({kinds,perKind,...request},{signal}={}) {
      const asked=kinds.filter(k=>Object.hasOwn(GEOAPIFY_KINDS,k));
      const limit=Math.min(GEOAPIFY_LIMITS.fetchPerKind,Math.max(perKind*2,20));
      const answers=await Promise.all(asked.map(kind=>guarded(signal,async()=>{
        // Unnamed records are never admitted, so they must not use up the limit.
        const payload=await read({categories:GEOAPIFY_KINDS[kind].categories,conditions:['named'],...area(request),limit},signal);
        return parseGeoapifyPlaces(payload,request,kind,now()).slice(0,perKind);
      })));
      return {attempted:asked.length>0,answeredKinds:asked.filter((_,index)=>!answers[index].failed),records:answers.flatMap(a=>a.value??[])};
    },
    async resolve(request,{signal,hiking=false}={}) {
      // A proximity-biased prefix query can fill six slots with unrelated
      // names. Inspect one larger page, retaining the saturation guard.
      const limit=hiking?GEOAPIFY_LIMITS.hikingCandidates:GEOAPIFY_LIMITS.namedCandidates;
      const answer=await guarded(signal,async()=>parseGeoapifyNamedPlace(await read({categories:allCategories,...area(request),
        name:request.name,limit},signal),request,now(),limit));
      return answer.failed?null:answer.value;
    }
  };
}
