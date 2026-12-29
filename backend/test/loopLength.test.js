import test from 'node:test';
import assert from 'node:assert/strict';
import {openLoopLength,withoutAssumedLength} from '../src/dynamicResearch/loopLength.js';
import {validateDynamicRequest} from '../src/dynamicResearch/contract.js';
import {planDynamicResearch} from '../src/dynamicResearch/planner.js';

// Synthetic map identities and geometry. No live lookup.
const at=(longitude,latitude=50)=>({latitude,longitude});
const place=(n,name,longitude)=>({id:'osm:node:'+n,name,category:'peak',coordinate:at(longitude),
  source:{provider:'openstreetmap',url:'https://www.openstreetmap.org/node/'+n}});
const summit=place(1,'Far summit',10.115),hill=place(2,'Near hill',10.03); // about 8.2 km and 2.1 km away
const body=(extra={},preferences={})=>({schemaVersion:3,parserSource:'remoteAI',researchMode:'web_and_map',locationName:'Start',locale:'de',
  prompt:'Rundwanderung über den Far summit',anchor:at(10),end:null,clientFeatures:['hiking_providers','open_loop_length'],
  preferences:{desiredFeatures:[],avoidFeatures:[],targetDurationMinutes:null,distanceOrigin:'planner_suggestion',preferenceOrigin:'planner_suggestion',...preferences},
  intent:{activityType:'hiking',routeType:'loop',targetDistanceKm:10,difficulty:null},
  constraints:{maximumDistanceKm:null,maximumElevationGainMeters:null,maximumDurationMinutes:null,hardAvoidances:[]},
  understanding:{mustVisitPlaces:['Far summit'],wishes:[],companions:[]},...extra});
const request=(...options)=>validateDynamicRequest(body(...options));

test('a far named place replaces the assumed length and nothing else',()=>{
  const asked=request(),open=withoutAssumedLength(asked,[summit]);
  assert.equal(open.intent.targetDistanceKm,null);
  assert.deepEqual({...open,intent:null},{...asked,intent:null});
  assert.equal(asked.intent.targetDistanceKm,10);
  assert.equal(withoutAssumedLength(request({},{distanceOrigin:'saved_profile'}),[summit]).intent.targetDistanceKm,null);
  // A near place fits, and without a named place the usual length stays.
  for(const named of [[hill],[]])assert.equal(withoutAssumedLength(asked,named),asked);
});

test('a stated length or duration stays binding, and so does an older client',()=>{
  for(const r of [request({},{distanceOrigin:'prompt'}),request({},{targetDurationMinutes:180}),request({clientFeatures:['hiking_providers']}),
    request({preferences:undefined}),request({intent:{activityType:'hiking',routeType:'loop',targetDistanceKm:null,difficulty:null}})]) {
    assert.equal(openLoopLength(r),false);assert.equal(withoutAssumedLength(r,[summit]),r);
  }
  assert.throws(()=>request({end:at(10.2),intent:{activityType:'hiking',routeType:'pointToPoint',targetDistanceKm:null,difficulty:null}}),/invalid_request/);
  assert.throws(()=>request({intent:{activityType:'biking',routeType:'loop',targetDistanceKm:25,difficulty:null}}),/invalid_request/);
});

test('the planner measures the loop to a far named place without the assumed length',async()=>{
  const plan=async(asked,named)=>{
    const targets=[];
    await planDynamicResearch(asked,{protectHikingHighlights:true,skipInitialWebResearch:true,search:async()=>[hill],
      resolve:async()=>({state:'resolved',place:named}),
      interact:async()=>({steps:[{id:'r',type:'function_call',name:'route_itinerary',arguments:{placeIds:[named.id]}}]}),
      route:async({request:used,places})=>{targets.push(used.intent.targetDistanceKm);
        return {accepted:true,statistics:{distanceMeters:23000},path:{points:{coordinates:[[10,50],...places.map(p=>[p.coordinate.longitude,50]),[10,50]]}},
          stopVisits:places.map(p=>({placeId:p.id}))};},
      reviewPlan:async()=>({decision:'complete',summary:'Measured.',remainingWishes:[],evidenceIds:[]})});
    return targets;
  };
  assert.deepEqual([...new Set(await plan(request(),summit))],[null]);
  assert.deepEqual([...new Set(await plan(request({},{distanceOrigin:'prompt'}),summit))],[10]);
  const near=request({understanding:{mustVisitPlaces:['Near hill'],wishes:[],companions:[]}});
  assert.deepEqual([...new Set(await plan(near,hill))],[10]);
});
