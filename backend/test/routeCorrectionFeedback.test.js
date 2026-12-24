import test from 'node:test';
import assert from 'node:assert/strict';
import {createDynamicItineraryRouter} from '../src/dynamicResearch/routing.js';
import {planDynamicResearch,DYNAMIC_LIMITS} from '../src/dynamicResearch/planner.js';
import {distanceMeters} from '../src/dynamicResearch/places.js';

const line=points=>({type:'LineString',coordinates:points.map(p=>[p.longitude,p.latitude])});
const call=(id,name,args)=>({type:'function_call',id,name,arguments:args});
const length=points=>points.slice(1).reduce((sum,p,i)=>sum+distanceMeters(points[i],p),0);
function fixture(latitude,longitude,triangle=false) {
 const a={latitude,longitude},b={latitude,longitude:longitude+0.04},c={latitude:latitude+0.03,longitude:longitude+0.04},d={latitude:latitude+0.03,longitude};
 const path=triangle?[a,b,d,a]:[a,b,c,d,a];
 const near={latitude,longitude:longitude+0.02};
 const missed={...near,latitude:latitude+106/111195};
 const places=[missed,b,near].map((coordinate,i)=>({id:`osm:node:${i+1}`,name:`Synthetic place ${i+1}`,coordinate,category:'viewpoint',source:{provider:'openstreetmap',url:`https://www.openstreetmap.org/node/${i+1}`}}));
 const request={prompt:'A loop with optional viewpoints.',anchor:a,intent:{activityType:'hiking',routeType:'loop',targetDistanceKm:length(path)/1000,difficulty:null},preferences:{desiredFeatures:['viewpoint']}};
 const response=(points,pathPoints=path)=>{const distance=length(pathPoints);return {provider:'graphhopper',snapped_waypoints:line(points),paths:[{distance,time:Math.round(distance*1000),ascend:50,descend:50,points:line(pathPoints),instructions:[{text:'Fixture',distance,time:Math.round(distance*1000),interval:[0,pathPoints.length-1],sign:0}],details:{road_class:[[0,pathPoints.length-1,'path']],surface:[],hike_rating:[]}}]};};
 return {a,b,c,d,path,places,request,response};
}

for(const [lat,lon,triangle] of [[57.2,-4.7,false],[-30,140,true],[40,-105,false]])test(`rejected waypoint feedback retains candidate length without declaring later stops reached (${lat},${lon})`,async()=>{
 const f=fixture(lat,lon,triangle);let routes=0,turn=0,feedback;
 const router=createDynamicItineraryRouter({provider:{route:async input=>{routes++;return f.response(input.points);}}});
 const result=await planDynamicResearch(f.request,{search:async()=>f.places,route:router,interact:async history=>{
  if(++turn===1)return {steps:[call('first','route_itinerary',{placeIds:[f.places[0].id,f.places[1].id]})]};
  feedback=JSON.parse(history.filter(s=>s.type==='function_result'&&s.name==='route_itinerary').at(-1).result[0].text);
  assert.equal(feedback.reasonCode,'waypoint_not_reached');
  assert.equal(feedback.statistics,null);
  assert.equal(feedback.rejectedCandidateDistanceMeters,length(f.path));
  assert.equal(feedback.waypointEvidence.thresholdMeters,100);
  assert.ok(feedback.waypointEvidence.distanceMeters>100&&feedback.waypointEvidence.distanceMeters<110);
  assert.deepEqual(feedback.reachedPlaceIds,[]);
  assert.deepEqual(feedback.unverifiedPlaceIds,[f.places[1].id]);
  assert.deepEqual(feedback.previousPlaceIds,[f.places[0].id,f.places[1].id]);
  assert.deepEqual(feedback.requiredPlaceIds,[]);
  assert.match(feedback.revisionInstruction,/omit an optional/);
  assert.match(feedback.revisionInstruction,/distance/);
  // Scripted model choice, not an LLM efficacy claim: substitute a sourced nearby POI.
  return {steps:[call('revision','route_itinerary',{placeIds:[f.places[2].id,f.places[1].id]})]};
 }},{limits:{...DYNAMIC_LIMITS,routes:2}});
 assert.equal(result.accepted,true);assert.equal(routes,2);assert.equal(turn,2);
 assert.equal(result.statistics.distanceMeters,length(f.path));assert.equal(result.metrics.backtrackingRatio,0);
 assert.equal(result.rejectedCandidateDistanceMeters,undefined);
});

test('an overlong correction remains rejected after waypoint feedback; no third route',async()=>{
 const f=fixture(57.2,-4.7);let routes=0,turn=0;
 const tall={...f.c,latitude:f.a.latitude+0.065},left={...f.d,latitude:tall.latitude};
 f.places.push({...f.places[1],id:'osm:node:4',coordinate:tall});
 const router=createDynamicItineraryRouter({provider:{route:async input=>f.response(input.points,++routes===1?f.path:[f.a,f.b,tall,left,f.a])}});
 await assert.rejects(planDynamicResearch(f.request,{search:async()=>f.places,route:router,
  interact:async()=>({steps:[call(`r${++turn}`,'route_itinerary',{placeIds:turn===1?[f.places[0].id,f.places[1].id]:[f.places[1].id,f.places[3].id]})]}),
  reviewPlan:async()=>assert.fail('Rejected geometry cannot reach quality review')
 },{limits:{...DYNAMIC_LIMITS,routes:2}}),e=>e.code==='research_no_acceptable_route'&&e.privatePlannerRoute.reasonCode==='soft_distance_deviation');
 assert.equal(routes,2);assert.equal(turn,2);
});

test('a required missed POI fails closed instead of being silently replaced',async()=>{
 const f=fixture(40,-105);let routes=0,turn=0;
 const router=createDynamicItineraryRouter({provider:{route:async input=>{routes++;return f.response(input.points);}}});
 await assert.rejects(planDynamicResearch(f.request,{search:async()=>f.places,route:router,resolve:async()=>({state:'resolved',place:f.places[0]}),
 interact:async()=>({steps:++turn===1?[call('named','resolve_named_place',{name:f.places[0].name,radiusMeters:5000,required:true})]:[call('route','route_itinerary',{placeIds:[f.places[0].id,f.places[1].id]})]})
 },{limits:{...DYNAMIC_LIMITS,routes:2}}),e=>e.privatePlannerReason==='required_place_unreachable');
 assert.equal(routes,1);assert.equal(turn,2);
});

test('malformed, conflicting or unproven provider data cannot supply a correction distance',async()=>{
 const f=fixture(-30,140,true);const input={request:f.request,places:f.places.slice(0,2)};
 for(const mutate of [r=>{r.provider='invented';},r=>{r.paths[0].distance*=10;},r=>{r.paths[0].points.coordinates=[];},r=>{r.paths[0].points.coordinates.forEach(p=>p.push(0));r.paths[0].ascend=0;r.paths[0].descend=0;r.paths[0].distance*=1.25;r.paths[0].instructions[0].distance=r.paths[0].distance;}]) {
  const response=f.response([f.a,...input.places.map(p=>p.coordinate),f.a]);mutate(response);
  const r=await createDynamicItineraryRouter({provider:{route:async()=>response}})(input);
  assert.equal(r.accepted,false);assert.equal(r.statistics,undefined);assert.equal(r.rejectedCandidateDistanceMeters,undefined);
 }
});

for(const omitRequired of [false,true])test(`optional omission preserves required identity; missing required blocks routing (${omitRequired})`,async()=>{
 const f=fixture(57.2,-4.7);let routes=0,turn=0;
 f.places.push({...f.places[1],id:'osm:node:4',name:'Synthetic return-side point',coordinate:f.d});
 const router=createDynamicItineraryRouter({provider:{route:async input=>{routes++;return f.response(input.points);}}});
 const pending=planDynamicResearch(f.request,{search:async()=>f.places,route:router,resolve:async()=>({state:'resolved',place:f.places[1]}),interact:async history=>{
  if(++turn===1)return {steps:[call('required','resolve_named_place',{name:f.places[1].name,radiusMeters:5000,required:true})]};
  if(turn===2)return {steps:[call('first','route_itinerary',{placeIds:[f.places[0].id,f.places[1].id]})]};
  const feedback=JSON.parse(history.filter(s=>s.type==='function_result'&&s.name==='route_itinerary').at(-1).result[0].text);
  assert.deepEqual(feedback.requiredPlaceIds,[f.places[1].id]);
  assert.deepEqual(feedback.unverifiedPlaceIds,[f.places[1].id]);
  // Preserve a sourced return-side shaping point instead of a deletion-only A-B-A loop.
  return {steps:[call('omit','route_itinerary',{placeIds:omitRequired?[f.places[2].id]:[f.places[1].id,f.places[3].id]})]};
 }},{limits:{...DYNAMIC_LIMITS,routes:2}});
 if(omitRequired){await assert.rejects(pending,e=>e.privatePlannerReason==='required_place_omitted');assert.equal(routes,1);}
 else {const result=await pending;assert.equal(result.accepted,true);assert.deepEqual(result.places.map(p=>p.id),[f.places[1].id,f.places[3].id]);assert.equal(routes,2);}
});

test('point-to-point correction keeps endpoints and uses only registered source coordinates',async()=>{
 const f=fixture(40,-105);f.request.intent.routeType='pointToPoint';f.request.end=f.c;f.path=[f.a,f.b,f.c];f.request.intent.targetDistanceKm=length(f.path)/1000;
 let turn=0,routes=0;
 const router=createDynamicItineraryRouter({provider:{route:async input=>{
  routes++;assert.deepEqual(input.points[0],f.a);assert.deepEqual(input.points.at(-1),f.c);
  assert.deepEqual(input.points[1],f.places[routes===1?0:2].coordinate);
  return f.response(input.points,f.path);
 }}});
 const result=await planDynamicResearch(f.request,{search:async()=>f.places,route:router,interact:async history=>{
  turn++;
  if(turn===2){const feedback=JSON.parse(history.filter(s=>s.type==='function_result'&&s.name==='route_itinerary').at(-1).result[0].text);assert.equal(feedback.rejectedCandidateDistanceMeters,length(f.path));}
  return {steps:[call(`r${turn}`,'route_itinerary',{placeIds:[f.places[turn===1?0:2].id,f.places[1].id]})]};
 }},{limits:{...DYNAMIC_LIMITS,routes:2}});
 assert.equal(result.accepted,true);assert.equal(routes,2);assert.equal(result.statistics.distanceMeters,length(f.path));
});

test('early validator exit cannot claim the next stop was reached',async()=>{
 const f=fixture(40,-105);let turn=0;
 const router=createDynamicItineraryRouter({provider:{route:async input=>f.response(input.points)}});
 const result=await planDynamicResearch(f.request,{search:async()=>f.places,route:router,interact:async history=>{
  if(++turn===1)return {steps:[call('first','route_itinerary',{placeIds:[f.places[0].id,f.places[1].id]})]};
  const feedback=JSON.parse(history.filter(s=>s.type==='function_result'&&s.name==='route_itinerary').at(-1).result[0].text);
  assert.equal(feedback.reasonCode,'waypoint_not_reached');
  assert.deepEqual(feedback.reachedPlaceIds,[]);
  assert.deepEqual(feedback.unverifiedPlaceIds,[f.places[1].id]);
  return {steps:[call('repair','route_itinerary',{placeIds:[f.places[2].id,f.places[1].id]})]};
 }},{limits:{...DYNAMIC_LIMITS,routes:2}});
 assert.equal(result.accepted,true);assert.equal(result.counts.routes,2);
});

test('deletion-only loop correction is rejected before provider IO; a sourced return-side point repairs it',async()=>{
 const f=fixture(57.2,-4.7);let routes=0,turns=0;
 f.places.push({...f.places[1],id:'osm:node:4',name:'Synthetic return-side point',coordinate:f.d});
 const router=createDynamicItineraryRouter({provider:{route:async input=>{routes++;return f.response(input.points);}}});
 const result=await planDynamicResearch(f.request,{search:async()=>f.places,route:router,interact:async history=>{
  turns++;
  if(turns===1)return {steps:[call('initial','route_itinerary',{placeIds:[f.places[0].id,f.places[1].id]})]};
  const feedback=JSON.parse(history.filter(s=>s.type==='function_result'&&s.name==='route_itinerary').at(-1).result[0].text);
  assert.equal(routes,1,'deletion-only correction must not spend the remaining provider call');
  if(turns===2){
   assert.equal(feedback.reasonCode,'waypoint_not_reached');
   return {steps:[call('delete-only','route_itinerary',{placeIds:[f.places[1].id]})]};
  }
  assert.equal(turns,3);assert.equal(feedback.accepted,false);
  assert.equal(feedback.reasonCode,'loop_circuit_underspecified');assert.equal(feedback.remainingRouteAttempts,1);
  assert.ok(feedback.circuitSelection.sourcedAlternatives.some(p=>p.placeId===f.places[3].id));
  return {steps:[call('shaped-repair','route_itinerary',{placeIds:[f.places[1].id,f.places[3].id]})]};
 }},{limits:{...DYNAMIC_LIMITS,routes:2}});
 assert.equal(result.accepted,true);assert.equal(turns,3);assert.equal(routes,2);
 assert.equal(result.counts.avoidedRouteCalls,1);
 assert.deepEqual(result.places.map(p=>p.id),[f.places[1].id,f.places[3].id]);
});

test('a loop over the one remaining highlight is measured when another way back can be planned',async()=>{
 const f=fixture(57.2,-4.7),asked=[];let turns=0;
 const plain=createDynamicItineraryRouter({provider:{route:async input=>f.response(input.points)}});
 const result=await planDynamicResearch(f.request,{search:async()=>f.places,route:plain,loopReturns:async()=>null,
  routeCandidates:async({request,places},{reserveCandidate,onCandidate})=>{
   asked.push(places.map(p=>p.id));assert.equal(reserveCandidate(places),true);
   const measured=asked.length===1?{accepted:false,reasonCode:'waypoint_not_reached',unreachedPlaceIds:[places[0].id]}
    :{...await plain({request,places:[f.places[2],f.places[1]]}),selectedPlaceIds:places.map(p=>p.id),stopVisits:[{placeId:places[0].id,targetKind:'poi',targetReached:true,poiVisitConfirmed:false}]};
   onCandidate(places,measured);return measured;
  },interact:async()=>({steps:[call(`turn${++turns}`,'route_itinerary',{placeIds:(turns===1?f.places.slice(0,2):[f.places[1]]).map(p=>p.id)})]})},
  {limits:{...DYNAMIC_LIMITS,routes:2}});
 assert.equal(result.accepted,true);
 assert.deepEqual(asked,[[f.places[0].id,f.places[1].id],[f.places[1].id]]);
 assert.equal(result.counts.avoidedRouteCalls??0,0);
});
