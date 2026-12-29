import test from 'node:test';
import assert from 'node:assert/strict';
import {OPEN_START,buildDayStartQuery,buildWoodQuery,createStartChooser,readStarts} from '../src/dynamicResearch/openStart.js';
import {createLLMFirstPlanningEndpoint} from '../src/llmPlanning/llmFirstPlanningEndpoint.js';
import {validateDynamicRequest} from '../src/dynamicResearch/contract.js';
import {distanceMeters} from '../src/dynamicResearch/places.js';
import {STREET,TRAIL,walkGraph,walkGraphs,walkingLoops} from '../src/dynamicResearch/walkingLoops.js';

// A synthetic town with streets, a wood 4 km south of it and a summit 12 km north.
const town={latitude:50,longitude:10},E5=1e5,east=111195*Math.cos(town.latitude*Math.PI/180);
const now=Date.now(),stamp=new Date(now-60000).toISOString();
const place=(x,y)=>({latitude:Math.round((town.latitude+y/111195+90)*E5)/E5-90,longitude:Math.round((town.longitude+x/east+180)*E5)/E5-180});
const spots={1:[0,0],2:[1000,0],3:[1000,1000],4:[0,1000],
  11:[0,-4000],12:[2500,-4000],13:[2500,-6500],14:[0,-6500],15:[1250,-4000],16:[2500,-5250],17:[1250,-6500],18:[0,-5250],
  21:[0,5000],22:[0,8000],23:[0,12000]};
const at=id=>place(...spots[id]);
const links=[[1,2,STREET],[2,3,STREET],[3,4,STREET],[4,1,STREET],[1,11,STREET],[4,21,STREET],
  [11,15,TRAIL],[15,12,TRAIL],[12,16,TRAIL],[16,13,TRAIL],[13,17,TRAIL],[17,14,TRAIL],[14,18,TRAIL],[18,11,TRAIL],[21,22,TRAIL],[22,23,TRAIL]];
const ids=Object.keys(spots).map(Number);
const tile={nodes:ids.map(id=>[id,Math.round((at(id).longitude+180)*E5),Math.round((at(id).latitude+90)*E5)]),
  edges:links.map(([a,b,kind])=>{const m=Math.round(distanceMeters(at(a),at(b)));return [ids.indexOf(a),ids.indexOf(b),m,kind,kind===TRAIL&&a<20?9:0,m,m];})};
const target=(id,graph)=>{
  const evidence=[{id:'osm:node:'+id,url:'https://www.openstreetmap.org/node/'+id,coordinate:at(id)},
    ...[1,2].map(n=>({id:`osm:way:${id}${n}`,highway:'path',nodeIds:[id]}))].map(e=>({...e,version:1,snapshotAt:stamp}));
  const found={osmId:'osm:node:'+id,activityType:'hiking',relationship:'shared_node_on_trail_paths',trailJunction:true,coordinate:at(id),evidence};
  walkGraphs.set(found,graph);
  return found;
};
const node=(id,name,spot,tags)=>({type:'node',id,lat:place(...spot).latitude,lon:place(...spot).longitude,tags:{...(name?{name}:{}),...tags}});
const mapped=elements=>({osm3s:{timestamp_osm_base:stamp},elements});
const stops=[node(101,'Am Waldrand, Süd',[30,-4000],{highway:'bus_stop'}),node(102,'Tiefgarage Markt',[40,-4000],{amenity:'parking'}),
  node(103,'Rathaus',[10,10],{highway:'bus_stop'}),node(104,'Betriebshof',[60,-4000],{amenity:'parking',access:'private'})];
const villages=[node(201,'Bergdorf',[0,5020],{place:'village'}),node(202,'Einzelhof',[0,5400],{place:'hamlet'}),node(203,'Hochparkplatz',[0,8000],{amenity:'parking'})];
function chooser({answer=()=>mapped(stops),sights=[{name:'Hoher Berg',coordinate:at(23),languages:12}],failing=false}={}) {
  const queries=[];
  return {queries,...createStartChooser({userAgent:'fixture/1.0',now:()=>now,loadKnown:async()=>sights,walks:async()=>[tile],
    woods:async groups=>groups.map(g=>g.filter(p=>Number(p.split(',')[0])<town.latitude-3300/111195).length/g.length),
    junctions:async({anchor})=>{const graph=walkGraph([tile]);return ids.filter(id=>id>10&&id<20&&distanceMeters(anchor,at(id))<6000).map(id=>target(id,graph));},
    fetchImpl:async(url,init)=>{if(failing)throw new Error('offline');const data=new URLSearchParams(init.body).get('data');queries.push(data);return Response.json(answer(data));}})};
}
const request=(extra={},intent={})=>({prompt:'Eine Runde durch den Wald bei Musterstadt',locationName:'Musterstadt',anchor:town,clientFeatures:['hiking_providers','open_start'],
  intent:{activityType:'hiking',routeType:'loop',targetDistanceKm:10,difficulty:null,...intent},
  preferences:{desiredFeatures:['forest'],distanceOrigin:'planner_suggestion',targetDurationMinutes:null},
  understanding:{mustVisitPlaces:[],companions:[],wishes:[]},...extra});
const summit=(extra={})=>request({prompt:'Eine Runde über den Hohen Berg',preferences:{desiredFeatures:[],distanceOrigin:'planner_suggestion',targetDurationMinutes:null},
  understanding:{mustVisitPlaces:['Hoher Berg'],companions:[],wishes:[]},...extra});

test('a forest loop near a town begins at a named stop beside the woods',async()=>{
  const c=chooser(),start=await c.choose(request());
  assert.equal(start.name,'Am Waldrand, Süd');
  assert.equal(start.kind,'bus_stop');
  // The start lies on the path network, not on the stop itself.
  assert.ok(distanceMeters(start.coordinate,at(11))<2);
  assert.deepEqual(start.source,{provider:'openstreetmap',url:'https://www.openstreetmap.org/node/101',snapshotAt:stamp});
  assert.equal(c.queries.length,1);
  assert.ok(Buffer.byteLength(c.queries[0])<20000);
  // No other wish and a built-up town: the country around it is meant.
  assert.equal((await chooser().choose(request({prompt:'Rundweg bei Musterstadt',preferences:{desiredFeatures:[]}}))).name,'Am Waldrand, Süd');
});

test('the start stays when it is the user\'s own, already in the woods or nothing better is known',async()=>{
  const unread=async asked=>{const c=chooser();assert.equal(await c.choose(asked),null);assert.deepEqual(c.queries,[]);};
  await unread(request({clientFeatures:['hiking_providers']}));
  for(const prompt of ['Waldrunde ab Musterstadt','A forest walk from Musterstadt','Waldrunde, Start in Musterstadt'])await unread(request({prompt}));
  await unread(request({anchor:at(15)}));
  await unread(request({understanding:{mustVisitPlaces:[],companions:['stroller'],wishes:[]}}));
  await unread(request({understanding:{mustVisitPlaces:[],companions:[],wishes:[],namedTrails:['Musterweg']}}));
  await unread(request({},{activityType:'biking'}));
  await unread(request({preferences:{desiredFeatures:['viewpoint']}}));
  assert.equal(await chooser({answer:()=>mapped(stops.slice(1))}).choose(request()),null);
  assert.equal(await chooser({failing:true}).choose(request()),null);
  // By bus there is no use in a car park.
  const parking=chooser({answer:()=>mapped([node(105,'Waldparkplatz',[30,-4000],{amenity:'parking'})])});
  assert.equal((await parking.choose(request())).name,'Waldparkplatz');
  assert.equal(await parking.choose(request({prompt:'Waldrunde bei Musterstadt mit dem Bus'})),null);
});

test('a far summit is reached from the village that makes it a normal day',async()=>{
  const c=chooser({answer:()=>mapped(villages)}),start=await c.choose(summit());
  assert.equal(start.name,'Bergdorf');
  assert.equal(start.thereAndBackMeters,14000);
  assert.equal(c.queries.length,1);
  // Of two villages the one with a railway station comes first. A nearer car park does not beat a village.
  const both=[...villages,node(204,'Bahndorf',[0,8000],{place:'village'}),node(205,'Bahndorf',[300,8000],{railway:'halt'})];
  assert.equal((await chooser({answer:()=>mapped(both)}).choose(summit())).name,'Bahndorf');
  // Measured on paths, the present start is near enough.
  assert.equal(await chooser({answer:()=>mapped(villages)}).choose(summit({anchor:at(21)})),null);
  // A stated length, an unknown sight, two sights.
  for(const asked of [summit({preferences:{desiredFeatures:[],distanceOrigin:'prompt'}}),
    summit({preferences:{desiredFeatures:[],distanceOrigin:'planner_suggestion',targetDurationMinutes:240}}),
    summit({understanding:{mustVisitPlaces:['Anderer Berg'],companions:[],wishes:[]}}),
    summit({understanding:{mustVisitPlaces:['Hoher Berg','Waldsee'],companions:[],wishes:[]}})]) {
    const quiet=chooser({answer:()=>mapped(villages)});
    assert.equal(await quiet.choose(asked),null);
    assert.deepEqual(quiet.queries,[]);
  }
});

test('the user\'s own start is kept and only gets a hint',async()=>{
  const c=chooser({answer:()=>mapped(villages)}),own=summit({clientFeatures:['hiking_providers'],prompt:'Runde ab Musterstadt über den Hohen Berg'});
  assert.equal(await c.choose(own),null);
  assert.equal((await c.closer(own)).name,'Bergdorf');
  assert.equal(await c.closer(summit()),null);
  assert.equal(await c.closer(request({clientFeatures:['hiking_providers']})),null);
});

test('a cancelled request stops, everything else is optional',async()=>{
  const stop=new AbortController();stop.abort(new Error('gone'));
  await assert.rejects(chooser().choose(request(),{signal:stop.signal}));
  assert.equal(await chooser({answer:()=>({remark:'runtime error'})}).choose(request()),null);
  assert.equal(createStartChooser({userAgent:'fixture/1.0'}),undefined);
});

test('starts are named public places with a recent map date',()=>{
  const read=elements=>readStarts(mapped(elements),now).map(p=>p.name);
  assert.deepEqual(read(stops),['Am Waldrand, Süd','Rathaus']);
  // One name for both directions, and an English name where readers know no other script.
  assert.deepEqual(read([stops[0],node(106,'Am Waldrand, Süd',[60,-4010],{highway:'bus_stop'}),node(107,'裏見の滝',[0,0],{amenity:'parking','name:en':'Urami Falls'})]),['Am Waldrand, Süd','Urami Falls']);
  assert.throws(()=>readStarts({osm3s:{timestamp_osm_base:new Date(now-9*86400000).toISOString()},elements:[]},now));
  assert.match(buildDayStartQuery(town),/around:9000,50\.000,10\.000/);
  assert.match(buildWoodQuery([[town,at(11)]]),/around:480,50\.000,10\.000,49\.964,10\.000/);
});

test('the quick comparison finds the same circuit as the full one',()=>{
  const graph=walkGraph([tile]),places=[12,13,14,15,16,17,18].map(id=>{const p={id:'osm:node:'+id,coordinate:at(id),trailJunction:true};walkGraphs.set(p,graph);return p;});
  const ask=quick=>walkingLoops({anchor:at(11),target:10000,places,forest:true,quick})[0];
  assert.ok(Math.abs(ask(true).meters-10000)<50);
  assert.equal(ask(true).wood,1);
  assert.equal(ask(true).meters,ask(false).meters);
});

const body=(extra={})=>({schemaVersion:3,parserSource:'remoteAI',prompt:'Eine Runde durch den Wald bei Musterstadt',locationName:'Musterstadt',locale:'de',anchor:town,end:null,
  intent:{activityType:'hiking',routeType:'loop',targetDistanceKm:6,difficulty:null},
  constraints:{maximumDistanceKm:null,maximumDurationMinutes:null,maximumElevationGainMeters:null,hardAvoidances:[]},clientFeatures:['hiking_providers','open_start'],...extra});
test('only hiking loops can leave the start open',()=>{
  assert.deepEqual(validateDynamicRequest(body()).clientFeatures,['hiking_providers','open_start']);
  const highlights={...body(),clientFeatures:['hiking_providers','trail_highlights']};
  assert.deepEqual(validateDynamicRequest(highlights).clientFeatures,['hiking_providers','trail_highlights']);
  assert.throws(()=>validateDynamicRequest({...highlights,intent:{...highlights.intent,activityType:'biking'}}));
  assert.throws(()=>validateDynamicRequest(body({end:at(21),intent:{activityType:'hiking',routeType:'pointToPoint',targetDistanceKm:null,difficulty:null}})),/invalid_request/);
  assert.throws(()=>validateDynamicRequest(body({intent:{activityType:'biking',routeType:'loop',targetDistanceKm:6,difficulty:null}})),/invalid_request/);
});

test('the endpoint plans from the chosen start and reports it, or adds the hint',async()=>{
  const start={id:'osm:node:101',name:'Am Waldrand, Süd',kind:'bus_stop',coordinate:at(11)};
  const plan=async starts=>{
    const used=[];let turn=0;
    const spot={latitude:at(11).latitude-0.005,longitude:at(11).longitude};
    const result=await createLLMFirstPlanningEndpoint({env:{NODE_ENV:'test',LLM_FIRST_PLANNING_ENABLED:'true',INTENT_PROVIDER_ENABLED:'true',ROUTE_PROVIDER_ENABLED:'true',DYNAMIC_RESEARCH_ENABLED:'true',
      DYNAMIC_RESEARCH_BUDGET_APPROVAL_ID:'offline-fixture-only',DYNAMIC_RESEARCH_DAILY_REQUEST_LIMIT:'2',ROUTE_GLOBAL_MAX_COST:'24',APP_ATTEST_INSTALLATION_MAX_COST:'24',
      ROUTE_GLOBAL_WINDOW_SECONDS:'86400',APP_ATTEST_INSTALLATION_WINDOW_SECONDS:'86400'},logger:{info(){}},
      authorizer:{authorize:async()=>({authorized:true,limitsConsumed:true,rateLimitKey:'offline',release:async()=>{}})},
      dynamicResearchDependencies:{starts,search:async()=>[{id:'osm:node:1',name:'Mapped hill',category:'viewpoint',coordinate:spot,source:{provider:'openstreetmap'}}],enrich:async()=>null,
        interact:async()=>{const call=[['search_places',{radiusMeters:4000,kinds:['viewpoint']}],['route_itinerary',{placeIds:['osm:node:1']}]][turn++];
          return {steps:call?[{type:'function_call',id:'c'+turn,name:call[0],arguments:call[1]}]:[]};},
        route:async({request:r})=>{used.push([r.locationName,r.anchor]);return {accepted:true,geometryProvider:'openrouteservice',statistics:{distanceMeters:6100},limitations:[]};}}})(body());
    assert.equal(result.statusCode,200,JSON.stringify(result.payload));
    return {route:result.payload.route,used:used[0]};
  };
  const moved=await plan({choose:async()=>start,closer:async()=>{throw new Error('not asked');}});
  assert.deepEqual(moved.route.start,start);
  assert.deepEqual(moved.used,[start.name,start.coordinate]);
  assert.equal(moved.route.closerStart,undefined);
  const hint=await plan({choose:async()=>null,closer:async()=>start});
  assert.deepEqual(hint.route.closerStart,start);
  assert.deepEqual(hint.used,['Musterstadt',town]);
  assert.equal((await plan(undefined)).route.start,undefined);
});
