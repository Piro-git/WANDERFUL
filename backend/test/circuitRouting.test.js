import test from 'node:test';
import assert from 'node:assert/strict';
import {circuitFixture} from './helpers/circuitFixture.js';
import {createDynamicItineraryRouter} from '../src/dynamicResearch/routing.js';
import {createDynamicCircuitRouter,circuitShapingPlaces,buildCircuitCandidates,measuredStreetShare,routeCharacter,characterWeaknesses,betterCharacter} from '../src/dynamicResearch/circuitRouting.js';
import {routeError} from '../src/routing/routeErrors.js';

async function run(f,{required=[],maximum=3,providerFailure,abortAfter,missFirst=false}={}) {
  let used=0;const requests=[],diagnostics=[],controller=new AbortController();
  const router=createDynamicCircuitRouter({route:createDynamicItineraryRouter({provider:{route:async request=>{
    requests.push(request);if(providerFailure)throw routeError(providerFailure);
    const response=f.response(request.points);
    if(missFirst&&requests.length===1){const bad=f.places[0].coordinate;response.snapped_waypoints.coordinates[1]=[bad.longitude,bad.latitude+0.002];}
    if(abortAfter)controller.abort();return response;
  }}})});
  const result=await router({request:f.request,places:f.places,registeredPlaces:f.places,requiredPlaceIds:required},
    {signal:controller.signal,remainingCandidates:maximum,reserveCandidate:()=>{assert.ok(used<maximum);used++;return true;},onCandidate:(stops,measured)=>diagnostics.push({stops,measured})});
  return {result,requests,diagnostics,used};
}

for(const spur of [false,true])test(`normal circuit / spur highlight ${spur}: exact mapped nodes shape a verified separate return`,async()=>{
  const f=circuitFixture({spur}),plain=createDynamicItineraryRouter({provider:{route:async req=>f.response(req.points)}});
  assert.equal((await plain({request:f.request,places:f.places})).reasonCode,'excessive_backtracking');
  const {result,requests,used}=await run(f);
  assert.equal(result.accepted,true,JSON.stringify(result));assert.equal(used,1);assert.equal(requests[0].algorithm,undefined);
  assert.equal(result.stopVisits.length,1);assert.equal(result.stopVisits[0].placeId,f.places[0].id);
  assert.ok(result.metrics.backtrackingRatio<=0.45);assert.ok(result.waypointChecks.every(c=>c.routeApproachMeters<=100&&c.snapDistanceMeters<=100));
  assert.equal(result.circuitEvidence.shapingTargets.length,2);assert.deepEqual(result.selectedPlaceIds,[f.places[0].id]);
  for(const p of requests[0].points)assert.ok(Object.values(f.coords).some(c=>c.latitude===p.latitude&&c.longitude===p.longitude));
});

test('optional unreachable target is removed after measured failure; required target is never removed',async()=>{
  for(const required of [false,true]){
    const f=circuitFixture({missed:true}),{result,used,diagnostics}=await run(f,{required:required?[f.places[0].id]:[]});
    assert.equal(result.accepted,!required,JSON.stringify(result));assert.equal(used,required?1:2);
    assert.ok(diagnostics[0].measured.unreachedPlaceIds.includes(f.places[0].id));
    if(!required){assert.deepEqual(result.circuitEvidence.omittedPlaceIds,[f.places[0].id]);assert.deepEqual(result.selectedPlaceIds,[f.places[1].id]);}
  }
});

test('two missed optional targets retain the meaningful highlight and construct a circuit in the same selection turn',async()=>{
  const f=circuitFixture({missed:true});f.places.unshift({...structuredClone(f.places[0]),id:'osm:node:7',name:'Synthetic other missed target',
    coordinate:{latitude:f.request.anchor.latitude+0.002,longitude:f.request.anchor.longitude+0.02}});
  const {result,used,diagnostics}=await run(f,{maximum:2});
  assert.equal(result.accepted,true);assert.equal(used,2);assert.equal(diagnostics[0].measured.waypointFailures.length,2);
  assert.deepEqual(result.selectedPlaceIds,[f.places.at(-1).id]);assert.equal(result.circuitEvidence.shapingTargets.length,2);
});

test('hard distance and strict repeated-path limits still reject; no statistical threshold is relaxed',async()=>{
  for(const constraints of [{maximumDistanceKm:4},{hardAvoidances:['repeatedPath']}]) {
    const f=circuitFixture();f.request.constraints={hardAvoidances:[],...constraints};
    const {result,used}=await run(f);assert.equal(result.accepted,false);assert.ok(used<=3);
  }
});

test('missing topology produces honest measured rejection; denied or contradictory nodes cannot shape a loop',async()=>{
  const f=circuitFixture();f.places[0].access.routingTargets=[];
  const {result,used}=await run(f);assert.equal(result.accepted,false);assert.equal(result.reasonCode,'excessive_backtracking');assert.equal(used,1);
  const base=circuitFixture(),other=structuredClone(base.places[0]);
  other.access.routingTargets.forEach(t=>{t.coordinate.latitude+=0.001;t.evidence[0].coordinate.latitude+=0.001;});
  assert.equal(circuitShapingPlaces([...base.places,other],'hiking').length,0);
  const denied=circuitFixture();denied.places[0].access.routingTargets.forEach(t=>t.evidence[1].activityAccess='no');
  assert.equal(circuitShapingPlaces(denied.places,'hiking').length,0);
  assert.equal(circuitShapingPlaces(circuitFixture().places,'biking').length,0);
});

test('provider outage and caller abort stop immediately; missing connection uses at most a distinct bounded candidate',async()=>{
  await assert.rejects(run(circuitFixture(),{providerFailure:'routing_unavailable'}),{code:'routing_unavailable'});
  await assert.rejects(run(circuitFixture(),{abortAfter:true}),{code:'request_cancelled'});
  const {result,used,requests}=await run(circuitFixture(),{providerFailure:'route_not_found'});
  assert.equal(result.accepted,false);assert.equal(result.reasonCode,'route_connection_not_found');assert.equal(used,3);
  assert.equal(new Set(requests.map(r=>JSON.stringify(r.points))).size,3);
});

test('candidate reservations and source order are preserved, including outside Harz and at the antimeridian',async()=>{
  for(const location of [{latitude:57.2,longitude:-4.7},{latitude:35.2,longitude:139.2},{latitude:10,longitude:179.94}]){
    const f=circuitFixture(location),{result}=await run(f);assert.equal(result.accepted,true,JSON.stringify(result));
    const candidates=buildCircuitCandidates({request:f.request,places:f.places,shapingPlaces:circuitShapingPlaces(f.places,'hiking')});
    assert.ok(candidates.length>1);assert.equal(new Set(candidates.map(c=>c.key)).size,candidates.length);
  }
  const f=circuitFixture({missed:true}),{result,used}=await run(f,{maximum:1});
  assert.equal(result.accepted,false);assert.equal(used,1);
});

test('street share is measured by length from complete road_class details, unknown stays unknown',()=>{
  const coordinates=[[10,51],[10.001,51],[10.002,51],[10.004,51]];
  assert.equal(measuredStreetShare({points:{coordinates},details:{road_class:[[0,3,'path']]}}),0);
  const share=measuredStreetShare({points:{coordinates},details:{road_class:[[0,2,'RESIDENTIAL'],[2,3,'track']]}});
  assert.ok(Math.abs(share-0.5)<0.01,String(share));
  assert.equal(measuredStreetShare({points:{coordinates},details:{road_class:[[0,2,'path']]}}),null,'partial coverage');
  assert.equal(measuredStreetShare({points:{coordinates},details:{}}),null);
});

async function runWithShares(shares,{maximum=5,activityType}={}) {
  const f=circuitFixture();if(activityType)f.request.intent.activityType=activityType;
  const coordinates=[[10,51],[10.001,51],[10.002,51]];let used=0,calls=0;
  // Measured stand-in: every circuit is accepted with the given street share (null = no details).
  const router=createDynamicCircuitRouter({route:async()=>{
    const share=shares[calls++];
    const road_class=share===null?[]:share===1?[[0,2,'residential']]:share===0.5?[[0,1,'residential'],[1,2,'path']]:[[0,2,'path']];
    return {accepted:true,stopVisits:[],path:{points:{coordinates},details:{road_class}},call:calls};
  }});
  const result=await router({request:f.request,places:f.places,registeredPlaces:f.places},
    {remainingCandidates:maximum,reserveCandidate:()=>{assert.ok(used<maximum);used++;return true;}});
  return {result,used};
}

test('a loop along streets is kept as fallback while a distinct circuit on trails is tried',async()=>{
  const trails=await runWithShares([1,0]);
  assert.equal(trails.used,2);assert.equal(trails.result.call,2,'the trail circuit wins');
  const lessStreet=await runWithShares([1,0.5,1]);
  assert.equal(lessStreet.used,3);assert.equal(lessStreet.result.call,2,'the least street-bound accepted circuit wins');
  const allStreets=await runWithShares([1,1,1]);
  assert.equal(allStreets.result.accepted,true,'an accepted route is never lost');assert.equal(allStreets.result.call,1);
  assert.equal((await runWithShares([0])).used,1,'no extra routing when the first circuit keeps to trails');
  assert.equal((await runWithShares([null])).used,1,'unknown road classes are not treated as streets');
  assert.equal((await runWithShares([1],{activityType:'biking'})).used,1,'bike routes may use quiet roads');
});

test('a slightly longer path wins over a paved footway to the same highlight', async () => {
  const f = circuitFixture();
  let calls = 0;
  const router = createDynamicCircuitRouter({route:async () => {
    const paved = ++calls === 1;
    return {accepted:true,stopVisits:[],path:{points:{coordinates:[[10,51],[10.001,51],[10.004,51]]},
      details:{road_class:[[0,2,'footway']],surface:[[0,1,'gravel'],[1,2,paved?'asphalt':'ground']]}},
      statistics:{distanceMeters:(f.request.intent.targetDistanceKm + (paved?0:0.3))*1000}};
  }});
  const result = await router({request:f.request,places:f.places,registeredPlaces:f.places},
    {remainingCandidates:5,reserveCandidate:()=>true});
  assert.equal(calls,2);
  assert.deepEqual(result.selectedPlaceIds,f.places.map(p=>p.id));
  assert.equal(result.path.details.surface.at(-1)[2],'ground');

  const path = {points:{coordinates:[[0,0],[0.001,0],[0.004,0]]},
    details:{road_class:[[0,2,'footway']],surface:[[0,1,'gravel'],[1,2,'asphalt']]}};
  const character = () => routeCharacter({path},f.request);
  assert.ok(Math.abs(character().builtWays-0.75)<0.001);
  assert.equal(character().street,0);
  for (const surface of [[],[[1,2,'asphalt']],[[0,2,'missing']],[[0,2,'gravel'],[1,2,'asphalt']]]) {
    path.details.surface = surface;
    assert.equal(character().builtWays,null);
  }
  path.details.road_class = [[0,2,'other']];
  assert.equal(character().street,null);
});

test('point-to-point tries one off-route trail junction and keeps the original when the detour adds little or costs too much', async () => {
  const f = circuitFixture();
  const end = {latitude:f.request.anchor.latitude,longitude:f.request.anchor.longitude + 0.1};
  const request = {...f.request,end,intent:{...f.request.intent,routeType:'pointToPoint',targetDistanceKm:null}};
  for (const [scenario,winner] of [['trail',2],['long',1],['unknown',1],['busy',1],['gap',1]]) {
    let calls = 0;
    const router = createDynamicCircuitRouter({route:async ({places})=>{
      calls++;
      if (calls===2 && scenario==='busy') throw routeError('routing_rate_limited');
      assert.ok(places.some(p=>p.id===f.places[0].id));
      const coordinates = [request.anchor,...places.map(p=>p.coordinate),end].map(p=>[p.longitude,p.latitude]);
      const edges = coordinates.length-1;
      const surface = calls===1?'asphalt':scenario==='unknown'?'missing':'ground';
      return {accepted:true,call:calls,stopVisits:places.map(p=>({placeId:p.id})),statistics:{distanceMeters:calls===1?10000:scenario==='long'?13500:11000},
        path:{points:{coordinates},details:{road_class:[[0,edges,'footway']],surface:[[0,edges,surface]]}}};
    }});
    const result = await router({request,places:f.places,registeredPlaces:scenario==='gap'?[]:f.places,
      requiredPlaceIds:f.places.map(p=>p.id)},{remainingCandidates:5,reserveCandidate:()=>true});
    assert.equal(calls,scenario==='gap'?1:2,scenario);
    assert.equal(result.call,winner,scenario);
    assert.deepEqual(result.stopVisits,[{placeId:f.places[0].id}]);
  }
});

test('with the same shape and distance, a mapped trail junction comes first', () => {
  const f = circuitFixture();
  const [trail] = circuitShapingPlaces(f.places,'hiking').filter(p=>p.id==='osm:node:3');
  assert.equal(trail.trailJunction,true);
  const road = {...trail,id:'osm:node:19',trailJunction:false};
  const request = f.request;
  const first = () => buildCircuitCandidates({request,places:f.places,shapingPlaces:[road,trail]})
    .find(c=>c.stops.length===2).stops.find(p=>p.routingRole==='shaping').id;
  assert.equal(first(),trail.id);
  request.understanding = {companions:['wheelchair']};
  assert.equal(first(),road.id);
});

// Measured stand-in: every circuit is accepted on trails with the given retraced share and climb.
async function runWithCharacter(routes,{intent={},preferences,maximum=5}={}) {
  const f=circuitFixture();const request={...f.request,intent:{...f.request.intent,...intent},...(preferences?{preferences}:{})};
  const coordinates=[[10,51],[10.001,51],[10.002,51]];let used=0,calls=0;
  const router=createDynamicCircuitRouter({route:async()=>{
    const {repeat=0,gain=0,km=request.intent.targetDistanceKm}=routes[calls++];
    return {accepted:true,stopVisits:[],path:{points:{coordinates},details:{road_class:[[0,2,'path']]}},metrics:{backtrackingRatio:repeat},
      statistics:{distanceMeters:km*1000,durationSeconds:3600,elevationGainMeters:gain*km},call:calls};
  }});
  const result=await router({request,places:f.places,registeredPlaces:f.places},
    {remainingCandidates:maximum,reserveCandidate:()=>{assert.ok(used<maximum);used++;return true;}});
  return {result,used};
}

test('a loop that retraces much of its way is kept while a distinct circuit is tried',async()=>{
  const cleaner=await runWithCharacter([{repeat:0.4},{repeat:0.1}]);
  assert.equal(cleaner.used,2);assert.equal(cleaner.result.call,2,'the circuit with a separate return wins');
  assert.equal((await runWithCharacter([{repeat:0.2}])).used,1,'a modest overlap needs no extra routing');
  // A later circuit must be materially better; a few metres never replace the first accepted one.
  const same=await runWithCharacter([{repeat:0.29},{repeat:0.27},{repeat:0.26}]);
  assert.equal(same.used,3);assert.equal(same.result.call,1);
  assert.equal((await runWithCharacter([{repeat:0.4},{repeat:0.4}],{maximum:4})).result.accepted,true,'an accepted route is never lost');
  // Wish repair and one revision keep their route calls: with three left, no extra circuit.
  assert.equal((await runWithCharacter([{repeat:0.4},{repeat:0.1}],{maximum:3})).used,1);
  assert.equal((await runWithShares([1,0],{maximum:3})).used,1);
});

test('measured climb counts only when the request asks for gentle terrain',async()=>{
  assert.equal((await runWithCharacter([{gain:90},{gain:20}])).used,1,'climb is no weakness without such a wish');
  for(const options of [{intent:{difficulty:'easy'}},
    {preferences:{desiredFeatures:[],avoidFeatures:['steepClimbs'],targetDurationMinutes:null,distanceOrigin:'prompt',preferenceOrigin:'prompt'}}]) {
    const gentle=await runWithCharacter([{gain:90},{gain:20}],options);
    assert.equal(gentle.used,2);assert.equal(gentle.result.call,2,'the gentler circuit wins');
  }
  // Asked-for gentleness outranks a cleaner loop shape.
  const steepButClean=await runWithCharacter([{gain:60,repeat:0.3},{gain:90,repeat:0},{gain:62,repeat:0.3}],{intent:{difficulty:'easy'}});
  assert.equal(steepButClean.result.call,1);
});

test('route character is compared in fixed steps and unknown is never a difference',()=>{
  const f=circuitFixture(),path={points:{coordinates:[[10,51],[10.001,51]]},details:{road_class:[]}};
  const unknown=routeCharacter({path},f.request);
  assert.deepEqual([unknown.street,unknown.repeat,unknown.gainPerKm],[null,null,null]);
  assert.deepEqual(characterWeaknesses(unknown),[]);
  const c=(street,repeat)=>({gainPerKm:null,street,repeat,deviation:null});
  assert.equal(betterCharacter(c(0.1,0.4),c(0.5,0)),true,'streets weigh more than a retraced path');
  assert.equal(betterCharacter(c(0.42,0),c(0.44,0)),false);assert.equal(betterCharacter(c(null,0.1),c(0.9,0.1)),false);
  assert.equal(betterCharacter(c(null,0.1),c(0.9,0.3)),true);
  assert.deepEqual(characterWeaknesses({gainPerKm:60,street:0.5,repeat:0.3,deviation:0}),['steep','street','repeat']);
});

test('a street-bound loop from the real itinerary router still comes back when no other circuit is accepted',async()=>{
  const f=circuitFixture();let calls=0;
  const router=createDynamicCircuitRouter({route:createDynamicItineraryRouter({provider:{route:async request=>{
    const response=f.response(request.points);
    if(++calls===1)for(const path of response.paths)path.details.road_class=[[0,path.points.coordinates.length-1,'residential']];
    return response;
  }}})});
  // The planner's full route budget: three circuits fit before the reserved repair calls.
  const result=await router({request:f.request,places:f.places,registeredPlaces:f.places},{remainingCandidates:5,reserveCandidate:()=>true});
  assert.equal(result.accepted,true);assert.equal(measuredStreetShare(result.path),1);assert.equal(calls,3);
});

test('one-way hikes can cut retracing without road data, with the same stops and budget',async()=>{
  for(const [scenario,expected] of [['cleaner',2],['too long',1],['no evidence',1],['negligible',1],['more streets',1],
      ['lost streets',1],['reserved',1],['lost wish',1],['rejected',1]]) {
    const f=circuitFixture(),end={latitude:40,longitude:-104.9};
    const request={...f.request,end,intent:{...f.request.intent,routeType:'pointToPoint',targetDistanceKm:null}};
    const stops=[...f.places,{...f.places[0],id:'osm:node:88',coordinate:{latitude:40,longitude:-104.93}}];
    let calls=0;
    const router=createDynamicCircuitRouter({route:async({places})=>{
      const first=++calls===1;
      assert.deepEqual(places.filter(p=>p.routingRole!=='shaping'),stops);
      if(!first&&scenario==='rejected')return {accepted:false,reasonCode:'hard_constraint_exceeded'};
      const coordinates=[request.anchor,...places.map(p=>p.coordinate),end].map(p=>[p.longitude,p.latitude]);
      const road=first?'path':scenario==='more streets'?'residential':null;
      const details=['more streets','lost streets'].includes(scenario)&&road?{road_class:[[0,coordinates.length-1,road]]}:{};
      const repeat=first?0.3412:scenario==='negligible'?0.32:scenario==='no evidence'?null:0.08;
      return {accepted:true,call:calls,stopVisits:places.map(p=>({placeId:p.id})),path:{points:{coordinates},details},
        statistics:{distanceMeters:first?10000:scenario==='too long'?13000:11000},metrics:{backtrackingRatio:repeat}};
    }});
    const result=await router({request,places:stops,registeredPlaces:f.places,requiredPlaceIds:stops.map(p=>p.id)},
      {remainingCandidates:scenario==='reserved'?3:5,reserveCandidate:()=>true,preservesWishes:()=>scenario!=='lost wish'});
    assert.equal(calls,scenario==='reserved'?1:2,scenario);
    assert.equal(result.call,expected,scenario);
    assert.deepEqual(result.selectedPlaceIds,stops.map(p=>p.id));
    assert.equal(result.circuitEvidence.shapingTargets.length,expected-1);
  }
});

test('paving is length-weighted even without road classes, with unknown gaps and no inference for wheel users',async()=>{
  const f=circuitFixture();
  const coordinates=[[0,0],[0.001,0],[0.004,0]];
  const path=surface=>({points:{coordinates},details:{surface}});
  const mixed=[[0,1,'gravel'],[1,2,'asphalt']];
  const character=surface=>routeCharacter({path:path(surface)},f.request);
  assert.equal(character(mixed).paved,null);
  f.request.preferences.desiredFeatures=['Forest'];
  assert.ok(Math.abs(character(mixed).paved-0.75)<0.001);
  assert.deepEqual(characterWeaknesses(character(mixed)),['paved']);
  for(const unknown of [[],[[1,2,'asphalt']],[[0,2,'other']],[[0,2,'gravel'],[1,2,'paved']]])
    assert.equal(character(unknown).paved,null);
  let calls=0;
  const router=createDynamicCircuitRouter({route:async()=>({accepted:true,stopVisits:[],statistics:{distanceMeters:10000},
    path:path(++calls===1?mixed:[[0,2,'ground']])})});
  const result=await router({request:f.request,places:f.places,registeredPlaces:f.places},{remainingCandidates:5,reserveCandidate:()=>true});
  assert.equal(calls,2);
  assert.equal(result.path.details.surface[0][2],'ground');
  for(const companion of ['stroller','wheelchair']) {
    f.request.understanding={companions:[companion]};
    assert.equal(character(mixed).paved,null);
  }
});
