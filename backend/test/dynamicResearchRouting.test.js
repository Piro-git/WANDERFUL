import test from 'node:test';
import assert from 'node:assert/strict';
import {createDynamicItineraryRouter} from '../src/dynamicResearch/routing.js';
import {routeError} from '../src/routing/routeErrors.js';
import {distanceMeters} from '../src/dynamicResearch/places.js';
import {buildGraphHopperRequest} from '../src/routing/graphHopperProvider.js';
const points=[{latitude:57.2,longitude:-4.7},{latitude:57.21,longitude:-4.68},{latitude:57.22,longitude:-4.7},{latitude:57.21,longitude:-4.72},{latitude:57.2,longitude:-4.7}];
const geom=points=>({type:'LineString',coordinates:points.map(p=>[p.longitude,p.latitude])});
function response() {
 const distance=points.slice(1).reduce((total,p,i)=>total+distanceMeters(points[i],p),0);
 return {provider:'graphhopper',snapped_waypoints:geom(points),paths:[{distance,time:Math.round(distance/1.2*1000),ascend:100,descend:100,
  points:geom(points),instructions:[{text:'Continue',distance,time:Math.round(distance/1.2*1000),interval:[0,4],sign:0}],
  details:{road_class:[[0,4,'path']],surface:[],hike_rating:[]}}]};
}
const input={request:{anchor:points[0],intent:{activityType:'hiking',routeType:'loop',targetDistanceKm:6,difficulty:null}},places:points.slice(1,-1).map((coordinate,i)=>({id:`osm:node:${i+1}`,coordinate}))};
test('central routing receives source coordinates and evaluated path yields honest measured statistics',async()=>{
 let calls=0;
 const route=createDynamicItineraryRouter({provider:{route:async request=>{calls++;assert.deepEqual(request.points,points);assert.equal(request.profile,'foot');assert.equal(request.algorithm,undefined);return response();}}});
 const result=await route(input);
 assert.equal(result.accepted,true);assert.equal(calls,1);assert.equal(result.statistics.distanceMeters,response().paths[0].distance);
 assert.equal(result.geometryProvider,'graphhopper');assert.equal(result.waypointChecks.length,5);
});
test('walking itineraries request trail costs between real stops for loops and point-to-point trips', async () => {
  for (const routeType of ['loop','pointToPoint']) {
    for (const activityType of ['hiking','trailRunning','biking']) {
      const intent = {...input.request.intent,routeType,activityType,difficulty:'easy'};
      const request = {...input.request,intent,end:points.at(-1),preferences:{avoidFeatures:['steepClimbs','repeatedPath']},
        constraints:{hardAvoidances:['majorRoads']}};
      const router = createDynamicItineraryRouter({provider:{route:async validated => {
        assert.deepEqual(validated.points,points);
        if (activityType === 'biking') assert.equal(validated.preferences,undefined);
        else assert.deepEqual(validated.preferences,{activityType,avoid:['majorRoads','steepClimbs'],difficulty:'easy'});
        return response();
      }}});
      await router({request,places:input.places});
    }
  }
  for (const companion of ['wheelchair','stroller']) {
    const router = createDynamicItineraryRouter({provider:{route:async validated => {
      assert.equal(validated.preferences,undefined);
      return response();
    }}});
    await router({...input,request:{...input.request,understanding:{companions:[companion]}}});
  }
});
for(const locale of [undefined,'en','de'])test(`dynamic routing forwards explicit UI locale ${locale??'omitted'} to GraphHopper without changing instructions`,async()=>{
 const expected=locale??'en';
 const r=response();r.paths[0].instructions[0].text=expected==='de'?'Geradeaus gehen':'Continue straight';
 const route=createDynamicItineraryRouter({provider:{route:async request=>{
  assert.equal(request.locale,expected);
  const body=JSON.parse(buildGraphHopperRequest(request,{baseUrl:'https://graphhopper.com/api/1',apiKey:'offline-fixture'},{unsimplifiedGeometry:true}).init.body);
  assert.equal(body.locale,expected);assert.equal(body.instructions,true);assert.equal(body.way_point_max_distance,0);
  return r;
 }}});
 // English prompt + German UI, and German prompt + omitted locale: prompt language has no effect.
 const result=await route({...input,request:{...input.request,prompt:locale==='de'?'Plan a loop':'Plane eine Rundwanderung',...(locale===undefined?{}:{locale})}});
 assert.equal(result.accepted,true);
 assert.deepEqual(result.path.instructions,r.paths[0].instructions);
 assert.equal(result.statistics.distanceMeters,r.paths[0].distance);
});
test('strict distance, duration and missing elevation evidence reject with measured revision feedback',async()=>{
 for(const constraints of [{maximumDistanceKm:4},{maximumDurationMinutes:10},{maximumElevationGainMeters:50}]) {
  const route=createDynamicItineraryRouter({provider:{route:async()=>response()}});
  const result=await route({...input,request:{...input.request,constraints}});
  assert.equal(result.accepted,false);assert.equal(result.reasonCode,'hard_constraint_exceeded');assert.ok(result.statistics.distanceMeters>4000);
 }
});
test('unsupported strict exclusions fail without spending a route call',async()=>{
 let calls=0;const route=createDynamicItineraryRouter({provider:{route:async()=>{calls++;return response();}}});
 const result=await route({...input,request:{...input.request,constraints:{hardAvoidances:['crowds']}}});
 assert.equal(result.reasonCode,'hard_constraint_evidence_unavailable');assert.equal(calls,0);
});
test('soft distance deviation gives feedback but cannot become final success',async()=>{
 const route=createDynamicItineraryRouter({provider:{route:async()=>response()}});
 const result=await route({...input,request:{...input.request,intent:{...input.request.intent,targetDistanceKm:15}}});
 assert.equal(result.reasonCode,'soft_distance_deviation');assert.ok(result.statistics.distanceMeters>0);
});
test('an automatic loop is rejected for a graded mountain path, a chosen stop is not',async()=>{
 const shaping=input.places.map(p=>({...p,routingRole:'shaping',trailJunction:true}));
 const run=async(places,rating,intent={})=>{
  const r=response();r.paths[0].details.hike_rating=[[1,2,rating]];
  return createDynamicItineraryRouter({provider:{route:async()=>r}})({...input,places,
   request:{...input.request,intent:{...input.request.intent,activityType:'hiking',...intent}}});
 };
 assert.equal((await run(shaping,2)).accepted,true);
 const rejected=await run(shaping,3);
 assert.equal(rejected.reasonCode,'difficulty_evidence_conflict');assert.ok(rejected.statistics.distanceMeters>0);
 assert.equal((await run(shaping,2,{difficulty:'easy'})).reasonCode,'difficulty_evidence_conflict');
 assert.equal((await run(shaping,3,{difficulty:'hard'})).accepted,true);
 assert.equal((await run(shaping,4,{difficulty:'hard'})).reasonCode,'difficulty_evidence_conflict');
 assert.equal((await run(input.places,4)).accepted,true);
});
test('incorrect provenance, missing snaps and fabricated statistics are rejected',async()=>{
 for(const mutate of [r=>{r.provider='mock';},r=>{delete r.snapped_waypoints;},r=>{r.paths[0].distance=15000;}]) {
  const r=response();mutate(r);const route=createDynamicItineraryRouter({provider:{route:async()=>r}});
  const result=await route(input);assert.equal(result.accepted,false);assert.equal(result.statistics,undefined);
 }
});
test('strict road avoidance needs continuous allowed evidence',async()=>{
 const r=response();r.paths[0].details.road_class=[[1,4,'path']];
 const route=createDynamicItineraryRouter({provider:{route:async()=>r}});
 const result=await route({...input,request:{...input.request,constraints:{hardAvoidances:['majorRoads']}}});
 assert.equal(result.reasonCode,'road_exclusion_unverified');
});

test('confirmed missing connection is revision feedback; service errors and cancellation remain failures',async()=>{
 const route=createDynamicItineraryRouter({provider:{route:async()=>{throw routeError('route_not_found');}}});
 assert.deepEqual(await route(input),{accepted:false,reasonCode:'route_connection_not_found'});
 for(const code of ['routing_unavailable','routing_rate_limited','configuration_missing','request_cancelled','route_timed_out']) {
  const error=routeError(code);
  const failing=createDynamicItineraryRouter({provider:{route:async()=>{throw error;}}});
  await assert.rejects(failing(input),error);
 }
 await assert.rejects(route(input,{signal:AbortSignal.abort()}),{code:'route_not_found'});
});


test('a place beyond the strict approach threshold is identified for model revision',async()=>{
 const route=createDynamicItineraryRouter({provider:{route:async()=>response()}});
 const selected=structuredClone(input.places);selected[0].coordinate.latitude+=0.0011;
 const result=await route({...input,places:selected});
 assert.equal(result.accepted,false);assert.equal(result.reasonCode,'place_approach_too_far');
 assert.equal(result.waypointEvidence.role,'stop');assert.equal(result.waypointEvidence.index,1);assert.equal(result.waypointEvidence.thresholdMeters,100);assert.equal(result.waypointEvidence.measurement,'source_to_snap');
 assert.deepEqual(result.unreachedPlaceIds,['osm:node:1']);
 assert.equal(result.statistics.distanceMeters,response().paths[0].distance);
});


test('pilot location limit reserves start and end before spending provider calls',async()=>{
 let calls=0;const route=createDynamicItineraryRouter({provider:{route:async()=>{calls++;return response();}}});
 const result=await route({...input,places:[...input.places,input.places[0]]});
 assert.deepEqual(result,{accepted:false,reasonCode:'too_many_places'});assert.equal(calls,0);
});

test('documented boundary entrance is routed without moving the POI or claiming a visit',async()=>{
 const selected=structuredClone(input.places),poi=selected[0];
 const entrance=structuredClone(poi.coordinate);poi.coordinate.latitude+=0.005;poi.id='osm:way:8';
 poi.access={state:'documented',placeId:poi.id,evidence:[{id:poi.id,nodeIds:[999,7,6,999]},{id:'osm:node:999'}],
 target:{kind:'entrance',osmId:'osm:node:999',relationship:'entrance_node_on_poi_boundary',coordinate:entrance,remainingWalkMeters:null,poiVisitConfirmed:false}};
 const router=createDynamicItineraryRouter({provider:{route:async req=>{assert.deepEqual(req.points[1],entrance);return response();}}});
 const result=await router({...input,places:selected});assert.equal(result.accepted,true);
 assert.equal(result.stopVisits[0].targetKind,'entrance');assert.equal(result.stopVisits[0].poiVisitConfirmed,false);
 assert.notDeepEqual(poi.coordinate,entrance);
 poi.access.evidence[0].nodeIds=[7,6,5,7];
 await assert.rejects(router({...input,places:selected}),{message:'invalid_access_evidence'});
});

// A direct hike: GraphHopper's own alternatives replace the first path only for a
// measured drop in streets/paved footways within a bounded detour (synthetic paths).
const directStart={latitude:57.2,longitude:-4.7},directEnd={latitude:57.23,longitude:-4.7};
function directPath(via,roadClass,surface='ground') {
 const line=[directStart,via,directEnd];
 const distance=line.slice(1).reduce((total,p,i)=>total+distanceMeters(line[i],p),0);
 return {distance,time:Math.round(distance/1.2*1000),ascend:50,descend:50,points:geom(line),
  instructions:[{text:'Continue',distance,time:Math.round(distance/1.2*1000),interval:[0,2],sign:0}],
  details:{road_class:[[0,2,roadClass]],surface:[[0,2,surface]],hike_rating:[]}};
}
const directRequest=(activityType='hiking',extra={})=>({anchor:directStart,end:directEnd,locale:'en',
 intent:{activityType,routeType:'pointToPoint',targetDistanceKm:null,difficulty:null},...extra});
const streetFirst=directPath({latitude:57.215,longitude:-4.7},'residential','asphalt');
const trailNearby=directPath({latitude:57.215,longitude:-4.69},'track','gravel');
const trailFarAway=directPath({latitude:57.215,longitude:-4.62},'path','ground');
test('a direct hike chooses a GraphHopper alternative only for fewer streets within a bounded detour',async()=>{
 const seen=[];
 const router=paths=>createDynamicItineraryRouter({provider:{route:async validated=>{
  seen.push(validated);
  return {provider:'graphhopper',snapped_waypoints:geom([directStart,directEnd]),paths:structuredClone(paths)};
 }}});
 const chosen=await router([streetFirst,trailFarAway,trailNearby])({request:directRequest(),places:[]});
 assert.equal(chosen.accepted,true);
 assert.equal(seen[0].algorithm,'alternative_route');assert.equal(seen[0].alternativeRoute.maxPaths,3);
 // No walking cost model with alternatives: the standard graph serves them without flexible mode.
 assert.equal(seen[0].preferences,undefined);
 assert.equal(chosen.statistics.distanceMeters,trailNearby.distance);
 // A trail more than 25 % longer never replaces the first path.
 const kept=await router([streetFirst,trailFarAway])({request:directRequest('trailRunning'),places:[]});
 assert.equal(kept.statistics.distanceMeters,streetFirst.distance);
 // Equal composition keeps GraphHopper's first path.
 const same=await router([trailNearby,directPath({latitude:57.215,longitude:-4.695},'path')])({request:directRequest(),places:[]});
 assert.equal(same.statistics.distanceMeters,trailNearby.distance);
});
test('alternatives are not requested with stops, for bikes or for wheel-bound companions',async()=>{
 const cases=[[directRequest('biking'),[]],[directRequest('hiking',{understanding:{companions:['stroller']}}),[]],
  [directRequest(),[{id:'osm:node:9',coordinate:{latitude:57.215,longitude:-4.69}}]]];
 for(const [request,places] of cases) {
  const router=createDynamicItineraryRouter({provider:{route:async validated=>{
   assert.equal(validated.algorithm,undefined);
   return {provider:'graphhopper',snapped_waypoints:geom(validated.points),paths:[directPath({latitude:57.215,longitude:-4.69},'track')]};
  }}});
  await router({request,places});
 }
});
test('a greener alternative that fails a hard limit never costs the valid first path',async()=>{
 const router=createDynamicItineraryRouter({provider:{route:async()=>({provider:'graphhopper',
  snapped_waypoints:geom([directStart,directEnd]),paths:structuredClone([streetFirst,trailNearby])})}});
 // The greener path is a little longer; a maximum between both lengths keeps the first path.
 const maximumDistanceKm=(streetFirst.distance+trailNearby.distance)/2/1000;
 assert.ok(trailNearby.distance>streetFirst.distance);
 const kept=await router({request:directRequest('hiking',{constraints:{maximumDistanceKm}}),places:[]});
 assert.equal(kept.accepted,true);assert.equal(kept.statistics.distanceMeters,streetFirst.distance);
 const greener=await router({request:directRequest('hiking',{constraints:{maximumDistanceKm:trailNearby.distance/1000+1}}),places:[]});
 assert.equal(greener.statistics.distanceMeters,trailNearby.distance);
});

test('direct hiking alternatives can improve paving for a forest wish without trading paths for streets',async()=>{
 const first=directPath({latitude:57.215,longitude:-4.7},'path','asphalt');
 const street=directPath({latitude:57.215,longitude:-4.696},'residential','gravel');
 const router=createDynamicItineraryRouter({provider:{route:async()=>({provider:'graphhopper',
   snapped_waypoints:geom([directStart,directEnd]),paths:structuredClone([first,street,trailNearby])})}});
 const distance=async desiredFeatures=>(await router({request:directRequest('hiking',{preferences:{desiredFeatures}}),places:[]})).statistics.distanceMeters;
 assert.equal(await distance([]),first.distance);
 assert.equal(await distance(['forest']),trailNearby.distance);
 first.details.surface=[[0,1,'asphalt']];
 assert.equal(await distance(['forest']),first.distance);
});
