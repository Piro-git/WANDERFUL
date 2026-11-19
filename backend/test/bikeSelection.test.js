import test from 'node:test';
import assert from 'node:assert/strict';
import {circuitFixture} from './helpers/circuitFixture.js';
import {createDynamicCircuitRouter} from '../src/dynamicResearch/circuitRouting.js';
import {betterBikeCharacter,bikeRouteCharacter,bikeWeaknesses,surfaceLoss} from '../src/routing/cycling/bikeSelection.js';

const STEP=0.000899322;
// A 1 km straight path with the given surface intervals (indices over 10 segments).
function measured(surface,{road=[[0,10,'cycleway']],repeat=0,ascend=0,meters=1000}={}) {
  return {accepted:true,stopVisits:[],statistics:{distanceMeters:meters,elevationGainMeters:ascend},metrics:{backtrackingRatio:repeat},
    path:{distance:meters,ascend,points:{type:'LineString',coordinates:Array.from({length:11},(_,i)=>[10,50+i*STEP,100])},instructions:[],
      details:{road_class:road,surface}}};
}
const asphalt=[[0,10,'asphalt']],gravel=[[0,2,'asphalt'],[2,10,'compacted']],mud=[[0,5,'asphalt'],[5,10,'ground']],mixed=[[0,9,'asphalt'],[9,10,'gravel']];
const request=(bikeType,extra={})=>({intent:{activityType:'biking',routeType:'loop',targetDistanceKm:1,difficulty:null,...(bikeType?{bikeType}:{}),...extra}});

test('surface loss follows the bike type', () => {
  const c=s=>bikeRouteCharacter(measured(s),request('road'));
  assert.equal(c(asphalt).surface,0);
  assert.ok(Math.abs(c(mixed).surface-0.1)<1e-6);
  assert.ok(bikeRouteCharacter(measured(gravel),request('gravel')).surface<bikeRouteCharacter(measured(asphalt),request('gravel')).surface);
  assert.ok(bikeRouteCharacter(measured(mud),request('gravel')).surface>bikeRouteCharacter(measured(gravel),request('gravel')).surface);
  assert.equal(surfaceLoss(null,'road'),null);
  assert.equal(bikeRouteCharacter(measured(asphalt),request(null)).bikeType,'touring','no named bike means touring');
  assert.equal(bikeRouteCharacter(measured(asphalt),{...request(null),prompt:'Rennradrunde ab Girona'}).bikeType,'road','an app without bikeType still sends the prompt');
  assert.equal(bikeRouteCharacter(measured(asphalt),{...request('gravel'),prompt:'Rennradrunde'}).bikeType,'gravel','a forwarded type wins');
});

test('weaknesses name what a rider of this type would notice', () => {
  const w=(s,type,o)=>bikeWeaknesses(bikeRouteCharacter(measured(s,o),request(type)));
  assert.deepEqual(w(mixed,'road'),['surface']);
  assert.deepEqual(w(asphalt,'road'),[]);
  assert.deepEqual(w(asphalt,'gravel'),['surface'],'gravel without gravel');
  assert.deepEqual(w(gravel,'gravel'),[]);
  assert.deepEqual(w(mud,'touring'),['surface']);
  assert.deepEqual(w(gravel,'touring'),[],'touring tolerates compacted ways');
  assert.deepEqual(w(asphalt,'touring',{road:[[0,4,'primary'],[4,10,'residential']]}),['traffic']);
  assert.deepEqual(w(asphalt,'touring',{repeat:0.4}),['repeat']);
  const steep=bikeRouteCharacter(measured(asphalt,{ascend:30}),request('touring',{difficulty:'easy'}));
  assert.deepEqual(bikeWeaknesses(steep),['steep']);
  assert.deepEqual(bikeWeaknesses(bikeRouteCharacter(measured(asphalt,{ascend:30}),request('touring'))),[],'climb counts only when gentle terrain is asked');
});

test('unknown surface is neither a match nor a miss', () => {
  const unknown=bikeRouteCharacter(measured([[0,10,'missing']]),request('road'));
  assert.equal(unknown.surface,0,'no known unpaved metres');
  assert.deepEqual(bikeWeaknesses(unknown),[]);
  const noDetail=bikeRouteCharacter({...measured(asphalt),path:{...measured(asphalt).path,details:{road_class:[[0,10,'cycleway']]}}},request('road'));
  assert.equal(noDetail.surface,null);
  assert.equal(betterBikeCharacter(noDetail,bikeRouteCharacter(measured(mixed),request('road'))),false);
});

test('ranking follows the type: surface first for road, climb first for gentle touring', () => {
  const road=s=>bikeRouteCharacter(measured(s),request('road'));
  assert.equal(betterBikeCharacter(road(asphalt),road(mixed)),true);
  assert.equal(betterBikeCharacter(road(mixed),road(asphalt)),false);
  const tour=(o)=>bikeRouteCharacter(measured(asphalt,o),request('touring',{difficulty:'easy'}));
  assert.equal(betterBikeCharacter(tour({ascend:5}),tour({ascend:40,road:[[0,10,'cycleway']]})),true);
  assert.equal(betterBikeCharacter(tour({}),tour({})),false);
});

// Circuit router with a stand-in itinerary router: every circuit is accepted with the given surface.
async function runWithSurfaces(surfaces,bikeType,{maximum=5,routeType='loop'}={}) {
  const f=circuitFixture();const request={...f.request,intent:{...f.request.intent,activityType:'biking',routeType,...(bikeType?{bikeType}:{})}};
  let used=0,calls=0;
  const router=createDynamicCircuitRouter({route:async()=>({...measured(surfaces[calls++]),call:calls})});
  // Shaping targets must be bike-permitted for a ride.
  const places=f.places.map(p=>({...p,access:{...p.access,routingTargets:(p.access.routingTargets??[]).map(t=>({...t,activityType:'biking',
    evidence:t.evidence.map(e=>e.id.startsWith('osm:way:')?{...e,activityAccess:'yes'}:e)}))}}));
  const result=await router({request,places,registeredPlaces:places},
    {remainingCandidates:maximum,reserveCandidate:()=>{assert.ok(used<maximum);used++;return true;}});
  return {result,used};
}

test('a road ride over gravel is kept while a paved circuit is tried', async () => {
  const better=await runWithSurfaces([mixed,asphalt],'road');
  assert.equal(better.used,2);assert.equal(better.result.call,2,'the paved circuit wins');
  const kept=await runWithSurfaces([mixed,mixed,mixed],'road');
  assert.equal(kept.result.accepted,true,'an accepted ride is never lost');assert.equal(kept.result.call,1);
  assert.equal((await runWithSurfaces([asphalt],'road')).used,1,'no extra routing for a paved first circuit');
  assert.equal((await runWithSurfaces([gravel],null)).used,1,'touring accepts compacted ways');
});

test('a gravel ride on asphalt looks for more gravel', async () => {
  const run=await runWithSurfaces([asphalt,gravel],'gravel');
  assert.equal(run.used,2);assert.equal(run.result.call,2);
});

test('a one-way ride keeps its single route: trail detours belong to walks', async () => {
  const run=await runWithSurfaces([mixed,asphalt],'road',{routeType:'pointToPoint'});
  assert.equal(run.used,1);assert.equal(run.result.call,1);assert.equal(run.result.accepted,true);
});
