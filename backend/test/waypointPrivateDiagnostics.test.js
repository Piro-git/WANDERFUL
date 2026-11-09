import test from 'node:test';
import assert from 'node:assert/strict';
import {safeWaypointFailures,safeSelectedStops} from '../src/llmPlanning/waypointFailureEvidence.js';
import {safePrivateProgress,createPrivatePlanningLogger} from '../src/ownerAccess/privatePlanningDiagnostics.js';
import {createDynamicItineraryRouter} from '../src/dynamicResearch/routing.js';
import {distanceMeters} from '../src/dynamicResearch/places.js';

const secret={id:'PRIVATE_SOURCE_ID',name:'PRIVATE_NAME',prompt:'PRIVATE_PROMPT',url:'https://private.example',coordinate:{latitude:51,longitude:10},raw:'PRIVATE_RESPONSE'};
const stop={index:1,ref:1,required:true,introducedInAttempt:1};
const negative={reasonCode:'waypoint_not_reached',index:1,count:3,role:'stop',measurement:'source_to_path',distanceMeters:106.24,thresholdMeters:100};
const row={attempt:1,accepted:false,durationMs:5,reasonCode:'waypoint_not_reached',selectedStops:[stop],waypointFailures:[negative]};
function project(value){const safe=safePrivateProgress({privatePlannerAttempts:[value]}),logs=[];createPrivatePlanningLogger({info:v=>logs.push(v)}).info({event:'llm_first_planning_completed',...safe});assert.deepEqual(logs[0].diagnosticRouteAttempts,safe.diagnosticRouteAttempts);return logs[0].diagnosticRouteAttempts[0];}

test('both filters preserve only closed request-local references and negative numeric evidence',()=>{
 const p=project({...row,...secret,selectedStops:[{...stop,...secret}],waypointFailures:[{...negative,...secret}]});
 assert.deepEqual(p.selectedStops,[stop]);assert.deepEqual(p.waypointFailures,[negative]);
 assert.ok(!/PRIVATE|coordinate|https:/.test(JSON.stringify(p)));
});

test('invalid identity references and oversized selections are omitted as a unit',()=>{
 for(const patch of [{index:0},{index:2},{ref:'osm:node:9'},{ref:0},{ref:16},{ref:1.5},{required:'true'},{introducedInAttempt:0},{introducedInAttempt:2},{introducedInAttempt:Infinity}]){
  assert.equal(safeSelectedStops([{...stop,...patch}],1),null);
  const p=project({...row,selectedStops:[{...stop,...patch}]});assert.equal(p.selectedStops,undefined);assert.equal(p.waypointFailures,undefined);
 }
 assert.equal(safeSelectedStops(Array(4).fill(stop),1),null);
 assert.equal(safeSelectedStops([stop,{...stop,index:2}],1),null);
 assert.deepEqual(safeSelectedStops([{...stop,ref:15,introducedInAttempt:5}],5),[{...stop,ref:15,introducedInAttempt:5}]);
});

test('negative evidence rejects invalid counts, identity strings, distances and arbitrary reasons',()=>{
 for(const patch of [{index:3},{count:6},{count:2},{role:'start'},{measurement:'PRIVATE'},{reasonCode:'PRIVATE'},{distanceMeters:Infinity},{distanceMeters:100},{distanceMeters:21000001},{thresholdMeters:151}]){
  const value=[{...negative,...patch}];
  if(patch.count===2)assert.equal(project({...row,waypointFailures:value}).waypointFailures,undefined);
  else assert.equal(safeWaypointFailures(value),null);
 }
 assert.equal(safeWaypointFailures(Array(6).fill(negative)),null);assert.equal(safeWaypointFailures([negative,negative]),null);
 assert.equal(project({...row,accepted:true}).waypointFailures,undefined);
 assert.equal(project({...row,reasonCode:'PRIVATE'}).waypointFailures,undefined);
});

test('ordered failure remains distinct from global absence with no failed source identity',async()=>{
 const a={latitude:40,longitude:-105},b={latitude:40,longitude:-104.98},c={latitude:40.02,longitude:-104.98},d={latitude:40.02,longitude:-105};
 const path=[a,b,c,d,a],stops=[c,b],points=[a,...stops,a];
 const distance=path.slice(1).reduce((sum,p,i)=>sum+distanceMeters(path[i],p),0),line=ps=>({type:'LineString',coordinates:ps.map(p=>[p.longitude,p.latitude])});
 const response={provider:'graphhopper',snapped_waypoints:line(points),paths:[{distance,time:100000,ascend:10,descend:10,points:line(path),instructions:[{text:'Fixture',distance,time:100000,interval:[0,4],sign:0}],details:{road_class:[[0,4,'path']],surface:[],hike_rating:[]}}]};
 const measured=await createDynamicItineraryRouter({provider:{route:async()=>response}})({request:{anchor:a,intent:{activityType:'hiking',routeType:'loop',targetDistanceKm:null,difficulty:null}},places:stops.map((coordinate,i)=>({id:'osm:node:'+i,coordinate}))});
 assert.equal(measured.reasonCode,'waypoint_order_invalid');assert.equal(measured.unreachedPlaceIds,undefined);
 assert.equal(measured.waypointEvidence,undefined); // existing feedback contract remains unchanged
 const p=project({...row,reasonCode:measured.reasonCode,selectedStops:[stop,{...stop,index:2,ref:2,required:false}],waypointFailures:measured.waypointFailures});
 assert.equal(p.waypointFailures[0].reasonCode,'waypoint_order_invalid');assert.equal(p.waypointFailures[0].index,2);
 assert.equal(p.waypointFailures[0].thresholdMeters,100);assert.ok(p.waypointFailures[0].distanceMeters>100);
 assert.equal(p.waypointFailures[0].measurement,'snap_to_path');
});
