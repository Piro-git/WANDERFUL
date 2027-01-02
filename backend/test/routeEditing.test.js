import assert from 'node:assert/strict';
import {randomUUID} from 'node:crypto';
import {readFileSync,writeFileSync} from 'node:fs';
import test from 'node:test';
import {distanceMeters} from '../src/dynamicResearch/places.js';
import {createDevelopmentRouteAuthorizer} from '../src/routing/routeAuthorization.js';
import {InMemoryRouteRateLimiter} from '../src/routing/routeRateLimiter.js';
import {editCost,validateRouteEdit} from '../src/routeEditing/contract.js';
import {createRouteEditEndpoint} from '../src/routeEditing/editEndpoint.js';
import {createRouteEditor} from '../src/routeEditing/routeEditor.js';
import {heldRanges,lineProfile,openings,pinsFor,positionsOn,reversed} from '../src/routeEditing/shaping.js';
import {buildWordsRequest,createWordReader,readWishes} from '../src/routeEditing/words.js';
import {handleIntentHttpRequest} from '../src/server.js';

// A made-up network without a place: every straight line is a way. Heights rise to the north.
const M=1/111195,at=(x,y)=>({latitude:50+y*M,longitude:10+x*M/Math.cos(50*Math.PI/180)});
const height=(x,y)=>300+Math.max(0,y)/10;
const xy=p=>[(p.longitude-10)*Math.cos(50*Math.PI/180)/M,(p.latitude-50)/M];
function trace(points,step=100) {
  const line=[],marks=[0];
  points.forEach((p,i)=>{
    if(!i){line.push(p);return;}
    const a=points[i-1],n=Math.max(1,Math.round(distanceMeters(a,p)/step));
    for(let k=1;k<=n;k++)line.push({latitude:a.latitude+(p.latitude-a.latitude)*k/n,longitude:a.longitude+(p.longitude-a.longitude)*k/n});
    marks.push(line.length-1);
  });
  return {line:line.map(p=>[p.longitude,p.latitude,height(...xy(p))]),marks};
}
function orsFeature(points,{ends=false}={}) {
  const {line,marks:all}=trace(points),marks=ends?[0,line.length-1]:all,segments=[];
  let total=0;
  for(let i=1;i<marks.length;i++) {
    let meters=0;
    for(let k=marks[i-1]+1;k<=marks[i];k++)meters+=distanceMeters({longitude:line[k-1][0],latitude:line[k-1][1]},{longitude:line[k][0],latitude:line[k][1]});
    total+=meters;
    segments.push({steps:[{type:11,way_points:[marks[i-1],marks[i]],instruction:'Losgehen',name:'Weg',distance:meters,duration:meters/1.4},
      {type:10,way_points:[marks[i],marks[i]],instruction:'Ankunft',distance:0,duration:0}]});
  }
  return {type:'Feature',geometry:{type:'LineString',coordinates:line},properties:{summary:{distance:total,duration:total/1.4},segments,way_points:marks,
    extras:{surface:{values:[[0,line.length-1,10]]},waytype:{values:[[0,line.length-1,4]]},traildifficulty:{values:[[0,line.length-1,1]]}}}};
}
// A rectangle of 4 x 3 km with one stop at its far corner.
const corners=[at(0,0),at(4000,0),at(4000,3000),at(0,3000),at(0,0)],old=trace(corners);
const body=(overrides={})=>({schemaVersion:1,locale:'de',activityType:'hiking',routeType:'loop',line:old.line,
  points:[{...corners[0],kind:'start',lineIndex:0,name:'Dorf'},{...corners[2],kind:'stop',lineIndex:old.marks[2],id:'osm:node:7',name:'Alte Burg',category:'castle'},
    {...corners[0],kind:'end',lineIndex:old.line.length-1,name:'Dorf'}],
  edit:{kind:'points'},before:{distanceMeters:14000,ascentMeters:300,hikeRating:1},...overrides});
const env={DYNAMIC_HIKING_PROVIDER:'openrouteservice',OPENROUTESERVICE_API_KEY:'synthetic',ROUTE_PROVIDER_ENABLED:'true',NODE_ENV:'test'};
function service({alternatives=points=>[points]}={}) {
  const calls=[];
  const fetchImpl=async(url,init)=>{
    assert.equal(new URL(url).hostname,'api.heigit.org');
    const asked=JSON.parse(init.body),points=asked.coordinates.map(([longitude,latitude])=>({longitude,latitude}));
    calls.push({points,alternatives:asked.alternative_routes});
    return Response.json({type:'FeatureCollection',features:asked.alternative_routes?alternatives(points).map(way=>orsFeature(way,{ends:true})):[orsFeature(points)]});
  };
  return {fetchImpl,calls};
}
const provider={route:async()=>assert.fail('GraphHopper must not be asked')};
const near=(points,target,meters)=>points.some(p=>distanceMeters(p,target)<=meters);

test('an edit request is closed and checked before anything is asked',()=>{
  assert.equal(validateRouteEdit(body()).points.length,3);
  const wrong=[{schemaVersion:2},{extra:1},{locale:'fr'},{activityType:'skiing'},{line:[[10,50]]},{line:[[10,50],[10,95]]},{edit:{kind:'fly'}},
    {edit:{kind:'words'}},{edit:{kind:'words',text:'<b>'}},{edit:{kind:'shorter',text:'x'}},{openLegs:[2]},{openLegs:[0,0]},
    {before:{distanceMeters:0,ascentMeters:0}},{points:body().points.slice(0,2)},{points:[...body().points].reverse()}];
  for(const change of wrong)assert.throws(()=>validateRouteEdit({...body(),...change}),{code:'invalid_request'},JSON.stringify(change).slice(0,80));
  const stops=Array.from({length:7},(_,i)=>({...corners[2],kind:'stop',lineIndex:40,id:'s'+i}));
  assert.throws(()=>validateRouteEdit(body({points:[body().points[0],...stops,body().points[2]]})),{code:'invalid_request'});
  assert.deepEqual(['points','reverse','shorter','words'].map(editCost),[2,2,4,6]);
});

test('a moved point frees only the way around it, the rest is held by points of the present line',async()=>{
  const {fetchImpl,calls}=service(),request=validateRouteEdit(body()),moved=at(4600,3000);
  request.points[1]={...request.points[1],...moved,moved:true};
  const result=await createRouteEditor({env,provider,fetchImpl})(request);
  assert.equal(calls.length,1);
  const asked=calls[0].points;
  assert.ok(asked.length<=25&&asked.length>8);
  assert.ok(near(asked,moved,1)&&!near(asked,corners[2],400));
  // The two far corners stay on the route although nobody asked for them.
  const line=result.path.points.coordinates.map(([longitude,latitude])=>({longitude,latitude}));
  for(const p of [corners[1],corners[3]])assert.ok(near(line,p,400));
  assert.deepEqual(result.points.map(p=>[p.kind,p.id,p.name]),[['start',undefined,'Dorf'],['stop','osm:node:7','Alte Burg'],['end',undefined,'Dorf']]);
  assert.ok(distanceMeters(line[result.points[1].lineIndex],moved)<1);
  assert.equal(result.points[2].lineIndex,line.length-1);
  // Held points are never announced as reached places.
  assert.equal(result.path.instructions.filter(i=>i.sign===5).length,1);
  assert.equal(result.geometryProvider,'openrouteservice');
});

test('shaping: free zones, pins inside the limit, reversing and positions',()=>{
  const request=validateRouteEdit(body()),profile=lineProfile(request.line),{points}=request;
  assert.deepEqual(heldRanges({profile,points}).map(r=>r.length),[1,1]);
  assert.deepEqual(heldRanges({profile,points,openLegs:[0]}).map(r=>r.length),[0,1]);
  const cut={from:1000,to:3000},held=heldRanges({profile,points,cuts:[cut]})[0];
  assert.deepEqual(held.map(r=>[Math.round(r.from),Math.round(r.to/10)*10]),[[0,1000],[3000,7000]]);
  assert.deepEqual(pinsFor({profile,points,openLegs:[],cuts:[],budget:0}),[[],[]]);
  const back=reversed({line:request.line,points,openLegs:[0]});
  assert.deepEqual(back.points.map(p=>p.kind),['start','stop','end']);
  assert.deepEqual(back.openLegs,[1]);
  assert.equal(back.points[1].lineIndex,request.line.length-1-points[1].lineIndex);
  // Out and back over the same points: positions follow the walk.
  const there=[[10,50],[10.01,50],[10.02,50],[10.01,50],[10,50]];
  assert.deepEqual(positionsOn(there,[there[0],there[2],[10.01,50],there[0]]),[0,2,3,4]);
  assert.ok(openings({line:request.line,profile,points,goal:'shorter'}).length>0);
});

test('shorter cuts a corner, keeps the stop and measures the result',async()=>{
  const {fetchImpl,calls}=service(),request=validateRouteEdit(body({edit:{kind:'shorter'}}));
  const result=await createRouteEditor({env,provider,fetchImpl})(request);
  assert.ok(result.path.distance<=0.95*14000&&result.path.distance>9000);
  assert.ok(result.points.some(p=>p.id==='osm:node:7'));
  assert.ok(calls.length<=4&&calls[0].alternatives.target_count===3);
  assert.deepEqual(result.applied,['shorter']);
});

test('when no way between the stops is shorter, the stop with the fitting detour goes and is missing in the answer',async()=>{
  // Straight ways only: nothing can be cut between these stops.
  const spots=[at(0,0),at(4000,0),at(2600,1300),at(0,2000),at(0,0)],line=trace(spots);
  const points=spots.map((p,i)=>({...p,kind:i===0?'start':i===4?'end':'stop',lineIndex:line.marks[i],...(i>0&&i<4?{id:'osm:node:'+i,name:'Ort '+i}:{})}));
  const length=lineProfile(line.line).length;
  const request=validateRouteEdit(body({line:line.line,points,edit:{kind:'shorter'},before:{distanceMeters:length,ascentMeters:200}}));
  const result=await createRouteEditor({env,provider,fetchImpl:service().fetchImpl})(request);
  assert.deepEqual(result.points.filter(p=>p.kind==='stop').map(p=>p.name),['Ort 2','Ort 3']);
  assert.ok(result.path.distance<=0.95*length&&result.path.distance>=0.5*length);
});

test('longer pulls the middle of a leg outwards and keeps every stop',async()=>{
  const {fetchImpl,calls}=service(),request=validateRouteEdit(body({edit:{kind:'longer'}}));
  const result=await createRouteEditor({env,provider,fetchImpl})(request);
  assert.ok(result.path.distance>=1.05*14000&&result.path.distance<=1.7*14000);
  assert.ok(result.points.some(p=>p.id==='osm:node:7')&&calls.length<=4&&calls.every(c=>!c.alternatives));
});

test('a point set by hand moves to the nearest way, a named stop may not',async()=>{
  const shifted=async(url,init)=>{
    const points=JSON.parse(init.body).coordinates.map(([longitude,latitude])=>({longitude,latitude}));
    return Response.json({features:[orsFeature(points.map(p=>distanceMeters(p,at(4600,3000))<1?at(4400,3000):p))]});
  };
  const own=validateRouteEdit(body());
  own.points[1]={...at(4600,3000),kind:'via',lineIndex:own.points[1].lineIndex,moved:true};
  const result=await createRouteEditor({env,provider,fetchImpl:shifted})(own);
  assert.ok(distanceMeters(result.points[1],at(4400,3000))<1);
});

test('a run uses the same paths and keeps its own pace',async()=>{
  const {fetchImpl}=service(),before={distanceMeters:14000,ascentMeters:300,hikeRating:1};
  const walk=await createRouteEditor({env,provider,fetchImpl})(validateRouteEdit(body({edit:{kind:'reverse'}})));
  const run=await createRouteEditor({env,provider,fetchImpl})(validateRouteEdit(body({activityType:'trailRunning',edit:{kind:'reverse'},
    before:{...before,durationSeconds:7200}})));
  assert.equal(run.geometryProvider,'openrouteservice');
  assert.ok(run.path.time>0.45*walk.path.time&&run.path.time<0.6*walk.path.time);
});

test('flatter takes the lower way only when the climb is measurably smaller',async()=>{
  // The present line climbs to 3000 m north in the middle of its first leg.
  const up=[at(0,0),at(2000,2500),at(4000,0),at(4000,-1500),at(0,-1500),at(0,0)],line=trace(up);
  const points=[{...up[0],kind:'start',lineIndex:0},{...up[2],kind:'stop',lineIndex:line.marks[2],id:'osm:node:1',name:'See'},{...up[0],kind:'end',lineIndex:line.line.length-1}];
  const request=validateRouteEdit(body({line:line.line,points,edit:{kind:'flatter'},before:{distanceMeters:13400,ascentMeters:250}}));
  const flat=service(),result=await createRouteEditor({env,provider,fetchImpl:flat.fetchImpl})(request);
  assert.ok(result.path.ascend<=230);
  const steep=service({alternatives:([a,b])=>[[a,at(2000,2600),b]]});
  // The proposal climbs as much. Only the way past the stop is flatter, and the answer shows that it is gone.
  const past=await createRouteEditor({env,provider,fetchImpl:steep.fetchImpl})(request);
  assert.ok(past.path.ascend<=230&&!past.points.some(p=>p.kind==='stop'));
});

test('commands without map data or without a way say so, the line is never guessed',async()=>{
  const edit=createRouteEditor({env,provider,fetchImpl:service().fetchImpl});
  await assert.rejects(edit(validateRouteEdit(body({edit:{kind:'woods'}}))),{reason:'woods_unknown'});
  await assert.rejects(edit(validateRouteEdit(body({edit:{kind:'words',text:'schöner'}}))),{reason:'words_unavailable'});
  // The network ends 300 m before the point.
  const short=async(url,init)=>{
    const points=JSON.parse(init.body).coordinates.map(([longitude,latitude])=>({longitude,latitude}));
    return Response.json({features:[orsFeature(points.map(p=>distanceMeters(p,at(4600,3000))<1?at(4300,3000):p))]});
  };
  const request=validateRouteEdit(body());
  request.points[1]={...request.points[1],...at(4600,3000),moved:true};
  await assert.rejects(createRouteEditor({env,provider,fetchImpl:short})(request),{reason:'point_off_paths'});
  const none=async()=>Response.json({error:{code:2010}},{status:404});
  await assert.rejects(createRouteEditor({env,provider,fetchImpl:none})(request),{reason:'no_way_there'});
});

test('GraphHopper routes keep to the five points of its free plan',async()=>{
  const asked=[];
  const graphHopper={async route(query,config){
    asked.push(query);assert.equal(config.shapingIndices,undefined);
    const f=orsFeature(query.points),p=f.properties;
    return {provider:'graphhopper',paths:[{distance:p.summary.distance,time:Math.round(p.summary.duration*1000),ascend:300,descend:300,points:f.geometry,
      snapped_waypoints:{type:'LineString',coordinates:query.points.map(x=>[x.longitude,x.latitude])},
      instructions:p.segments.map(s=>({text:'Weiter',distance:s.steps[0].distance,time:Math.round(s.steps[0].duration*1000),interval:s.steps[0].way_points,sign:0})),details:{}}]};
  }};
  const result=await createRouteEditor({env:{},provider:graphHopper})(validateRouteEdit(body({activityType:'biking'})));
  assert.equal(result.geometryProvider,'graphhopper');
  assert.equal(asked[0].profile,'bike');
  assert.equal(asked[0].points.length,5);
  const many=[1,2,3,4].map(i=>({...at(i*900,0),kind:'stop',lineIndex:i*9,id:'s'+i}));
  await assert.rejects(createRouteEditor({env:{},provider:graphHopper})(validateRouteEdit(body({activityType:'biking',points:[body().points[0],...many,body().points[2]]}))),{reason:'too_many_points'});
});

test('a slow answer to a sentence still counts, a missing one ends after twelve seconds',async t=>{
  t.mock.timers.enable({apis:['setTimeout']});
  const input={text:'etwas kürzer',locale:'de',stops:[]},googleEnv={AI_PROVIDER:'google',GOOGLE_API_KEY:'synthetic-key'};
  const answer=()=>new Response(JSON.stringify({output_text:'{"wishes":[{"kind":"shorter","stop":0,"place":""}]}'}),{headers:{'content-type':'application/json'}});
  let arrive;
  const slow=createWordReader({env:googleEnv,fetchImpl:()=>new Promise(resolve=>{arrive=()=>resolve(answer());})})(input);
  t.mock.timers.tick(8000);arrive();
  assert.deepEqual(await slow,[{kind:'shorter'}]);
  const never=createWordReader({env:googleEnv,fetchImpl:()=>new Promise(()=>{})})(input);
  t.mock.timers.tick(12000);
  await assert.rejects(never,{code:'routing_unavailable'});
});

test('words become commands from a closed list and a place only from the sentence',async()=>{
  const input={text:'Ohne die Burg, dafür über den Teufelsfelsen und kürzer',locale:'de',stops:['Alte Burg']};
  const wishes=readWishes({wishes:[{kind:'via_place',stop:0,place:'Teufelsfelsen'},{kind:'without_stop',stop:1,place:''},{kind:'shorter',stop:0,place:''}]},input);
  assert.deepEqual(wishes,[{kind:'without_stop',stop:1},{kind:'via_place',name:'Teufelsfelsen'}]);
  assert.deepEqual(readWishes({wishes:[{kind:'via_place',stop:0,place:'Brocken'},{kind:'delete',stop:0,place:''},{kind:'without_stop',stop:3,place:''}]},input),[]);
  assert.throws(()=>readWishes({},input),{code:'routing_unavailable'});
  const sent=JSON.parse(buildWordsRequest(input,{provider:'google',model:'gemini-3.8-flash',apiKey:'k'}).body);
  assert.equal(sent.store,false);
  assert.ok(!/latitude|longitude/.test(sent.input));
  const {fetchImpl}=service(),place={id:'osm:node:9',name:'Teufelsfelsen',category:'rock',coordinate:at(2000,300),source:{provider:'openstreetmap',url:'https://www.openstreetmap.org/node/9'}};
  const edit=createRouteEditor({env,provider,fetchImpl,words:async()=>wishes,resolvePlace:async({name})=>name==='Teufelsfelsen'?{state:'resolved',place}:{state:'ambiguous'}});
  const result=await edit(validateRouteEdit(body({edit:{kind:'words',text:input.text}})));
  assert.deepEqual(result.applied,['without_stop','via_place']);
  assert.deepEqual(result.points.map(p=>p.id),[undefined,'osm:node:9',undefined]);
  assert.equal(result.places[0].name,'Teufelsfelsen');
  const unclear=createRouteEditor({env,provider,fetchImpl,words:async()=>[{kind:'via_place',name:'Teich'}],resolvePlace:async()=>({state:'ambiguous'})});
  await assert.rejects(unclear(validateRouteEdit(body({edit:{kind:'words',text:'über den Teich'}}))),{reason:'place_unclear',detail:'Teich'});
});

// Three days over 36 km with one stop. Nights at 12 and 24 km.
const trek=trace([at(0,0),at(18000,0),at(36000,0)]);
const trekBody=(overrides={})=>({...body(),routeType:'pointToPoint',line:trek.line,before:{distanceMeters:36000,ascentMeters:0},points:[
  {...at(0,0),kind:'start',lineIndex:0,name:'Anfang'},{...at(12000,0),kind:'night',lineIndex:120,id:'night-1',name:'Talheim',town:'osm:node:11'},
  {...at(18000,0),kind:'stop',lineIndex:180,id:'osm:node:7',name:'Alte Burg',category:'castle'},
  {...at(24000,0),kind:'night',lineIndex:240,id:'night-2'},{...at(36000,0),kind:'end',lineIndex:360,name:'Ende'}],...overrides});
const nights=result=>result.points.filter(p=>p.kind==='night').map(p=>[p.id??null,p.name??null,Math.round(lineProfile(result.path.points.coordinates).along[p.lineIndex]/1000)]);

test('the nights of a longer hike are points of the route that only their owner moves',async()=>{
  const request=validateRouteEdit(trekBody());
  assert.deepEqual(request.points.map(p=>p.town),[undefined,'osm:node:11',undefined,undefined,undefined]);
  const night=trekBody().points[1];
  for(const points of [[...trekBody().points.slice(0,1),{...night,town:'x'},...trekBody().points.slice(2)],[trekBody().points[0],{...night,kind:'via'},trekBody().points[4]],
    [trekBody().points[0],...Array.from({length:14},(_,i)=>({...at(i*100,0),kind:'night',lineIndex:i+1})),trekBody().points[4]]])
    assert.throws(()=>validateRouteEdit(trekBody({points})),{code:'invalid_request'});
  assert.throws(()=>validateRouteEdit(trekBody({activityType:'biking'})),{code:'invalid_request'});

  const {fetchImpl,calls}=service(),asked=[];
  const found={days:3,snapshotAt:'2026-12-24T11:00:00Z',towns:[],options:[]};
  const edit=createRouteEditor({env,provider,fetchImpl,stageTowns:async input=>{asked.push(input);return found;}});
  // A night dragged into a village beside the way: the way goes there, the other night and the stop stay.
  request.points[1]={...request.points[1],...at(11000,900),moved:true,town:undefined};
  const result=await edit(request);
  assert.ok(near(calls[0].points,at(11000,900),1)&&near(calls[0].points,at(24000,0),1)&&calls[0].points.length<=25);
  assert.deepEqual(nights(result).map(n=>n[2]),[11,24]);
  assert.equal(result.path.instructions.filter(i=>i.sign===5).length,1);
  assert.deepEqual(asked[0].ends,result.points.filter(p=>p.kind==='night').map((p,i)=>({day:i+1,lineIndex:p.lineIndex})));
  assert.equal(asked[0].days,3);
  assert.deepEqual(result.stageTowns,found);
  // Without an answer about villages the nights stay where they are.
  const alone=await createRouteEditor({env,provider,fetchImpl,stageTowns:async()=>{throw Error('offline');}})(validateRouteEdit(trekBody({edit:{kind:'reverse'}})));
  assert.deepEqual(nights(alone),[['night-2',null,12],['night-1','Talheim',24]]);
  assert.equal('stageTowns' in alone,false);
});

test('a way straight across never leaves out a night',async()=>{
  const spots=[at(0,0),at(4000,0),at(2600,1300),at(0,2000),at(0,0)],line=trace(spots),length=lineProfile(line.line).length;
  const points=spots.map((p,i)=>({...p,kind:i===0?'start':i===4?'end':i===1?'night':'stop',lineIndex:line.marks[i],...(i>0&&i<4?{id:'p'+i}:{})}));
  const edit=createRouteEditor({env,provider,fetchImpl:service().fetchImpl});
  const result=await edit(validateRouteEdit(body({line:line.line,points,edit:{kind:'shorter'},before:{distanceMeters:length,ascentMeters:200}})));
  assert.deepEqual(result.points.map(p=>p.id),[undefined,'p1',undefined]);
});

test('a sentence moves the end of one day, and only between the days beside it',async()=>{
  const input={text:'Tag 1 soll in Neudorf enden und Tag 2 kürzer',locale:'de',stops:['Alte Burg'],nights:['Talheim','']};
  const said=[{kind:'day_end',stop:0,place:'Neudorf',day:1},{kind:'day_shorter',stop:0,place:'',day:2}];
  assert.deepEqual(readWishes({wishes:said},input),[{kind:'day_end',day:1,name:'Neudorf'},{kind:'day_shorter',day:2}]);
  assert.deepEqual(readWishes({wishes:[{...said[0],day:3},{...said[1],day:4}]},input),[]);
  assert.deepEqual(readWishes({wishes:said},{...input,nights:[]}),[]);
  const config={provider:'google',model:'gemini-3.8-flash',apiKey:'k'},sent=JSON.parse(buildWordsRequest(input,config).body);
  assert.ok(sent.input.includes('"days":[{"number":1,"endsAt":"Talheim"},{"number":2},{"number":3}]'));
  assert.ok(sent.response_format.schema.properties.wishes.items.properties.kind.enum.includes('day_end'));
  const single=JSON.parse(buildWordsRequest({...input,nights:undefined},config).body);
  assert.ok(!/day_end/.test(JSON.stringify(single)));

  const places={Neudorf:at(9000,800),Hinterhof:at(30000,100),Talheim:at(13600,0)};
  const resolvePlace=async({name})=>({state:'resolved',place:{id:'osm:node:5',name,category:'place',coordinate:places[name]}});
  const options=[{day:1,id:'osm:node:21',name:'Früh',alongMeters:9600},{day:1,id:'osm:node:22',name:'Spät',alongMeters:14500},{day:2,id:'osm:node:23',name:'Davor',alongMeters:21600}];
  const run=(wish,given={})=>createRouteEditor({env,provider,fetchImpl:service().fetchImpl,words:async()=>[wish],resolvePlace,
    stageTowns:async({days})=>({days,snapshotAt:'2026-12-24T11:00:00Z',towns:[],options,...given})})(validateRouteEdit(trekBody({edit:{kind:'words',text:'x'}})));
  const moved=await run({kind:'day_end',day:1,name:'Neudorf'});
  assert.deepEqual(moved.applied,['day_end']);
  assert.equal(nights(moved)[0][1],'Neudorf');
  assert.ok(distanceMeters(moved.points[1],places.Neudorf)<1&&moved.points[1].town==='osm:node:5');
  // A village with this name next to the day wins over one far away, and over a house with its name.
  const search=async()=>[{id:'osm:node:31',name:'Neudorf',kind:'place',coordinate:at(10000,7000)},{id:'osm:node:32',name:'Bad Neudorf',kind:'place',coordinate:at(10000,300)},
    {id:'osm:node:33',name:'Neudorf Inn',kind:'lodging',coordinate:at(10000,50)}];
  const found=await createRouteEditor({env,provider,fetchImpl:service().fetchImpl,words:async()=>[{kind:'day_end',day:1,name:'Neudorf'}],findDayEnds:search})(
    validateRouteEdit(trekBody({edit:{kind:'words',text:'x'}})));
  assert.deepEqual([found.points[1].name,found.points[1].town],['Bad Neudorf','osm:node:32']);
  // On the way already: the line stays.
  const near2=await run({kind:'day_end',day:1,name:'Talheim'});
  assert.ok(Math.abs(near2.path.distance-36000)<30&&nights(near2)[0][2]===14);
  await assert.rejects(run({kind:'day_end',day:1,name:'Hinterhof'}),{reason:'day_order',detail:'Hinterhof'});
  // Day 2 from 12 to 24 km: it starts at the later village or ends at the earlier one.
  const shorter=await run({kind:'day_shorter',day:2});
  assert.deepEqual(nights(shorter).map(n=>n.slice(1)),[['Talheim',12],['Davor',22]]);
  assert.deepEqual(nights(await run({kind:'day_longer',day:2}))[0].slice(1),['Früh',10]);
  await assert.rejects(run({kind:'day_shorter',day:3}),{reason:'no_other_day_end'});
  await assert.rejects(run({kind:'day_shorter',day:1},{options:[]}),{reason:'no_other_day_end'});
});

test('a day nobody named is the longest one, and a tour can take one day less',async()=>{
  const input={text:'mach einen Tag kürzer',locale:'de',stops:[],nights:['Talheim','']};
  const said=(kind,day)=>({kind,stop:0,place:'',day});
  assert.deepEqual(readWishes({wishes:[said('day_shorter',0),said('fewer_days',0)]},input),[{kind:'day_shorter',day:0},{kind:'fewer_days'}]);
  assert.deepEqual(readWishes({wishes:[{...said('day_end',0),place:'Tag'}]},input),[]);
  assert.deepEqual(readWishes({wishes:[said('fewer_days',0)]},{...input,nights:[]}),[]);

  // 9, 16 and 11 km.
  const points=(...at2)=>{const all=trekBody().points;return [all[0],...at2.map((k,i)=>({...at(k*1000,0),kind:'night',lineIndex:k*10,id:'night-'+(i+1),name:'Nacht '+(i+1)})),
    {...all[4],...at(36000,0)}];};
  const options=[{day:1,id:'osm:node:21',name:'Früh',alongMeters:7600},{day:1,id:'osm:node:22',name:'Spät',alongMeters:13000},{day:2,id:'osm:node:23',name:'Davor',alongMeters:22000}];
  const asked=[],run=(edit,request={},given={})=>createRouteEditor({env,provider,fetchImpl:service().fetchImpl,words:async()=>[edit],
    stageTowns:async q=>{asked.push(q);return {days:q.days,snapshotAt:'2026-12-24T11:00:00Z',towns:[],options,...given};}})(
    validateRouteEdit(trekBody({points:points(9,25),edit:edit.kind==='fewer_days'?edit:{kind:'words',text:'x'},...request})));
  assert.deepEqual(nights(await run({kind:'day_shorter',day:0})).map(n=>n[2]),[9,22]);
  assert.deepEqual(nights(await run({kind:'day_longer',day:0})).map(n=>n[2]),[13,25]);

  // 36 km in two days are 18 km a day: the whole way stays and the night moves to a village near the middle.
  const two=await run({kind:'fewer_days'},{},{towns:[{day:1,id:'osm:node:24',name:'Mitte',alongMeters:17200}]});
  assert.deepEqual(nights(two),[['night-1','Mitte',17]]);
  assert.ok(Math.abs(two.path.distance-36000)<30&&two.points.at(-1).name==='Ende');
  assert.equal(asked.find(q=>!q.ends).days,2);
  assert.deepEqual(nights(await run({kind:'fewer_days'}))[0],['night-1',null,18]);
  // Nothing useful is left of a tour of two days.
  await assert.rejects(run({kind:'fewer_days'},{points:points(18)}),{reason:'no_fewer_days'});
  assert.throws(()=>validateRouteEdit(trekBody({points:[trekBody().points[0],trekBody().points[4]],edit:{kind:'fewer_days'}})),{code:'invalid_request'});

  // 45 km in two days would be too much. The tour ends where the last night was.
  const long=trace([at(0,0),at(45000,0)]),far=[{...at(0,0),kind:'start',lineIndex:0,name:'Anfang'},{...at(13000,0),kind:'night',lineIndex:130,id:'night-1',name:'Talheim'},
    {...at(31000,0),kind:'night',lineIndex:310,id:'night-2',name:'Waldheim',town:'osm:node:12'},{...at(38000,0),kind:'stop',lineIndex:380,id:'osm:node:7',name:'Alte Burg'},
    {...at(45000,0),kind:'end',lineIndex:450,name:'Ende'}];
  const cut=await run({kind:'fewer_days'},{line:long.line,points:far,before:{distanceMeters:45000,ascentMeters:0}});
  assert.ok(Math.abs(cut.path.distance-31000)<30);
  assert.deepEqual(cut.points.map(p=>[p.kind,p.name]),[['start','Anfang'],['night','Talheim'],['end','Waldheim']]);
  assert.deepEqual(cut.applied,['fewer_days']);
});

test('the endpoint authorizes, limits, tells the story of the changed route and keeps quiet in the log',async()=>{
  const lines=[],{fetchImpl}=service(),authorizer=createDevelopmentRouteAuthorizer();
  const options={env,provider,fetchImpl,authorizer,logger:{info:line=>lines.push(line)},editLimiter:new InMemoryRouteRateLimiter({maxCost:5})};
  const endpoint=createRouteEditEndpoint(options),headers=()=>({'x-trailmind-request-id':randomUUID()});
  const first=await endpoint(body({edit:{kind:'reverse'}}),{headers:headers()});
  assert.equal(first.statusCode,200);
  assert.equal(first.payload.state,'edited');
  assert.equal(first.payload.guide.providers[0],'openrouteservice');
  assert.ok(first.payload.guide.sections.some(s=>s.placeId==='osm:node:7'&&s.text.includes('Alte Burg')));
  assert.equal((await endpoint(body({edit:{kind:'woods'}}),{headers:headers()})).statusCode,429);
  assert.equal((await endpoint({...body(),extra:1},{headers:headers()})).statusCode,400);
  assert.equal((await createRouteEditEndpoint({...options,env:{...env,ROUTE_PROVIDER_ENABLED:'false'}})(body(),{headers:headers()})).statusCode,503);
  const kept=await createRouteEditEndpoint({...options,editLimiter:undefined})(body({edit:{kind:'woods'}}),{headers:headers()});
  assert.deepEqual([kept.statusCode,kept.payload],[200,{schemaVersion:1,state:'kept',reason:'woods_unknown'}]);
  const text=JSON.stringify(lines);
  assert.ok(lines.every(l=>l.event==='route_edit_completed')&&!/Burg|Dorf|latitude|10\.0/.test(text));
  const http=await handleIntentHttpRequest({method:'POST',url:'/api/edit-route',body:body(),headers:headers()},{...options,editLimiter:undefined});
  assert.equal(http.payload.state,'edited');
});

test('the app and this service agree on one request and its answer',async()=>{
  // The iOS tests build the same request from a route and read the same answer.
  const file=new URL('../../TrailMindTests/Fixtures/route-edit-contract.json',import.meta.url),contract=JSON.parse(readFileSync(file,'utf8'));
  const request=validateRouteEdit(contract.request),{surroundings,...route}=await createRouteEditor({env,provider,fetchImpl:service().fetchImpl})(request);
  const answer=JSON.parse(JSON.stringify({schemaVersion:1,state:'edited',...route}));
  if(process.env.UPDATE_ROUTE_EDIT_CONTRACT==='1')writeFileSync(file,JSON.stringify({request:contract.request,answer})+'\n');
  else assert.deepEqual(answer,contract.answer);
  assert.deepEqual(answer.points.map(p=>p.kind),['start','via','stop','end']);
});

test('the app and this service agree on a night that is moved to a village beside the way',async()=>{
  const file=new URL('../../TrailMindTests/Fixtures/route-edit-days-contract.json',import.meta.url),update=process.env.UPDATE_ROUTE_EDIT_CONTRACT==='1';
  const six=v=>Math.round(v*1e6)/1e6,spot=p=>({latitude:six(p.latitude),longitude:six(p.longitude)}),way=trace([at(0,0),at(18000,0),at(36000,0)],300);
  const village=(day,id,name,x,y,rest={})=>({day,id:'osm:node:'+id,name,kind:'place',coordinate:spot(at(x,y)),lodgings:2,offsetMeters:0,alongMeters:x,...rest});
  const stay={id:'osm:node:41',name:'Gasthof Linde',kind:'guest_house',coordinate:spot(at(11000,950)),website:'https://example.org/linde',phone:'+49 30 000000',meters:50};
  const contract=update?{request:{schemaVersion:1,locale:'de',activityType:'hiking',routeType:'pointToPoint',
    line:way.line.map(([x,y,z])=>[six(x),six(y),Math.round(z*10)/10]),points:[
      {...spot(at(0,0)),kind:'start',lineIndex:0,name:'Anfang'},{...spot(at(11000,900)),kind:'night',lineIndex:37,id:'night-1',moved:true},
      {...spot(at(18000,0)),kind:'stop',lineIndex:60,id:'osm:node:7',name:'Alte Burg',category:'castle'},
      {...spot(at(24000,0)),kind:'night',lineIndex:80,id:'night-2',name:'Waldheim',town:'osm:node:12'},{...spot(at(36000,0)),kind:'end',lineIndex:120,name:'Ende'}],
    edit:{kind:'points'},before:{distanceMeters:36000,ascentMeters:0,durationSeconds:32400}}}:JSON.parse(readFileSync(file,'utf8'));
  const stageTowns=async({days})=>({days,snapshotAt:'2026-12-24T11:00:00Z',towns:[village(1,13,'Neudorf',11000,900,{stays:[stay]}),village(2,12,'Waldheim',24000,0)],
    options:[village(1,14,'Altdorf',9000,0,{lodgings:0})]});
  const {surroundings,...route}=await createRouteEditor({env,provider,fetchImpl:service().fetchImpl,stageTowns})(validateRouteEdit(contract.request));
  const answer=JSON.parse(JSON.stringify({schemaVersion:1,state:'edited',...route}));
  if(update)writeFileSync(file,JSON.stringify({request:contract.request,answer})+'\n');
  else assert.deepEqual(answer,contract.answer);
  assert.deepEqual(answer.points.map(p=>p.kind),['start','night','stop','night','end']);
});
