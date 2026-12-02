import test from 'node:test';
import assert from 'node:assert/strict';
import {circuitFixture} from './helpers/circuitFixture.js';
import {createDynamicItineraryRouter} from '../src/dynamicResearch/routing.js';
import {createDynamicCircuitRouter,ROUND_TRIP_SEED} from '../src/dynamicResearch/circuitRouting.js';
import {bikeRouteCharacter,lessRepeatedBikeCharacter} from '../src/routing/cycling/bikeSelection.js';

// A ride loop that retraces itself: with no bike-network shaping targets the application
// measures GraphHopper's round trip and the circular stop order itself. The kept ride is
// replaced only by a clearly less retraced one and is never lost.
const STEP=0.000899322;
function measured({repeat,road='cycleway'}) {
  return {accepted:true,stopVisits:[],statistics:{distanceMeters:1000,elevationGainMeters:0},metrics:{backtrackingRatio:repeat},
    path:{distance:1000,ascend:0,points:{type:'LineString',coordinates:Array.from({length:11},(_,i)=>[10,50+i*STEP,100])},instructions:[],
      details:{road_class:[[0,10,road]],surface:[[0,10,'asphalt']]}}};
}
const anchor={latitude:50,longitude:10};
const stop=(id,latitude,longitude)=>({id,name:id,coordinate:{latitude,longitude}});
// East, north, west of the start, ordered as a zigzag (east, west, north).
const zigzag=[stop('osm:node:1',50,10.1),stop('osm:node:2',50,9.9),stop('osm:node:3',50.1,10)];
const rideRequest=(extra={})=>({prompt:'40 km bike loop',anchor,end:null,intent:{activityType:'biking',routeType:'loop',targetDistanceKm:40,difficulty:null},
  constraints:{hardAvoidances:[]},preferences:{desiredFeatures:[]},clientFeatures:['bike_stop_approach','stop_free_loop'],...extra});

async function run(outcomes,{request=rideRequest(),places=zigzag,maximum=5,required=[]}={}) {
  const calls=[];let used=0;
  const router=createDynamicCircuitRouter({route:async args=>{
    calls.push(args);
    const next=outcomes[calls.length-1];
    return next.accepted===false?next:measured(next);
  }});
  const result=await router({request,places,registeredPlaces:places,requiredPlaceIds:required},
    {remainingCandidates:maximum,reserveCandidate:()=>{assert.ok(used<maximum);used++;return true;}});
  return {result,calls};
}

test('a retraced ride loop is replaced by a clearly less retraced round trip from the start', async () => {
  const {result,calls}=await run([{repeat:0.37},{repeat:0.05}]);
  assert.equal(calls.length,2);
  assert.deepEqual(calls[1].roundTrip,{seed:ROUND_TRIP_SEED});
  assert.deepEqual(calls[1].places,[],'the round trip has no stops');
  assert.equal(result.metrics.backtrackingRatio,0.05);
  assert.deepEqual(result.selectedPlaceIds,[]);
});

test('a rejected ride can use the same bounded circuit alternatives', async () => {
  const rejected={accepted:false,reasonCode:'excessive_backtracking'};
  const recovered=await run([rejected,{repeat:0.03}]);
  assert.equal(recovered.calls.length,2);
  assert.deepEqual(recovered.calls[1].roundTrip,{seed:ROUND_TRIP_SEED});
  assert.equal(recovered.calls[1].request.intent.activityType,'biking');
  assert.equal(recovered.calls[1].request.intent.targetDistanceKm,40);
  assert.equal(recovered.result.metrics.backtrackingRatio,0.03);
  assert.deepEqual(recovered.result.selectedPlaceIds,[]);

  const withRequiredStop=await run([rejected,{repeat:0.04}],{required:[zigzag[0].id]});
  assert.equal(withRequiredStop.calls[1].roundTrip,undefined);
  assert.deepEqual(new Set(withRequiredStop.result.selectedPlaceIds),new Set(zigzag.map(p=>p.id)));

  const failed=await run([rejected,{accepted:false,reasonCode:'soft_distance_deviation'},rejected]);
  assert.equal(failed.calls.length,3);
  assert.equal(failed.result.reasonCode,'excessive_backtracking');
  assert.equal((await run([rejected],{maximum:3})).calls.length,1);
});

test('without a better round trip the stops are tried in circular order, and the first ride is kept if neither helps', async () => {
  const reordered=await run([{repeat:0.37},{repeat:0.33},{repeat:0.1}]);
  assert.equal(reordered.calls.length,3);
  assert.deepEqual(reordered.calls[2].places.map(p=>p.id),['osm:node:1','osm:node:3','osm:node:2'],'east, north, west: the way out and home part');
  assert.equal(reordered.calls[2].roundTrip,undefined);
  assert.equal(reordered.result.metrics.backtrackingRatio,0.1);
  assert.deepEqual(reordered.result.selectedPlaceIds,['osm:node:1','osm:node:3','osm:node:2']);

  const kept=await run([{repeat:0.37},{accepted:false,reasonCode:'soft_distance_deviation'},{repeat:0.36}]);
  assert.equal(kept.calls.length,3);
  assert.equal(kept.result.metrics.backtrackingRatio,0.37,'an accepted ride is never lost');
  assert.deepEqual(kept.result.selectedPlaceIds,zigzag.map(p=>p.id));
});

test('stops in the same direction do not hide the widest empty sector', async () => {
  const [nearEast,,north]=zigzag;
  const farEast=stop('osm:node:4',50,10.2);
  const {result,calls}=await run([{repeat:0.37},{repeat:0.10}],{
    request:rideRequest({clientFeatures:['bike_stop_approach']}),places:[nearEast,north,farEast]
  });
  assert.equal(calls.length,2);
  assert.deepEqual(calls[1].places,[nearEast,farEast,north]);
  assert.equal(result.metrics.backtrackingRatio,0.10);
});

test('a round trip never replaces stops the user named, wished for or required, nor reaches an app that cannot show it', async () => {
  const wished=await run([{repeat:0.37},{repeat:0.1}],{request:rideRequest({understanding:{wishKinds:['viewpoint']}})});
  assert.equal(wished.calls[1].roundTrip,undefined,'only the circular order is tried');
  assert.equal(wished.calls[1].places.length,3);
  const named=await run([{repeat:0.37},{repeat:0.1}],{request:rideRequest({understanding:{mustVisitPlaces:['Zeist']}})});
  assert.equal(named.calls[1].roundTrip,undefined);
  const required=await run([{repeat:0.37},{repeat:0.1}],{required:['osm:node:1']});
  assert.equal(required.calls[1].roundTrip,undefined);
  const shipped=await run([{repeat:0.37},{repeat:0.1}],{request:rideRequest({clientFeatures:['bike_stop_approach']})});
  assert.equal(shipped.calls[1].roundTrip,undefined,'the shipped app rejects a loop without stops');
  assert.equal(shipped.calls[1].places.length,3);
});

test('no extra routing for a loop that hardly retraces, without spare route calls, or for walks', async () => {
  assert.equal((await run([{repeat:0.2}])).calls.length,1);
  assert.equal((await run([{repeat:0.37}],{maximum:3})).calls.length,1,'the wish repair and one model revision keep their calls');
  const walk=rideRequest();walk.intent={...walk.intent,activityType:'hiking'};
  assert.equal((await run([{repeat:0.37}],{request:walk})).calls.length,1);
  // Two stops have no other circular order than the reverse, which shares the same paths.
  const two=await run([{repeat:0.37},{repeat:0.33}],{places:zigzag.slice(0,2)});
  assert.equal(two.calls.length,2);assert.equal(two.result.metrics.backtrackingRatio,0.37);
});

test('a less retraced ride must not be worse otherwise', () => {
  const request={intent:{activityType:'biking',routeType:'loop',targetDistanceKm:1,difficulty:null,bikeType:'touring'}};
  const c=o=>bikeRouteCharacter(measured(o),request);
  assert.equal(lessRepeatedBikeCharacter(c({repeat:0.1}),c({repeat:0.37})),true);
  assert.equal(lessRepeatedBikeCharacter(c({repeat:0.3}),c({repeat:0.37})),false,'a small drop is not worth a different route');
  assert.equal(lessRepeatedBikeCharacter(c({repeat:0.1,road:'primary'}),c({repeat:0.37})),false,'more traffic loses');
});

test('the itinerary router measures a round trip with the same checks and only checks the requested start', async () => {
  const f=circuitFixture({spur:false}),requests=[];
  const route=createDynamicItineraryRouter({provider:{route:async request=>{
    requests.push(request);
    // GraphHopper also reports the points it generated for the round trip.
    return f.response([f.coords[1],f.coords[2],f.coords[3],f.coords[4],f.coords[1]]);
  }}});
  const request={...f.request,intent:{...f.request.intent,activityType:'biking'}};
  const result=await route({request,places:[],roundTrip:{seed:ROUND_TRIP_SEED}});
  assert.equal(result.accepted,true,JSON.stringify({reason:result.reasonCode}));
  assert.equal(requests[0].algorithm,'round_trip');
  assert.equal(requests[0].points.length,1);
  assert.deepEqual(requests[0].roundTrip,{distanceMeters:Math.round(f.request.intent.targetDistanceKm*1000),seed:ROUND_TRIP_SEED});
  assert.deepEqual(result.stopVisits,[]);
  assert.match(result.explanation,/round trip from your start/);
  await assert.rejects(route({request,places:f.places,roundTrip:{seed:ROUND_TRIP_SEED}}),/invalid_round_trip/);
  await assert.rejects(route({request:{...request,intent:{...request.intent,routeType:'pointToPoint'}},places:[],roundTrip:{seed:1}}),/invalid_round_trip/);
});

// The whole planner: a retraced 40 km ride loop through three model-chosen stops. Only a client
// that accepts a loop without stops gets GraphHopper's round trip; every other client keeps stops.
test('the planner delivers the stop-free round trip only to a client that accepts it', async () => {
  const {planDynamicResearch}=await import('../src/dynamicResearch/planner.js');
  const center={latitude:52.09,longitude:5.12};
  const source=id=>({provider:'openstreetmap',url:`https://www.openstreetmap.org/node/${id}`,version:1});
  const sights=[[1,52.09,5.22],[2,52.09,5.02],[3,52.19,5.12]].map(([id,latitude,longitude])=>
    ({id:`osm:node:${id}`,name:`Sight ${id}`,category:'castle',coordinate:{latitude,longitude},source:source(id)}));
  const plan=async clientFeatures=>{
    const routed=[];
    const route=async({places,roundTrip})=>{
      routed.push(roundTrip?'round_trip':places.map(p=>p.id).join(','));
      const coordinates=[[center.longitude,center.latitude],...places.map(p=>[p.coordinate.longitude,p.coordinate.latitude]),[center.longitude+0.1,center.latitude+0.05],[center.longitude,center.latitude]];
      const last=coordinates.length-1;
      return {accepted:true,stopVisits:places.map(p=>({placeId:p.id,targetKind:'poi',targetReached:true,poiVisitConfirmed:false})),
        path:{distance:40000,ascend:50,points:{type:'LineString',coordinates},instructions:[],details:{road_class:[[0,last,'cycleway']],surface:[[0,last,'asphalt']]}},
        statistics:{distanceMeters:40000,durationSeconds:9000,elevationGainMeters:50},metrics:{backtrackingRatio:roundTrip?0.04:0.37},limitations:[]};
    };
    const {createDynamicCircuitRouter}=await import('../src/dynamicResearch/circuitRouting.js');
    const request={prompt:'40 km bike loop from Utrecht on cycle paths',researchMode:'mapped_places',anchor:center,end:null,locale:'en',
      intent:{routeType:'loop',activityType:'biking',targetDistanceKm:40,difficulty:null},
      constraints:{maximumDistanceKm:null,maximumDurationMinutes:null,maximumElevationGainMeters:null,hardAvoidances:[]},
      preferences:{desiredFeatures:[],avoidFeatures:[],targetDurationMinutes:null,distanceOrigin:'prompt',preferenceOrigin:'prompt'},
      understanding:{mustVisitPlaces:[],companions:[],wishes:[],wishKinds:[]},...(clientFeatures?{clientFeatures}:{})};
    const result=await planDynamicResearch(request,{search:async()=>sights,
      access:async({places})=>places.map(p=>({schemaVersion:1,placeId:p.id,state:'unknown',reason:'connection_not_documented',checkedAt:new Date().toISOString(),evidence:[],target:null,routingTargets:[]})),
      interact:(()=>{let turns=0;return async()=>({steps:++turns===1
        ?[{type:'function_call',id:'s',name:'search_places',arguments:{radiusMeters:15000,kinds:['castle']}}]
        :turns===2?[{type:'function_call',id:'r',name:'route_itinerary',arguments:{placeIds:sights.map(p=>p.id)}}]:[]});})(),
      route,routeCandidates:createDynamicCircuitRouter({route})});
    return {result,routed};
  };
  const opted=await plan(['bike_stop_approach','stop_free_loop']);
  assert.equal(opted.result.accepted,true,JSON.stringify(opted.result).slice(0,400));
  assert.deepEqual(opted.routed,['osm:node:1,osm:node:2,osm:node:3','round_trip']);
  assert.deepEqual(opted.result.places,[]);
  assert.deepEqual(opted.result.stopVisits,[]);
  assert.equal(opted.result.metrics.backtrackingRatio,0.04);
  const shipped=await plan(['bike_stop_approach']);
  assert.equal(shipped.result.accepted,true);
  assert.ok(!shipped.routed.includes('round_trip'),'the shipped app rejects a loop without stops');
  assert.ok(shipped.result.places.length>0);
});
