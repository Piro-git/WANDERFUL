import test from 'node:test';
import assert from 'node:assert/strict';
import {circuitFixture} from './helpers/circuitFixture.js';
import {createDynamicItineraryRouter} from '../src/dynamicResearch/routing.js';
import {createDynamicCircuitRouter,circuitShapingPlaces,buildCircuitCandidates} from '../src/dynamicResearch/circuitRouting.js';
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
