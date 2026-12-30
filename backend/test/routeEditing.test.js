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
import {buildWordsRequest,readWishes} from '../src/routeEditing/words.js';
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
