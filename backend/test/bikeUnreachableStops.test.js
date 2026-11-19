import test from 'node:test';
import assert from 'node:assert/strict';
import {createDynamicCircuitRouter} from '../src/dynamicResearch/circuitRouting.js';

// Places without routing targets: no shaping, as for most rides on the free provider plan.
const place=(n)=>({id:`osm:node:${n}`,coordinate:{latitude:50+n/100,longitude:10}});
const accepted=stops=>({accepted:true,stopVisits:stops.map(p=>({placeId:p.id,targetReached:true})),statistics:{distanceMeters:40000},
  metrics:{backtrackingRatio:0},path:{points:{type:'LineString',coordinates:[[10,50],[10,50.1]]},details:{}}});
const missed=(id,reasonCode='waypoint_snap_exceeded')=>({accepted:false,reasonCode,unreachedPlaceIds:[id],waypointFailures:[{reasonCode,role:'stop'}]});

async function run({activityType='biking',routeType='loop',stops=[1,2,3].map(place),required=[],fail=['osm:node:2'],reasonCode}={}) {
  const seen=[];
  const route=async({places})=>{seen.push(places.map(p=>p.id));const off=places.find(p=>fail.includes(p.id));return off?missed(off.id,reasonCode):accepted(places);};
  const request={prompt:'Radtour',intent:{activityType,routeType,targetDistanceKm:40,difficulty:null},constraints:{hardAvoidances:[]}};
  const result=await createDynamicCircuitRouter({route})({request,places:stops,registeredPlaces:stops,requiredPlaceIds:required},
    {remainingCandidates:5,reserveCandidate:()=>true});
  return {result,seen};
}

test('a ride drops an optional stop off the bike network and routes the rest', async () => {
  const {result,seen}=await run();
  assert.equal(seen.length,2);
  assert.deepEqual(seen[1],['osm:node:1','osm:node:3']);
  assert.equal(result.accepted,true);
  assert.deepEqual(result.selectedPlaceIds,['osm:node:1','osm:node:3']);
  assert.deepEqual(result.circuitEvidence.omittedPlaceIds,['osm:node:2']);
});

test('a one-way ride may lose all optional stops', async () => {
  const {result,seen}=await run({routeType:'pointToPoint',stops:[place(1)],fail:['osm:node:1'],reasonCode:'waypoint_not_reached'});
  assert.deepEqual(seen,[['osm:node:1'],[]]);
  assert.equal(result.accepted,true);
});

test('required stops, too few loop stops, other reasons and walks keep the old behaviour', async () => {
  assert.equal((await run({required:['osm:node:2']})).seen.length,1,'a required stop is never dropped');
  assert.equal((await run({stops:[1,2].map(place)})).seen.length,1,'a loop keeps at least two stops');
  assert.equal((await run({reasonCode:'soft_distance_deviation'})).seen.length,1,'only failures that name the stop');
  assert.equal((await run({activityType:'hiking'})).seen.length,1,'walks are unchanged');
});

test('a failed retry still names the stop it left out', async () => {
  const seen=[];
  const route=async({places})=>{seen.push(places.map(p=>p.id));
    return places.some(p=>p.id==='osm:node:2')?missed('osm:node:2'):{accepted:false,reasonCode:'soft_distance_deviation'};};
  const stops=[1,2,3].map(place);
  const request={prompt:'Radtour',intent:{activityType:'biking',routeType:'loop',targetDistanceKm:40,difficulty:null},constraints:{hardAvoidances:[]}};
  const result=await createDynamicCircuitRouter({route})({request,places:stops,registeredPlaces:stops,requiredPlaceIds:[]},
    {remainingCandidates:5,reserveCandidate:()=>true});
  assert.equal(seen.length,2);
  assert.equal(result.accepted,false);assert.equal(result.reasonCode,'soft_distance_deviation');
  assert.deepEqual(result.unreachedPlaceIds,['osm:node:2']);
  assert.deepEqual(result.measuredPlaceIds,['osm:node:1','osm:node:3'],'the distance belongs to the shorter itinerary');
});
