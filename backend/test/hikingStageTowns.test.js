import test from 'node:test';
import assert from 'node:assert/strict';
import {createDynamicDependencies} from '../src/dynamicResearch/composition.js';
import {validateDynamicRequest} from '../src/dynamicResearch/contract.js';
import {planDynamicResearch} from '../src/dynamicResearch/planner.js';
import {createDayEndSearch,createStageTownLookup} from '../src/dynamicResearch/stageTowns.js';

// Synthetic flat line along a parallel, about 60 km, a vertex every 300 m.
const east=111195*Math.cos(Math.PI*50/180),NOW=Date.parse('2026-12-24T12:00:00Z');
const at=(km,north=0)=>({lat:50+north/111195,lon:10+km*1000/east});
const line=(ascent=()=>0)=>Array.from({length:201},(_,i)=>{const p=at(i*0.3);return [p.lon,p.lat,ascent(i*0.3)];});
let ids=0;
const town=(name,km,north=0,tags={})=>({type:'node',id:++ids,...at(km,north),tags:{place:'village',name,...tags}});
const beds=(count,km,north=0)=>Array.from({length:count},()=>({type:'way',id:++ids,center:at(km,north)}));
const hut=(name,km,north=0,tags={})=>({type:'way',id:++ids,center:at(km,north),tags:{tourism:'alpine_hut',name,...tags}});
const answer=(elements,change={})=>({osm3s:{timestamp_osm_base:'2026-12-24T11:00:00Z'},elements,...change});
async function look(elements,{days=3,coordinates=line(),change,near=[],ends}={}) {
  const queries=[];
  const lookup=createStageTownLookup({userAgent:'Offline fixture',now:()=>NOW,fetchImpl:async(_,init)=>{
    const query=new URLSearchParams(init.body).get('data');
    queries.push(query);
    if(!query.includes('waterway'))return Response.json(answer(elements,change));
    if(near instanceof Error)throw near;
    return Response.json(answer(near));}});
  return {queries,result:await lookup({coordinates,days,...(ends?{ends}:{})})};
}
// What the second question brings back: a river, a bridge and places to sleep with their names.
const river=(...spots)=>({type:'way',id:++ids,geometry:[...spots.map(([km,north])=>at(km,north)),null]});
const bridge=(km,north)=>({type:'way',id:++ids,center:at(km,north)});
const inn=(name,km,north=0,tags={})=>({type:'node',id:++ids,...at(km,north),tags:{tourism:'hotel',name,...tags}});
const names=result=>result?.towns.map(t=>[t.day,t.name])??null;

test('each day ends in a village with lodgings near an even share of the way',async()=>{
  const {result,queries}=await look([town('Even',19,600),...beds(4,19,700),town('Late',25),...beds(4,25),town('Second',41),...beds(1,41)]);
  assert.deepEqual(names(result),[[1,'Even'],[2,'Second']]);
  assert.equal(result.days,3);
  assert.equal(result.snapshotAt,'2026-12-24T11:00:00Z');
  const {id,...first}=result.towns[0];
  assert.match(id,/^osm:node:\d+$/);
  assert.equal(first.kind,'place');assert.equal(first.lodgings,4);assert.ok(Math.abs(first.offsetMeters-600)<15);
  assert.equal(queries.length,2);
  // Only rounded points of the two stretches in question leave the server.
  for(const query of queries)assert.ok(!/\d\.\d{4}/.test(query));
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
test('a village across a river counts only with a bridge close by',async()=>{
  const places=[town('Across',20,900),...beds(6,20,900),town('This side',23,-500),...beds(3,23,-500)],elbe=river([10,400],[20,450],[30,400]);
  assert.deepEqual(names((await look(places,{days:3})).result),[[1,'Across']]);
  assert.deepEqual(names((await look(places,{near:[elbe]})).result),[[1,'This side']]);
  assert.deepEqual(names((await look(places,{near:[elbe,bridge(20.3,450)]})).result),[[1,'Across']]);
  assert.deepEqual(names((await look(places,{near:[elbe,bridge(22,440)]})).result),[[1,'This side']]);
  assert.equal((await look(places.slice(0,7),{near:[elbe]})).result,null);
});
test('each day brings the places to sleep that can be reached, nearest first',async()=>{
  const near=[inn('Far inn',20.5,200,{website:'example.org/inn','contact:phone':'+49 351 1234; 5678'}),inn('Near hut',20.1,100,{tourism:'alpine_hut',website:'javascript:alert(1)',phone:'call me'}),
    inn('Over the river',20,-700),inn('Shop',20,0,{tourism:'information'}),river([10,-600],[30,-600])];
  const {result}=await look([town('Even',20),...beds(4,20)],{near});
  assert.deepEqual(result.towns[0].stays.map(({id,coordinate,...stay})=>stay),[
    {name:'Near hut',kind:'alpine_hut',meters:result.towns[0].stays[0].meters},
    {name:'Far inn',kind:'hotel',website:'https://example.org/inn',phone:'+49 351 1234',meters:result.towns[0].stays[1].meters}]);
  assert.ok(Math.abs(result.towns[0].stays[0].meters-141)<5);
  // Without the second answer the village stays and nothing is claimed about beds.
  const {result:plain}=await look([town('Even',20),...beds(4,20)],{near:Error('offline')});
  assert.deepEqual(names(plain),[[1,'Even']]);
  assert.equal('stays' in plain.towns[0],false);
});
test('other villages earlier or later on the way are offered, never one beside the chosen one',async()=>{
  const places=[['Early',14.5],['Even',20],['Next door',20.5],['Late',25],['Second',40]].flatMap(([name,km])=>[town(name,km),...beds(3,km)]);
  const {result}=await look(places);
  assert.deepEqual(names(result),[[1,'Even'],[2,'Second']]);
  assert.deepEqual(result.options.map(o=>[o.day,o.name,Math.round(o.alongMeters/100)/10]),[[1,'Early',14.5],[1,'Late',25]]);
});
test('a route that passes one village twice can end two days there',async()=>{
  // Out to km 30 and back on the same line: km 20 and km 40 are the same place.
  const there=line().slice(0,101),coordinates=[...there,...there.slice(0,-1).reverse()];
  const {result}=await look([town('Base',20),...beds(5,20)],{coordinates});
  assert.deepEqual(result.towns.map(t=>[t.day,t.name,Math.round(t.alongMeters/1000)]),[[1,'Base',20],[2,'Base',40]]);
});
test('a place somebody names is searched around the route, and its name stays data',async()=>{
  const queries=[],search=createDayEndSearch({userAgent:'Offline fixture',now:()=>NOW,fetchImpl:async(_,init)=>{
    queries.push(new URLSearchParams(init.body).get('data'));
    return Response.json(answer([town('Kurort Even',20),inn('Even Inn',21),{type:'node',id:++ids,...at(3),tags:{place:'village'}}]));}});
  const points=line().map(([longitude,latitude])=>({longitude,latitude}));
  assert.deepEqual((await search({name:'Even',points,radiusMeters:10000})).map(p=>[p.name,p.kind]),[['Kurort Even','place'],['Even Inn','lodging']]);
  await search({name:'St. "Anna" (Tal)\\',points,radiusMeters:10000});
  assert.ok(queries[1].includes('(^|[ /-])St\\\\. \\"Anna\\" \\\\(Tal\\\\)\\\\\\\\($|'));
});
test('a busy map service is asked once more, a refused question is not',async()=>{
  const ask=async statuses=>{
    let calls=0;
    const lookup=createStageTownLookup({userAgent:'Offline fixture',now:()=>NOW,retryMs:1,fetchImpl:async()=>{
      const status=statuses[calls++]??200;
      return status===200?Response.json(answer([town('Even',20),...beds(4,20)])):new Response('busy',{status});}});
    return lookup({coordinates:line(),days:3}).then(r=>[calls,names(r)],()=>[calls,null]);
  };
  assert.deepEqual(await ask([429]),[3,[[1,'Even']]]);
  assert.deepEqual(await ask([504,504]),[2,null]);
  assert.deepEqual(await ask([400]),[1,null]);
});
test('the ends somebody chose stay where they are and get the name next to them',async()=>{
  const places=[town('Even',20),...beds(4,20),town('Early',11,300),town('Known',11.6,0),...beds(1,11.6),town('Second',40),...beds(2,40)];
  const index=km=>Math.round(km/0.3),ends=[{day:1,lineIndex:index(11.1)},{day:2,lineIndex:index(39)}];
  const {result,queries}=await look(places,{ends});
  assert.deepEqual(names(result),[[1,'Early'],[2,'Second']]);
  assert.equal(result.towns[0].lodgings,1);
  assert.equal(Math.round(result.towns[0].alongMeters/100),111);
  assert.deepEqual(result.options.map(o=>[o.day,o.name]),[[1,'Even']]);
  assert.ok(queries[0].includes(at(11.1).lon.toFixed(3)));
  // The place known there before wins over a nearer one.
  assert.deepEqual(names((await look(places,{ends:[{...ends[0],id:'osm:node:'+places[6].id},ends[1]]})).result)[0],[1,'Known']);
  assert.deepEqual((await look([],{ends})).result,{days:3,snapshotAt:'2026-12-24T11:00:00Z',towns:[],options:[]});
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
