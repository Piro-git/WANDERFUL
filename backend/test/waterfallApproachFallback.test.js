import test from 'node:test';
import assert from 'node:assert/strict';
import {createDynamicCircuitRouter} from '../src/dynamicResearch/circuitRouting.js';

const anchor={latitude:37.74,longitude:-119.59};
const waterfall={id:'wikidata:Q10',name:'Fixture Falls',category:'waterfall',coordinate:{latitude:37.75,longitude:-119.59}};
const viewpoint={id:'osm:node:1',name:'Fixture View',category:'viewpoint',coordinate:{latitude:37.74,longitude:-119.575}};
const snapshotAt='2026-11-01T00:00:00Z';
// A mapped trail junction shared by two documented foot ways.
const junction=(n,coordinate)=>({osmId:`osm:node:${n}`,activityType:'hiking',relationship:'shared_node_on_documented_paths',coordinate,
  evidence:[{id:`osm:node:${n}`,coordinate,url:`https://www.openstreetmap.org/node/${n}`,version:1,snapshotAt},
    ...[1,2].map(w=>({id:`osm:way:${n*10+w}`,highway:'path',access:'yes',nodeIds:[n],version:1,snapshotAt}))]});
const holder={id:'osm:node:900',name:'Junction holder',category:'named_place',coordinate:{latitude:37.745,longitude:-119.6},
  access:{state:'unknown',routingTargets:[
    // About 234 m east of the falls: eligible as an approach.
    junction(100,{latitude:37.75,longitude:-119.58734}),
    junction(101,{latitude:37.735,longitude:-119.585})]}};
const request={prompt:'Waterfall loop hike',anchor,intent:{activityType:'hiking',routeType:'loop',targetDistanceKm:8,difficulty:null},
  understanding:{wishKinds:['waterfall']},constraints:{hardAvoidances:[]}};
const accepted=stops=>({accepted:true,stopVisits:stops.map(p=>({placeId:p.id,targetReached:true,poiVisitConfirmed:false})),
  statistics:{distanceMeters:8000,ascentMeters:100},metrics:{backtrackingRatio:0},path:{points:{type:'LineString',coordinates:[[-119.59,37.74],[-119.58,37.75]]},details:{}}});

test('a rejected waterfall approach falls back to a circuit without the waterfall', async () => {
  const seen=[];
  const route=async({places})=>{
    seen.push(places.map(p=>p.waterfallApproach?`${p.id}@approach`:p.id));
    if(places.some(p=>p.id===waterfall.id))return {accepted:false,reasonCode:'waypoint_snap_exceeded',unreachedPlaceIds:[waterfall.id],
      waypointFailures:[{reasonCode:'waypoint_snap_exceeded',role:'stop'}]};
    if(places.some(p=>p.waterfallApproach))return {accepted:false,reasonCode:'excessive_backtracking'};
    return accepted(places);
  };
  const places=[waterfall,viewpoint];
  const result=await createDynamicCircuitRouter({route})({request,places,registeredPlaces:[...places,holder],requiredPlaceIds:[]},
    {remainingCandidates:5,reserveCandidate:()=>true});
  assert.equal(seen.length,3);
  assert.ok(seen[1].includes('osm:node:100@approach'),'the second attempt is the bounded approach');
  assert.ok(!seen[2].some(id=>id===waterfall.id||id.endsWith('@approach')),'the third attempt leaves the waterfall out');
  assert.equal(result.accepted,true);
  assert.ok(!result.selectedPlaceIds.includes(waterfall.id));
  assert.ok(!result.approachPlaces);
  assert.deepEqual(result.circuitEvidence.omittedPlaceIds,[waterfall.id]);
});
