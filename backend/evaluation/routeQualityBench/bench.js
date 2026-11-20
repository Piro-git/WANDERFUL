import {readFileSync} from 'node:fs';
import {validateDynamicRequest} from '../../src/dynamicResearch/contract.js';
import {measuredStreetShare} from '../../src/dynamicResearch/circuitRouting.js';
import {bikeCharacter} from '../../src/routing/cycling/bikeCharacter.js';

// Route quality bench for the research engine. Each case runs the real intent
// step and the real planner; the bench only records what happened. Every value
// in a result is a measurement or a closed state, never a judgement of scenery,
// access or safety. Geometry, provider bodies and keys are never written out.
export const BENCH_SCHEMA_VERSION=1;
const ACTIVITIES=new Set(['hiking','trailRunning','biking']);
const ROUTE_TYPES=new Set(['loop','pointToPoint']);
const finite=value=>typeof value==='number'&&Number.isFinite(value);
const round=(value,digits=3)=>finite(value)?Number(value.toFixed(digits)):null;
const validCoordinate=c=>c&&finite(c.latitude)&&finite(c.longitude)&&Math.abs(c.latitude)<=90&&Math.abs(c.longitude)<=180;

export function loadCases(path) {
  const suite=JSON.parse(readFileSync(path,'utf8'));
  if(suite?.schemaVersion!==1||!Array.isArray(suite.cases)||!suite.cases.length)throw new TypeError('invalid_bench_cases');
  const ids=new Set();
  for(const c of suite.cases) {
    if(typeof c.id!=='string'||!/^[a-z0-9-]{3,80}$/.test(c.id)||ids.has(c.id))throw new TypeError(`invalid_bench_case_id:${c.id}`);
    ids.add(c.id);
    if(typeof c.prompt!=='string'||!c.prompt.trim()||!['de','en'].includes(c.locale)||!validCoordinate(c.anchor)||
      (c.end!==undefined&&!validCoordinate(c.end))||!Array.isArray(c.tags)||typeof c.expect!=='object')throw new TypeError(`invalid_bench_case:${c.id}`);
  }
  return suite.cases;
}

export function selectCases(cases,{ids=[],tags=[],limit}={}) {
  let selected=cases.filter(c=>(!ids.length||ids.includes(c.id))&&(!tags.length||tags.some(t=>c.tags.includes(t))));
  if(Number.isInteger(limit)&&limit>0)selected=selected.slice(0,limit);
  return selected;
}

// The research request the app would send for this intent (DynamicResearchPlanningClient.requestBody).
// Differences that remain: the app derives hard avoidances from its own prompt patterns and may
// apply a saved hiking profile; the bench sends neither.
export function researchRequest(caseDef,intent,{researchMode='web_and_map',clientFeatures=[]}={}) {
  const routeType=intent.routeType??(caseDef.end?'pointToPoint':'loop');
  // The app asks for the place when the intent step names none; the bench does not guess one.
  const locationName=intent.startLocationQuery??intent.regionQuery??null;
  if(researchMode==='web_and_map'&&!locationName)throw Object.assign(new TypeError('location_missing'),{code:'location_missing'});
  const u=intent.understanding??{};
  const target=finite(intent.targetDistanceKm)?Math.min(100,Math.max(1,intent.targetDistanceKm)):null;
  const understanding={mustVisitPlaces:u.mustVisitPlaces??[],companions:u.companions??[],wishes:u.wishes??[],
    ...(u.summary?{summary:u.summary}:{}),...(u.wishKinds?.length?{wishKinds:u.wishKinds}:{}),
    ...(u.requiredWishKinds?.length?{requiredWishKinds:u.requiredWishKinds}:{}),...(u.namedTrails?.length?{namedTrails:u.namedTrails}:{})};
  return validateDynamicRequest({schemaVersion:3,parserSource:'remoteAI',prompt:caseDef.prompt,locale:caseDef.locale,plannedStartAt:null,
    researchMode,...(researchMode==='web_and_map'?{locationName}:{}),
    // Sent only when asked for: a deployed backend without the field rejects it.
    ...(clientFeatures.length?{clientFeatures}:{}),
    anchor:caseDef.anchor,end:routeType==='pointToPoint'?caseDef.end??null:null,
    intent:{activityType:ACTIVITIES.has(intent.activityType)?intent.activityType:'hiking',routeType,targetDistanceKm:target,
      difficulty:['easy','moderate','hard'].includes(intent.difficulty)?intent.difficulty:null,
      // Only sent when the intent step returned it, as the app does; a deployed backend without
      // the field keeps rejecting unknown intent keys.
      ...(intent.activityType==='biking'&&intent.bikeType?{bikeType:intent.bikeType}:{}),
      ...(intent.activityType==='biking'&&typeof intent.bikeAssist==='boolean'?{bikeAssist:intent.bikeAssist}:{})},
    preferences:{desiredFeatures:intent.desiredFeatures??[],avoidFeatures:intent.avoidFeatures??[],
      targetDurationMinutes:finite(intent.targetDurationMinutes)&&intent.targetDurationMinutes<=1440?intent.targetDurationMinutes:null,
      distanceOrigin:target===null?'planner_suggestion':'prompt',preferenceOrigin:'prompt'},
    constraints:{maximumDistanceKm:finite(u.maximumDistanceKm)?u.maximumDistanceKm:null,maximumDurationMinutes:finite(u.maximumDurationMinutes)?u.maximumDurationMinutes:null,
      maximumElevationGainMeters:finite(u.maximumElevationGainMeters)?u.maximumElevationGainMeters:null,hardAvoidances:[]},
    understanding});
}

// Did the intent step understand what the case expects? Lists must contain the
// expected values (extra values are allowed); "not*" lists must not contain them.
export function understandingChecks(expect,intent) {
  const u=intent?.understanding??{};
  const actual={routeType:intent?.routeType,activityType:intent?.activityType,difficulty:intent?.difficulty,
    targetDistanceKm:intent?.targetDistanceKm,targetDurationMinutes:intent?.targetDurationMinutes,
    maximumDistanceKm:u.maximumDistanceKm,maximumElevationGainMeters:u.maximumElevationGainMeters,
    wishKinds:u.wishKinds,requiredWishKinds:u.requiredWishKinds,companions:u.companions,mustVisitPlaces:u.mustVisitPlaces,
    desiredFeatures:intent?.desiredFeatures,avoidFeatures:intent?.avoidFeatures};
  const fold=s=>String(s).normalize('NFKD').replace(/\p{M}+/gu,'').toLowerCase().trim();
  return Object.entries(expect??{}).map(([field,expected])=>{
    const negated=field.startsWith('not')&&field.length>3;
    const key=negated?field[3].toLowerCase()+field.slice(4):field;
    const value=actual[key];
    let pass;
    if(Array.isArray(expected)) {
      const list=Array.isArray(value)?value.map(fold):[];
      pass=negated?expected.every(e=>!list.includes(fold(e))):expected.every(e=>list.includes(fold(e)));
    } else if(finite(expected)) {
      // Everyday phrases ("Halbtag", "Feierabend") map to a size; allow 10 %.
      pass=finite(value)&&Math.abs(value-expected)<=Math.max(0.5,expected*0.1);
    } else pass=value===expected;
    return {field,expected,actual:value??null,pass};
  });
}

// Measured facts of one delivered route (primary or variant).
export function routeMetrics(route,request) {
  const s=route?.statistics??{};
  const km=finite(s.distanceMeters)?s.distanceMeters/1000:null;
  const target=request.intent.targetDistanceKm;
  const targetMinutes=request.preferences?.targetDurationMinutes;
  const items=Array.isArray(route?.wishCoverage?.items)?route.wishCoverage.items:[];
  const count=(list,state)=>list.filter(i=>i.status===state).length;
  const required=items.filter(i=>i.required===true),kinds=items.filter(i=>i.type==='kind'),places=items.filter(i=>i.type==='place');
  return {
    plannerSource:route?.plannerSource??null,
    distanceKm:round(km,2),durationMinutes:finite(s.durationSeconds)?Math.round(s.durationSeconds/60):null,
    elevationGainMeters:finite(s.elevationGainMeters)?Math.round(s.elevationGainMeters):null,
    gainPerKm:km>0&&finite(s.elevationGainMeters)?round(s.elevationGainMeters/km,1):null,
    targetDistanceDeviation:finite(target)&&km!==null?round(Math.abs(km-target)/target):null,
    targetDurationDeviation:finite(targetMinutes)&&finite(s.durationSeconds)?round(Math.abs(s.durationSeconds/60-targetMinutes)/targetMinutes):null,
    streetShare:round(measuredStreetShare(route?.path)),
    backtrackingRatio:round(route?.metrics?.backtrackingRatio),
    stops:Array.isArray(route?.places)?route.places.length:0,
    wishKinds:{total:kinds.length,onRoute:count(kinds,'on_route'),notOnRoute:count(kinds,'not_on_route'),notFound:count(kinds,'not_found'),notChecked:count(kinds,'not_checked')},
    mustVisit:{total:places.length,onRoute:count(places,'on_route')},
    required:{total:required.length,onRoute:count(required,'on_route')},
    qualityDecision:route?.qualityReview?.decision??null,
    reviewedBy:route?.qualityReview?.reviewedBy??null,
    alternatives:Array.isArray(route?.alternatives)?route.alternatives.length:0,
    bike:request.intent.activityType==='biking'?bikeMetrics(route?.path):null,
    calls:route?.counts?{generations:route.counts.generations,routes:route.counts.routes,searches:route.counts.searches,resolutions:route.counts.resolutions}:null
  };
}

// Cycling character of a delivered route (docs/BIKE_ROUTE_ENGINE_V1.md, section 5).
// Only details the provider returned are measured; the rest stays null.
const BIKE_FIELDS=['trafficShare','tertiaryShare','quietShare','networkShare','smoothPavedShare','cobblestoneShare',
  'firmUnpavedShare','looseUnpavedShare','roughShare','pushShare','maxSustainedGradient','climbPerKm','turnsPerKm'];
export function bikeMetrics(path) {
  const c=bikeCharacter(path);
  if(!c)return null;
  return {...Object.fromEntries(BIKE_FIELDS.map(k=>[k,round(c[k])])),
    coverage:{roadClass:round(c.coverage.roadClass),surface:round(c.coverage.surface)}};
}

const safeCode=error=>{const code=error?.code??error?.message;return typeof code==='string'&&/^[a-z0-9_]{2,80}$/.test(code)?code:'unclassified';};
const safeStage=error=>typeof error?.privatePlannerStage==='string'&&/^[a-z_]{2,60}$/.test(error.privatePlannerStage)?error.privatePlannerStage:null;

export async function runCase(caseDef,{parseIntent,plan,now=Date.now,researchMode='web_and_map',clientFeatures=[],timeoutMs=180000}) {
  const started=now(),base={id:caseDef.id,tags:caseDef.tags};
  let intent;
  try{intent=await parseIntent({prompt:caseDef.prompt,locale:caseDef.locale});}
  catch(error){return {...base,state:'intent_failed',failureCode:safeCode(error),elapsedMs:now()-started};}
  const intentMs=now()-started;
  const understanding=understandingChecks(caseDef.expect,intent);
  const withIntent={...base,intentMs,parserSource:intent?.parserSource??null,understanding:{passed:understanding.filter(c=>c.pass).length,total:understanding.length,
    failed:understanding.filter(c=>!c.pass)}};
  let request;
  try{request=researchRequest(caseDef,intent,{researchMode,clientFeatures});}
  catch(error){return {...withIntent,state:'request_invalid',failureCode:safeCode(error),elapsedMs:now()-started};}
  const controller=new AbortController(),timer=setTimeout(()=>controller.abort(),timeoutMs);
  const planStarted=now();
  try {
    const route=await plan(request,{signal:controller.signal});
    const planMs=now()-planStarted;
    return {...withIntent,state:route?.accepted===true?'routed':'not_accepted',planMs,elapsedMs:now()-started,
      route:routeMetrics(route,request),
      variants:(Array.isArray(route?.alternatives)?route.alternatives:[]).map(v=>routeMetrics({...v,counts:null},request))};
  } catch(error) {
    return {...withIntent,state:'plan_failed',failureCode:safeCode(error),failureStage:safeStage(error),planMs:now()-planStarted,elapsedMs:now()-started};
  } finally {clearTimeout(timer);}
}

export async function runBench(cases,options) {
  const results=[];
  // Sequential on purpose: providers are rate limited, and timings stay comparable.
  for(const caseDef of cases) {
    const result=await runCase(caseDef,options);
    results.push(result);
    options.onResult?.(result);
  }
  return results;
}

const median=values=>{const v=values.filter(finite).sort((a,b)=>a-b);if(!v.length)return null;const m=Math.floor(v.length/2);return v.length%2?v[m]:(v[m-1]+v[m])/2;};
const percentile=(values,p)=>{const v=values.filter(finite).sort((a,b)=>a-b);return v.length?v[Math.min(v.length-1,Math.ceil(p*v.length)-1)]:null;};
const rate=(hit,total)=>total?round(hit/total):null;
const seconds=ms=>finite(ms)?round(ms/1000,1):null;

export function summarize(results,{label=null,startedAt=null}={}) {
  const routed=results.filter(r=>r.state==='routed');
  const routes=routed.map(r=>r.route);
  const sum=(list,pick)=>list.reduce((n,x)=>n+pick(x),0);
  const failures={};
  for(const r of results.filter(r=>r.state!=='routed')){const key=`${r.state}:${r.failureCode??'none'}`;failures[key]=(failures[key]??0)+1;}
  const understandingTotal=sum(results,r=>r.understanding?.total??0);
  const wishTotal=sum(routes,m=>m.wishKinds.total),requiredTotal=sum(routes,m=>m.required.total),mustTotal=sum(routes,m=>m.mustVisit.total);
  return {schemaVersion:BENCH_SCHEMA_VERSION,label,startedAt,cases:results.length,
    routedRate:rate(routed.length,results.length),
    applicationSelectionRate:rate(routes.filter(m=>m.plannerSource==='application_selection').length,routed.length),
    partialRate:rate(routes.filter(m=>m.qualityDecision==='partial').length,routed.length),
    understandingRate:rate(sum(results,r=>r.understanding?.passed??0),understandingTotal),
    wishOnRouteRate:rate(sum(routes,m=>m.wishKinds.onRoute),wishTotal),
    requiredOnRouteRate:rate(sum(routes,m=>m.required.onRoute),requiredTotal),
    mustVisitOnRouteRate:rate(sum(routes,m=>m.mustVisit.onRoute),mustTotal),
    medianTargetDistanceDeviation:round(median(routes.map(m=>m.targetDistanceDeviation))),
    medianTargetDurationDeviation:round(median(routes.map(m=>m.targetDurationDeviation))),
    medianStreetShare:round(median(routes.map(m=>m.streetShare))),
    streetHeavyRate:rate(routes.filter(m=>finite(m.streetShare)&&m.streetShare>0.4).length,routes.filter(m=>finite(m.streetShare)).length),
    medianBacktrackingRatio:round(median(routes.map(m=>m.backtrackingRatio))),
    repeatHeavyRate:rate(routes.filter(m=>finite(m.backtrackingRatio)&&m.backtrackingRatio>0.25).length,routes.filter(m=>finite(m.backtrackingRatio)).length),
    variantsPerRoute:routed.length?round(sum(routes,m=>m.alternatives)/routed.length,2):null,
    medianPlanSeconds:seconds(median(results.map(r=>r.planMs))),
    p90PlanSeconds:seconds(percentile(results.map(r=>r.planMs),0.9)),
    medianGenerations:median(routes.map(m=>m.calls?.generations)),
    medianRouteCalls:median(routes.map(m=>m.calls?.routes)),
    ...(results.some(r=>r.tags?.includes('biking'))?{bike:bikeSummary(results)}:{}),
    failures};
}

// Medians of the cycling character over routed biking cases, overall and per bike:<type> tag.
function bikeGroup(results) {
  const bikes=results.filter(r=>r.state==='routed'&&r.route?.bike).map(r=>r.route.bike);
  const m=key=>round(median(bikes.map(b=>b[key])));
  return {cases:results.length,routed:results.filter(r=>r.state==='routed').length,measured:bikes.length,
    medianTrafficShare:m('trafficShare'),trafficHeavyRate:rate(bikes.filter(b=>finite(b.trafficShare)&&b.trafficShare>0.25).length,bikes.filter(b=>finite(b.trafficShare)).length),
    medianQuietShare:m('quietShare'),medianSmoothPavedShare:m('smoothPavedShare'),
    medianUnpavedShare:round(median(bikes.map(b=>finite(b.firmUnpavedShare)&&finite(b.looseUnpavedShare)?b.firmUnpavedShare+b.looseUnpavedShare:null))),
    medianLooseUnpavedShare:m('looseUnpavedShare'),medianPushShare:m('pushShare'),medianMaxSustainedGradient:m('maxSustainedGradient'),
    medianTurnsPerKm:m('turnsPerKm'),medianSurfaceCoverage:round(median(bikes.map(b=>b.coverage.surface)))};
}
export function bikeSummary(results) {
  const biking=results.filter(r=>r.tags?.includes('biking'));
  const types=[...new Set(biking.flatMap(r=>r.tags.filter(t=>t.startsWith('bike:'))))].sort();
  return {...bikeGroup(biking),byType:Object.fromEntries(types.map(t=>[t.slice(5),bikeGroup(biking.filter(r=>r.tags.includes(t)))]))};
}

// Signed differences current - baseline for every shared numeric metric.
export function compareSummaries(baseline,current) {
  const out={};
  for(const [key,value] of Object.entries(current))if(finite(value)&&finite(baseline?.[key]))out[key]=round(value-baseline[key]);
  // Cycling medians are nested per bike type; compare them under dotted keys.
  const groups=[['bike',current.bike,baseline?.bike],...Object.entries(current.bike?.byType??{}).map(([t,g])=>[`bike.${t}`,g,baseline?.bike?.byType?.[t]])];
  for(const [prefix,group,base] of groups)if(group&&base)
    for(const [key,value] of Object.entries(group))if(finite(value)&&finite(base[key]))out[`${prefix}.${key}`]=round(value-base[key]);
  return out;
}

const percent=v=>v===null||v===undefined?'–':`${Math.round(v*100)} %`;
const plain=v=>v===null||v===undefined?'–':String(v);
function bikeReport(bike) {
  const pct=v=>v===null||v===undefined?'–':`${Math.round(v*100)} %`;
  const groups=[['alle',bike],...Object.entries(bike.byType)];
  const cell=(g,key,format=pct)=>format(g[key]);
  const rows=[['Geroutet / gemessen',g=>`${g.routed}/${g.cases} · ${g.measured}`],['Verkehrsreiche Straßentypen (Median)',g=>cell(g,'medianTrafficShare')],
    ['Routen > 25 % verkehrsreich',g=>cell(g,'trafficHeavyRate')],['Radwege und ruhige Straßentypen (Median)',g=>cell(g,'medianQuietShare')],
    ['Glatt asphaltiert (Median)',g=>cell(g,'medianSmoothPavedShare')],['Unbefestigt (Median)',g=>cell(g,'medianUnpavedShare')],
    ['Lose/weich unbefestigt (Median)',g=>cell(g,'medianLooseUnpavedShare')],['Schieben/Treppen (Median)',g=>cell(g,'medianPushShare')],
    ['Steilstes Stück ≥ 200 m (Median)',g=>cell(g,'medianMaxSustainedGradient')],['Abbiegungen pro km (Median)',g=>cell(g,'medianTurnsPerKm',v=>v??'–')],
    ['Belag-Abdeckung (Median)',g=>cell(g,'medianSurfaceCoverage')]];
  return ['## Rad','',`| Kennzahl | ${groups.map(([n])=>n).join(' | ')} |`,`|---|${groups.map(()=>'---').join('|')}|`,
    ...rows.map(([name,f])=>`| ${name} | ${groups.map(([,g])=>f(g)).join(' | ')} |`),'',
    'Straßentypen und Belag stammen aus OpenStreetMap über GraphHopper. Sie beschreiben den kartierten Weg, nicht das Verkehrsaufkommen. Fehlende Path Details bleiben „–".',''];
}

export function markdownReport(summary,results,{delta=null}={}) {
  const row=(name,key,format=plain)=>`| ${name} | ${format(summary[key])} |${delta?` ${delta[key]===undefined?'':(delta[key]>0?'+':'')+format(delta[key])} |`:''}`;
  const head=delta?'| Kennzahl | Wert | Δ zur Basis |\n|---|---|---|':'| Kennzahl | Wert |\n|---|---|';
  const lines=[`# Route-Qualitäts-Messung${summary.label?` – ${summary.label}`:''}`,'',`${summary.cases} Anfragen${summary.startedAt?`, gestartet ${summary.startedAt}`:''}.`,'',head,
    row('Route geliefert','routedRate',percent),row('davon von der App gewählt (Rückfall)','applicationSelectionRate',percent),row('davon „teilweise passend"','partialRate',percent),
    row('Intent richtig verstanden','understandingRate',percent),row('Wunsch-Arten auf der Route','wishOnRouteRate',percent),
    row('Pflichtwünsche auf der Route','requiredOnRouteRate',percent),row('Genannte Orte auf der Route','mustVisitOnRouteRate',percent),
    row('Abweichung Zieldistanz (Median)','medianTargetDistanceDeviation',percent),row('Abweichung Zieldauer (Median)','medianTargetDurationDeviation',percent),
    row('Straßenanteil (Median)','medianStreetShare',percent),row('Routen > 40 % Straße','streetHeavyRate',percent),
    row('Doppelt gegangen (Median)','medianBacktrackingRatio',percent),row('Routen > 25 % doppelt','repeatHeavyRate',percent),
    row('Varianten pro Route','variantsPerRoute'),row('Planungszeit Median (s)','medianPlanSeconds'),row('Planungszeit P90 (s)','p90PlanSeconds'),
    row('KI-Aufrufe (Median)','medianGenerations'),row('Routing-Aufrufe (Median)','medianRouteCalls'),'',
    ...(summary.bike?bikeReport(summary.bike):[]),
    '## Fehlschläge','',...(Object.keys(summary.failures).length?Object.entries(summary.failures).map(([k,n])=>`- ${k}: ${n}`):['- keine']),'',
    '## Pro Anfrage','','| Fall | Ergebnis | km | Ziel-Abw. | Straße | doppelt | Wünsche | Pflicht | Intent | Zeit (s) |','|---|---|---|---|---|---|---|---|---|---|',
    ...results.map(r=>{const m=r.route;
      return `| ${r.id} | ${r.state}${r.failureCode?` (${r.failureCode})`:''}${m?.plannerSource==='application_selection'?' · Rückfall':''} | ${plain(m?.distanceKm)} | ${percent(m?.targetDistanceDeviation)} | ${percent(m?.streetShare)} | ${percent(m?.backtrackingRatio)} | ${m?`${m.wishKinds.onRoute}/${m.wishKinds.total}`:'–'} | ${m?`${m.required.onRoute}/${m.required.total}`:'–'} | ${r.understanding?`${r.understanding.passed}/${r.understanding.total}`:'–'} | ${finite(r.elapsedMs)?(r.elapsedMs/1000).toFixed(0):'–'} |`;}),
    '','Alle Werte sind GraphHopper-Messungen oder Zustände der Wunsch-Prüfung. Sie sagen nichts über Aussicht, Zugang oder Sicherheit.'];
  return lines.join('\n')+'\n';
}
