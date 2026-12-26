import test from 'node:test';
import assert from 'node:assert/strict';
import {planDynamicResearch,DYNAMIC_LIMITS} from '../src/dynamicResearch/planner.js';
import {variantCandidates,selectMultiDayVariant,variantLabels,pathOverlap,nearlyIdenticalPaths,VARIANT_REVIEW_LIMITATION,preservesOnRouteWishes} from '../src/dynamicResearch/routeVariants.js';
import {createDynamicDependencies} from '../src/dynamicResearch/composition.js';
import {createLLMFirstPlanningEndpoint} from '../src/llmPlanning/llmFirstPlanningEndpoint.js';
import {safePrivateProgress} from '../src/ownerAccess/privatePlanningDiagnostics.js';
import {hikingWayBounds,measuredWayShares} from '../src/dynamicResearch/wayShares.js';
import {distanceMeters} from '../src/dynamicResearch/places.js';
import {circuitFixture} from './helpers/circuitFixture.js';

// Synthetic offline fixtures only: no provider is contacted. Geometry is a straight
// polyline through the requested points so overlap and labels are predictable.
const anchor={latitude:47,longitude:11},end={latitude:47,longitude:11.06};
const place=(n,latitude,longitude,category='viewpoint')=>({id:`osm:node:${n}`,name:`Fixture place ${n}`,coordinate:{latitude,longitude},category,
  commonsFile:`Fixture${n}.jpg`,source:{provider:'openstreetmap',url:`https://www.openstreetmap.org/node/${n}`}});
const P1=place(1,47.02,11),P2=place(2,47.02,11.03),P3=place(3,47,11.03),P4=place(4,46.98,11,'peak');
const loopRequest={prompt:'Fixture loop request',anchor,intent:{routeType:'loop',activityType:'hiking',targetDistanceKm:8}};
const lineRequest={prompt:'Fixture line request',anchor,end,intent:{routeType:'pointToPoint',activityType:'hiking',targetDistanceKm:8}};
const fc=(id,name,args)=>({type:'function_call',id,name,arguments:args});
const complete={decision:'complete',summary:'The measured route uses the sourced places.',remainingWishes:[],evidenceIds:[]};

function densify(points,stepMeters=100) {
  const out=[[points[0].longitude,points[0].latitude]];
  for(let i=1;i<points.length;i++){
    const a=points[i-1],b=points[i],n=Math.max(1,Math.ceil(distanceMeters(a,b)/stepMeters));
    for(let s=1;s<=n;s++)out.push([a.longitude+(b.longitude-a.longitude)*s/n,a.latitude+(b.latitude-a.latitude)*s/n]);
  }
  return out;
}
const chordMeters=points=>points.slice(1).reduce((sum,p,i)=>sum+distanceMeters(points[i],p),0);
function measure({request,places},{step=100,constantPath=null,elevation}={}) {
  const points=[request.anchor,...places.map(p=>p.coordinate),request.intent.routeType==='loop'?request.anchor:request.end];
  const coordinates=constantPath??densify(points,step);
  const distance=chordMeters(points);
  return {accepted:true,geometryProvider:'graphhopper',path:{points:{type:'LineString',coordinates}},
    statistics:{distanceMeters:Math.round(distance),durationSeconds:Math.round(distance/1.2),elevationGainMeters:elevation?elevation(places):100*places.length+(places.some(p=>p.category==='peak')?300:0)},
    stopVisits:places.map(p=>({placeId:p.id,targetKind:'poi',targetReached:true,poiVisitConfirmed:false})),limitations:['Fixture limitation.']};
}
function deps({turns,registry=[P1,P2,P3,P4],route,reviewPlan=async()=>complete,variants=true,extra={}}) {
  let index=0;const routeCalls=[];
  return {routeCalls,interact:async()=>({steps:turns[index++]??[]}),search:async()=>registry,enrich:async()=>null,
    route:async(input,options)=>{routeCalls.push(input.places.map(p=>p.id));return route?route(input,options,routeCalls.length):measure(input);},
    reviewPlan,...(variants?{routeVariants:true}:{}),...extra};
}
const loopTurns=(ids=[P1,P2],args={})=>[[fc('s','search_places',{radiusMeters:5000,kinds:['viewpoint']})],[fc('r','route_itinerary',{placeIds:ids.map(p=>p.id),...args})]];
const ids=places=>places.map(p=>p.id);

test('candidate builder: loop yields fewer/more variants once each, keeps required stops and skips attempted or reversed itineraries',()=>{
  const accessChecked=new Set(ids([P1,P2,P3,P4]));
  const out=variantCandidates({request:loopRequest,selected:[P1,P2],registered:[P1,P2,P3,P4],accessChecked});
  assert.deepEqual(out.map(c=>c.kind),['fewer_stops','more_stops']);
  assert.deepEqual(ids(out[0].stops),[P1.id]);
  assert.ok(ids(out[1].stops).includes(P3.id),'same-category discovered place is preferred');
  const required=variantCandidates({request:loopRequest,selected:[P1,P2],registered:[P1,P2,P3,P4],accessChecked,requiredPlaceIds:new Set([P1.id,P2.id])});
  assert.deepEqual(required.map(c=>c.kind),['more_stops']);assert.ok(required.every(c=>[P1.id,P2.id].every(id=>ids(c.stops).includes(id))));
  const attempted=variantCandidates({request:loopRequest,selected:[P1,P2],registered:[P1,P2,P3,P4],accessChecked,attemptedKeys:new Set([JSON.stringify([P1.id])])});
  assert.notDeepEqual(ids(attempted[0].stops),[P1.id]);
  // An unchecked or failed place is never added.
  const unchecked=variantCandidates({request:loopRequest,selected:[P1,P2],registered:[P1,P2,P3,P4],accessChecked:new Set(ids([P1,P2])),failedPlaces:new Map()});
  assert.deepEqual(unchecked.map(c=>c.kind),['fewer_stops']);
  const full=variantCandidates({request:loopRequest,selected:[P1,P2,P3],registered:[P1,P2,P3,P4],accessChecked});
  assert.ok(!full.some(c=>c.kind==='more_stops'),'never more than three stops');
});

test('candidate builder: verified shaping nodes give a distinct alternate circuit, never a reversal',()=>{
  const f=circuitFixture({spur:true});
  const out=variantCandidates({request:f.request,selected:f.places,registered:f.places,accessChecked:new Set(ids(f.places))});
  const circuit=out.find(c=>c.kind==='alternate_circuit');
  assert.ok(circuit,'alternate circuit candidate');assert.ok(circuit.stops.some(p=>p.routingRole==='shaping'));
  assert.deepEqual(circuit.stops.filter(p=>p.routingRole!=='shaping').map(p=>p.id),ids(f.places));
  const again=variantCandidates({request:f.request,selected:f.places,registered:f.places,accessChecked:new Set(ids(f.places)),
    attemptedKeys:new Set([JSON.stringify(ids([...circuit.stops].reverse()))])});
  assert.notDeepEqual(ids(again.find(c=>c.kind==='alternate_circuit')?.stops??[]),ids(circuit.stops));
});

test('point-to-point candidates never build a loop circuit and may drop to the direct line',()=>{
  const out=variantCandidates({request:lineRequest,selected:[P2],registered:[P1,P2,P3],accessChecked:new Set(ids([P1,P2,P3]))});
  assert.deepEqual(out.map(c=>c.kind),['fewer_stops','more_stops']);assert.deepEqual(out[0].stops,[]);
});

test('overlap and labels use measured geometry and statistics only',()=>{
  const a=densify([anchor,P1.coordinate,P2.coordinate,anchor]),b=densify([anchor,P1.coordinate,anchor]);
  assert.ok(pathOverlap(a,a)>0.99);assert.equal(nearlyIdenticalPaths(a,a),true);
  assert.ok(pathOverlap(b,a)>0.99);assert.ok(pathOverlap(a,b)<0.5);assert.equal(nearlyIdenticalPaths(a,b),false);
  const labels=variantLabels({distanceMeters:7700,elevationGainMeters:200},[{distanceMeters:4400,elevationGainMeters:100},{distanceMeters:9000,elevationGainMeters:300}],8);
  assert.deepEqual(labels,{primary:['closest_match'],variants:[['shorter','easier'],['longer','more_elevation']]});
  assert.deepEqual(variantLabels({distanceMeters:7000,elevationGainMeters:null},[{distanceMeters:8200,elevationGainMeters:400}],8).variants,[['closest_match','longer']]);
  assert.deepEqual(variantLabels({distanceMeters:7000},[{distanceMeters:9000}],8).primary,[],'a tie is no closest match');
  assert.deepEqual(variantLabels({distanceMeters:7000,elevationGainMeters:200},[{distanceMeters:7100,elevationGainMeters:220}],null),{primary:[],variants:[[]]});
});

test('loop: two measured variants are added from the same research without a model turn',async()=>{
  const d=deps({turns:loopTurns()});let turns=0;const interact=d.interact;d.interact=async h=>{turns++;return interact(h);};
  const diagnostics=[];
  const result=await planDynamicResearch(loopRequest,d,{onPrivateDiagnostic:v=>diagnostics.push(safePrivateProgress(v))});
  assert.equal(turns,2,'no extra model turn');assert.equal(result.counts.routes,3);
  assert.deepEqual(d.routeCalls,[ids([P1,P2]),[P1.id],ids([P1,P2,P3])]);
  assert.deepEqual(result.places.map(p=>p.id),ids([P1,P2]),'primary route unchanged');assert.ok(result.qualityReview);
  assert.deepEqual(result.labels,['closest_match']);
  assert.equal(result.alternatives.length,2);
  const [shorter,longer]=result.alternatives;
  assert.deepEqual([shorter.kind,longer.kind],['fewer_stops','more_stops']);
  assert.deepEqual(shorter.labels,['shorter','easier']);assert.deepEqual(longer.labels,['longer','more_elevation']);
  for(const v of result.alternatives) {
    assert.equal(v.qualityReviewed,false);assert.equal(v.reviewState,'geometry_checked');assert.equal(v.geometryProvider,'graphhopper');
    assert.ok(v.limitations.includes(VARIANT_REVIEW_LIMITATION));assert.equal(v.qualityReview,undefined);assert.equal(v.guide,undefined);
    assert.ok(Array.isArray(v.path.points.coordinates));assert.equal(v.localConditions.scope,'route_corridor');
    assert.ok(v.places.every(p=>p.photo===null&&p.access?.routingTargets===undefined));
  }
  assert.equal(diagnostics.at(-1).diagnosticVariantAttempts,2);assert.equal(diagnostics.at(-1).diagnosticVariantCount,2);
  assert.ok(!JSON.stringify(diagnostics).includes('Fixture place'));
});

test('point-to-point: variants keep the verified end and include the direct line option',async()=>{
  const turns=[[fc('s','search_places',{radiusMeters:5000,kinds:['viewpoint']})],[fc('r','route_itinerary',{placeIds:[P2.id]})]];
  const d=deps({turns,registry:[P1,P2,P3]});
  const result=await planDynamicResearch(lineRequest,d);
  assert.ok(result.alternatives.length>=1);
  assert.ok(result.alternatives.every(v=>['fewer_stops','more_stops'].includes(v.kind)));
  for(const v of result.alternatives) {
    const last=v.path.points.coordinates.at(-1);assert.deepEqual(last,[end.longitude,end.latitude]);
  }
  assert.deepEqual(d.routeCalls[1],[],'direct verified start-to-end line');
});

test('duplicate filter drops variants that match the primary geometry, honestly yielding none',async()=>{
  const primary=densify([anchor,P1.coordinate,P2.coordinate,anchor]);
  const d=deps({turns:loopTurns(),route:input=>measure(input,{constantPath:primary})});
  const result=await planDynamicResearch(loopRequest,d);
  assert.equal(d.routeCalls.length,3,'attempts are spent and counted');assert.equal(result.counts.routes,3);
  assert.equal(result.alternatives,undefined);assert.equal(result.labels,undefined);
});

test('a second variant matching the first variant is also dropped',async()=>{
  const first=densify([anchor,P1.coordinate,anchor]);
  const d=deps({turns:loopTurns(),route:(input,_,n)=>n===1?measure(input):measure(input,{constantPath:first})});
  const result=await planDynamicResearch(loopRequest,d);
  assert.equal(result.alternatives.length,1);
});

for(const [routes,expected] of [[1,0],[2,1]])test(`route budget ${routes}: variants only use the remaining reserved attempts (${expected})`,async()=>{
  const d=deps({turns:loopTurns()});
  const result=await planDynamicResearch(loopRequest,d,{limits:{...DYNAMIC_LIMITS,routes}});
  assert.equal(d.routeCalls.length,1+expected);assert.equal(result.counts.routes,1+expected);
  assert.equal(result.alternatives?.length??0,expected);assert.deepEqual(result.places.map(p=>p.id),ids([P1,P2]));
});

test('a correction that used the budget leaves fewer variants and never repeats an attempted itinerary',async()=>{
  const turns=[[fc('s','search_places',{radiusMeters:5000,kinds:['viewpoint']})],[fc('r1','route_itinerary',{placeIds:[P1.id]})],[fc('r2','route_itinerary',{placeIds:ids([P1,P2])})]];
  const d=deps({turns,route:(input,_,n)=>n===1?{accepted:false,reasonCode:'soft_distance_deviation',statistics:{distanceMeters:4400}}:measure(input)});
  const result=await planDynamicResearch(loopRequest,d,{limits:{...DYNAMIC_LIMITS,routes:3}});
  assert.equal(d.routeCalls.length,3);assert.equal(result.alternatives.length,1);
  assert.ok(!d.routeCalls.slice(2).some(c=>JSON.stringify(c)===JSON.stringify([P1.id])),'failed itinerary is not retried as a variant');
});

test('required destinations stay in every variant',async()=>{
  const d=deps({turns:loopTurns([P1,P2],{requiredPlaceIds:ids([P1,P2])})});
  const result=await planDynamicResearch(loopRequest,d);
  assert.ok(result.alternatives.length>=1);
  for(const v of result.alternatives)assert.ok([P1.id,P2.id].every(id=>v.places.some(p=>p.id===id)));
});

test('wish preservation allows additional wishes and reordered items but never replaces a fulfilled identity',()=>{
  const coverage=items=>({items:items.map(([id,status])=>({id,status}))});
  const primary=coverage([['kind:peak','on_route'],['kind:waterfall','not_on_route']]);
  assert.equal(preservesOnRouteWishes(primary,coverage([['kind:waterfall','on_route'],['kind:peak','on_route']])),true);
  assert.equal(preservesOnRouteWishes(primary,coverage([['kind:waterfall','on_route'],['kind:peak','not_on_route']])),false);
  assert.equal(preservesOnRouteWishes(primary,coverage([])),false);
  assert.equal(preservesOnRouteWishes(coverage([['kind:peak','not_checked']]),coverage([])),true);
});

test('a variant cannot exchange a fulfilled wish for a different wish after an unsuccessful repair',async()=>{
  // The primary square passes the peak on its bottom edge. Removing P3 cuts
  // diagonally past the waterfall instead, losing the peak at equal wish count.
  const peak=place(8,47,11.015,'peak'),waterfall=place(9,47.01,11.015,'waterfall');
  const request={...loopRequest,understanding:{wishKinds:['peak','waterfall']}};
  const d=deps({turns:loopTurns([P1,P2,P3]),registry:[P1,P2,P3,peak,waterfall],
    route:(input,_,n)=>n===2?{accepted:false,reasonCode:'soft_distance_deviation',statistics:{distanceMeters:15000}}:measure(input)});
  const result=await planDynamicResearch(request,d);
  assert.deepEqual(d.routeCalls,[ids([P1,P2,P3]),ids([P1,P2,waterfall]),ids([P1,P2])]);
  assert.deepEqual(result.wishCoverage.items.map(i=>[i.id,i.status]),[
    ['kind:peak','on_route'],['kind:waterfall','not_on_route']
  ]);
  assert.deepEqual(result.places.map(p=>p.id),ids([P1,P2,P3]),'reviewed primary is retained');
  assert.equal(result.alternatives,undefined,'gaining a waterfall cannot compensate for losing the peak');
});

test('variant failures, rejections and provider errors never affect the primary route',async()=>{
  for(const failure of [()=>{throw new Error('provider_unavailable');},()=>({accepted:false,reasonCode:'soft_distance_deviation'}),()=>({accepted:true}),()=>null]) {
    const d=deps({turns:loopTurns(),route:(input,_,n)=>n===1?measure(input):failure()});
    const result=await planDynamicResearch(loopRequest,d);
    assert.deepEqual(result.places.map(p=>p.id),ids([P1,P2]));assert.equal(result.alternatives,undefined);assert.ok(result.qualityReview);
  }
});

test('variants outside the already checked condition area are not delivered',async()=>{
  const far=place(9,47.5,11.5);
  const d=deps({turns:loopTurns(),registry:[P1,P2,far],route:(input,_,n)=>n>1&&input.places.some(p=>p.id===far.id)?measure(input):n===1?measure(input):{accepted:false,reasonCode:'soft_distance_deviation'}});
  // Allow the chord filter by removing the distance target.
  const result=await planDynamicResearch({...loopRequest,intent:{...loopRequest.intent,targetDistanceKm:null}},d);
  assert.ok(d.routeCalls.some(c=>c.includes(far.id)),'candidate was measured');
  assert.ok(!(result.alternatives??[]).some(v=>v.places.some(p=>p.id===far.id)));
});

test('a stalled variant provider is stopped by the variant timer and the primary route is still delivered',async t=>{
  t.mock.timers.enable({apis:['setTimeout','Date']});
  let variantStarted,variantSignal;const started=new Promise(resolve=>{variantStarted=resolve;});
  const d=deps({turns:loopTurns(),route:(input,options,n)=>{if(n===1)return measure(input);variantSignal=options.signal;variantStarted();return new Promise(()=>{});}});
  const pending=planDynamicResearch(loopRequest,d);
  await started;t.mock.timers.tick(8000);
  const result=await pending;
  assert.equal(variantSignal.aborted,true);assert.equal(d.routeCalls.length,2,'no further variant after the timer');
  assert.deepEqual(result.places.map(p=>p.id),ids([P1,P2]));assert.equal(result.alternatives,undefined);
});

test('variants are off unless the composition enables them',async()=>{
  const d=deps({turns:loopTurns(),variants:false});
  const result=await planDynamicResearch(loopRequest,d);
  assert.equal(d.routeCalls.length,1);assert.equal(result.alternatives,undefined);
  const env={AI_PROVIDER:'google',GOOGLE_MODEL:'gemini-3.8-flash',GOOGLE_API_KEY:'offline-fixture',DYNAMIC_RESEARCH_USER_AGENT:'TrailMind offline fixture'};
  const provider={route:async()=>{throw new Error('not called');}};
  assert.equal(createDynamicDependencies({env,provider}).routeVariants,true);
  assert.equal(createDynamicDependencies({env:{...env,DYNAMIC_RESEARCH_ROUTE_VARIANTS:'disabled'},provider}).routeVariants,false);
});

// Media in parallel with the quality review.
function mediaDeps({turns=loopTurns(),reviewPlan,enrich,photo=async e=>({file:e.imageFile,license:'CC0'})}={}) {
  const d=deps({turns,reviewPlan,variants:false});
  d.enrich=enrich??(async p=>({imageFile:p.commonsFile}));d.photo=photo;return d;
}

test('media starts before the quality review settles and is attached to the reviewed route in stop order',async()=>{
  const events=[];let enriched;const seen=new Promise(resolve=>{enriched=resolve;});
  const d=mediaDeps({enrich:async p=>{events.push(`enrich:${p.id}`);enriched();return {imageFile:p.commonsFile};},
    reviewPlan:async()=>{events.push('review:start');
      const outcome=await Promise.race([seen.then(()=>'media_running'),new Promise(resolve=>setTimeout(()=>resolve('sequential'),2000))]);
      events.push(`review:end:${outcome}`);return complete;}});
  const result=await planDynamicResearch(loopRequest,d);
  assert.ok(events.indexOf(`enrich:${P1.id}`)<events.indexOf('review:end:media_running'),JSON.stringify(events));
  assert.deepEqual(result.places.map(p=>p.id),ids([P1,P2]));
  assert.deepEqual(result.places.map(p=>p.photo?.file),['Fixture1.jpg','Fixture2.jpg']);
});

test('variants reuse only completed media of shared stops and start no media lookup of their own',async()=>{
  const lookups=[];const d=mediaDeps({enrich:async p=>{lookups.push(p.id);return {imageFile:p.commonsFile};}});d.routeVariants=true;
  const result=await planDynamicResearch(loopRequest,d);
  assert.deepEqual(lookups.sort(),ids([P1,P2]),'only the reviewed primary stops are looked up');
  const fewer=result.alternatives.find(v=>v.kind==='fewer_stops'),more=result.alternatives.find(v=>v.kind==='more_stops');
  assert.deepEqual(fewer.places.map(p=>p.photo?.file),['Fixture1.jpg']);
  assert.deepEqual(more.places.map(p=>p.photo?.file??null),['Fixture1.jpg','Fixture2.jpg',null]);
});

test('a media failure is isolated from the quality review and the route',async()=>{
  const d=mediaDeps({enrich:async()=>{throw new Error('commons_unavailable');}});
  const result=await planDynamicResearch(loopRequest,d);
  assert.ok(result.qualityReview);assert.ok(result.places.every(p=>p.photo===null));
});

test('a quality review failure keeps the measured route and its loaded media',async()=>{
  const d=mediaDeps({reviewPlan:async()=>{throw new Error('review_provider_failure');}});
  const result=await planDynamicResearch(loopRequest,d);
  assert.deepEqual(result.places.map(p=>p.photo?.file),['Fixture1.jpg','Fixture2.jpg']);
});

test('a revision discards speculative media; the revised route reuses completed per-place media without a second lookup',async()=>{
  const turns=[[fc('s','search_places',{radiusMeters:5000,kinds:['viewpoint']})],[fc('r1','route_itinerary',{placeIds:ids([P1,P2])})],[fc('r2','route_itinerary',{placeIds:ids([P1,P3])})]];
  let reviews=0;const lookups=[];
  const d=mediaDeps({turns,enrich:async p=>{lookups.push(p.id);return {imageFile:p.commonsFile};},
    reviewPlan:async()=>++reviews===1?{decision:'revise',summary:'Use a different sourced stop.',remainingWishes:['Different stop'],evidenceIds:[]}:complete});
  const result=await planDynamicResearch(loopRequest,d);
  assert.equal(reviews,2);assert.deepEqual(result.places.map(p=>p.id),ids([P1,P3]));
  assert.deepEqual(result.places.map(p=>p.photo?.file),['Fixture1.jpg','Fixture3.jpg']);
  assert.equal(lookups.filter(id=>id===P1.id).length,1,'cached media reused');
});

test('a rejection cancels in-flight speculative media and still fails honestly',async()=>{
  let aborted=false;
  const d=mediaDeps({enrich:(_,{signal})=>new Promise(resolve=>signal.addEventListener('abort',()=>{aborted=true;resolve(null);},{once:true})),
    reviewPlan:async()=>({decision:'reject',summary:'The measured route does not fit the request.',remainingWishes:[],evidenceIds:[]})});
  await assert.rejects(planDynamicResearch(loopRequest,d),{code:'research_no_acceptable_route'});
  assert.equal(aborted,true);
});

// Endpoint: real accepted count, additive payload, response-size protection.
const endpointRequest={schemaVersion:3,parserSource:'remoteAI',prompt:'Fixture endpoint loop near the village.',anchor,end:null,
  intent:{activityType:'hiking',routeType:'loop',targetDistanceKm:8,difficulty:null},constraints:{maximumDistanceKm:null,maximumDurationMinutes:null,maximumElevationGainMeters:null,hardAvoidances:[]}};
const endpointEnv={NODE_ENV:'test',LLM_FIRST_PLANNING_ENABLED:'true',INTENT_PROVIDER_ENABLED:'true',ROUTE_PROVIDER_ENABLED:'true',DYNAMIC_RESEARCH_ENABLED:'true',
  DYNAMIC_RESEARCH_BUDGET_APPROVAL_ID:'offline-fixture-only',DYNAMIC_RESEARCH_DAILY_REQUEST_LIMIT:'2',ROUTE_GLOBAL_MAX_COST:'24',APP_ATTEST_INSTALLATION_MAX_COST:'24',
  ROUTE_GLOBAL_WINDOW_SECONDS:'86400',APP_ATTEST_INSTALLATION_WINDOW_SECONDS:'86400'};
async function endpointRun(route,trailLines) {
  const logs=[];const d=deps({turns:loopTurns(),route});
  if(trailLines)d.trailLines=trailLines;
  const result=await createLLMFirstPlanningEndpoint({env:endpointEnv,logger:{info:e=>logs.push(e)},dynamicResearchDependencies:d,
    authorizer:{authorize:async()=>({authorized:true,limitsConsumed:true,rateLimitKey:'offline',release:async()=>{}})}})(endpointRequest);
  return {result,logs,completed:logs.find(e=>e.event==='llm_first_planning_completed')};
}

test('optional hiking cartography keeps route geometry, variant delivery and private logs separate',async()=>{
  const trail={id:'123456789.0',version:1,snapshotAt:new Date().toISOString(),points:[[11,47],[11.001,47.001]]};
  const {result,logs}=await endpointRun(undefined,new Map([[trail.id,trail]]));
  assert.equal(result.statusCode,200);
  assert.deepEqual(result.payload.route.trailLines,[trail]);
  assert.equal(result.payload.route.alternatives.length,2);
  assert.ok(result.payload.route.alternatives.every(alt=>!alt.trailLines));
  assert.ok(!JSON.stringify(logs).includes(trail.id));
  const oversized=await endpointRun(undefined,new Map([[trail.id,{...trail,id:'x'.repeat(5_000_000)}]]));
  assert.equal(oversized.result.statusCode,200);
  assert.ok(!('trailLines' in oversized.result.payload.route));
  assert.equal(oversized.result.payload.route.alternatives.length,2);
  assert.deepEqual(oversized.result.payload.route.path,result.payload.route.path);
});

test('endpoint logs the real delivered route count without place data',async()=>{
  const {result,completed,logs}=await endpointRun();
  assert.equal(result.statusCode,200);assert.equal(result.payload.route.alternatives.length,2);
  assert.equal(completed.acceptedCount,3);assert.equal(completed.diagnosticVariantCount,2);
  assert.ok(!JSON.stringify(logs).includes('Fixture place'));assert.ok(!JSON.stringify(logs).includes(String(P1.coordinate.latitude)));
  const single=await endpointRun(input=>measure(input,{constantPath:densify([anchor,P1.coordinate,P2.coordinate,anchor])}));
  assert.equal(single.completed.acceptedCount,1);assert.equal(single.result.payload.route.alternatives,undefined);
});

test('an oversized variant payload is dropped so the reviewed primary route is still delivered',async()=>{
  // A synthetic oversized variant field stands in for an unusually large provider response.
  const {result,completed}=await endpointRun((input,_,n)=>n===1?measure(input):{...measure(input),explanation:'x'.repeat(3_000_000)});
  assert.equal(result.statusCode,200);assert.equal(result.payload.route.alternatives,undefined);assert.equal(result.payload.route.labels,undefined);
  assert.deepEqual(result.payload.route.places.map(p=>p.id),ids([P1,P2]));assert.equal(completed.acceptedCount,1);
});

test('a hiking variant spends its extra stop on a missing wish before another viewpoint',()=>{
  const falls=place(5,47.012,11.02,'waterfall');
  const registry=[P1,P2,P3,P4,falls];
  const extra=(understanding,primaryCoverage)=>variantCandidates({request:{...loopRequest,understanding},primaryCoverage,selected:[P1],registered:registry,
    accessChecked:new Set(registry.map(p=>p.id))}).find(c=>c.kind==='more_stops').stops.find(p=>p.id!==P1.id).id;
  const wishKinds=['viewpoint','waterfall','peak'];
  assert.equal(extra({wishKinds,requiredWishKinds:['peak']}),P4.id);
  assert.equal(extra({wishKinds:['viewpoint','waterfall']}),falls.id);
  assert.equal(extra({wishKinds,requiredWishKinds:['peak']},{items:[{id:'kind:peak',status:'on_route'}]}),falls.id);
  assert.equal(extra({wishKinds,mustVisitPlaces:[P2.name]}),P2.id);
  falls.access={state:'excluded'};
  assert.notEqual(extra({wishKinds:['viewpoint','waterfall']}),falls.id);
});

const tripRequest={...lineRequest,prompt:'Wanderung für 3 Tage (mehrtägige Tour mit Übernachtung)',
  intent:{...lineRequest.intent,targetDistanceKm:null},understanding:{mustVisitPlaces:[],companions:[],wishes:[]}};

test('multi-day: a shorter trip keeps two highlights and every named or fulfilled stop, never a bare connection',()=>{
  const selected=[P1,P2,P3];
  const options={request:tripRequest,multiDay:true,selected,registered:selected};
  const compact=params=>variantCandidates({...options,...params}).map(item=>ids(item.stops));
  assert.ok(compact({}).length>0&&compact({}).every(stops=>stops.length===2));
  const pinned=compact({requiredPlaceIds:new Set([P2.id])});
  assert.equal(pinned.length,2);
  assert.ok(pinned.every(stops=>stops.length===2&&stops.includes(P2.id)));
  const named={...tripRequest,understanding:{mustVisitPlaces:[P3.name]}};
  assert.deepEqual(compact({request:named,primaryCoverage:{items:[{status:'on_route',place:{role:'stop',id:P1.id}}]}}),[[P1.id,P3.id]]);
  assert.deepEqual(compact({selected:[P1,P2]}).map(stops=>stops.length),[1,1]);
  assert.deepEqual(compact({selected:[P1],registered:[P1]}),[]);
  // One highlight for each day when the primary has more to give up.
  const five=[P1,P2,P3,place(7,47,11.04),place(8,47.01,11.05)];
  assert.ok(compact({selected:five,registered:five,trip:{days:3,maximumStops:6},maximumStops:6}).every(stops=>stops.length>=3));
  assert.deepEqual(compact({requiredPlaceIds:new Set(ids(selected))}),[]);
});

test('multi-day: vary sourced highlights, skip failed, excluded and unchecked places',()=>{
  const selected=[P1],registered=[P1,P2,P3,P4,place(5,47,11.02,'lake'),{...place(6,47,11.01,'rock'),access:{state:'excluded'}}];
  const options=variantCandidates({request:tripRequest,multiDay:true,selected,registered,
    requiredPlaceIds:new Set([P1.id]),failedPlaces:new Map([[P2.id,'failed']]),
    accessChecked:new Set(ids(registered).filter(id=>id!=='osm:node:5'))});
  assert.deepEqual(options.map(o=>ids(o.stops).filter(id=>id!==P1.id)),[[P4.id],[P3.id]]);
});

test('multi-day: the rounded Phase 12 distance and ascent pairs support a compact option without inferring way types',()=>{
  for(const [km,ascent,shortKm,shortAscent] of [[39.82,813,30.92,354],[62.27,1750,50.68,1232]]) {
    const primary={statistics:{distanceMeters:km*1000,elevationGainMeters:ascent}};
    const compact={kind:'fewer_stops',measured:{statistics:{distanceMeters:shortKm*1000,elevationGainMeters:shortAscent}}};
    assert.deepEqual(selectMultiDayVariant(tripRequest,primary,[compact]),[compact]);
  }
});

test('multi-day: compare actual climb, street metres and retracing, excluding trivial changes and expensive detours',()=>{
  const data=(distance,gain,road='path',repeat=0)=>({statistics:{distanceMeters:distance,elevationGainMeters:gain},
    path:{points:{coordinates:[[11,47],[11.03,47]]},details:{road_class:[[0,1,road]]}},metrics:{backtrackingRatio:repeat}});
  const primary=data(30000,500);
  const fewer=(...args)=>({kind:'fewer_stops',measured:data(...args)});
  const more=(...args)=>({kind:'more_stops',measured:data(...args)});
  const middle=fewer(27000,400),via=more(32000,600);
  const choose=(...items)=>selectMultiDayVariant(tripRequest,primary,items);
  for(const shortcut of [fewer(25000,900),fewer(25000,500,'residential'),fewer(25000,500,'path',0.15)]) {
    assert.deepEqual(choose(shortcut,middle),[middle]);
  }
  assert.deepEqual(choose(fewer(28500,500,'service'),fewer(29600,500),fewer(32000,500)),[]);
  assert.deepEqual(choose(more(42000,500),more(32000,1900),more(31000,600,'primary'),more(28500,500)),[]);
  assert.deepEqual(choose(more(33000,700),via),[via]);
  assert.deepEqual(choose(middle,{...via,coverage:{items:[{status:'on_route'}]}})[0].kind,'more_stops');
});

test('multi-day planning: one complementary verified path preserves the fixed stop, primary review and shared limits',async()=>{
  for(const routes of [1,2,5]) {
    const turns=[[fc('r','route_itinerary',{placeIds:ids([P1,P2,P3]),requiredPlaceIds:[P2.id]})]];
    const d=deps({turns,extra:{planHikingTrips:true}});
    let diagnostics;
    const result=await planDynamicResearch(tripRequest,d,{limits:{...DYNAMIC_LIMITS,routes},onPrivateDiagnostic:v=>{diagnostics=v;}});
    assert.deepEqual(ids(result.places),ids([P1,P2,P3]));
    assert.equal(result.qualityReview.decision,'complete');
    assert.ok(d.routeCalls.length<=routes);
    assert.equal(diagnostics.privateVariantSummary.accepted,routes===1?0:1);
    if(routes===1){assert.equal(result.alternatives,undefined);continue;}
    assert.ok(d.routeCalls[1].length===2&&d.routeCalls[1].includes(P2.id));
    assert.equal(result.alternatives.length,1);
    const [other]=result.alternatives;
    assert.ok(other.places.length===2&&ids(other.places).includes(P2.id));
    assert.equal(other.qualityReviewed,false);
    assert.equal(other.qualityReview,undefined);
    assert.ok(other.statistics.distanceMeters<result.statistics.distanceMeters);
  }
});

test('multi-day planning: a direct primary can gain a researched stop, but never a failed or excessive detour',async()=>{
  const hill=place(5,47.012,11.03);
  for(const failure of [false,true]) {
    const d=deps({turns:[[fc('r','route_itinerary',{placeIds:[]})]],registry:[P1,hill],extra:{planHikingTrips:true},
      route:input=>{
        if(failure&&input.places[0]?.id===hill.id)throw new Error('offline routing failure');
        return measure(input,{elevation:()=>100});
      }});
    const result=await planDynamicResearch(tripRequest,d);
    assert.deepEqual(result.places,[]);
    assert.deepEqual(d.routeCalls,[[],[hill.id],[P1.id]]);
    if(failure){assert.equal(result.alternatives,undefined);continue;}
    assert.equal(result.alternatives.length,1);
    assert.equal(result.alternatives[0].kind,'more_stops');
    assert.deepEqual(ids(result.alternatives[0].places),[hill.id]);
  }
});

// Phase 14 aggregate measurements on synthetic straight segments. No provider
// tracks are embedded. The remaining distance deliberately has no road class.
function tripMeasurement(distance,gain,street,repeat=0) {
  const scale=1/111195;
  const path={points:{coordinates:[[11,0],[11+street*scale,0],[11+distance*scale,0]]},
    details:{road_class:[[0,1,'secondary']]}};
  return {statistics:{distanceMeters:distance,elevationGainMeters:gain},metrics:{backtrackingRatio:repeat},path};
}
const compactTrip=measured=>({measured,kind:'fewer_stops'});

test('partial way evidence is length weighted, leaves gaps unknown and rejects broken intervals',()=>{
  const path=tripMeasurement(10000,300,7000).path;
  const bounds=hikingWayBounds(path);
  assert.ok(Math.abs(bounds.street.min-0.7)<1e-8);
  assert.equal(bounds.street.max,1);
  assert.equal(bounds.trail.min,0);
  assert.ok(Math.abs(bounds.trail.max-0.3)<1e-8);
  assert.equal(measuredWayShares(path,true),null,'legacy complete-data consumers stay strict');
  for(const rows of [[],[[0,1,'unmapped']],[[0,2,'path'],[1,2,'track']],[[0,3,'path']],[[0,1.5,'path']],[[0,0,'path']],[[1,2,'path'],[0,1,'path']]]) {
    assert.equal(hikingWayBounds({...path,details:{road_class:rows}}),null);
  }
  path.details.road_class=[[0,1,'footway'],[1,2,'track']];
  const full=hikingWayBounds(path);
  assert.equal(full.street.max,0);
  assert.equal(full.trail.min,full.trail.max);
  assert.ok(Math.abs(full.trail.min-0.3)<1e-8);
});

test('flexible multi-day hiking selects the middle Phase 14 itinerary and avoids a street-heavy shortcut',()=>{
  const base=tripMeasurement(39763,797,13590,0.003);
  const direct=compactTrip(tripMeasurement(30919,354,22625));
  const middle=compactTrip(tripMeasurement(35273,576,17799,0.003));
  for(const items of [[direct,middle],[middle,direct]])assert.deepEqual(selectMultiDayVariant(tripRequest,base,items),[middle]);
  assert.deepEqual(selectMultiDayVariant(tripRequest,base,[direct]),[]);
  for(const request of [
    {...tripRequest,intent:{...tripRequest.intent,targetDistanceKm:31},preferences:{distanceOrigin:'prompt'}},
    {...tripRequest,preferences:{targetDurationMinutes:500,distanceOrigin:'saved_profile'}},
    {...tripRequest,understanding:{companions:['wheelchair']}},
    {...tripRequest,intent:{...tripRequest.intent,difficulty:'easy'}}
  ])assert.deepEqual(selectMultiDayVariant(request,base,[direct,middle]),[direct]);
  const summit=tripMeasurement(59983,1627,24955,0.162);
  const summitOnly=compactTrip(tripMeasurement(50678,1232,23535,0.151));
  assert.deepEqual(selectMultiDayVariant(tripRequest,summit,[summitOnly]),[summitOnly]);
});

test('incomplete evidence cannot earn a shortcut credit or turn an unknown segment into a trail',()=>{
  const base=tripMeasurement(30000,500,2000);
  const climb=compactTrip(tripMeasurement(29000,800,100));
  assert.deepEqual(selectMultiDayVariant(tripRequest,base,[climb]),[]);
  const a=compactTrip(tripMeasurement(23000,400,7000)),b=compactTrip(tripMeasurement(24000,400,5000));
  b.measured.path.details.road_class.push([1,2,'path']);
  assert.deepEqual(selectMultiDayVariant(tripRequest,base,[a,b]),[a],'overlapping bounds show no material advantage');
  a.measured.path.details.road_class.push([1,2,'footway']);
  assert.deepEqual(selectMultiDayVariant(tripRequest,base,[a,b]),[b]);
});

test('multi-day coverage separates suggestions from named, structured, legacy and saved wishes',async()=>{
  const peak=place(20,47.004,11.02,'peak'),view=place(21,47.02,11.04);
  for(const [origin,structured,protect] of [['planner_suggestion',false,false],['planner_suggestion',true,true],
    ['prompt',false,true],['saved_profile',false,true],[undefined,false,true]]) {
    const request={...tripRequest,preferences:{desiredFeatures:['viewpoint'],preferenceOrigin:origin},
      understanding:{...tripRequest.understanding,mustVisitPlaces:[peak.name],wishKinds:structured?['peak','viewpoint']:['peak'],
        requiredWishKinds:structured?['viewpoint']:[]}};
    const d=deps({turns:[[fc('r','route_itinerary',{placeIds:ids([peak,view]),requiredPlaceIds:[peak.id]})]],
      registry:[peak,view],extra:{planHikingTrips:true}});
    const result=await planDynamicResearch(request,d);
    assert.deepEqual(ids(result.places),ids([peak,view]));
    assert.equal(result.wishCoverage.items.some(i=>i.id==='kind:viewpoint'),protect);
    if(protect) {
      assert.equal(result.alternatives,undefined);
      assert.equal(d.routeCalls.length,1);
    } else {
      assert.deepEqual(d.routeCalls[1],[peak.id]);
      assert.deepEqual(ids(result.alternatives[0].places),[peak.id]);
      assert.deepEqual(result.alternatives[0].wishCoverage.items.map(i=>i.id),['kind:peak','place:0']);
    }
    assert.deepEqual(request.preferences.desiredFeatures,['viewpoint']);
  }
});

test('multi-day rejects a small side trip on an otherwise shared path, without changing day routes',async()=>{
  const detour=place(30,47.006,11.03);
  const primary=densify([anchor,P3.coordinate,detour.coordinate,P3.coordinate,end]);
  const direct=densify([anchor,end]);
  // Use a wider corridor so the out-and-back adds only about 15 percent.
  const destination={...end,longitude:11.1};
  const long=densify([anchor,P3.coordinate,detour.coordinate,P3.coordinate,destination]);
  const short=densify([anchor,destination]);
  assert.ok(pathOverlap(long,short)>0.8&&pathOverlap(long,short)<0.9&&pathOverlap(short,long)>0.99);
  assert.equal(nearlyIdenticalPaths(long,short),false);
  assert.equal(nearlyIdenticalPaths(primary,direct,0.8),false);
  const d=deps({turns:[[fc('r','route_itinerary',{placeIds:[P3.id,detour.id]})]],registry:[P3,detour],
    route:input=>({...measure(input,{constantPath:input.places.length>1?long:short}),
      statistics:{distanceMeters:input.places.length>1?8900:7600,elevationGainMeters:100}}),extra:{planHikingTrips:true}});
  const r=await planDynamicResearch({...tripRequest,end:destination},d);
  assert.equal(d.routeCalls.length,3);
  assert.equal(r.alternatives,undefined);
});

test('requested woodland can favor a moderate alternative, with bounded lookup and no claim on failure',async()=>{
  for(const mode of ['mapped','outage','missing','budget','large-detour']) {
    const samples=[];
    const d=deps({turns:[[fc('r','route_itinerary',{placeIds:ids([P1,P2,P3])})]],registry:[P1,P2,P3],
      route:(input,_,call)=>({...measure(input),statistics:{distanceMeters:input.places.length===3?30000:
        call===2?22000:mode==='large-detour'?28000:24000,elevationGainMeters:200}}),
      extra:{planHikingTrips:true,forestLookup:async paths=>{
        samples.push(paths.length);
        if(paths.length===1)return [0.5];
        if(mode==='outage')throw Error('offline');
        return mode==='missing'?[null,0.8]:[0.2,0.8];
      }}});
    const result=await planDynamicResearch({...tripRequest,preferences:{desiredFeatures:['forest']}},
      d,{limits:{...DYNAMIC_LIMITS,accessChecks:mode==='budget'?1:3}});
    assert.deepEqual(samples,mode==='budget'?[1]:[1,2]);
    assert.equal(result.alternatives[0].statistics.distanceMeters,mode==='mapped'?24000:22000);
    assert.equal(result.alternatives[0].guide,undefined);
    assert.equal(result.counts.routes,3);
  }
});

test('full multi-day primary can still bypass pavement on the compact route using one archived fork',async()=>{
  const coordinate={latitude:47.002,longitude:11.015},id='osm:node:900';
  const fork={osmId:id,coordinate,activityType:'hiking',relationship:'shared_node_on_trail_paths',trailJunction:true,
    evidence:[{id,coordinate},...[1,2].map(n=>({id:'osm:way:'+n,nodeIds:[900,n],highway:'path'}))]
      .map(e=>({...e,version:1,snapshotAt:'2026-10-10T12:00:00Z'}))};
  const near=place(51,47,11.004);
  for(const mode of ['gain','missing','missed','outage']) {
    const d=deps({turns:[[fc('r','route_itinerary',{placeIds:ids([near,P2,P3]),requiredPlaceIds:ids([near,P3])})]],
      registry:[near,P2,P3],extra:{planHikingTrips:true,archivedNearby:async()=>[[fork]]},
      route:input=>{
        const result=measure(input,{elevation:()=>100});
        const shaped=input.places.some(p=>p.id===id);
        if(shaped&&mode==='outage')throw Error('offline');
        if(shaped&&mode==='missed')result.stopVisits[0].targetReached=false;
        const last=result.path.points.coordinates.length-1;
        result.path.details={road_class:[[0,shaped?10:22,'residential']],
          surface:shaped?[[0,10,'paved'],[10,last,mode==='missing'?'other':'gravel']]:[[0,last,'paved']]};
        return result;
      }});
    const result=await planDynamicResearch(tripRequest,d);
    assert.deepEqual(d.routeCalls.at(-1),[near.id,id,P3.id]);
    assert.ok(d.routeCalls.length<=4);
    const [option]=result.alternatives;
    assert.deepEqual(ids(option.places),ids([near,P3]));
    assert.deepEqual(option.stopVisits.map(v=>v.placeId),ids([near,P3]));
    assert.equal(option.path.details.road_class[0][1],mode==='gain'?10:22,mode);
  }
});

test('three required stops survive a two-fork archive bypass, including rejected trials',async()=>{
  const selected=[place(51,47,11.008),place(52,47,11.05),place(53,47,11.055)];
  const fork=(n,longitude,latitude=47.002)=>{
    const coordinate={latitude,longitude},osmId='osm:node:'+n;
    return {osmId,coordinate,activityType:'hiking',relationship:'shared_node_on_trail_paths',trailJunction:true,
      evidence:[{id:osmId,coordinate},...[1,2].map(i=>({id:'osm:way:'+i,nodeIds:[n,i],highway:'track'}))]
        .map(e=>({...e,version:1,snapshotAt:'2026-10-10T12:00:00Z'}))};
  };
  for(const mode of ['gain','missed','repeat','opposite','disconnected','excess','provider','surface-gap','hidden-miss']) {
    const d=deps({turns:[[fc('r','route_itinerary',{placeIds:ids(selected),requiredPlaceIds:ids(selected)})]],
      variants:false,registry:selected,extra:{planHikingTrips:true,archivedNearby:async probes=>{
        assert.equal(probes.length,3);
        const a=fork(901,11.02),b=fork(902,11.04,mode==='opposite'?46.998:47.002);
        const network=new Map([a,b].map(({osmId,coordinate})=>[osmId,{coordinate,edges:new Map()}]));
        if(mode!=='disconnected')network.get(a.osmId).edges.set(b.osmId,mode==='excess'?4500:1520);
        return {groups:[[],[a],[b]],network};
      }},route:input=>{
        const result=measure(input,{elevation:()=>50});
        const shaped=input.places.length>3;
        result.geometryProvider=shaped&&mode==='provider'?'openrouteservice':'geoapify';
        result.metrics={backtrackingRatio:shaped&&mode==='repeat'?0.05:0};
        result.waypointChecks=Array.from({length:input.places.length+2},(_,waypointIndex)=>({waypointIndex}));
        if(shaped&&mode==='missed')result.stopVisits.at(-1).targetReached=false;
        if(shaped&&mode==='hidden-miss')result.stopVisits[1].targetReached=false;
        const last=result.path.points.coordinates.length-1;
        result.path.details={road_class:[[9,shaped?19:36,'residential']],
          surface:shaped?[[0,14,'paved'],[mode==='surface-gap'?35:15,last,'gravel']]:[[0,33,'paved'],[34,last,'gravel']]};
        return result;
      }});
    const result=await planDynamicResearch(tripRequest,d);
    assert.deepEqual(ids(result.places),ids(selected));
    assert.deepEqual(result.stopVisits.map(v=>v.placeId),ids(selected));
    if(['opposite','disconnected','excess'].includes(mode)){assert.equal(d.routeCalls.length,1,mode);continue;}
    assert.deepEqual(d.routeCalls[1],[selected[0].id,'osm:node:901','osm:node:902',selected[1].id,selected[2].id]);
    assert.equal(result.path.details.road_class[0][1],mode==='gain'?19:36,mode);
    if(mode==='gain') {
      assert.equal(result.circuitEvidence.shapingTargets.length,2);
      assert.deepEqual(result.waypointChecks.map(c=>c.waypointIndex),[0,1,2,3,4]);
    }
  }
});

test('multi-day compares a second highlight sequence before review and preserves the checked winner',async()=>{
  const fixed=place(41,47,11.012),optional=place(42,47.004,11.023),last=place(43,47,11.046);
  const middle=place(44,47,11.03,'lake');
  const selected=[fixed,optional,last],alternate=[fixed,middle,last];
  for(const mode of ['gain','pin','rejected','missing','wrong-provider','unreached','budget','forest','unknown-forest',
    'worse-forest','outage','climb','explicit','named-trail','surface','worse-road','no-switch']) {
    const required=mode==='pin'?selected:[fixed];
    const request=structuredClone(tripRequest);
    if(mode==='explicit')request.intent.targetDistanceKm=6;
    if(mode==='named-trail')request.understanding.namedTrails=['Example trail'];
    if(mode.includes('forest'))request.preferences={desiredFeatures:['forest']};
    let reviewed;
    const d=deps({turns:[[fc('r','route_itinerary',{placeIds:ids(selected),requiredPlaceIds:ids(required)})]],
      variants:false,registry:[...selected,middle],extra:{planHikingTrips:true,
        ...(mode.includes('forest')?{forestLookup:async paths=>mode==='unknown-forest'?null:
          (mode==='worse-forest'?[0.7,0.2]:[0.2,0.7]).slice(0,paths.length)}:{})},
      reviewPlan:async c=>{reviewed=ids(c.selectedPlaces);return complete;},
      route:input=>{
        const alt=input.places.some(p=>p.id===middle.id);
        if(alt&&mode==='outage')throw Error('offline');
        if(alt&&mode==='rejected')return {accepted:false,reasonCode:'routing_failure'};
        const r=measure(input,{elevation:()=>alt&&mode==='climb'?900:100});
        r.geometryProvider=alt&&mode==='wrong-provider'?'openrouteservice':'geoapify';
        r.metrics={backtrackingRatio:0};
        const end=r.path.points.coordinates.length-1;
        const road=alt?(mode==='worse-road'?24:mode==='no-switch'?18:4):18;
        r.path.details={road_class:[[0,road,'residential'],[road,end,'track']],
          surface:alt&&mode==='surface'?[[0,end,'asphalt']]:[[0,road,'asphalt'],[road,end,'gravel']]};
        if(alt&&mode==='missing')delete r.path.details.surface;
        if(alt&&mode==='unreached')r.stopVisits[0].targetReached=false;
        return r;
      }});
    const result=await planDynamicResearch(request,d,{limits:mode==='budget'?{...DYNAMIC_LIMITS,routes:4}:DYNAMIC_LIMITS});
    const winner=['gain','forest'].includes(mode)?alternate:selected;
    assert.deepEqual(ids(result.places),ids(winner),mode);
    assert.deepEqual(reviewed,ids(winner),mode);
    assert.deepEqual(result.stopVisits.map(v=>v.placeId),ids(winner),mode);
    assert.equal(d.routeCalls.length,['pin','budget','explicit','named-trail'].includes(mode)?1:2,mode);
    if(d.routeCalls.length===2)assert.deepEqual(d.routeCalls[1],ids(alternate),mode);
  }
});
