import test from 'node:test';
import assert from 'node:assert/strict';
import {createDynamicItineraryRouter} from '../src/dynamicResearch/routing.js';
import {distanceMeters} from '../src/dynamicResearch/places.js';

const line=points=>({type:'LineString',coordinates:points.map(p=>[p.longitude,p.latitude])});

function routeFixture(corners,stops) {
  const path=[...corners,corners[0]];
  const waypoints=[corners[0],...stops,corners[0]];
  const distance=path.slice(1).reduce((sum,point,index)=>sum+distanceMeters(path[index],point),0);
  const response={provider:'graphhopper',snapped_waypoints:line(waypoints),paths:[{
    distance,time:Math.round(distance/1.2*1000),ascend:120,descend:120,
    points:line(path),instructions:[{text:'Continue',distance,time:Math.round(distance/1.2*1000),interval:[0,path.length-1],sign:0}],
    details:{road_class:[[0,path.length-1,'path']],surface:[],hike_rating:[]}
  }]};
  const input={request:{anchor:corners[0],intent:{activityType:'hiking',routeType:'loop',targetDistanceKm:null,difficulty:null}},
    places:stops.map((coordinate,index)=>({id:`osm:node:${index+1}`,coordinate}))};
  return {input,response,distance};
}

test('sparse GraphHopper geometry reaches stops in the middle of route segments',async()=>{
  const a={latitude:57.2,longitude:-4.7},b={latitude:57.2,longitude:-4.68};
  const c={latitude:57.21,longitude:-4.68},d={latitude:57.21,longitude:-4.7};
  const stops=[{latitude:57.2,longitude:-4.69},{latitude:57.21,longitude:-4.69}];
  const {input,response,distance}=routeFixture([a,b,c,d],stops);
  const result=await createDynamicItineraryRouter({provider:{route:async()=>response}})(input);
  assert.equal(result.accepted,true);
  assert.equal(result.statistics.distanceMeters,distance);
  assert.ok(result.waypointChecks.slice(1,3).every(check=>check.routeApproachMeters<1));
});

test('segment projection works across the date line and rejects a distant stop',async()=>{
  const a={latitude:10,longitude:179.98},b={latitude:10,longitude:-179.98};
  const c={latitude:10.01,longitude:-179.98},d={latitude:10.01,longitude:179.98};
  const stops=[{latitude:10,longitude:180},{latitude:10.01,longitude:180}];
  const {input,response}=routeFixture([a,b,c,d],stops);
  const route=createDynamicItineraryRouter({provider:{route:async()=>response}});
  assert.equal((await route(input)).accepted,true);
  const outside=structuredClone(input);
  outside.places[0].coordinate.latitude+=0.003;
  const offRouteResponse=structuredClone(response);
  offRouteResponse.snapped_waypoints.coordinates[1]=[
    outside.places[0].coordinate.longitude,outside.places[0].coordinate.latitude
  ];
  const result=await createDynamicItineraryRouter({provider:{route:async()=>offRouteResponse}})(outside);
  assert.equal(result.accepted,false);
  assert.equal(result.reasonCode,'waypoint_not_reached');
  assert.equal(result.waypointEvidence.role,'stop');assert.equal(result.waypointEvidence.index,1);assert.equal(result.waypointEvidence.thresholdMeters,100);assert.ok(result.waypointEvidence.distanceMeters>100);
  assert.deepEqual(result.unreachedPlaceIds,['osm:node:1']);
  assert.equal(result.statistics,undefined);
  const unsnapped=await route(outside);
  assert.equal(unsnapped.reasonCode,'waypoint_snap_exceeded');
  assert.equal(unsnapped.waypointEvidence.measurement,'source_to_snap');assert.equal(unsnapped.waypointEvidence.thresholdMeters,150);
  assert.deepEqual(unsnapped.unreachedPlaceIds,['osm:node:1']);
  assert.equal(unsnapped.statistics,undefined);
});

test('an earlier sparse segment cannot satisfy a later stop out of order',async()=>{
  const a={latitude:40,longitude:-105},b={latitude:40,longitude:-104.98};
  const c={latitude:40.01,longitude:-104.98},d={latitude:40.01,longitude:-105};
  const first={latitude:40,longitude:-104.99},second={latitude:40.01,longitude:-104.99};
  const {input,response}=routeFixture([a,b,c,d],[second,first]);
  const result=await createDynamicItineraryRouter({provider:{route:async()=>response}})(input);
  assert.equal(result.accepted,false);
  assert.equal(result.reasonCode,'waypoint_order_invalid');
  assert.equal(result.unreachedPlaceIds,undefined);
  assert.equal(result.statistics,undefined);
});

test('dynamic stop corridor matches the native 100 metre boundary',async()=>{
  const a={latitude:57.2,longitude:-4.7},b={latitude:57.2,longitude:-4.68};
  const c={latitude:57.21,longitude:-4.68},d={latitude:57.21,longitude:-4.7};
  for(const [metres,accepted] of [[98,true],[102,false]]) {
    const stop={latitude:57.2+metres/111_195,longitude:-4.69};
    const {input,response}=routeFixture([a,b,c,d],[stop,{latitude:57.21,longitude:-4.69}]);
    const result=await createDynamicItineraryRouter({provider:{route:async()=>response}})(input);
    assert.equal(result.accepted,accepted);
    if(!accepted) {
      assert.equal(result.reasonCode,'waypoint_not_reached');
  assert.equal(result.waypointEvidence.role,'stop');assert.equal(result.waypointEvidence.index,1);assert.equal(result.waypointEvidence.thresholdMeters,100);assert.ok(result.waypointEvidence.distanceMeters>100);
      assert.deepEqual(result.unreachedPlaceIds,['osm:node:1']);
      assert.equal(result.statistics,undefined);
    }
  }
});

test('the first valid segment wins when a later revisit is closer',async()=>{
  const a={latitude:40,longitude:-105},b={latitude:40,longitude:-104.98};
  const c={latitude:40.01,longitude:-104.98},d={latitude:40.01,longitude:-105};
  const e={latitude:40.0005,longitude:-105},f={latitude:40.0005,longitude:-104.995};
  const g={latitude:40,longitude:-104.995};
  const stops=[{latitude:40.0004,longitude:-104.9955},{latitude:40,longitude:-104.985}];
  const {input,response}=routeFixture([a,b,c,d,e,f,g],stops);
  const result=await createDynamicItineraryRouter({provider:{route:async()=>response}})(input);
  assert.equal(result.accepted,true);
  assert.equal(result.waypointChecks[1].routePointIndex,1);
  assert.equal(result.waypointChecks[2].routePointIndex,1);
});

for(const role of ['start','end'])test('failed '+role+' is identified without inventing an unreachable POI',async()=>{
  const a={latitude:57.2,longitude:-4.7},b={latitude:57.2,longitude:-4.68},c={latitude:57.21,longitude:-4.68},d={latitude:57.21,longitude:-4.7};
  const {input,response}=routeFixture([a,b,c,d],[b,c]);
  const outside={latitude:57.196,longitude:-4.7};
  if(role==='start'){input.request.anchor=outside;input.request.intent.routeType='pointToPoint';input.request.end=a;response.snapped_waypoints.coordinates[0]=[outside.longitude,outside.latitude];}
  else {input.request.intent.routeType='pointToPoint';input.request.end=outside;response.snapped_waypoints.coordinates[3]=[outside.longitude,outside.latitude];}
  const result=await createDynamicItineraryRouter({provider:{route:async()=>response}})(input);
  assert.equal(result.reasonCode,'waypoint_not_reached');assert.equal(result.waypointEvidence.role,role);
  assert.equal(result.waypointEvidence.index,role==='start'?0:3);assert.equal(result.waypointEvidence.count,4);assert.equal(result.unreachedPlaceIds,undefined);
});

// Synthetic two-miss regression; no historical live geometry is available.
for(const [lat,lon] of [[57.2,-4.7],[-30,140],[40,-105]])test(`one rejected route reports every geometrically missed target (${lat},${lon})`,async()=>{
  const a={latitude:lat,longitude:lon},b={latitude:lat,longitude:lon+0.04},c={latitude:lat+0.03,longitude:lon+0.04},d={latitude:lat+0.03,longitude:lon};
  const stops=[{latitude:lat+106/111195,longitude:lon+0.01},{latitude:lat+113/111195,longitude:lon+0.03},c];
  const {input,response}=routeFixture([a,b,c,d],stops);
  // Both provider snaps lie on the path; original source targets remain outside100m.
  response.snapped_waypoints.coordinates[1][1]=lat;response.snapped_waypoints.coordinates[2][1]=lat;
  const result=await createDynamicItineraryRouter({provider:{route:async()=>response}})(input);
  assert.equal(result.reasonCode,'waypoint_not_reached');assert.equal(result.waypointEvidence.index,1);
  assert.deepEqual(result.unreachedPlaceIds,['osm:node:1','osm:node:2']);
  assert.equal(result.reachedPlaceIds,undefined);assert.equal(result.statistics,undefined);
});

test('negative audit preserves source-to-snap100m even when both points approach the path',async()=>{
  const a={latitude:40,longitude:-105},b={latitude:40,longitude:-104.96},c={latitude:40.03,longitude:-104.96},d={latitude:40.03,longitude:-105};
  const stops=[{latitude:40+106/111195,longitude:-104.99},{latitude:40+90/111195,longitude:-104.97}];
  const {input,response}=routeFixture([a,b,c,d],stops);
  response.snapped_waypoints.coordinates[1][1]=40+30/111195;
  response.snapped_waypoints.coordinates[2][1]=40-20/111195;
  const result=await createDynamicItineraryRouter({provider:{route:async()=>response}})(input);
  assert.equal(result.reasonCode,'waypoint_not_reached');assert.deepEqual(result.unreachedPlaceIds,['osm:node:1','osm:node:2']);
});

test('negative audit uses a proven entrance target rather than the distant POI center',async()=>{
  const a={latitude:40,longitude:-105},b={latitude:40,longitude:-104.96},c={latitude:40.03,longitude:-104.96},d={latitude:40.03,longitude:-105};
  const missed={latitude:40+106/111195,longitude:-104.99};
  const {input,response}=routeFixture([a,b,c,d],[missed,c]);
  const poi=input.places[1];poi.id='osm:way:8';poi.coordinate={...c,latitude:c.latitude+0.01};
  poi.access={state:'documented',placeId:poi.id,evidence:[{id:poi.id,nodeIds:[99,7,6,99]},{id:'osm:node:99'}],
    target:{kind:'entrance',osmId:'osm:node:99',relationship:'entrance_node_on_poi_boundary',coordinate:c,remainingWalkMeters:null,poiVisitConfirmed:false}};
  const result=await createDynamicItineraryRouter({provider:{route:async request=>{assert.deepEqual(request.points[2],c);return response;}}})(input);
  assert.deepEqual(result.unreachedPlaceIds,['osm:node:1']);assert.equal(result.reachedPlaceIds,undefined);
});
