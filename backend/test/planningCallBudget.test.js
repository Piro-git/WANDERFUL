import test from 'node:test';
import assert from 'node:assert/strict';
import {createPlanningCallBudget,PlanningCallLimitError} from '../src/dynamicResearch/callBudget.js';
import {createGeminiResearchInteraction} from '../src/dynamicResearch/gemini.js';
import {planDynamicResearch} from '../src/dynamicResearch/planner.js';
import {safePrivateFailure,safePrivateProgress,createPrivatePlanningLogger} from '../src/ownerAccess/privatePlanningDiagnostics.js';
const budget=()=>createPlanningCallBudget({google:11,graphhopper:3,selection:4});
const attempt=async(b,provider,phase,stage)=>stage?b.run(stage,()=>b.reserveAttempt(provider,phase)):b.reserveAttempt(provider,phase);
test('maximum composition accounts all stages and rejects any further attempt before sending',async()=>{
 const b=budget();await attempt(b,'google','intent');await attempt(b,'graphhopper','geocode');
 for(const p of ['search','read'])await attempt(b,'google',p,'initialResearch');
 for(let i=0;i<3;i++)await attempt(b,'google','itinerary','selection');
 for(let i=0;i<2;i++)await attempt(b,'graphhopper','route');
 for(const p of ['search','read','conditions'])await attempt(b,'google',p,'currentInformation');
 for(let i=0;i<2;i++)await attempt(b,'google','quality','quality');
 assert.equal(b.snapshot().used.google,11);assert.equal(b.snapshot().used.graphhopper,3);const before=b.snapshot();
 for(const [provider,phase,stage] of [['google','intent'],['graphhopper','geocode'],['google','search','initialResearch'],['google','itinerary','selection'],['graphhopper','route'],['google','read','currentInformation'],['google','quality','quality']]){
  let sent=0;await assert.rejects(async()=>{await attempt(b,provider,phase,stage);sent++;},PlanningCallLimitError);assert.equal(sent,0);assert.deepEqual(b.snapshot(),before);
 }
});
for(const [stage,phase,count] of [['initialResearch','search',2],['selection','itinerary',4],['currentInformation','conditions',3],['quality','quality',2]])test(stage+' rejects helper/retry attempts before total exhaustion',async()=>{
 const b=budget();for(let i=0;i<count;i++)await attempt(b,'google',phase,stage);
 const before=b.snapshot();await assert.rejects(()=>attempt(b,'google',phase,stage),e=>e.code==='research_budget_exhausted'&&e.privatePlannerBudget.name===stage);assert.deepEqual(b.snapshot(),before);
});
test('planner shares transport usage and reserves route/correction and finalization',async()=>{
 const b=budget();await attempt(b,'google','intent');for(const p of ['search','read'])await attempt(b,'google',p,'initialResearch');
 const o={firstRoute:true,currentInformationPending:true,canCorrect:true};assert.equal(b.selectionContext(o).allowLookups,true);
 await attempt(b,'google','itinerary','selection');assert.equal(b.selectionContext(o).allowLookups,true);await attempt(b,'google','itinerary','selection');const n=b.selectionContext(o);
 assert.equal(n.allowLookups,false);assert.equal(n.reservedRouteTurns,2);assert.equal(n.reservedFinalizationGoogle,4);
 assert.throws(()=>b.assertLookupAllowed(n),e=>e.privatePlannerReason==='selection_lookup_reserve');n.remaining.selection=999;assert.equal(b.snapshot().remaining.selection,2);
 await attempt(b,'google','itinerary','selection');assert.throws(()=>b.selectionContext(o),e=>e.privatePlannerReason==='selection_route_reserve');
});
test('finalization shortage and invalid stages fail closed',async()=>{
 const b=createPlanningCallBudget({google:7,graphhopper:3,selection:4});await attempt(b,'google','intent');for(const p of ['search','read'])await attempt(b,'google',p,'initialResearch');
 assert.throws(()=>b.selectionContext({firstRoute:true,currentInformationPending:true,canCorrect:true}),e=>e.privatePlannerReason==='finalization_reserve');
 assert.throws(()=>b.reserveAttempt('google','search'),TypeError);assert.throws(()=>b.reserveAttempt('google','route'),TypeError);
});
test('local cap survives real HTTP normalization; real HTTP 503 remains provider_unavailable',async()=>{
 const b=budget();for(let i=0;i<4;i++)await attempt(b,'google','itinerary','selection');let sent=0;
 const interact=createGeminiResearchInteraction({apiKey:'synthetic',model:'gemini-fixture',fetchImpl:async()=>{b.reserveAttempt('google','itinerary');sent++;return Response.json({status:'requires_action',steps:[]});}});
 await assert.rejects(()=>b.run('selection',()=>interact([])),e=>e instanceof PlanningCallLimitError&&e.code==='research_budget_exhausted');assert.equal(sent,0);
 const failing=createGeminiResearchInteraction({apiKey:'synthetic',model:'gemini-fixture',fetchImpl:async()=>new Response('{}',{status:503,headers:{'content-type':'application/json'}})});await assert.rejects(()=>failing([]),{code:'provider_unavailable'});
});
const req={prompt:'Keep my named destination',anchor:{latitude:1,longitude:1},end:null,intent:{routeType:'loop',activityType:'hiking',targetDistanceKm:10},preferences:{desiredFeatures:['viewpoint']}};
const p={id:'osm:node:1',name:'Required',coordinate:{latitude:1.01,longitude:1},source:{provider:'openstreetmap'}};
const call=(id,name,args)=>({type:'function_call',id,name,arguments:args});
for(const state of ['ambiguous','no_match_in_region','unavailable'])test('required unresolved name never silently becomes optional: '+state,async()=>{
 let turn=0,history;
 const deps={search:async()=>[p],resolve:async()=>{if(state==='unavailable')throw Object.assign(new Error('outage'),{code:'provider_unavailable'});return {state};},
  interact:async h=>{history=h;return {steps:[turn++===0?call('resolve','resolve_named_place',{name:'Important',radiusMeters:1000,required:true}):call('r','route_itinerary',{placeIds:[p.id]})]};},
  route:async()=>({accepted:true,statistics:{distanceMeters:10000}})};
 const result=await planDynamicResearch(req,deps);
 assert.match(JSON.stringify(history),/requiredDestinationUnconfirmed/);
 const item=result.wishCoverage.items.find(i=>i.wish==='Important');
 assert.deepEqual([item.type,item.status,item.reason],state==='unavailable'?['place','not_checked','source_unavailable']:['place','not_found',state==='ambiguous'?'ambiguous_match':'no_match']);
});
test('a required unresolved name with no route afterwards keeps its plain reason',async()=>{
 let turn=0;
 const deps={search:async()=>[p],resolve:async()=>({state:'ambiguous'}),route:()=>assert.fail('route'),
  interact:async()=>({steps:turn++===0?[call('resolve','resolve_named_place',{name:'Important',radiusMeters:1000,required:true})]:[]})};
 await assert.rejects(()=>planDynamicResearch(req,deps),e=>e.code==='research_no_acceptable_route'&&e.privatePlannerReason==='required_place_unresolved');
});
test('required destination cannot be omitted or downgraded by a repeated optional lookup',async()=>{
 let turn=0;const other={...p,id:'osm:node:2'};
 const steps=[[call('n1','resolve_named_place',{name:'Required',radiusMeters:1000,required:true})],[call('n2','resolve_named_place',{name:'Required',radiusMeters:1000,required:false})],[call('r','route_itinerary',{placeIds:[other.id]})]];
 await assert.rejects(()=>planDynamicResearch(req,{search:async()=>[other],resolve:async()=>({state:'resolved',place:p}),interact:async()=>({steps:steps[turn++]}),route:()=>assert.fail('omitted required route')}),e=>e.privatePlannerReason==='required_place_omitted');
});
test('target and cap fields cross both private filters without raw identities or location',()=>{
 const secret={name:'PRIVATE',coordinate:{latitude:51,longitude:10},id:'PRIVATE',prompt:'PRIVATE'};
 const evidence={index:1,count:5,role:'stop',measurement:'source_to_path',distanceMeters:112.0143,thresholdMeters:100};
 for(const kind of ['poi_node','poi_way_center','poi_relation_center','mapped_entrance']){
 const progress=safePrivateProgress({privatePlannerAttempts:[{attempt:1,accepted:false,durationMs:2,reasonCode:'waypoint_not_reached',waypointEvidence:evidence,targetEvidence:{kind,accessState:'unknown',sourceOffsetMeters:50,poiVisitConfirmed:false,...secret}}]});
 const rows=[];createPrivatePlanningLogger({info:v=>rows.push(v)}).info({event:'llm_first_planning_completed',...progress,...safePrivateFailure(new PlanningCallLimitError('selection',2,3,'selection_lookup_reserve',2))});
 assert.equal(rows[0].diagnosticRouteAttempts[0].targetEvidence.kind,kind);assert.equal(rows[0].diagnosticCode,'research_budget_exhausted');assert.equal(rows[0].diagnosticReason,'selection_lookup_reserve');assert.ok(!JSON.stringify(rows).includes('PRIVATE'));assert.ok(!JSON.stringify(rows).includes('coordinate'));
 }
});

test('real router distinguishes a rejected area center from its documented mapped entrance',async()=>{
 const {createDynamicItineraryRouter}=await import('../src/dynamicResearch/routing.js');
 const {distanceMeters}=await import('../src/dynamicResearch/places.js');
 const toLat=m=>m/6371000*180/Math.PI;
 const coordinates=[[0,0],[0.01,0],[0.01,0.01],[0,0.01],[0,0]];
 const distance=coordinates.slice(1).reduce((sum,c,i)=>sum+distanceMeters({longitude:coordinates[i][0],latitude:coordinates[i][1]},{longitude:c[0],latitude:c[1]}),0);
 for(const entrance of [false,true]){
  const point={...p,id:'osm:way:8',coordinate:{longitude:0.01,latitude:-toLat(entrance?200:112.0143)}};
  if(entrance)point.access={placeId:point.id,state:'documented',evidence:[{id:point.id,nodeIds:[1,2,3,1]},{id:'osm:node:2'}],target:{kind:'entrance',osmId:'osm:node:2',relationship:'entrance_node_on_poi_boundary',coordinate:{longitude:0.01,latitude:-toLat(112.0143)},poiVisitConfirmed:false,remainingWalkMeters:null}};
  const router=createDynamicItineraryRouter({provider:{route:async request=>{
   const snaps=request.points.map(c=>[c.longitude,c.latitude]);snaps[1][1]+=toLat(56.00715);
   return {provider:'graphhopper',paths:[{distance,time:Math.round(distance*1000),ascend:1,descend:1,points:{type:'LineString',coordinates},instructions:[{text:'Fixture',distance,time:Math.round(distance*1000),interval:[0,4],sign:0}],details:{road_class:[[0,4,'path']],surface:[],hike_rating:[]}}],snapped_waypoints:{type:'LineString',coordinates:snaps}};
  }}});
  const measured=await router({request:{...req,anchor:{latitude:0,longitude:0},intent:{...req.intent,targetDistanceKm:null},constraints:{}},places:[point]});
  assert.equal(measured.reasonCode,'waypoint_not_reached');assert.equal(measured.waypointEvidence.measurement,'source_to_path');assert.ok(Math.abs(measured.waypointEvidence.distanceMeters-112.0143)<0.001);
  assert.equal(measured.targetEvidence.kind,entrance?'mapped_entrance':'poi_way_center');assert.equal(measured.targetEvidence.accessState,entrance?'documented':'unknown');assert.ok(Math.abs(measured.targetEvidence.sourceOffsetMeters-(entrance?87.9857:0))<0.001);
 }
});
