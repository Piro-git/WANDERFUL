import test from 'node:test';
import assert from 'node:assert/strict';
import {createDynamicDependencies} from '../src/dynamicResearch/composition.js';
import {validateDynamicRequest} from '../src/dynamicResearch/contract.js';
import {planDynamicResearch} from '../src/dynamicResearch/planner.js';
import {createStageTownLookup} from '../src/dynamicResearch/stageTowns.js';

// Synthetic flat line along a parallel, about 60 km, a vertex every 300 m.
const east=111195*Math.cos(Math.PI*50/180),NOW=Date.parse('2026-12-24T12:00:00Z');
const at=(km,north=0)=>({lat:50+north/111195,lon:10+km*1000/east});
const line=(ascent=()=>0)=>Array.from({length:201},(_,i)=>{const p=at(i*0.3);return [p.lon,p.lat,ascent(i*0.3)];});
let ids=0;
const town=(name,km,north=0,tags={})=>({type:'node',id:++ids,...at(km,north),tags:{place:'village',name,...tags}});
const beds=(count,km,north=0)=>Array.from({length:count},()=>({type:'way',id:++ids,center:at(km,north)}));
const hut=(name,km,north=0,tags={})=>({type:'way',id:++ids,center:at(km,north),tags:{tourism:'alpine_hut',name,...tags}});
const answer=(elements,change={})=>({osm3s:{timestamp_osm_base:'2026-12-24T11:00:00Z'},elements,...change});
async function look(elements,{days=3,coordinates=line(),change}={}) {
  const queries=[];
  const lookup=createStageTownLookup({userAgent:'Offline fixture',now:()=>NOW,fetchImpl:async(_,init)=>{
    queries.push(new URLSearchParams(init.body).get('data'));return Response.json(answer(elements,change));}});
  return {queries,result:await lookup({coordinates,days})};
}
const names=result=>result?.towns.map(t=>[t.day,t.name])??null;

test('each day ends in a village with lodgings near an even share of the way',async()=>{
  const {result,queries}=await look([town('Even',19,600),...beds(4,19,700),town('Late',25),...beds(4,25),town('Second',41),...beds(1,41)]);
  assert.deepEqual(names(result),[[1,'Even'],[2,'Second']]);
  assert.equal(result.days,3);
  assert.equal(result.snapshotAt,'2026-12-24T11:00:00Z');
  const {id,...first}=result.towns[0];
  assert.match(id,/^osm:node:\d+$/);
  assert.equal(first.kind,'place');assert.equal(first.lodgings,4);assert.ok(Math.abs(first.offsetMeters-600)<15);
  assert.equal(queries.length,1);
  // Only rounded points of the two stretches in question leave the server.
  assert.ok(!/\d\.\d{4}/.test(queries[0]));
  assert.ok(!queries[0].includes('50.000,10.000'));
});
test('ascent moves the end of a day like in the app',async()=>{
  // 2,000 m up within the first 10 km count as 20 km more, so half the effort is km 20, not km 30.
  const places=[town('Early',14),...beds(3,14),town('Middle',29),...beds(3,29)];
  assert.deepEqual(names((await look(places,{days:2})).result),[[1,'Middle']]);
  assert.deepEqual(names((await look(places,{days:2,coordinates:line(km=>Math.min(km,10)*200)})).result),[[1,'Early']]);
});
test('no lodging, too far from the way or too uneven means no village for that day',async()=>{
  assert.equal((await look([town('Empty',20)])).result,null);
  assert.equal((await look([town('Far',20,1700),...beds(5,20,1700)])).result,null);
  assert.equal((await look([town('Uneven',29.9),...beds(5,29.9)])).result,null);
  assert.deepEqual(names((await look([town('Only',40),...beds(5,40),town('Empty',20)])).result),[[2,'Only']]);
});
test('a named hut beside the way helps only where no village fits',async()=>{
  const huts=[hut('Hut',20,100),...beds(1,20,100),hut('Remote hut',40,900),...beds(1,40,900)];
  const {result}=await look(huts);
  assert.deepEqual(result.towns.map(t=>[t.day,t.name,t.kind,t.lodgings]),[[1,'Hut','lodging',1]]);
  assert.match(result.towns[0].id,/^osm:way:\d+$/);
  assert.deepEqual(names((await look([...huts,town('Village',23),...beds(3,23)])).result),[[1,'Village']]);
});
test('a name in another script uses the mapped English name',async()=>{
  assert.deepEqual(names((await look([town('湯元',20,0,{'name:en':'Yumoto'}),town('湖畔',40),...beds(3,20),...beds(3,40)])).result),[[1,'Yumoto'],[2,'湖畔']]);
});
test('a short route, one day, an old map or an incomplete answer yields nothing',async()=>{
  const fits=[town('Even',20),...beds(4,20)];
  for(const options of [{days:1},{days:15},{coordinates:line().slice(0,5)}]) {
    const {result,queries}=await look(fits,options);
    assert.equal(result,null);assert.equal(queries.length,0);
  }
  await assert.rejects(look(fits,{change:{remark:'runtime error: Query timed out'}}));
  await assert.rejects(look(fits,{change:{osm3s:{timestamp_osm_base:'2026-12-01T00:00:00Z'}}}));
});

const point=km=>({latitude:at(km).lat,longitude:at(km).lon});
const request=validateDynamicRequest({schemaVersion:3,parserSource:'remoteAI',researchMode:'mapped_places',locale:'de',
  prompt:'Drei Tage wandern, 3 Tage (mehrtägige Tour mit Übernachtung)',locationName:'Start',endLocationName:'End',anchor:point(0),end:point(60),
  intent:{activityType:'hiking',routeType:'pointToPoint',targetDistanceKm:null,difficulty:null},
  preferences:{desiredFeatures:[],avoidFeatures:[],targetDurationMinutes:null,distanceOrigin:'planner_suggestion',preferenceOrigin:'planner_suggestion'},
  constraints:{maximumDurationMinutes:null,maximumElevationGainMeters:null,maximumDistanceKm:null,hardAvoidances:[]},
  understanding:{mustVisitPlaces:[],companions:[],wishes:[]}});
const stops=[15,30,45].map((km,i)=>({id:'osm:node:'+(900+i),coordinate:point(km),name:'Hill '+i,category:'viewpoint',
  source:{provider:'openstreetmap',url:'https://www.openstreetmap.org/node/'+(900+i)}}));
async function plan({model=true,stageTowns,change={}}) {
  const asked=[];
  const result=await planDynamicResearch({...request,...change},{planHikingTrips:true,applicationFallback:true,search:async()=>stops,
    interact:async()=>model?{status:'requires_action',steps:[{type:'function_call',name:'route_itinerary',id:'r',arguments:{placeIds:[stops[0].id],requiredPlaceIds:[]}}]}:{steps:[]},
    route:async()=>({accepted:true,statistics:{distanceMeters:60000},limitations:[],path:{points:{coordinates:line()}}}),
    stageTowns:async input=>{asked.push(input);return stageTowns();}});
  return {asked,result};
}
test('a finished multi-day plan names the villages, with and without the assistant',async()=>{
  const found={days:3,snapshotAt:'2026-12-24T11:00:00Z',towns:[{day:1,id:'osm:node:1',name:'Even',kind:'place',coordinate:point(19),lodgings:4,offsetMeters:600}]};
  for(const model of [true,false]) {
    const {asked,result}=await plan({model,stageTowns:async()=>found});
    assert.equal(result.plannerSource==='application_selection',!model);
    assert.deepEqual(result.stageTowns,found);
    assert.equal(asked.length,1);
    assert.equal(asked[0].days,3);
    assert.equal(asked[0].coordinates.length,201);
    // A failed lookup never costs the route.
    for(const stageTowns of [async()=>{throw Error('offline');},async()=>null]) {
      const {result:plain}=await plan({model,stageTowns});
      assert.equal('stageTowns' in plain,false);
      assert.equal(plain.accepted,true);
    }
  }
  const day=await plan({stageTowns:async()=>found,change:{prompt:'Eine Wanderung (ohne Übernachtung)'}});
  assert.equal(day.asked.length,0);
});
test('only the interactive hiking planner looks for villages',()=>{
  const env={AI_PROVIDER:'google',GOOGLE_API_KEY:'offline',DYNAMIC_RESEARCH_USER_AGENT:'Offline fixture',DYNAMIC_INTERACTIVE_WEB_RESEARCH_ENABLED:'true'};
  const build=(change={},options={})=>createDynamicDependencies({request:{...request,...change},env,fetchImpl:async()=>{throw Error('offline');},...options});
  assert.equal(typeof build().stageTowns,'function');
  assert.equal(build({intent:{...request.intent,activityType:'biking'}}).stageTowns,undefined);
});
