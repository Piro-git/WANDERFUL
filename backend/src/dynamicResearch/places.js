import {publicSourceURL} from './publicSources.js';
import {fetchBoundedJson} from '../llmPlanning/adapters/providerHttp.js';

export const PLACE_LIMITS = Object.freeze({maximumPlaces:80, maximumRadiusMeters:20000,
  maximumSnapshotAgeMs:7*86400000, maximumResponseBytes:262144, timeoutMs:30000,
  maximumNamedPlaces:12, maximumCorridorMeters:20000, sameNameMeters:300, sameEntityMeters:1000});
// Each kind lists alternative tag sets; a record matches when every pair of one
// alternative matches. Keep scripts/osm-places/transform.py KINDS in step.
const categories = Object.freeze({viewpoint:[[['tourism','viewpoint']]], peak:[[['natural','peak']]],
  waterfall:[[['waterway','waterfall']]], lake:[[['water','lake']]], hut:[[['tourism','alpine_hut']]], landmark:[[['historic','monument']]],
  castle:[[['historic','castle']],[['historic','ruins']]], cave:[[['natural','cave_entrance']]], gorge:[[['natural','gorge']]],
  rock:[[['natural','rock']],[['natural','cliff']],[['natural','bare_rock']],[['natural','stone']]],
  food:[[['amenity','restaurant']],[['amenity','cafe']],[['amenity','biergarten']],[['tourism','alpine_hut']]],
  swimming:[[['leisure','bathing_place']],[['leisure','swimming_area']]], spring:[[['natural','spring']]],
  alpine_hut:[[['tourism','alpine_hut']]], wilderness_hut:[[['tourism','wilderness_hut']]], campsite:[[['tourism','camp_site']]],
  emergency_shelter:[[['amenity','shelter'],['shelter_type','basic_hut']]]});
const stayKinds=new Set(['alpine_hut','wilderness_hut','campsite','emergency_shelter']);
// Highlight kinds the planner may search; overnight stays have their own search.
export const PLACE_SEARCH_KINDS=Object.freeze(Object.keys(categories).filter(k=>!stayKinds.has(k)));
export const placeKindTags=kind=>Object.hasOwn(categories,kind)?structuredClone(categories[kind]):null;
const matchesKind=(kind,tags)=>categories[kind].some(alternative=>alternative.every(([key,value])=>tags?.[key]===value));
const fail=()=>{throw Object.assign(new TypeError('invalid_place_evidence'),{code:'invalid_place_evidence'});};
export function validCoordinate(point) {
  return point && Number.isFinite(point.latitude)&&Math.abs(point.latitude)<=90&&
    Number.isFinite(point.longitude)&&Math.abs(point.longitude)<=180;
}
export function distanceMeters(a,b) {
  if(!validCoordinate(a)||!validCoordinate(b))fail();
  const rad=Math.PI/180, dlat=(b.latitude-a.latitude)*rad, dlon=(b.longitude-a.longitude)*rad;
  const x=Math.sin(dlat/2)**2+Math.cos(a.latitude*rad)*Math.cos(b.latitude*rad)*Math.sin(dlon/2)**2;
  return 6371000*2*Math.atan2(Math.sqrt(x),Math.sqrt(Math.max(0,1-x)));
}
export function safeLabel(value, maximum=180) {
  if(typeof value!=='string'||!value.trim()||value.length>maximum||/[\u0000-\u001f\u007f<>]/.test(value))return null;
  return value.trim();
}
// Only an explicit `File:` value is a direct Commons-media identity. Categories,
// URLs and secondary/attribute tags are deliberately not interchangeable with it.
function commonsFile(value) {
  if(typeof value!=='string'||!value.startsWith('File:'))return null;
  const file=safeLabel(value.slice(5),240);
  return file&&!/[\\/]|\.\.|[|{}\[\]]/.test(file)?file:null;
}
// Bounding boxes use Overpass's spatial index. The records are still checked
// against the exact requested circle below, so corners never widen admission.
function sourceBoundValues(anchor,radiusMeters) {
  const radians=radiusMeters/6371000, degrees=180/Math.PI;
  const south=Math.max(-90,anchor.latitude-radians*degrees),north=Math.min(90,anchor.latitude+radians*degrees);
  const delta=south===-90||north===90?180:Math.asin(Math.min(1,Math.sin(radians)/Math.cos(anchor.latitude/degrees)))*degrees;
  const wrap=x=>((x+540)%360)-180;
  return {south,west:delta===180?-180:wrap(anchor.longitude-delta),north,east:delta===180?180:wrap(anchor.longitude+delta)};
}
function sourceBounds(anchor,radiusMeters) {
  const {south,west,north,east}=sourceBoundValues(anchor,radiusMeters);
  return `${south},${west},${north},${east}`;
}
const nameKeys=Object.freeze(['name','name:en','name:de','official_name','short_name']);
// Spelling-tolerant keys of a place name. osm_places.name_key in
// supabase/migrations/20261107120000_osm_places_ranking_v2.sql mirrors this
// exactly; change both together. A key is a match aid, never a new name.
const SEPARATORS=/[\s\-‐‑‒–—―'’‘`´.,_/()&+:;!?"„“”«»]/gu;
export function placeNameKey(value,transliterate=true) {
  let key=value.normalize('NFC').toLowerCase();
  if(transliterate)key=key.replaceAll('ä','ae').replaceAll('ö','oe').replaceAll('ü','ue');
  key=key.replaceAll('ß','ss').normalize('NFD').replace(/[\u0300-\u036f]/g,'');
  return key.replace(/^(der|die|das|the)\s+/,'').replace(SEPARATORS,'').replace(/(wasser)?(faelle|falle|falls|fall)$/,'fall');
}
const nameKeysOf=value=>[...new Set([placeNameKey(value,true),placeNameKey(value,false)])].filter(Boolean);
export const sameNameSpelling=(a,b)=>{const keys=nameKeysOf(a);return nameKeysOf(b).some(key=>keys.includes(key));};
// Small typos only: one edit from 6 characters, two from 12; shorter names must match.
export const placeNameEdits=key=>{const length=[...key].length;return length>=12?2:length>=6?1:0;};
export function withinEdits(a,b,maximum) {
  const x=[...a],y=[...b];
  if(Math.abs(x.length-y.length)>maximum)return false;
  let previous=Array.from({length:y.length+1},(_,j)=>j);
  for(let i=1;i<=x.length;i++) {
    const current=[i];let best=i;
    for(let j=1;j<=y.length;j++) {
      current[j]=Math.min(previous[j]+1,current[j-1]+1,previous[j-1]+(x[i-1]===y[j-1]?0:1));
      best=Math.min(best,current[j]);
    }
    if(best>maximum)return false;
    previous=current;
  }
  return previous[y.length]<=maximum;
}
// Utility equipment can carry the exact same name as a nearby recreation
// area. Never use that label alone to confirm an outdoor destination.
export const utilityEquipment=tags=>tags?.power==='substation'||tags?.man_made==='street_cabinet';
// exact: a mapped name equals the request. spelling: equal after case, umlaut/ß,
// accent, separator, leading article and (Wasser)Fall/Fälle folding. typo: small
// edit distance on those keys. Anything else is no match.
export function placeNameMatch(name,tags,{allowTypo=true}={}) {
  if(utilityEquipment(tags))return null;
  const mapped=nameKeys.map(key=>tags?.[key]).filter(value=>typeof value==='string'&&value);
  if(typeof name!=='string'||!name)return null;
  if(mapped.includes(name))return 'exact';
  const wanted=nameKeysOf(name),keys=mapped.flatMap(nameKeysOf);
  if(!wanted.length)return null;
  if(keys.some(key=>wanted.includes(key)))return 'spelling';
  if(!allowTypo)return null;
  const edits=placeNameEdits(wanted[0]);
  return edits&&keys.some(key=>withinEdits(wanted[0],key,edits))?'typo':null;
}
// Known names (Wikidata/Wikipedia link), a photo and a name raise prominence.
// public.osm_place_search computes the same score.
export function placeProminence(tags) {
  const has=key=>typeof tags?.[key]==='string'&&tags[key]!=='';
  return (has('wikidata')||has('wikipedia')?4:0)+(has('image')||has('wikimedia_commons')?2:0)+(nameKeys.some(has)?1:0);
}
// Planar metres from a point to the segment from-to (a point when both are
// equal), on an equirectangular projection at the segment's mean latitude.
// Accurate for these 20 km searches; osm_places.segment_distance mirrors it.
export function distanceToSegmentMeters(point,from,to) {
  if(!validCoordinate(point)||!validCoordinate(from)||!validCoordinate(to))fail();
  const scale=6371000*Math.PI/180,cos=Math.cos((from.latitude+to.latitude)/2*Math.PI/180);
  const wrap=x=>x-360*Math.floor((x+180)/360);
  const bx=wrap(to.longitude-from.longitude)*cos*scale,by=(to.latitude-from.latitude)*scale;
  const px=wrap(point.longitude-from.longitude)*cos*scale,py=(point.latitude-from.latitude)*scale;
  const length=bx*bx+by*by,t=length>0?Math.min(1,Math.max(0,(px*bx+py*by)/length)):0;
  return Math.hypot(px-t*bx,py-t*by);
}
const validCorridor=corridor=>corridor===undefined||!!corridor&&typeof corridor==='object'&&!Array.isArray(corridor)&&
  validCoordinate(corridor.from)&&validCoordinate(corridor.to)&&Number.isInteger(corridor.widthMeters)&&
  corridor.widthMeters>=250&&corridor.widthMeters<=PLACE_LIMITS.maximumCorridorMeters;
// A corridor keeps only places within widthMeters of the straight line from-to.
// It narrows the circle; it never claims a place lies on a walkable path.
export function withinPlaceCorridor(request,coordinate) {
  return !request.corridor||distanceToSegmentMeters(coordinate,request.corridor.from,request.corridor.to)<=request.corridor.widthMeters;
}
const rankDistance=(request,coordinate)=>request.corridor
  ?distanceToSegmentMeters(coordinate,request.corridor.from,request.corridor.to)
  :distanceToSegmentMeters(coordinate,request.anchor,request.anchor);
export function buildPlaceSearch({anchor,radiusMeters,kinds,corridor}) {
  if(!validCoordinate(anchor)||!Number.isInteger(radiusMeters)||radiusMeters<250||radiusMeters>PLACE_LIMITS.maximumRadiusMeters||
    !Array.isArray(kinds)||kinds.length<1||kinds.length>6||new Set(kinds).size!==kinds.length||kinds.some(k=>!Object.hasOwn(categories,k))||
    !validCorridor(corridor))fail();
  const bounds=sourceBounds(anchor,radiusMeters);
  // Model/source text never enters Overpass syntax. Only validated numbers and fixed predicates.
  const perKindLimit=Math.floor(PLACE_LIMITS.maximumPlaces/kinds.length);
  // Bound each category before combining: plentiful peaks must not crowd out viewpoints.
  // Overpass cannot sort, so linked (well-known) records are fetched as their own
  // smaller tier next to the rest; parsePlaces ranks and trims to perKindLimit.
  const tiers=[['[~"^(wikidata|wikipedia)$"~"."]',Math.ceil(perKindLimit/2)],['[!"wikidata"][!"wikipedia"]',perKindLimit]];
  const statements=kinds.map(k=>tiers.map(([tier,limit])=>`(${categories[k].map(alternative=>
    `nwr(${bounds})${alternative.map(([key,value])=>`["${key}"="${value}"]`).join('')}${stayKinds.has(k)?'':'["name"]'}${tier};`).join('')});out meta center ${limit};`).join('')).join('');
  return `[out:json][timeout:25][maxsize:16777216];${statements}`;
}
// German spelling variant of the requested name as a second exact literal.
const transliterated=name=>name.replaceAll('ß','ss').replaceAll('ä','ae').replaceAll('ö','oe').replaceAll('ü','ue')
  .replaceAll('Ä','Ae').replaceAll('Ö','Oe').replaceAll('Ü','Ue');
export function buildNamedPlaceSearch({anchor,radiusMeters,name}) {
  if(!validCoordinate(anchor)||!Number.isInteger(radiusMeters)||radiusMeters<250||radiusMeters>PLACE_LIMITS.maximumRadiusMeters||
    !safeLabel(name)||name!==name.trim()||!name.isWellFormed())fail();
  // Exact tag values, JSON-escaped as QL string literals; model text is never regex or syntax.
  const statements=[...new Set([name,transliterated(name)])].flatMap(value=>
    nameKeys.map(key=>`nwr(${sourceBounds(anchor,radiusMeters)})["${key}"=${JSON.stringify(value)}];`)).join('');
  return `[out:json][timeout:25][maxsize:16777216];(${statements});out meta center ${PLACE_LIMITS.maximumNamedPlaces};`;
}
function parseRecords(payload,request,now,named=false) {
  const snapshot=Date.parse(payload?.osm3s?.timestamp_osm_base);
  if(!Number.isFinite(now)||!Number.isFinite(snapshot)||snapshot>now+300000||now-snapshot>PLACE_LIMITS.maximumSnapshotAgeMs||
    payload?.remark||!Array.isArray(payload?.elements)||payload.elements.length>(named?PLACE_LIMITS.maximumNamedPlaces:Math.ceil(1.5*PLACE_LIMITS.maximumPlaces)+6))fail();
  const result=[],seen=new Set();
  for(const element of payload.elements) {
    if(!['node','way','relation'].includes(element?.type)||!Number.isSafeInteger(element.id)||element.id<=0||
      !Number.isSafeInteger(element.version)||element.version<1)continue;
    const match=named?placeNameMatch(request.name,element.tags):null;
    if(named&&!match)continue;
    // A spelling or typo match keeps the mapped name; only an exact alias may fall back to the request.
    const label=safeLabel(element.tags?.name)??(named?(match==='exact'?safeLabel(request.name):nameKeys.map(k=>safeLabel(element.tags?.[k])).find(Boolean)??null):null);
    const kind=(named?PLACE_SEARCH_KINDS:request.kinds).find(k=>matchesKind(k,element.tags))??(named?'named_place':null);
    const coordinate={latitude:element.type==='node'?element.lat:element.center?.lat,
      longitude:element.type==='node'?element.lon:element.center?.lon};
    const id=`osm:${element.type}:${element.id}`;
    const edited=Date.parse(element.timestamp);
    if((!label&&!stayKinds.has(kind))||!kind||!validCoordinate(coordinate)||distanceMeters(request.anchor,coordinate)>request.radiusMeters||
      !named&&!withinPlaceCorridor(request,coordinate)||!Number.isFinite(edited)||edited>snapshot+300000||seen.has(id))continue;
    if(stayKinds.has(kind) && (['no','private'].includes(element.tags?.access)||element.tags?.disused==='yes'||element.tags?.abandoned==='yes'||
      kind==='campsite' && (element.tags?.impromptu==='yes'||element.tags?.informal==='yes'||element.tags?.tents==='no')))continue;
    seen.add(id);
    const wikidataId=/^Q[1-9][0-9]{0,15}$/.test(element.tags?.wikidata??'')?element.tags.wikidata:null;
    const commonsFileName=commonsFile(element.tags?.wikimedia_commons)??commonsFile(element.tags?.image);
    result.push({rank:{prominence:placeProminence(element.tags),type:element.type,id:element.id,match},place:{
      id,name:label??id,category:kind,coordinate,coordinateKind:element.type==='node'?'mapped_point':'mapped_center',wikidataId,
      commonsFile:commonsFileName,
      ...(stayKinds.has(kind)?{stayIdentity:{nameKnown:label!==null,operator:safeLabel(element.tags?.operator),
        website:publicSourceURL(element.tags?.['contact:website']??element.tags?.website)?.href??null}}:{}),
      source:{provider:'openstreetmap',url:`https://www.openstreetmap.org/${element.type}/${element.id}`,
        license:'ODbL-1.0',attribution:'© OpenStreetMap contributors',version:element.version,
        updatedAt:new Date(edited).toISOString(),retrievedAt:new Date(now).toISOString(),snapshotAt:new Date(snapshot).toISOString()},
      facts:[kind==='named_place'?{code:'mapped_name',value:label}:{code:'mapped_category',value:kind},...mappedElevationFact(element.tags)],
      limitations:['Mapped identity and location; current access, visibility and safety are not verified.']}});
  }
  return result;
}
// The OSM `ele` tag as a mapped fact in metres ("1141", "1141 m"); anything else is omitted.
export function mappedElevationFact(tags) {
  const match=/^\s*(-?\d{1,4}(?:\.\d{1,2})?)\s*(?:m)?\s*$/.exec(typeof tags?.ele==='string'?tags.ele:typeof tags?.ele==='number'?String(tags.ele):'');
  const value=match?Number(match[1]):NaN;
  return Number.isFinite(value)&&value>=-450&&value<=8900?[{code:'mapped_elevation',value}]:[];
}
const byIdentity=(a,b)=>a.rank.type.localeCompare(b.rank.type)||a.rank.id-b.rank.id;
// Better-known places first, then those nearest the corridor (or the start) — the
// same order as the RPC — and at most perKindLimit per requested kind.
export function parsePlaces(payload,request,now=Date.now()) {
  buildPlaceSearch(request);
  const records=parseRecords(payload,request,now).map(r=>({...r,distance:rankDistance(request,r.place.coordinate)}))
    .sort((a,b)=>b.rank.prominence-a.rank.prominence||a.distance-b.distance||byIdentity(a,b));
  const perKindLimit=Math.floor(PLACE_LIMITS.maximumPlaces/request.kinds.length),counts=new Map();
  return records.filter(({place})=>{const n=(counts.get(place.category)??0)+1;counts.set(place.category,n);return n<=perKindLimit;}).map(r=>r.place);
}
// Same-name records describe one place when every pair lies within 300 m, or
// within 1 km when both carry the same Wikidata identity. Different Wikidata
// identities are never merged.
function samePlace(a,b) {
  const meters=distanceMeters(a.place.coordinate,b.place.coordinate);
  if(a.place.wikidataId&&b.place.wikidataId)return a.place.wikidataId===b.place.wikidataId&&meters<=PLACE_LIMITS.sameEntityMeters;
  return meters<=PLACE_LIMITS.sameNameMeters;
}
const matchOrder={exact:0,spelling:1,typo:2};
export function parseNamedPlace(payload,request,now=Date.now(),saturatedAt=PLACE_LIMITS.maximumNamedPlaces) {
  buildNamedPlaceSearch(request);
  const records=parseRecords(payload,request,now,true);
  // Saturated output may hide other identities. Never pick the first ambiguous match.
  if(payload.elements.length>=saturatedAt)return {state:'ambiguous'};
  // Spelling variants count with exact names: "Roßtrappe" elsewhere makes "Rosstrappe" ambiguous.
  const named=records.filter(r=>r.rank.match!=='typo'),candidates=named.length?named:records;
  if(!candidates.length)return {state:'no_match_in_region'};
  if(candidates.some((a,i)=>candidates.slice(i+1).some(b=>!samePlace(a,b))))return {state:'ambiguous'};
  // One place mapped several times: keep the categorized, best-known point.
  const [chosen,...aliases]=[...candidates].sort((a,b)=>(a.place.category==='named_place')-(b.place.category==='named_place')||
    b.rank.prominence-a.rank.prominence||(a.rank.type!=='node')-(b.rank.type!=='node')||matchOrder[a.rank.match]-matchOrder[b.rank.match]||byIdentity(a,b));
  const place=chosen.place,spread=Math.ceil(Math.max(0,...aliases.map(a=>distanceMeters(place.coordinate,a.place.coordinate))));
  return {state:'resolved',place:{...place,
    ...(aliases.length?{aliasIds:aliases.map(a=>a.place.id).sort()}:{}),
    ...(chosen.rank.match==='exact'?{}:{nameMatch:{requestedName:request.name,kind:chosen.rank.match}}),
    limitations:[...place.limitations,
      ...(chosen.rank.match==='exact'?[]:[`Matched from the requested spelling "${request.name}"; the mapped name is "${place.name}". Confirm it is the intended place.`]),
      ...(aliases.length?[`${aliases.length+1} mapped records with this name within ${spread} m are treated as one place (aliasIds).`]:[])]}};
}
// Our own Supabase copy of the same OSM records (see scripts/osm-places). It
// answers in Overpass's response shape, so parsing and validation are shared.
// Before supabase migration 20261107120000 the RPCs take only the previous
// parameters and the first ten kinds. A rejected call is retried once in that
// form: exact names only (at most 6, so 6 counts as saturated) and no corridor in
// SQL; the parser still applies the corridor, ranking and same-place merge.
const LEGACY_KINDS=new Set(['viewpoint','peak','waterfall','lake','hut','landmark','alpine_hut','wilderness_hut','campsite','emergency_shelter']);
function selfHostedRequest(source,request,named,userAgent,legacy=false) {
  if(legacy&&!named&&request.kinds.some(k=>!LEGACY_KINDS.has(k)))return null;
  const bounds=sourceBoundValues(request.anchor,request.radiusMeters),line=legacy?null:request.corridor;
  const body=named?{...bounds,place_name:request.name,...(legacy?{}:{fuzzy:true})}
    :{...bounds,kinds:request.kinds,per_kind:Math.floor(PLACE_LIMITS.maximumPlaces/request.kinds.length),
      ...(line?{line_from_lat:line.from.latitude,line_from_lon:line.from.longitude,line_to_lat:line.to.latitude,line_to_lon:line.to.longitude,corridor_meters:line.widthMeters}:{})};
  return {url:new URL(`rest/v1/rpc/${named?'osm_place_resolve':'osm_place_search'}`,source.url),
    init:{method:'POST',headers:{Accept:'application/json','Content-Type':'application/json','User-Agent':userAgent,apikey:source.key},body:JSON.stringify(body)}};
}
export function selfHostedPlaceSource(env) {
  const url=env?.OSM_PLACES_SUPABASE_URL?.trim(),key=env?.OSM_PLACES_SUPABASE_KEY?.trim();
  if(!url&&!key)return null;
  let parsed;try{parsed=new URL(url);}catch{throw new TypeError('research_configuration_missing');}
  if(parsed.protocol!=='https:'||parsed.pathname!=='/'||parsed.search||parsed.hash||!/^[A-Za-z0-9._-]{20,400}$/.test(key??''))
    throw new TypeError('research_configuration_missing');
  return Object.freeze({url:parsed.href,key});
}
function createSourceLookup({fetchImpl=globalThis.fetch,userAgent,now=Date.now,selfHosted=null}={},named=false) {
  if(!safeLabel(userAgent,200))throw new TypeError('research_configuration_missing');
  return async(request,{signal}={})=>{
    let stage=named?'planner_resolve_request':'planner_search_request';
    try {
      const query=named?buildNamedPlaceSearch(request):buildPlaceSearch(request);
      const {url,init}=selfHosted?selfHostedRequest(selfHosted,request,named,userAgent)
        :{url:new URL('https://overpass-api.de/api/interpreter'),
          init:{method:'POST',headers:{Accept:'application/json','Content-Type':'application/x-www-form-urlencoded','User-Agent':userAgent},body:new URLSearchParams({data:query}).toString()}};
      stage=named?'planner_resolve_http':'planner_search_http';
      const read=(url,init)=>fetchBoundedJson({url,fetchImpl,signal,init,
        deadlineMs:PLACE_LIMITS.timeoutMs,maximumAttempts:1,maximumResponseBytes:PLACE_LIMITS.maximumResponseBytes,
        maximumErrorResponseBytes:8192,setTimeoutImpl:setTimeout,clearTimeoutImpl:clearTimeout});
      let payload,legacy=false;
      try{payload=await read(url,init);}
      catch(error){
        const previous=selfHosted&&error?.code==='provider_rejected'&&!signal?.aborted?selfHostedRequest(selfHosted,request,named,userAgent,true):null;
        if(!previous)throw error;
        payload=await read(previous.url,previous.init);legacy=true;
      }
      stage=named?'planner_resolve_response':'planner_search_response';
      return named?parseNamedPlace(payload,request,now(),legacy?6:PLACE_LIMITS.maximumNamedPlaces):parsePlaces(payload,request,now());
    } catch(error){if(error instanceof Error)error.privateResearchStage=stage;throw error;}
  };
}

export const createDynamicPlaceSearch=options=>createSourceLookup(options);
export const createNamedPlaceResolver=options=>createSourceLookup(options,true);
