import test from 'node:test';
import assert from 'node:assert/strict';
import {llmPlanningAdapterError} from '../src/llmPlanning/adapters/adapterErrors.js';
import {createLLMFirstPlanningEndpoint} from '../src/llmPlanning/llmFirstPlanningEndpoint.js';
import {validateDynamicRequest} from '../src/dynamicResearch/contract.js';
import {createGeminiResearchInteraction} from '../src/dynamicResearch/gemini.js';
import {createPlanningCallBudget} from '../src/dynamicResearch/callBudget.js';
import {createDynamicCircuitRouter} from '../src/dynamicResearch/circuitRouting.js';
import {createDynamicItineraryRouter} from '../src/dynamicResearch/routing.js';
import {distanceMeters} from '../src/dynamicResearch/places.js';
import {InMemoryAppAttestRepository} from '../src/appAttest/appAttestRepository.js';
import {createRouteSessionAuthorizer} from '../src/appAttest/routeSessionAuthorizer.js';
import {hashOpaqueValue} from '../src/appAttest/clientData.js';
import {randomUUID} from 'node:crypto';
const request={schemaVersion:3,parserSource:'remoteAI',prompt:'Walk from the village to a viewpoint and return before lunch.',anchor:{latitude:57.2,longitude:-4.7},end:null,
 intent:{activityType:'hiking',routeType:'loop',targetDistanceKm:6,difficulty:null},constraints:{maximumDistanceKm:null,maximumDurationMinutes:null,maximumElevationGainMeters:null,hardAvoidances:[]}};
const env={NODE_ENV:'test',LLM_FIRST_PLANNING_ENABLED:'true',INTENT_PROVIDER_ENABLED:'true',ROUTE_PROVIDER_ENABLED:'true',DYNAMIC_RESEARCH_ENABLED:'true',
 DYNAMIC_RESEARCH_BUDGET_APPROVAL_ID:'offline-fixture-only',DYNAMIC_RESEARCH_DAILY_REQUEST_LIMIT:'2',
 ROUTE_GLOBAL_MAX_COST:'24',APP_ATTEST_INSTALLATION_MAX_COST:'24',
 ROUTE_GLOBAL_WINDOW_SECONDS:'86400',APP_ATTEST_INSTALLATION_WINDOW_SECONDS:'86400'};
const point=(latitude,longitude)=>({latitude,longitude});
const mappedPlace=(n,coordinate)=>({id:`osm:node:${n}`,name:`Fixture stop ${n}`,coordinate,category:'viewpoint',source:{provider:'openstreetmap'}});
function routedFixture(points,snaps,roadClass){
 const line=values=>({type:'LineString',coordinates:values.map(p=>[p.longitude,p.latitude])});
 const distance=points.slice(1).reduce((sum,p,i)=>sum+distanceMeters(points[i],p),0);
 return {provider:'graphhopper',snapped_waypoints:line(snaps),paths:[{distance,time:Math.round(distance*600),
  ascend:0,descend:0,points:line(points),instructions:[],details:{road_class:[[0,points.length-1,roadClass]]}}]};
}
function fixture() {
 let turn=0,releases=0,authorizations=0;const logs=[];
 const calls=[['search_places',{radiusMeters:4000,kinds:['viewpoint']}],['route_itinerary',{placeIds:['osm:node:1']}]];
 const dependencies={interact:async()=>{const action=calls[turn++];return {steps:action?[{type:'function_call',id:`c${turn}`,name:action[0],arguments:action[1]}]:[]};},
  search:async()=>[{id:'osm:node:1',name:'Mapped hill',category:'viewpoint',coordinate:{latitude:57.21,longitude:-4.7},source:{provider:'openstreetmap'}}],enrich:async()=>null,
  route:async()=>({accepted:true,geometryProvider:'graphhopper',statistics:{distanceMeters:6100},limitations:[]})};
 const options={env,logger:{info:entry=>logs.push(entry)},dynamicResearchDependencies:dependencies,
  authorizer:{authorize:async()=>{authorizations++;return {authorized:true,limitsConsumed:true,rateLimitKey:'offline',release:async()=>{releases++;}};}}};
 return {options,logs,counts:()=>({turn,releases,authorizations})};
}
test('schema 3 passes original prompt through authorized tool loop with no fallback',async()=>{
 const f=fixture();const result=await createLLMFirstPlanningEndpoint(f.options)(request);
 assert.equal(result.statusCode,200);assert.equal(result.payload.schemaVersion,3);assert.equal(result.payload.route.plannerSource,'gemini_tools');
 assert.deepEqual(f.counts(),{turn:2,releases:1,authorizations:1});
 assert.equal(f.logs.at(-1).fallbackAttemptCount,0);assert.ok(!JSON.stringify(f.logs).includes(request.prompt));
});

for(const required of [false,true])test('40 km ride with a missed '+(required?'required':'optional')+' stop',async()=>{
 const f=fixture(),deps=f.options.dynamicResearchDependencies;
 const anchor=point(50,10),north=point(50.1,10),far=point(50.1,10.12),east=point(50,10.12);
 const snap=point(50,10.04),missed=mappedPlace(1,point(50.00097,10.04));
 const stops=[missed,mappedPlace(2,north),mappedPlace(3,far),mappedPlace(4,east)];
 deps.search=async()=>stops;
 deps.phaseMaximumMs={};
 if(required){
  const interact=deps.interact;
  deps.interact=async(...args)=>{
   const result=await interact(...args);
   const step=result.steps[0];
   if(step?.name==='route_itinerary')step.arguments.requiredPlaceIds=[missed.id];
   return result;
  };
 }
 const calls=[];
 deps.route=createDynamicItineraryRouter({provider:{route:async spec=>{
  calls.push(spec);
  assert.equal(spec.profile,'bike');
  if(calls.length===1)return routedFixture([anchor,snap,anchor,north,far,east,anchor],
    [anchor,snap,anchor],'cycleway');
  return routedFixture([anchor,north,far,east,anchor],spec.points,'cycleway');
 }}});
 deps.routeCandidates=createDynamicCircuitRouter({route:deps.route});
 const result=await createLLMFirstPlanningEndpoint(f.options)({...request,anchor,
  prompt:'40 km Radtour ab Leipzig, eher flach',locale:'de',intent:{...request.intent,activityType:'biking',targetDistanceKm:40}});
 const [firstAttempt]=f.logs.at(-1).diagnosticRouteAttempts;
 assert.equal(firstAttempt.waypointFailures[0].thresholdMeters,100);
 assert.equal(Math.round(firstAttempt.waypointFailures[0].distanceMeters),108);
 if(required){
  assert.equal(result.statusCode,422);
  assert.match(result.payload.error.message,/erforderlichen Stopp/);
  assert.equal(calls.length,1);
  return;
 }
 assert.equal(result.statusCode,200,JSON.stringify(result.payload.error));
 assert.equal(calls.length,2);
 assert.equal(f.counts().turn,2,'the application repairs the circuit without a model revision turn');
 assert.equal(result.payload.route.plannerSource,'application_selection');
 assert.equal(result.payload.route.counts.routes,2);
 assert.ok(result.payload.route.statistics.distanceMeters>38000&&result.payload.route.statistics.distanceMeters<41000);
 assert.equal(result.payload.route.metrics.backtrackingRatio,0);
 assert.ok(result.payload.route.places.length>=2);
 assert.ok(result.payload.route.places.every(p=>p.id!==missed.id));
});

for(const shape of ['parallel paths','shared stem','shared stem detour','out and back'])test('valley loop geometry: '+shape,async()=>{
 const f=fixture(),deps=f.options.dynamicResearchDependencies;
 if(shape==='shared stem detour'){
  f.options.env={...env,DYNAMIC_RESEARCH_MAX_GENERATIONS:'4'};
  const interact=deps.interact;
  deps.interact=async history=>{
   const before=f.counts().turn;
   const result=await interact(history);
   if(before<2)return result;
   return {steps:[{type:'function_call',name:'route_itinerary',id:`repeat-${before}`,arguments:{placeIds:['osm:node:1']}}]};
  };
 }
 const sharedStem=shape.startsWith('shared stem');
 const anchor=point(0,0),far=point(sharedStem?0.08:0.09,0),neck=point(0.06,0);
 const stop=shape==='shared stem detour'?point(0.02,0):far;
 const points=shape==='parallel paths'?[anchor,far,point(0.09,0.00005),point(0,0.00005),anchor]:
  sharedStem?[anchor,...(stop===far?[]:[stop]),neck,point(0.06,0.01),point(0.08,0.01),far,neck,anchor]:
  [anchor,far,anchor];
 deps.search=async()=>[mappedPlace(1,stop)];
 deps.route=createDynamicItineraryRouter({provider:{route:async spec=>{
  assert.equal(spec.profile,'foot');
  return routedFixture(points,spec.points,'path');
 }}});
 const result=await createLLMFirstPlanningEndpoint(f.options)({...request,anchor,
  prompt:'20 km day hike in Yosemite Valley',intent:{...request.intent,targetDistanceKm:20}});
 if(shape==='parallel paths'){
  assert.equal(result.statusCode,200,JSON.stringify(result.payload.error));
  assert.equal(result.payload.route.metrics.backtrackingRatio,0);
 }else{
  assert.equal(result.statusCode,422);
  assert.equal(result.payload.route,undefined);
  assert.equal(result.payload.error.code,'research_no_acceptable_route');
  assert.match(result.payload.error.message,/repeated too much.*out-and-back/);
  const [attempt]=f.logs.at(-1).diagnosticRouteAttempts;
  assert.equal(attempt.reasonCode,shape==='shared stem detour'?'excessive_detour':'excessive_backtracking');
  assert.equal(attempt.backtrackingEvidence.threshold,0.45);
  assert.ok(attempt.backtrackingEvidence.ratio>(sharedStem?0.65:0.99));
  if(shape==='shared stem detour')assert.equal(f.logs.at(-1).diagnosticCode,'research_budget_exhausted');
 }
});

for(const mode of ['corrected','repeated','generation cap'])test('Lüneburg search arguments: '+mode,async()=>{
 const f=fixture(),deps=f.options.dynamicResearchDependencies;
 if(mode==='generation cap')f.options.env={...env,DYNAMIC_RESEARCH_MAX_GENERATIONS:'1'};
 const budget=createPlanningCallBudget({google:8,graphhopper:2,selection:4});
 deps.callBudget=budget;
 const invalid={radiusMeters:20001,kinds:['viewpoint'],extra:'synthetic invalid field'};
 const signature={type:'thought',signature:'opaque-fixture-thought'};
 const tool=(id,name,args)=>({type:'function_call',id,name,arguments:args});
 const initialCall=tool('invalid','search_places',invalid);
 let turns=0,searches=0,routes=0;
 deps.interact=createGeminiResearchInteraction({apiKey:'offline-fixture',model:'gemini-3.8-flash',fetchImpl:async(_url,init)=>{
  budget.reserveAttempt('google','itinerary');
  const {input}=JSON.parse(init.body);
  turns++;
  if(turns===1)return Response.json({status:'requires_action',steps:[signature,initialCall]});
  if(turns===2){
   assert.deepEqual(input.find(step=>step.type==='thought'),signature);
   assert.deepEqual(input.find(step=>step.type==='function_call'),initialCall);
   const feedback=input.find(step=>step.type==='function_result');
   assert.equal(feedback.call_id,'invalid');
   assert.equal(feedback.name,'search_places');
   const result=JSON.parse(feedback.result[0].text);
   assert.equal(result.error,'invalid_tool_arguments');
   assert.equal(result.reason,'search_schema');
   assert.match(result.instruction,/250 to 20000/);
   assert.doesNotMatch(JSON.stringify(result),/synthetic invalid field/);
   return Response.json({status:'requires_action',steps:[tool('repair','search_places',mode==='repeated'?invalid:{radiusMeters:7500,kinds:['viewpoint']})]});
  }
  assert.equal(turns,3);
  return Response.json({status:'requires_action',steps:[tool('route','route_itinerary',{placeIds:['osm:node:1']})]});
 }});
 const search=deps.search,route=deps.route;
 deps.search=async args=>{searches++;assert.equal(args.radiusMeters,7500);return search(args);};
 deps.route=async args=>{routes++;return route(args);};
 const result=await createLLMFirstPlanningEndpoint(f.options)({...request,locale:'de',
  prompt:'15 km Rundwanderung ab Lüneburg mit Aussicht',intent:{...request.intent,targetDistanceKm:15}});
 if(mode==='corrected'){
  assert.equal(result.statusCode,200);
  assert.equal(result.payload.route.counts.generations,3);
  assert.equal(result.payload.route.counts.toolCalls,3);
  assert.equal(searches,1);
  assert.equal(routes,1);
 }else{
  assert.equal(result.statusCode,mode==='repeated'?503:422);
  assert.equal(result.payload.error.code,mode==='repeated'?'research_unavailable':'research_budget_exhausted');
  if(mode==='repeated')assert.match(result.payload.error.message,/konkreten Startpunkt/);
  assert.equal(searches,0);
  assert.equal(routes,0);
 }
 const expectedTurns={'corrected':3,'repeated':2,'generation cap':1}[mode];
 assert.equal(turns,expectedTurns);
 assert.equal(budget.snapshot().used.selection,expectedTurns);
 assert.equal(f.counts().releases,1);
});
test('Everest summit gets a safety refusal before research while base camp is eligible',async()=>{
 const f=fixture(),endpoint=createLLMFirstPlanningEndpoint(f.options);
 for(const [prompt,locale,copy] of [['Summit of Mount Everest','en',/high-altitude mountaineering/],
   ['Zum Gipfel des Mount Everest','de',/Höhenbergsteiger-Expedition/]]) {
  const result=await endpoint({...request,prompt,locale});
  assert.equal(result.statusCode,422);assert.equal(result.payload.error.code,'expedition_mountaineering');
  assert.match(result.payload.error.message,copy);
 }
 assert.equal(f.counts().turn,0);
 const result=await endpoint({...request,prompt:'Hike to Everest Base Camp and see the summit'});
 assert.equal(result.statusCode,200);
});
test('required wish kinds are accepted only as a marked subset of the wished kinds',()=>{
  const understanding={mustVisitPlaces:[],companions:[],wishes:[],wishKinds:['waterfall','castle']};
  const body=u=>({...request,understanding:{...understanding,...u}});
  assert.deepEqual(validateDynamicRequest(body({requiredWishKinds:['castle']})).understanding.requiredWishKinds,['castle']);
  assert.deepEqual(validateDynamicRequest(body({requiredWishKinds:[]})).understanding.requiredWishKinds,[]);
  assert.equal(validateDynamicRequest(body({})).understanding.requiredWishKinds,undefined);
  for(const requiredWishKinds of [['lake'],['castle','castle'],['Castle'],'castle',null])
    assert.throws(()=>validateDynamicRequest(body({requiredWishKinds})),{code:'invalid_request'});
  const {wishKinds,...withoutKinds}=understanding;
  assert.throws(()=>validateDynamicRequest({...request,understanding:{...withoutKinds,requiredWishKinds:['castle']}}),{code:'invalid_request'});
});

test('schema 3 preserves an explicit en/de UI locale and the exact older request shape',()=>{
 assert.deepEqual(validateDynamicRequest(request),request);
 for(const locale of ['en','de']) {
  const body={...request,locale};const parsed=validateDynamicRequest(body);
  assert.deepEqual(parsed,body);assert.notEqual(parsed,body);
 }
});
for(const locale of [null,'fr','de-DE','DE',' en ',42,{},['de']])test(`unsupported locale ${JSON.stringify(locale)} is rejected before authorization or providers`,async()=>{
 const f=fixture();const result=await createLLMFirstPlanningEndpoint(f.options)({...request,locale});
 assert.equal(result.statusCode,400);assert.equal(result.payload.error.code,'invalid_request');
 assert.deepEqual(f.counts(),{turn:0,releases:0,authorizations:0});
});
test('changing locale cannot replay a consumed dynamic request ID or reserve another provider call',async()=>{
 const repository=new InMemoryAppAttestRepository();const token=Buffer.alloc(32,9).toString('base64url');
 await repository.createRouteSession({tokenHash:hashOpaqueValue(token),installationId:'offline-installation',expiresAt:Date.now()+300000,maximumCost:24});
 const f=fixture();f.options.authorizer=createRouteSessionAuthorizer({repository,env});
 const context={headers:{authorization:`TrailMindRouteSession ${token}`,'x-trailmind-request-id':randomUUID()}};
 const endpoint=createLLMFirstPlanningEndpoint(f.options);
 assert.equal((await endpoint({...request,locale:'en'},context)).statusCode,200);
 const replay=await endpoint({...request,locale:'de'},context);
 assert.equal(replay.statusCode,409);assert.equal(replay.payload.error.code,'request_replayed');
 assert.equal(f.counts().turn,2);assert.equal(repository.sessions.get(hashOpaqueValue(token)).remainingCost,12);
 assert.equal(repository.globalActiveByScope.get('route'),0);
});
test('an operator generation ceiling stops the endpoint before another provider generation or route',async()=>{
 const f=fixture();f.options.env={...env,DYNAMIC_RESEARCH_MAX_GENERATIONS:'1'};
 let routes=0;f.options.dynamicResearchDependencies.route=async()=>{routes++;assert.fail('route after budget exhaustion');};
 const result=await createLLMFirstPlanningEndpoint(f.options)(request);
 assert.notEqual(result.statusCode,200);assert.equal(f.counts().turn,1);
 assert.equal(routes,0);assert.equal(f.counts().releases,1);
});
test('new path is default off and rejects local-parser claims before provider work',async()=>{
 for(const [body,settings] of [[request,{...env,DYNAMIC_RESEARCH_ENABLED:undefined}],[{...request,parserSource:'localParser'},env],[{...request,extra:true},env]]) {
  const f=fixture();const result=await createLLMFirstPlanningEndpoint({...f.options,env:settings})(body);
  assert.notEqual(result.statusCode,200);assert.equal(f.counts().turn,0);
 }
});
test('hard unsupported request releases authorization without model or routing calls',async()=>{
 const f=fixture();const result=await createLLMFirstPlanningEndpoint(f.options)({...request,constraints:{...request.constraints,hardAvoidances:['crowds']}});
 assert.equal(result.statusCode,422);assert.deepEqual(f.counts(),{turn:0,releases:1,authorizations:1});
});
test('failed model generation produces service failure and releases lease',async()=>{
 const f=fixture();f.options.dynamicResearchDependencies.interact=async()=>{throw new Error('private upstream content');};
 const result=await createLLMFirstPlanningEndpoint(f.options)(request);
 assert.equal(result.statusCode,500);assert.ok(!JSON.stringify(result).includes('private'));assert.equal(f.counts().releases,1);
});

for (const [code,status,expected] of [
 ['rate_limited',429,'rate_limited'], ['provider_rejected',503,'research_unavailable'],
 ['configuration_missing',503,'feature_unavailable'], ['cancelled',499,'cancelled']
]) test(`grounded provider ${code} retains its native service outcome and releases authorization`,async()=>{
 const f=fixture();let searches=0,routes=0;
 f.options.env={...env,DYNAMIC_WEB_RESEARCH_ENABLED:'true'};
 f.options.dynamicResearchDependencies.reviewPlan=async()=>({decision:'complete',summary:'Fixture assessment.',remainingWishes:[],evidenceIds:[]});
 f.options.dynamicResearchDependencies.researchWeb=async()=>{throw llmPlanningAdapterError(code);};
 f.options.dynamicResearchDependencies.search=async()=>{searches++;assert.fail('no places after failed research');};
 f.options.dynamicResearchDependencies.route=async()=>{routes++;assert.fail('no route after failed research');};
 const result=await createLLMFirstPlanningEndpoint(f.options)({...request,researchMode:'web_and_map',locationName:'Public village'});
 assert.equal(result.statusCode,status);assert.equal(result.payload.error.code,expected);
 assert.deepEqual(f.counts(),{turn:0,releases:1,authorizations:1});assert.equal(searches,0);assert.equal(routes,0);
 assert.equal(f.logs.at(-1).errorCode,expected);assert.ok(!JSON.stringify(result).includes('llm_planning_adapter_'));
});

for(const code of ['web_research_unverified','provider_unavailable','invalid_response','timed_out'])
test(`optional web failure ${code} permits independent map evidence and still runs review`,async()=>{
 const f=fixture();f.options.env={...env,DYNAMIC_WEB_RESEARCH_ENABLED:'true'};
 let reviews=0;
 f.options.dynamicResearchDependencies.reviewPlan=async context=>{
  reviews++;assert.equal(context.webResearch,null);
  return {decision:'complete',summary:'Fixture assessment.',remainingWishes:[],evidenceIds:[]};
 };
 f.options.dynamicResearchDependencies.researchWeb=async()=>{throw Object.assign(Error('private content'),{code});};
 const result=await createLLMFirstPlanningEndpoint(f.options)({...request,researchMode:'web_and_map',locationName:'Village',locale:'de'});
 assert.equal(result.statusCode,200);assert.equal(result.payload.route.webResearch,undefined);
 assert.equal(result.payload.route.webResearchStatus,'unavailable');
 assert.match(result.payload.route.limitations.join(' '),/Webquellen konnten nicht bestätigt werden/);
 assert.equal(reviews,1);assert.equal(f.counts().turn,2);assert.equal(f.counts().releases,1);
 assert.equal(f.logs.at(-1).diagnosticCode,code);
 assert.ok(!JSON.stringify([result,f.logs]).includes('private content'));
});


test('invalid final evidence fails closed without publishing route or provider text',async()=>{
 const f=fixture();f.options.env={...env,DYNAMIC_WEB_RESEARCH_ENABLED:'true'};
 const text='Synthetic private research text.';
 f.options.dynamicResearchDependencies.reviewPlan=async()=>({decision:'complete',summary:'Fixture assessment.',remainingWishes:[],evidenceIds:[]});
 f.options.dynamicResearchDependencies.researchWeb=async()=>({provider:'google_grounding',retrievedAt:'2026-09-09T00:00:00Z',
  observedSearchQueries:1,blocks:[{text,citations:[{url:'https://park.example.org/source',title:'Source',startIndex:0,endIndex:text.length}]}],
  searchSuggestions:['<div>Offline suggestions</div>'],retrievedSourceURLs:['https://park.example.org/source']});
 // The source stub lacks the canonical OSM record URL; final evidence must reject it.
 const result=await createLLMFirstPlanningEndpoint(f.options)({...request,researchMode:'web_and_map',locationName:'Village'});
 assert.equal(result.statusCode,503);assert.equal(result.payload.error.code,'research_unavailable');
 assert.equal(result.payload.route,undefined);assert.equal(f.counts().releases,1);
 for(const value of [result,f.logs])assert.ok(!JSON.stringify(value).includes(text));
});

test('quality exhaustion is a bounded no-match outcome, not an outage or an unreviewed route',async()=>{
 const f=fixture();let routes=0;
 f.options.dynamicResearchDependencies.route=async()=>{routes++;return {accepted:true,statistics:{distanceMeters:6100}};};
 f.options.dynamicResearchDependencies.reviewPlan=async()=>({decision:'reject',summary:'The checked route does not meet the important wishes.',remainingWishes:['A named destination is absent.'],evidenceIds:[]});
 const result=await createLLMFirstPlanningEndpoint(f.options)(request);
 assert.equal(result.statusCode,422);assert.equal(result.payload.error.code,'research_no_acceptable_route');
 assert.equal(result.payload.route,undefined);assert.equal(routes,1);assert.equal(f.counts().releases,1);
 assert.match(result.payload.error.message,/hard limits were preserved/);
});

test('private per-attempt diagnostics persist at endpoint completion and never enter public route payloads',async()=>{
 const f=fixture(),result=await createLLMFirstPlanningEndpoint(f.options)(request);
 assert.equal(result.statusCode,200);const d=f.logs.at(-1);
 assert.equal(d.diagnosticRouteAttempts.length,1);assert.equal(d.diagnosticRouteAttempts[0].accepted,true);
 assert.ok(Number.isFinite(d.diagnosticPhaseDurations.model));assert.ok(Number.isFinite(d.diagnosticPhaseDurations.route));
 assert.ok(!JSON.stringify(result.payload).includes('diagnostic'));
});
test('endpoint terminal backtracking evidence stays private and preserves research_no_acceptable_route',async()=>{
 const f=fixture();f.options.env={...env,DYNAMIC_RESEARCH_MAX_ROUTES:'1'};
 f.options.dynamicResearchDependencies.reviewPlan=async()=>assert.fail('review of rejected geometry');
 f.options.dynamicResearchDependencies.route=async()=>({accepted:false,reasonCode:'excessive_backtracking',backtrackingEvidence:{metricVersion:'reverse_arc_length_v2',ratio:1,threshold:0.45,totalLengthMeters:2000,repeatedLengthMeters:2000,coordinates:'PRIVATE'}});
 const result=await createLLMFirstPlanningEndpoint(f.options)(request);assert.equal(result.payload.error.code,'research_no_acceptable_route');
 assert.match(result.payload.error.message,/repeated too much of the same path/);
 assert.ok(!JSON.stringify(result.payload).includes('reverse_arc_length'));assert.ok(!JSON.stringify(result.payload).includes('PRIVATE'));
 assert.equal(f.logs.at(-1).diagnosticRouteAttempts[0].backtrackingEvidence.ratio,1);assert.ok(!JSON.stringify(f.logs).includes('PRIVATE'));
});

test('schema 3 returns a specific coverage message without exposing provider text',async()=>{
 const f=fixture();
 f.options.dynamicResearchDependencies.route=async()=>({accepted:false,reasonCode:'route_area_outside_coverage',
  providerBody:'opaque detail from the upstream'});
 const result=await createLLMFirstPlanningEndpoint(f.options)(request);
 assert.deepEqual(result,{statusCode:422,payload:{error:{code:'research_no_acceptable_route',
  message:'The routing provider does not cover the requested area. Choose a different start or destination.'}}});
});

for(const [locale,message] of [
 ['en','The checked loop routes could not reach the requested stops on this activity’s routing network. Try other stops or a nearby trailhead.'],
 ['de','Die geprüften Rundrouten konnten die gewünschten Stopps auf dem Wegenetz für diese Aktivität nicht erreichen. Versuche andere Stopps oder einen anderen Startpunkt.']
])test(`schema 3 explains unreachable loop stops in ${locale} after a model gives up`,async()=>{
 const f=fixture();
 const dependencies=f.options.dynamicResearchDependencies,interact=dependencies.interact;
 dependencies.interact=(...args)=>f.counts().turn<2?interact(...args):{steps:[]};
 dependencies.route=async()=>({accepted:false,reasonCode:'waypoint_snap_exceeded',unreachedPlaceIds:['osm:node:1']});
 const result=await createLLMFirstPlanningEndpoint(f.options)({...request,locale});
 assert.deepEqual(result,{statusCode:422,payload:{error:{code:'research_no_acceptable_route',message}}});
});
