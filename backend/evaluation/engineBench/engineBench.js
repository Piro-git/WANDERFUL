import {createHash} from 'node:crypto';
import {existsSync,mkdirSync,readFileSync,writeFileSync} from 'node:fs';
import {join} from 'node:path';
import {validateDynamicRequest} from '../../src/dynamicResearch/contract.js';
import {createAccessLookup,createNearbyAccessLookup,unknownAccess} from '../../src/dynamicResearch/access.js';
import {createDynamicItineraryRouter} from '../../src/dynamicResearch/routing.js';
import {createDynamicCircuitRouter} from '../../src/dynamicResearch/circuitRouting.js';
import {createLegAlternativeProbe,createLoopExtensionProbe} from '../../src/dynamicResearch/legRepair.js';
import {measuredWayShares} from '../../src/dynamicResearch/wayShares.js';
import {DYNAMIC_LIMITS} from '../../src/dynamicResearch/planner.js';

// Engine bench: fixed itineraries through the real access lookups, loop shaping and
// itinerary router, without the planner model. Same stops every run, so a change in
// the numbers comes from the engine (or from the map data), not from model choices.
// Every value is a GraphHopper measurement or a closed state; nothing judges scenery.
export const ENGINE_BENCH_SCHEMA_VERSION=1;
const OSM_ID=/^osm:(node|way|relation):([1-9][0-9]{0,15})$/;
const finite=v=>typeof v==='number'&&Number.isFinite(v);
const round=(v,d=3)=>finite(v)?Number(v.toFixed(d)):null;
const validCoordinate=c=>c&&finite(c.latitude)&&finite(c.longitude)&&Math.abs(c.latitude)<=90&&Math.abs(c.longitude)<=180;

export function loadEngineCases(path) {
  const suite=JSON.parse(readFileSync(path,'utf8'));
  if(suite?.schemaVersion!==1||!Array.isArray(suite.cases)||!suite.cases.length)throw new TypeError('invalid_engine_cases');
  const ids=new Set();
  for(const c of suite.cases) {
    if(typeof c.id!=='string'||!/^[a-z0-9-]{3,80}$/.test(c.id)||ids.has(c.id))throw new TypeError(`invalid_engine_case_id:${c.id}`);
    ids.add(c.id);
    const loop=c.routeType==='loop';
    if(!['hiking','trailRunning','biking'].includes(c.activityType)||!['loop','pointToPoint'].includes(c.routeType)||!validCoordinate(c.anchor)||
      (loop?c.end!==undefined:!validCoordinate(c.end))||!Array.isArray(c.stops)||c.stops.length>3||(loop&&!c.stops.length)||
      c.stops.some(s=>!OSM_ID.test(s?.id)||typeof s.name!=='string'||!validCoordinate(s.coordinate)))throw new TypeError(`invalid_engine_case:${c.id}`);
  }
  return suite.cases;
}

export function selectEngineCases(cases,{ids=[],limit}={}) {
  const selected=cases.filter(c=>!ids.length||ids.includes(c.id));
  return Number.isInteger(limit)&&limit>0?selected.slice(0,limit):selected;
}

export function engineRequest(c) {
  return validateDynamicRequest({schemaVersion:3,parserSource:'remoteAI',prompt:`engine bench ${c.id}`,locale:'en',plannedStartAt:null,
    researchMode:'mapped_places',anchor:c.anchor,end:c.routeType==='pointToPoint'?c.end:null,
    intent:{activityType:c.activityType,routeType:c.routeType,targetDistanceKm:c.targetDistanceKm??null,difficulty:c.difficulty??null},
    preferences:{desiredFeatures:c.desiredFeatures??[],avoidFeatures:c.avoidFeatures??[],targetDurationMinutes:null,distanceOrigin:'prompt',preferenceOrigin:'prompt'},
    constraints:{maximumDistanceKm:c.maximumDistanceKm??null,maximumDurationMinutes:null,maximumElevationGainMeters:null,hardAvoidances:[]},
    understanding:{mustVisitPlaces:c.stops.filter(s=>s.required).map(s=>s.name),companions:c.companions??[],wishes:[]}});
}

const placeOf=s=>{
  const [,type,id]=s.id.match(OSM_ID);
  return {id:s.id,name:s.name,category:s.category??'attraction',coordinate:{...s.coordinate},
    source:{provider:'openstreetmap',url:`https://www.openstreetmap.org/${type}/${id}`}};
};

// Overpass answers per case on disk. "record" reads a stored answer and stores new ones,
// "replay" never goes online (a missing answer counts as an outage), "live" never stores.
// A case is assessed at its recording time, so the snapshot-age check keeps passing on
// replay and the shaping hints stay the same between runs.
export function overpassRecording({directory,caseId,mode='record',fetchImpl,now=Date.now}) {
  if(!['record','replay','live'].includes(mode))throw new TypeError('invalid_overpass_mode');
  const file=directory?join(directory,`${caseId}.json`):null;
  const stored=mode!=='live'&&file&&existsSync(file)?JSON.parse(readFileSync(file,'utf8')):null;
  const recording=stored??{schemaVersion:1,recordedAt:null,answers:{}};
  const state={source:stored?'replay':mode==='replay'?'missing':'live',reads:0,failures:0};
  const clock=()=>recording.recordedAt??now();
  const keyOf=body=>createHash('sha256').update(String(body)).digest('hex');
  const fetch=async(url,init={})=>{
    if(init.method!=='POST'||typeof init.body!=='string')return fetchImpl(url,init);
    state.reads++;
    const key=keyOf(init.body),hit=recording.answers[key];
    if(hit)return new Response(hit,{status:200,headers:{'content-type':'application/json'}});
    if(mode==='replay'){state.failures++;throw Object.assign(new Error('overpass_not_recorded'),{code:'provider_unavailable'});}
    let response;
    try{response=await fetchImpl(url,init);}catch(error){state.failures++;throw error;}
    const text=await response.text();
    if(response.ok&&mode==='record'&&file) {
      recording.recordedAt??=now();recording.answers[key]=text;
      mkdirSync(directory,{recursive:true});writeFileSync(file,JSON.stringify(recording)+'\n');
    }
    if(!response.ok)state.failures++;
    return new Response(text,{status:response.status,headers:{'content-type':response.headers.get('content-type')??'application/json'}});
  };
  return {fetch,clock,state};
}

// One case the way the planner routes a model itinerary: access check of the stops,
// nearby path junctions for loop stops without one, then the circuit router with the
// planner's route-call budget. Optional lookups that fail leave routing unchanged.
export async function runEngineCase(c,{provider,overpassFetch,clock=Date.now,userAgent,routeLimit=DYNAMIC_LIMITS.routes,signal}={}) {
  const started=Date.now();
  const request=engineRequest(c);
  const places=c.stops.map(placeOf);
  const lookups={access:'not_needed',nearby:'not_needed'};
  if(places.length) {
    try {
      const access=createAccessLookup({fetchImpl:overpassFetch,userAgent,now:clock});
      const checks=await access({places,activityType:c.activityType},{signal});
      places.forEach((p,i)=>{p.access=checks[i];});
      lookups.access='checked';
    } catch {
      places.forEach(p=>{p.access=unknownAccess(p,'source_unavailable',clock());});
      lookups.access='unavailable';
    }
  }
  const isolated=places.filter(p=>p.access?.state!=='excluded'&&!(p.access?.routingTargets?.length));
  if(c.routeType==='loop'&&lookups.access==='checked'&&isolated.length) {
    try {
      const nearby=createNearbyAccessLookup({fetchImpl:overpassFetch,userAgent,now:clock});
      const found=await nearby({places:isolated.map(p=>structuredClone(p)),activityType:c.activityType},{signal});
      found.forEach((entry,i)=>{
        if(entry?.placeId!==isolated[i].id||!entry.routingTargets?.length)return;
        isolated[i].access={...isolated[i].access,routingTargets:structuredClone(entry.routingTargets.slice(0,12))};
      });
      lookups.nearby='checked';
    } catch {lookups.nearby='unavailable';}
  }
  const hints=places.reduce((n,p)=>n+(p.access?.routingTargets?.length??0),0);
  const route=createDynamicItineraryRouter({provider,now:clock});
  const circuits=createDynamicCircuitRouter({route,legAlternatives:createLegAlternativeProbe({provider}),loopExtension:createLoopExtensionProbe({provider})});
  const attempts=[];let calls=0;
  let measured,error=null;
  try {
    measured=await circuits({request,places:places.map(p=>structuredClone(p)),registeredPlaces:places,requiredPlaceIds:c.stops.filter(s=>s.required).map(s=>s.id)},
      {signal,remainingCandidates:routeLimit,attemptedKeys:new Set(),
        reserveCandidate:()=>calls<routeLimit?(calls++,true):false,
        onCandidate:(stops,m)=>attempts.push({shaped:stops.some(p=>p.routingRole==='shaping'),accepted:m?.accepted===true,reasonCode:m?.reasonCode??null,
          backtracking:round(m?.accepted?m.metrics?.backtrackingRatio:m?.backtrackingEvidence?.ratio)})});
  } catch(e){error=e?.code??'routing_failure';}
  const path=measured?.accepted?measured.path:null;
  const shares=path?measuredWayShares(path,true):null;
  return {id:c.id,activityType:c.activityType,routeType:c.routeType,state:error?'error':measured?.accepted?'routed':'rejected',
    reasonCode:error??(measured?.accepted?null:measured?.reasonCode??null),
    distanceKm:path?round(measured.statistics.distanceMeters/1000,2):null,
    elevationGainMeters:path&&finite(measured.statistics.elevationGainMeters)?Math.round(measured.statistics.elevationGainMeters):null,
    targetDeviation:path&&finite(c.targetDistanceKm)?round(Math.abs(measured.statistics.distanceMeters/1000-c.targetDistanceKm)/c.targetDistanceKm):null,
    streetShare:round(shares?.street??measuredWayShares(path,false)?.street),builtWaysShare:round(shares?.builtWays),
    backtrackingRatio:round(measured?.accepted?measured.metrics?.backtrackingRatio:null),
    keptStops:measured?.accepted?(measured.stopVisits?.length??null):null,stops:c.stops.length,
    shapingTargets:measured?.circuitEvidence?.shapingTargets?.length??0,
    legRepaired:measured?.accepted===true&&Boolean(measured.circuitEvidence?.legAlternatives),
    loopExtended:measured?.accepted===true&&Boolean(measured.circuitEvidence?.loopExtension),routeCalls:calls,attempts,
    lookups,shapingHints:hints,elapsedMs:Date.now()-started};
}

export async function runEngineBench(cases,{onResult,...options}) {
  const results=[];
  for(const c of cases) {
    const recording=options.recordingFor?.(c)??null;
    const r=await runEngineCase(c,{...options,overpassFetch:recording?.fetch??options.overpassFetch,clock:recording?.clock??options.clock});
    if(recording)r.lookups.overpass=recording.state.source;
    results.push(r);onResult?.(r);
  }
  return results;
}

const median=xs=>{const s=xs.filter(finite).sort((a,b)=>a-b);if(!s.length)return null;const m=s.length>>1;return s.length%2?s[m]:(s[m-1]+s[m])/2;};
export function summarizeEngine(results,{label=null,startedAt=new Date().toISOString()}={}) {
  const routed=results.filter(r=>r.state==='routed');
  return {schemaVersion:ENGINE_BENCH_SCHEMA_VERSION,label,startedAt,cases:results.length,routed:routed.length,
    medianStreetShare:round(median(routed.map(r=>r.streetShare))),medianBuiltWaysShare:round(median(routed.map(r=>r.builtWaysShare))),
    medianBacktrackingRatio:round(median(routed.map(r=>r.backtrackingRatio))),medianTargetDeviation:round(median(routed.map(r=>r.targetDeviation))),
    routeCalls:results.reduce((n,r)=>n+r.routeCalls,0),
    perCase:Object.fromEntries(results.map(r=>[r.id,{state:r.state,reasonCode:r.reasonCode,distanceKm:r.distanceKm,streetShare:r.streetShare,
      builtWaysShare:r.builtWaysShare,backtrackingRatio:r.backtrackingRatio,routeCalls:r.routeCalls}]))};
}

const pct=v=>finite(v)?`${Math.round(v*100)} %`:'–';
const arrow=(a,b,f)=>a===undefined?f(b):`${f(a)} → ${f(b)}`;
export function engineReport(summary,results,{baseline=null}={}) {
  const before=id=>baseline?.perCase?.[id];
  const lines=[`# Engine bench${summary.label?`: ${summary.label}`:''}`,'',`Started ${summary.startedAt}. ${summary.routed} of ${summary.cases} cases routed, ${summary.routeCalls} route calls.`,''];
  if(baseline)lines.push(`Baseline: ${baseline.label??baseline.startedAt} (${baseline.routed} of ${baseline.cases} routed).`,'');
  lines.push('| Median | Value |','|---|---|',
    `| streets | ${arrow(baseline?.medianStreetShare,summary.medianStreetShare,pct)} |`,
    `| streets + paved footways | ${arrow(baseline?.medianBuiltWaysShare,summary.medianBuiltWaysShare,pct)} |`,
    `| retraced (backtracking) | ${arrow(baseline?.medianBacktrackingRatio,summary.medianBacktrackingRatio,pct)} |`,
    `| distance deviation | ${arrow(baseline?.medianTargetDeviation,summary.medianTargetDeviation,pct)} |`,'',
    '| Case | State | km | Streets | Streets + paved footways | Retraced | Calls | Shaping | Overpass |','|---|---|---|---|---|---|---|---|---|');
  for(const r of results) {
    const b=before(r.id);
    const state=`${r.state}${r.reasonCode?` (${r.reasonCode})`:''}`;
    lines.push(`| ${r.id} | ${b&&b.state!==r.state?`${b.state} → `:''}${state} | ${r.distanceKm??'–'} | ${b?arrow(b.streetShare,r.streetShare,pct):pct(r.streetShare)} | `+
      `${b?arrow(b.builtWaysShare,r.builtWaysShare,pct):pct(r.builtWaysShare)} | ${b?arrow(b.backtrackingRatio,r.backtrackingRatio,pct):pct(r.backtrackingRatio)} | `+
      `${r.routeCalls} | ${r.shapingTargets}/${r.shapingHints} | ${r.lookups.overpass??'–'} access ${r.lookups.access}, nearby ${r.lookups.nearby} |`);
  }
  lines.push('','Shaping: shaping targets used in the accepted route / junction hints found. Numbers are GraphHopper measurements, not judgements of scenery, access or safety.');
  return lines.join('\n')+'\n';
}
