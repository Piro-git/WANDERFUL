import test from 'node:test';
import assert from 'node:assert/strict';
import {circuitFixture} from './helpers/circuitFixture.js';
import {createDynamicItineraryRouter,BIKE_STOP_APPROACH} from '../src/dynamicResearch/routing.js';
import {createDynamicCircuitRouter} from '../src/dynamicResearch/circuitRouting.js';
import {validateDynamicRequest} from '../src/dynamicResearch/contract.js';
import {distanceMeters} from '../src/dynamicResearch/places.js';

// A one-way ride from node 1 to node 3 of the synthetic network with one stop north of
// node 2. The fixture provider snaps any unknown point to node 2, as GraphHopper joins a
// castle off every bike-legal way to the nearest rideable edge.
function ride({metersNorth=250,activityType='biking',clientFeatures=['bike_stop_approach']}={}) {
  const f=circuitFixture();
  const stop={id:'osm:node:7',name:'Synthetic castle',category:'castle',
    coordinate:{latitude:f.coords[2].latitude+metersNorth/111195,longitude:f.coords[2].longitude}};
  const requests=[];
  const itinerary=createDynamicItineraryRouter({provider:{route:async request=>{requests.push(request);return f.response(request.points);}}});
  const request={...f.request,end:f.coords[3],...(clientFeatures?{clientFeatures}:{}),
    intent:{...f.request.intent,activityType,routeType:'pointToPoint',targetDistanceKm:null}};
  const run=()=>createDynamicCircuitRouter({route:itinerary})({request,places:[stop],registeredPlaces:[stop],requiredPlaceIds:[]},
    {remainingCandidates:5,reserveCandidate:()=>true});
  return {f,stop,requests,run};
}

test('a ride reaches a stop off the bike network at the provider-snapped point and says so', async () => {
  const {f,stop,requests,run}=ride();
  const result=await run();
  assert.equal(result.accepted,true,result.reasonCode);
  assert.equal(requests.length,2);
  assert.deepEqual(requests[1].points[1],f.coords[2],'the retry routes to the snapped point');
  assert.deepEqual(result.selectedPlaceIds,[stop.id]);
  const [visit]=result.stopVisits;
  assert.equal(visit.targetKind,'bike_network_point');
  assert.equal(visit.poiVisitConfirmed,false);
  assert.deepEqual(visit.targetCoordinate,f.coords[2]);
  assert.equal(visit.straightLineOffsetMeters,Math.round(distanceMeters(stop.coordinate,f.coords[2])));
  assert.ok(visit.straightLineOffsetMeters>240&&visit.straightLineOffsetMeters<260);
  assert.ok(result.limitations.includes(BIKE_STOP_APPROACH.limitation));
});

test('without the client feature the stop is left out as before', async () => {
  const {requests,run}=ride({clientFeatures:null});
  const result=await run();
  assert.equal(result.accepted,true);
  assert.equal(requests[1].points.length,2,'the retry drops the stop');
  assert.deepEqual(result.stopVisits,[]);
  assert.ok(!result.limitations.includes(BIKE_STOP_APPROACH.limitation));
});

test('a stop too far from the bike network and walks are never approached', async () => {
  const far=ride({metersNorth:600});
  const farResult=await far.run();
  assert.equal(far.requests[1].points.length,2,'600 m away: the stop is left out instead');
  assert.ok(farResult.stopVisits.every(v=>v.targetKind!=='bike_network_point'));
  const walk=ride({activityType:'hiking'});
  const walkResult=await walk.run();
  assert.equal(walkResult.accepted,false);
  assert.equal(walk.requests.length,1,'walks keep their single attempt');
});

test('the request accepts only known, distinct client features', () => {
  const body={schemaVersion:3,prompt:'Radtour',parserSource:'remoteAI',anchor:{latitude:50,longitude:10},end:null,
    intent:{activityType:'biking',routeType:'loop',targetDistanceKm:40,difficulty:null},
    constraints:{maximumDistanceKm:null,maximumDurationMinutes:null,maximumElevationGainMeters:null,hardAvoidances:[]}};
  assert.deepEqual(validateDynamicRequest({...body,clientFeatures:['bike_stop_approach']}).clientFeatures,['bike_stop_approach']);
  assert.equal(validateDynamicRequest(body).clientFeatures,undefined);
  for(const clientFeatures of [['unknown'],['bike_stop_approach','bike_stop_approach'],'bike_stop_approach'])
    assert.throws(()=>validateDynamicRequest({...body,clientFeatures}),/invalid_request/);
});

test('a stop reached only at its bike-network point is no fulfilled wish', async () => {
  const {computeWishCoverage}=await import('../src/dynamicResearch/wishCoverage.js');
  const castle={id:'osm:node:7',name:'Synthetic castle',category:'castle',coordinate:{latitude:50.00225,longitude:10}};
  const request={prompt:'Radtour zur Burg',intent:{activityType:'biking',routeType:'pointToPoint',targetDistanceKm:null},
    understanding:{mustVisitPlaces:[],companions:[],wishes:[],wishKinds:['castle']},constraints:{hardAvoidances:[]}};
  const path=[[10,49.99],[10,50],[10.01,50]];
  const visit={placeId:castle.id,targetKind:'bike_network_point',targetReached:true,poiVisitConfirmed:false,
    targetCoordinate:{latitude:50,longitude:10},straightLineOffsetMeters:250};
  const item=stopVisits=>computeWishCoverage({request,selectedPlaces:[castle],path,places:[castle],stopVisits,
    statistics:{distanceMeters:1800}}).items.find(i=>i.id==='kind:castle');
  const short=item([visit]);
  assert.equal(short.status,'not_on_route');
  assert.equal(short.reason,'routing_failed');
  assert.equal(short.place.role,'candidate');
  assert.ok(short.place.distanceFromRouteMeters>240&&short.place.distanceFromRouteMeters<260);
  assert.deepEqual(short.candidateIds,[],'never offered again as a repair');
  assert.equal(item([]).status,'on_route','an ordinary stop keeps counting');
});
