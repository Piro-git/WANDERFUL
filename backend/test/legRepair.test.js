import test from 'node:test';
import assert from 'node:assert/strict';
import {createDynamicItineraryRouter} from '../src/dynamicResearch/routing.js';
import {createDynamicCircuitRouter} from '../src/dynamicResearch/circuitRouting.js';
import {LEG_REPAIR,legBoundaries,stitchLeg,weakestLeg} from '../src/dynamicResearch/legRepair.js';
import {distanceMeters} from '../src/dynamicResearch/places.js';
import {replayCampaignCapture} from '../src/ownerAccess/campaignReplay.js';
import {routeError} from '../src/routing/routeErrors.js';
import {circuitFixture} from './helpers/circuitFixture.js';

// Synthetic fixture geometry, not provider responses: a start A, a stop S 1.1 km north and
// a point D to the east. Routed alone, A-S-A walks the same way back; S-D-A is a separate return.
const A=[-105,40,1500],S=[-105,40.01,1560],D=[-104.99,40.005,1530];
const meters=(p,q)=>distanceMeters({latitude:p[1],longitude:p[0]},{latitude:q[1],longitude:q[0]});
function path(coordinates,legs) {
  const instructions=[];let start=0;
  legs.forEach((end,i)=>{
    instructions.push({text:'Synthetic',distance:sum(coordinates.slice(start,end+1)),time:Math.round(sum(coordinates.slice(start,end+1))*800),interval:[start,end],sign:0});
    instructions.push({text:i===legs.length-1?'Arrive':'Waypoint',distance:0,time:0,interval:[end,end],sign:i===legs.length-1?4:5});
    start=end;
  });
  let ascend=0,descend=0;
  for(let i=1;i<coordinates.length;i++){const e=coordinates[i][2]-coordinates[i-1][2];if(e>0)ascend+=e;else descend-=e;}
  const distance=sum(coordinates);
  return {distance,time:Math.round(distance*800),ascend,descend,points:{type:'LineString',coordinates},instructions,
    details:{road_class:[[0,coordinates.length-1,'path']],surface:[[0,coordinates.length-1,'ground']],hike_rating:[]}};
}
const sum=coordinates=>coordinates.slice(1).reduce((s,c,i)=>s+meters(coordinates[i],c),0);
const outAndBack={provider:'graphhopper',snapped_waypoints:{type:'LineString',coordinates:[A,S,A].map(c=>c.slice(0,2))},paths:[path([A,S,A],[1,2])]};
const returns=[path([S,A],[1]),path([S,D,A],[2])];
const stop={id:'osm:node:2',name:'Synthetic stop',coordinate:{latitude:S[1],longitude:S[0]},category:'viewpoint',
  source:{provider:'openstreetmap',url:'https://www.openstreetmap.org/node/2',version:1},access:{state:'unknown',reason:'source_unavailable',target:null,evidence:[]}};
const request={prompt:'Synthetic loop.',anchor:{latitude:A[1],longitude:A[0]},end:null,
  intent:{activityType:'hiking',routeType:'loop',targetDistanceKm:2.7,difficulty:null},constraints:{hardAvoidances:[]},preferences:{desiredFeatures:[]}};

async function run({alternatives=async()=>returns,places=[stop],maximum=5,legAlternatives}={}) {
  let used=0;const probes=[];
  const router=createDynamicCircuitRouter({route:createDynamicItineraryRouter({provider:{route:async()=>structuredClone(outAndBack)}}),
    ...(legAlternatives===null?{}:{legAlternatives:legAlternatives??(async(input,options)=>{probes.push(input);return alternatives(input,options);})})});
  const result=await router({request,places,registeredPlaces:places,requiredPlaceIds:[]},
    {remainingCandidates:maximum,reserveCandidate:()=>{assert.ok(used<maximum);used++;return true;}});
  return {result,used,probes};
}

test('a walked-back loop without mapped junctions gets its return leg from a GraphHopper alternative',async()=>{
  const plain=await run({legAlternatives:null});
  assert.equal(plain.result.reasonCode,'excessive_backtracking');assert.equal(plain.used,1);
  const {result,used,probes}=await run();
  assert.equal(result.accepted,true,JSON.stringify(result));
  assert.equal(used,2); // the route call and one probe; the stitched route is checked without another call
  assert.deepEqual(probes.map(p=>[p.from,p.to]),[[{latitude:S[1],longitude:S[0]},{latitude:A[1],longitude:A[0]}]]);
  assert.deepEqual(result.circuitEvidence.legAlternatives,{legIndices:[1],source:'graphhopper_alternative_route'});
  assert.deepEqual(result.selectedPlaceIds,[stop.id]);assert.equal(result.circuitEvidence.shapingTargets.length,0);
  assert.ok(result.metrics.backtrackingRatio<0.05);
  assert.deepEqual(result.path.points.coordinates,[A,S,D,A]);
  // Statistics are GraphHopper's pieces: the untouched leg plus the alternative.
  assert.ok(Math.abs(result.statistics.distanceMeters-(meters(A,S)+returns[1].distance))<0.01);
  assert.equal(result.statistics.elevationGainMeters,60);
});

test('a repair that finds no better alternative, or no answer, keeps the measured rejection',async()=>{
  for(const alternatives of [async()=>[returns[0]],async()=>{throw routeError('routing_rate_limited');}]) {
    const {result,used}=await run({alternatives});
    assert.equal(result.accepted,false);assert.equal(result.reasonCode,'excessive_backtracking');
    assert.ok(used<=3);assert.equal(result.circuitEvidence.legAlternatives,undefined);
  }
  // A route budget without a spare call does not probe.
  const {result,used,probes}=await run({maximum:1});
  assert.equal(result.reasonCode,'excessive_backtracking');assert.equal(used,1);assert.equal(probes.length,0);
});

test('mapped trail junctions keep priority: no probe when sourced shaping exists',async()=>{
  const f=circuitFixture();let probes=0;
  const router=createDynamicCircuitRouter({route:createDynamicItineraryRouter({provider:{route:async r=>f.response(r.points)}}),legAlternatives:async()=>{probes++;return [];}});
  const result=await router({request:f.request,places:f.places,registeredPlaces:f.places,requiredPlaceIds:[]},{remainingCandidates:3,reserveCandidate:()=>true});
  assert.equal(result.accepted,true);assert.equal(probes,0);
});

test('stitching keeps instructions, details and leg boundaries continuous',()=>{
  const original=path([A,S,A],[1,2]),stitched=stitchLeg(original,{index:1,from:1,to:2},returns[1]);
  assert.deepEqual(stitched.points.coordinates,[A,S,D,A]);
  assert.deepEqual(legBoundaries(stitched,3),[0,1,3]);
  assert.deepEqual(stitched.instructions.map(i=>[i.interval,i.sign]),[[[0,1],0],[[1,1],5],[[1,3],0],[[3,3],4]]);
  assert.deepEqual(stitched.details.road_class,[[0,1,'path'],[1,3,'path']]);
  assert.equal(stitched.ascend,60);assert.equal(stitched.descend,60);
  // The weak leg of an out-and-back is the later of the two equal legs: the way back.
  assert.equal(weakestLeg(original,3,'repeat').index,1);
  // Pieces that do not meet at the leg ends are never joined.
  assert.equal(stitchLeg(original,{index:1,from:1,to:2},path([D,A],[1])),null);
  assert.ok(LEG_REPAIR.maxWeightFactor<=2&&LEG_REPAIR.maxPaths<=3);
});

test('campaign replay skips leg-repair probes instead of failing the capture',async()=>{
  const replay=await replayCampaignCapture([
    {type:'provider_dispatch',attemptId:'00000000-0000-4000-8000-000000000000',payload:{profile:'foot',points:[[S[0],S[1]],[A[0],A[1]]],algorithm:'alternative_route'}},
    {type:'provider_response',response:{provider:'graphhopper',paths:returns}}]);
  assert.deepEqual(replay.results,[]);assert.equal(replay.partialEvidence,false);
});

test('a point-to-point walk with a street leg takes a greener alternative within the detour bound',async()=>{
  const E=[-105,40.02,1600],near=[-104.995,40.015,1580],far=[-104.98,40.015,1580];
  const original=path([A,S,E],[1,2]);
  original.details={road_class:[[0,1,'path'],[1,2,'residential']],surface:[[0,1,'ground'],[1,2,'asphalt']],hike_rating:[]};
  const response={provider:'graphhopper',snapped_waypoints:{type:'LineString',coordinates:[A,S,E].map(c=>c.slice(0,2))},paths:[original]};
  const p2p={...request,end:{latitude:E[1],longitude:E[0]},intent:{...request.intent,routeType:'pointToPoint',targetDistanceKm:null}};
  // GraphHopper's first alternative is the measured street leg itself.
  const street=path([S,E],[1]);street.details={road_class:[[0,1,'residential']],surface:[[0,1,'asphalt']],hike_rating:[]};
  const runWith=async alternative=>{
    let used=0;
    const router=createDynamicCircuitRouter({route:createDynamicItineraryRouter({provider:{route:async()=>structuredClone(response)}}),legAlternatives:async()=>[street,alternative]});
    const result=await router({request:p2p,places:[stop],registeredPlaces:[stop],requiredPlaceIds:[]},{remainingCandidates:5,reserveCandidate:()=>{used++;return true;}});
    return {result,used};
  };
  const green=await runWith(path([S,near,E],[2]));
  assert.equal(green.result.accepted,true);assert.deepEqual(green.result.circuitEvidence.legAlternatives?.legIndices,[1]);
  assert.deepEqual(green.result.path.points.coordinates,[A,S,near,E]);assert.equal(green.used,2);
  // More than a quarter longer than the measured walk: the street leg stays.
  const detour=await runWith(path([S,far,E],[2]));
  assert.equal(detour.result.accepted,true);assert.equal(detour.result.circuitEvidence.legAlternatives,undefined);
  assert.deepEqual(detour.result.path.points.coordinates,[A,S,E]);
});

test('a loop far below the requested distance gets a GraphHopper round trip inserted at its stop',async()=>{
  const {createLoopExtensionProbe,extensionDistance}=await import('../src/dynamicResearch/legRepair.js');
  const R1=[-104.985,40.01,1560],R2=[-104.985,40.025,1600],R3=[-105,40.025,1590];
  // GraphHopper's own round trip from the stop, with one generated via point of its own.
  const roundTrip=path([S,R1,R2,R3,S],[2,4]);
  const longRequest={...request,intent:{...request.intent,targetDistanceKm:7.5}};
  assert.ok(Math.abs(extensionDistance(longRequest,outAndBack.paths[0])-(7500-outAndBack.paths[0].distance)*0.9)<1e-6);
  assert.equal(extensionDistance(request,outAndBack.paths[0]),null); // 2.2 km against 2.7 km is not too short
  let used=0;const asked=[];
  const router=createDynamicCircuitRouter({route:createDynamicItineraryRouter({provider:{route:async()=>structuredClone(outAndBack)}}),
    legAlternatives:async()=>[],loopExtension:async input=>{asked.push(input);return [roundTrip];}});
  const result=await router({request:longRequest,places:[stop],registeredPlaces:[stop],requiredPlaceIds:[]},
    {remainingCandidates:5,reserveCandidate:()=>{used++;return true;}});
  assert.equal(result.accepted,true,JSON.stringify(result));assert.equal(used,2);
  assert.deepEqual(asked.map(a=>[a.at,a.seed]),[[{latitude:S[1],longitude:S[0]},11]]);
  assert.deepEqual(result.circuitEvidence.loopExtension,{placeId:stop.id,source:'graphhopper_round_trip'});
  assert.deepEqual(result.path.points.coordinates,[A,S,R1,R2,R3,S,A]);
  assert.ok(Math.abs(result.statistics.distanceMeters-(outAndBack.paths[0].distance+roundTrip.distance))<0.01);
  assert.deepEqual(result.selectedPlaceIds,[stop.id]);
  // The round trip's own via point is not a stop: only the real stop's instruction remains.
  assert.equal(result.path.instructions.filter(i=>i.sign===5).length,1);
  // The probe asks GraphHopper for a round trip from the stop's snapped point.
  let sent;
  await createLoopExtensionProbe({provider:{route:async r=>{sent=r;return {paths:[]};}}})({request:longRequest,at:{latitude:S[1],longitude:S[0]},distanceMeters:4000,seed:11});
  assert.equal(sent.algorithm,'round_trip');assert.equal(sent.points.length,1);assert.deepEqual(sent.roundTrip,{distanceMeters:4000,seed:11});
});

test('the round-trip detour exemption is internal to loops and bounded by the route length',async()=>{
  const route=createDynamicItineraryRouter({provider:{route:async()=>structuredClone(outAndBack)}});
  await assert.rejects(route({request:{...request,end:request.anchor,intent:{...request.intent,routeType:'pointToPoint'}},places:[stop],insertedRoundTripMeters:100}),{message:'invalid_round_trip'});
  await assert.rejects(route({request,places:[stop],insertedRoundTripMeters:-1}),{message:'invalid_round_trip'});
  assert.equal((await route({request,places:[stop],insertedRoundTripMeters:1e9})).reasonCode,'invalid_statistics');
});

test('campaign replay also skips a round trip probe',async()=>{
  const replay=await replayCampaignCapture([
    {type:'provider_dispatch',attemptId:'00000000-0000-4000-8000-000000000001',payload:{profile:'foot',points:[[S[0],S[1]]],algorithm:'round_trip'}},
    {type:'provider_response',response:{provider:'graphhopper',paths:returns.slice(0,1)}}]);
  assert.deepEqual(replay.results,[]);
  // A probe the provider refused leaves no partial evidence either.
  const failed=await replayCampaignCapture([
    {type:'provider_dispatch',attemptId:'00000000-0000-4000-8000-000000000002',payload:{profile:'foot',points:[[S[0],S[1]]],algorithm:'round_trip'}},
    {type:'provider_failure',code:'routing_rate_limited'}]);
  assert.deepEqual(failed.results,[]);assert.equal(failed.partialEvidence,false);
});

test('a rejected loop extension still leaves the leg repair for the original itinerary',async()=>{
  const R1=[-104.985,40.01,1560],R2=[-104.985,40.025,1600],R3=[-105,40.025,1590];
  // A round trip of the right length, but on a major road the request rules out.
  const roundTrip=path([S,R1,R2,R3,S],[2,4]);roundTrip.details.road_class=[[0,4,'primary']];
  const avoiding={...request,intent:{...request.intent,targetDistanceKm:7.5},constraints:{hardAvoidances:['majorRoads']}};
  const asked=[];let used=0;
  const router=createDynamicCircuitRouter({route:createDynamicItineraryRouter({provider:{route:async()=>structuredClone(outAndBack)}}),
    loopExtension:async()=>{asked.push('extension');return [roundTrip];},legAlternatives:async()=>{asked.push('leg');return returns;}});
  const result=await router({request:avoiding,places:[stop],registeredPlaces:[stop],requiredPlaceIds:[]},
    {remainingCandidates:5,reserveCandidate:()=>{used++;return true;}});
  assert.deepEqual(asked,['extension','leg']);
  // The leg repair alone leaves the loop too short, so the original rejection stands; it was tried.
  assert.equal(result.accepted,false);assert.equal(result.reasonCode,'excessive_backtracking');assert.equal(used,3);
  assert.equal(result.circuitEvidence?.loopExtension,undefined);
});
