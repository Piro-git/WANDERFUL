import test from 'node:test';
import assert from 'node:assert/strict';
import {planDynamicResearch,REVISION_UNFINISHED_LIMITATION} from '../src/dynamicResearch/planner.js';

const anchor={latitude:51.8,longitude:10.6};
const place=(id,name,category,latitude,longitude)=>({id:`osm:node:${id}`,name,category,coordinate:{latitude,longitude},source:{provider:'openstreetmap',url:`https://www.openstreetmap.org/node/${id}`}});
const falls=place(1,'Ilsefälle','waterfall',51.82,10.66),peak=place(2,'Brocken','peak',51.84,10.62);
const request={prompt:'Flache Rundwanderung mit Wasserfall',researchMode:'mapped_places',anchor,end:null,locale:'de',
  intent:{routeType:'loop',activityType:'hiking',targetDistanceKm:12,difficulty:null},
  constraints:{maximumDistanceKm:null,maximumDurationMinutes:null,maximumElevationGainMeters:null,hardAvoidances:[]},
  preferences:{desiredFeatures:[],avoidFeatures:[],targetDurationMinutes:null,distanceOrigin:'prompt',preferenceOrigin:'prompt'},
  understanding:{mustVisitPlaces:[],companions:[],wishes:[],wishKinds:['waterfall']}};
const call=(id,name,args)=>({type:'function_call',id,name,arguments:args});
const through=stops=>[[anchor.longitude,anchor.latitude],...stops.map(p=>[p.coordinate.longitude,p.coordinate.latitude]),[anchor.longitude,anchor.latitude]];
const revise={decision:'revise',summary:'A flatter circuit may fit better.',remainingWishes:['flat'],evidenceIds:[]};

function fixture({secondTurn,secondReview}) {
  const seen={turns:0,routes:0,reviews:0};
  const deps={search:async()=>[falls,peak],
    interact:async()=>{seen.turns++;
      if(seen.turns===1)return {steps:[call('r1','route_itinerary',{placeIds:[falls.id]})]};
      return secondTurn(seen);},
    route:async({places})=>{seen.routes++;return {accepted:true,path:{points:{coordinates:through(places)}},
      statistics:{distanceMeters:12400,durationSeconds:13000,elevationGainMeters:420},limitations:['Routes are planning aids.']};},
    reviewPlan:async context=>{seen.reviews++;return seen.reviews===1?revise:secondReview(context);}};
  return {seen,deps};
}

test('a revision that cannot finish delivers the reviewed route as a partial match',async()=>{
  // The model's correction turn is malformed, which ends planning.
  const {seen,deps}=fixture({secondTurn:async()=>({steps:[call('x','not_a_tool',{})]})});
  const result=await planDynamicResearch(request,deps);
  assert.equal(result.accepted,true);assert.equal(result.plannerSource,'gemini_tools');
  assert.deepEqual(result.places.map(p=>p.name),['Ilsefälle']);
  assert.equal(result.statistics.distanceMeters,12400);
  assert.equal(result.qualityReview.decision,'partial');assert.ok(result.qualityReview.remainingWishes.length>0);
  assert.ok(result.limitations.includes(REVISION_UNFINISHED_LIMITATION));
  assert.deepEqual(result.wishCoverage.items.map(i=>[i.wish,i.status]),[['waterfall','on_route']]);
  assert.deepEqual([seen.routes,seen.reviews],[1,1],'no extra provider call');
});

test('without a pending revision, a reviewer rejection or a cancellation, nothing is delivered',async()=>{
  // The reviewer rejects the revised itinerary: the earlier one is not offered instead.
  const rejected=fixture({secondTurn:async seen=>seen.turns===2?{steps:[call('r2','route_itinerary',{placeIds:[peak.id]})]}:{steps:[]},
    secondReview:async()=>({decision:'reject',summary:'Not defensible.',remainingWishes:['waterfall'],evidenceIds:[]})});
  await assert.rejects(planDynamicResearch(request,rejected.deps),{code:'research_no_acceptable_route'});
  // The caller cancels while the correction runs.
  const controller=new AbortController();
  const cancelled=fixture({secondTurn:async()=>{controller.abort();return {steps:[]};}});
  await assert.rejects(planDynamicResearch(request,cancelled.deps,{signal:controller.signal}),{code:'request_cancelled'});
  // No itinerary was ever reviewed: the failure stays a failure.
  const never={...fixture({secondTurn:async()=>({steps:[]})}).deps,interact:async()=>({steps:[]})};
  await assert.rejects(planDynamicResearch(request,never),{code:'model_did_not_finish_route'});
});

test('the overall deadline during the revision still delivers the reviewed route',async()=>{
  const {DYNAMIC_LIMITS}=await import('../src/dynamicResearch/planner.js');
  // The correction turn never answers; the planner's own deadline ends it.
  const {deps}=fixture({secondTurn:()=>new Promise(()=>{})});
  const started=Date.now();
  // Long enough that a revision is still allowed when the review asks for it.
  const result=await planDynamicResearch(request,deps,{limits:{...DYNAMIC_LIMITS,deadlineMs:4000}});
  assert.equal(result.qualityReview.decision,'partial');
  assert.ok(result.limitations.includes(REVISION_UNFINISHED_LIMITATION));
  assert.ok(Date.now()-started<8000);
});

test('a named destination the revision could not find is still reported',async()=>{
  const {deps}=fixture({secondTurn:async seen=>seen.turns===2?{steps:[call('n','resolve_named_place',{name:'Wilseder Berg',radiusMeters:9000})]}:{steps:[]}});
  deps.resolve=async()=>({state:'no_match_in_region'});
  const result=await planDynamicResearch(request,deps);
  assert.equal(result.qualityReview.decision,'partial');
  const missing=result.wishCoverage.items.find(i=>i.wish==='Wilseder Berg');
  assert.deepEqual([missing?.status,missing?.reason],['not_found','no_match']);
});

// Reviewer reproduction: the reviewer asks for a revision, and the revision turn looks up the
// castle with malformed arguments. main delivered the earlier route without the castle; a
// mandatory or user-named lookup that never finished validation now leaves the failure as is.
for(const [name,lookup,named,batch] of [
  ['required true',{name:'Raven Castle',radiusMeters:20001,required:true},false,'alone'],
  ['required omitted',{name:'Raven Castle',radiusMeters:20001},false,'alone'],
  ['required omitted beside route_itinerary',{name:'Raven Castle',radiusMeters:20001},false,'route'],
  ['user-named alias marked optional',{name:'Raven Castle, Testshire',radiusMeters:20001,required:false},true,'alone']
])test('a malformed mandatory lookup during a revision delivers no earlier route: '+name,async()=>{
  const {seen,deps}=fixture({secondTurn:async()=>({steps:[call('castle','resolve_named_place',lookup),
    ...(batch==='route'?[call('r2','route_itinerary',{placeIds:[falls.id]})]:[])]})});
  let resolutions=0;deps.resolve=async()=>{resolutions++;return {state:'no_match_in_region'};};
  const named_=named?{...request,understanding:{...request.understanding,mustVisitPlaces:['Raven Castle','Ilsefälle']}}:request;
  await assert.rejects(planDynamicResearch(named_,deps),{code:batch==='route'?'invalid_tool_call':'invalid_tool_arguments'});
  assert.deepEqual([seen.routes,seen.reviews,resolutions],[1,1,0]);
});

test('a malformed optional lookup during a revision still delivers the reviewed route, as on main',async()=>{
  const {seen,deps}=fixture({secondTurn:async()=>({steps:[call('cafe','resolve_named_place',{name:'Cafe',radiusMeters:20001,required:false})]})});
  const result=await planDynamicResearch(request,deps);
  assert.equal(result.qualityReview.decision,'partial');
  assert.ok(result.limitations.includes(REVISION_UNFINISHED_LIMITATION));
  assert.deepEqual([seen.routes,seen.reviews],[1,1]);
});

const STRETCH={kind:'forest',fromMeters:1000,toMeters:3400};
const withContext=deps=>({...deps,surroundings:async()=>({forest:0.4,water:null,stretches:[STRETCH]}),
  highlightLookup:async(coordinates,{wide})=>wide?[{...place(9,'Bank am Hang','viewpoint',51.8205,10.659),origin:'archive'}]:[]});

test('the route before a revision and the application route also tell woods and places along the way',async()=>{
  const wide={...request,clientFeatures:['trail_highlights']},broken=async()=>({steps:[call('x','not_a_tool',{})]});
  const before=await planDynamicResearch(wide,withContext(fixture({secondTurn:broken}).deps));
  assert.ok(before.limitations.includes(REVISION_UNFINISHED_LIMITATION));
  assert.deepEqual(before.stretches,[STRETCH]);assert.match(JSON.stringify(before.guide),/40 %/);
  // An older app never asked for the parts.
  assert.equal((await planDynamicResearch(request,withContext(fixture({secondTurn:broken}).deps))).stretches,undefined);
  // A map that cannot be read leaves the route as it is.
  const offline=await planDynamicResearch(wide,{...withContext(fixture({secondTurn:broken}).deps),surroundings:async()=>{throw Error('offline');}});
  assert.equal(offline.accepted,true);assert.equal(offline.stretches,undefined);
  const own=await planDynamicResearch(wide,{...withContext(fixture({secondTurn:broken}).deps),interact:async()=>({steps:[]}),applicationFallback:true});
  assert.equal(own.plannerSource,'application_selection');assert.deepEqual(own.stretches,[STRETCH]);
});

test('a reviewed route without the wish gives way to a free loop that has it',async()=>{
  const {DYNAMIC_LIMITS}=await import('../src/dynamicResearch/planner.js');
  const near=place(3,'Kleine Fälle','waterfall',51.815,10.6);
  // Both stops together retrace. The reviewer asks for the waterfall, and the correction uses the last route.
  const run=async change=>{
    const {seen,deps}=fixture({});
    const measure=deps.route;
    const result=await planDynamicResearch(request,{...deps,search:async()=>[peak,near],loopReturns:async()=>null,
      interact:async()=>{seen.turns++;return {steps:[call('r'+seen.turns,'route_itinerary',{placeIds:seen.turns===1?[peak.id]:[near.id,peak.id]})]};},
      route:async input=>{const measured=await measure(input);return input.places.length>1?{accepted:false,reasonCode:'excessive_backtracking',statistics:measured.statistics}:measured;},...change},
      {limits:{...DYNAMIC_LIMITS,routes:3}});
    return {seen,result};
  };
  const free=await run({applicationFallback:true,fallbackRoutes:2});
  assert.deepEqual(free.result.places.map(p=>p.name),['Kleine Fälle']);assert.equal(free.result.plannerSource,'application_selection');
  assert.deepEqual(free.result.wishCoverage.items.map(i=>[i.wish,i.status]),[['waterfall','on_route']]);
  // Where routes cost money the reviewed route is delivered as before.
  const paid=await run({applicationFallback:true});
  assert.deepEqual(paid.result.places.map(p=>p.name),['Brocken']);assert.ok(paid.seen.routes<free.seen.routes);
  assert.ok(paid.result.limitations.includes(REVISION_UNFINISHED_LIMITATION));
});
