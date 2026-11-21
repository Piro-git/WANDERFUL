import {fetchBoundedJson} from '../llmPlanning/adapters/providerHttp.js';
import {distanceMeters,safeLabel,validCoordinate,withinPlaceCorridor} from './places.js';
import {WIKIDATA_PLACE_LIMITS,WIKIDATA_USER_AGENT} from './wikidataPlaces.js';

// Area discovery from the Wikidata Query Service for kinds that OpenStreetMap
// distributors do not categorise (waterfalls, gorges) or categorise loosely.
// One query per kind keeps each subclass walk small (measured 0.7-3.6 s).
export const WIKIDATA_AREA_LIMITS=Object.freeze({requestMs:8000,responseBytes:262144,rows:80,duplicateNameMeters:300});
const ENDPOINT='https://query.wikidata.org/sparql';
const ENTITY=/^http:\/\/www\.wikidata\.org\/entity\/(Q[1-9][0-9]{0,15})$/;
export const WIKIDATA_AREA_CLASSES=Object.freeze({
  waterfall:Object.freeze(['Q34038']),
  lake:Object.freeze(['Q23397']),
  castle:Object.freeze(['Q23413','Q17715832','Q751876']), // castle, castle ruin, château
  cave:Object.freeze(['Q35509']),
  gorge:Object.freeze(['Q150784','Q2042028']) // canyon, ravine
});
// An item that is also directly an area or a settlement is not the feature
// itself (observed: a protected area also typed as a waterfall).
const EXCLUDED_CLASSES=new Set(['Q473972','Q179049','Q46169','Q486972','Q532','Q515','Q3957']);
const unavailable=new Set(['provider_unavailable','timed_out','rate_limited','provider_rejected','configuration_missing','invalid_response','invalid_content_type','redirect_rejected','response_too_large']);
const invalid=()=>{throw Object.assign(new TypeError('invalid_response'),{code:'invalid_response'});};
const nameKey=s=>s.normalize('NFKC').toLocaleLowerCase('en').replace(/[^\p{L}\p{N}]+/gu,' ').trim();

export function buildWikidataAreaQuery({anchor,radiusMeters,kind}) {
  if(!validCoordinate(anchor)||!Number.isInteger(radiusMeters)||radiusMeters<250||radiusMeters>20000||!Object.hasOwn(WIKIDATA_AREA_CLASSES,kind))
    throw Object.assign(new TypeError('invalid_place_evidence'),{code:'invalid_place_evidence'});
  // Only validated numbers and fixed class identifiers enter the query text.
  const classes=WIKIDATA_AREA_CLASSES[kind].map(id=>`wd:${id}`).join(' ');
  return `SELECT ?item ?lat ?lon ?prec ?globe ?rev ?mod ?links ?en ?de ?mul (GROUP_CONCAT(DISTINCT ?type) AS ?types) WHERE {
SERVICE wikibase:around { ?item wdt:P625 ?location. bd:serviceParam wikibase:center "Point(${anchor.longitude.toFixed(6)} ${anchor.latitude.toFixed(6)})"^^geo:wktLiteral; wikibase:radius "${(radiusMeters/1000).toFixed(3)}". }
VALUES ?class { ${classes} }
?item wdt:P31/wdt:P279* ?class; wdt:P31 ?type.
?item p:P625 ?statement. ?statement a wikibase:BestRank; psv:P625 ?value.
?value wikibase:geoLatitude ?lat; wikibase:geoLongitude ?lon; wikibase:geoPrecision ?prec; wikibase:geoGlobe ?globe.
?item schema:version ?rev; schema:dateModified ?mod; wikibase:sitelinks ?links.
OPTIONAL { ?item rdfs:label ?en. FILTER(LANG(?en)="en") }
OPTIONAL { ?item rdfs:label ?de. FILTER(LANG(?de)="de") }
OPTIONAL { ?item rdfs:label ?mul. FILTER(LANG(?mul)="mul") }
} GROUP BY ?item ?lat ?lon ?prec ?globe ?rev ?mod ?links ?en ?de ?mul ORDER BY DESC(?links) LIMIT ${WIKIDATA_AREA_LIMITS.rows}`;
}

const value=(row,key)=>typeof row?.[key]?.value==='string'?row[key].value:null;
const integer=text=>/^(0|[1-9][0-9]{0,15})$/.test(text??'')&&Number.isSafeInteger(Number(text))?Number(text):null;

// Same admission as the named Wikidata resolver: exactly one best-rank Earth
// coordinate whose published resolution fits the 100 m point limit.
export function parseWikidataAreaPlaces(payload,request,kind,now=Date.now(),language='en') {
  const rows=payload?.results?.bindings;
  if(!Array.isArray(rows)||rows.length>WIKIDATA_AREA_LIMITS.rows||!Array.isArray(payload?.head?.vars))invalid();
  const items=new Map();
  for(const row of rows) {
    const id=value(row,'item')?.match(ENTITY)?.[1];
    if(!id)continue;
    if(!items.has(id))items.set(id,[]);
    items.get(id).push(row);
  }
  const order=[language,...['en','de'].filter(l=>l!==language),'mul'];
  const result=[];
  for(const [id,group] of items) {
    if(new Set(group.map(r=>[value(r,'lat'),value(r,'lon'),value(r,'prec')].join('|'))).size!==1)continue;
    const row=group[0];
    const latitude=Number(value(row,'lat')??NaN),longitude=Number(value(row,'lon')??NaN),precision=Number(value(row,'prec'));
    const coordinate={latitude,longitude};
    if(value(row,'globe')!=='http://www.wikidata.org/entity/Q2'||!validCoordinate(coordinate)||!Number.isFinite(precision)||precision<=0)continue;
    const precisionMeters=Math.ceil(precision*111320*Math.hypot(1,Math.cos(latitude*Math.PI/180)));
    if(precisionMeters>WIKIDATA_PLACE_LIMITS.maximumCoordinatePrecisionMeters||distanceMeters(request.anchor,coordinate)>request.radiusMeters||!withinPlaceCorridor(request,coordinate))continue;
    const types=(value(row,'types')??'').split(' ').map(t=>t.match(ENTITY)?.[1]);
    if(!types.length||types.some(t=>!t)||types.some(t=>EXCLUDED_CLASSES.has(t)))continue;
    const revision=integer(value(row,'rev')),links=integer(value(row,'links')),modified=Date.parse(value(row,'mod'));
    if(!revision||links===null||!Number.isFinite(modified)||modified>now+300000)continue;
    const name=order.map(key=>safeLabel(value(row,key))).find(Boolean);
    if(!name)continue;
    result.push({id:`wikidata:${id}`,name,category:kind,coordinate,coordinateKind:'entity_coordinate',
      coordinatePrecisionDegrees:precision,coordinatePrecisionMeters:precisionMeters,wikidataId:id,commonsFile:null,
      source:{provider:'wikidata',url:`https://www.wikidata.org/wiki/${id}`,license:'CC0',attribution:'Wikidata contributors',
        revision,updatedAt:new Date(modified).toISOString(),retrievedAt:new Date(now).toISOString()},
      facts:[{code:'sourced_category',value:kind},{code:'wikipedia_sitelinks',value:links}],
      limitations:['Wikidata classifies this item and publishes its coordinate resolution; presence on the ground, current access, scenery and safety are not verified.']});
  }
  // Sitelinks rank notability. The same name nearby is one feature entered twice.
  const ranked=result.map(r=>({r,d:distanceMeters(request.anchor,r.coordinate),links:r.facts[1].value}))
    .sort((a,b)=>b.links-a.links||a.d-b.d||a.r.id.localeCompare(b.r.id)).map(x=>x.r);
  return ranked.filter((r,i)=>!ranked.slice(0,i).some(o=>nameKey(o.name)===nameKey(r.name)&&
    distanceMeters(o.coordinate,r.coordinate)<=WIKIDATA_AREA_LIMITS.duplicateNameMeters));
}

export function createWikidataAreaSearch({fetchImpl=globalThis.fetch,now=Date.now}={}) {
  let down=false;
  const read=(query,signal)=>fetchBoundedJson({url:new URL(ENDPOINT),fetchImpl,signal,
    init:{method:'POST',credentials:'omit',headers:{Accept:'application/sparql-results+json','Content-Type':'application/x-www-form-urlencoded','User-Agent':WIKIDATA_USER_AGENT},
      body:new URLSearchParams({query}).toString()},
    deadlineMs:WIKIDATA_AREA_LIMITS.requestMs,maximumAttempts:1,maximumResponseBytes:WIKIDATA_AREA_LIMITS.responseBytes,
    maximumErrorResponseBytes:4096,setTimeoutImpl:setTimeout,clearTimeoutImpl:clearTimeout});
  return {
    supports:kind=>Object.hasOwn(WIKIDATA_AREA_CLASSES,kind),
    async search({kinds,perKind,language,...request},{signal}={}) {
      const asked=kinds.filter(k=>Object.hasOwn(WIKIDATA_AREA_CLASSES,k));
      const answers=await Promise.all(asked.map(async kind=>{
        if(down)return {failed:true};
        try{
          const payload=await read(buildWikidataAreaQuery({...request,kind}),signal);
          return {value:parseWikidataAreaPlaces(payload,request,kind,now(),language==='de'?'de':'en').slice(0,perKind)};
        }catch(error){
          if(signal?.aborted||!unavailable.has(error?.code))throw error;
          // A timeout or overload is a missing subset; a rate limit closes the service for this request.
          if(error.code==='rate_limited')down=true;
          return {failed:true};
        }
      }));
      return {attempted:asked.length>0,answered:answers.some(a=>!a.failed),records:answers.flatMap(a=>a.value??[])};
    }
  };
}
