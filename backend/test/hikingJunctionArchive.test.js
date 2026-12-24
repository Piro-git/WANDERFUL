import test from 'node:test';
import assert from 'node:assert/strict';
import {createHash} from 'node:crypto';
import {gzipSync} from 'node:zlib';
import {mkdtemp,rm,writeFile} from 'node:fs/promises';
import {tmpdir} from 'node:os';
import {join} from 'node:path';
import {junctionArchive} from '../src/dynamicResearch/junctionArchive.js';
import {archivedNearbyTargets,createLoopJunctionLookup} from '../src/dynamicResearch/access.js';
import {createDynamicDependencies} from '../src/dynamicResearch/composition.js';

const anchor={latitude:45,longitude:10};
const request={anchor,targetDistanceKm:5};
const base='https://maps.example.org/trails';
const digest=bytes=>createHash('sha256').update(bytes).digest('hex');
const now=Date.now();
const timestamp=new Date(now-30000).toISOString();
const metadata={timestamp,version:2};
const tile=(lat,lon)=>(Math.floor(lat*20)+1800)*7200+Math.floor(lon*20)+3600;
const fork=(id,lat,lon)=>[
  {type:'node',id,lat,lon,...metadata},
  {type:'way',id:id*10,nodes:[id+500,id,id+600],...metadata,tags:{highway:'track'}},
  {type:'way',id:id*10+1,nodes:[id,id+700],...metadata,tags:{highway:'path'}}
];
const east=fork(1,45.011,10.002),west=fork(2,45.006,9.987);
function pack(groups=[west,east,fork(3,60,55)]) {
  const tiles=[],chunks=[];
  for(const records of groups) {
    const {lat,lon}=records[0];
    const chunk=gzipSync(JSON.stringify(records));
    tiles.push([tile(lat,lon),chunk.length,digest(chunk)]);
    chunks.push(chunk);
  }
  const bytes=Buffer.concat(chunks);
  return {bytes,index:{schema:1,snapshot:timestamp,generation:digest(bytes),tiles}};
}
function host({index,bytes},modify=null) {
  const calls=[];
  const fetchImpl=async(url,init)=>{
    calls.push({url:url.href,init});
    if(url.href===base+'/current.json')return Response.json(index);
    const [a,b]=init.headers.Range.slice(6).split('-').map(Number);
    const body=bytes.subarray(a,b+1);
    const options={status:206,headers:{'Content-Range':'bytes '+a+'-'+b+'/'+bytes.length}};
    return modify?modify(body,options):new Response(body,options);
  };
  return {calls,fetchImpl};
}
function reader(archive,fallback=[],snapshot) {
  return createLoopJunctionLookup({userAgent:'test',now:()=>now,archive,snapshot,
    fetchImpl:async()=>{fallback.push('public');return Response.json({osm3s:{timestamp_osm_base:timestamp},elements:[]});}});
}
const remote=(server,clock=()=>now)=>junctionArchive({base,now:clock,fetchImpl:server.fetchImpl});

test('interactive composition reads only the two adjoining tiles and reuses public data across plans',async()=>{
  const data=pack(),server=host(data);
  const env={AI_PROVIDER:'google',GOOGLE_MODEL:'gemini-3.8-flash',GOOGLE_API_KEY:'offline-fixture',
    DYNAMIC_RESEARCH_USER_AGENT:'Offline fixture',DYNAMIC_HIKING_JUNCTIONS_ARCHIVE:base};
  const deps=()=>createDynamicDependencies({env,fetchImpl:server.fetchImpl,provider:{route:async()=>{}}});
  for(let i=0;i<2;i++) {
    const result=await deps().loopJunctions(request);
    assert.deepEqual(result.map(t=>t.osmId),['osm:node:2','osm:node:1']);
    assert.ok(result.every(t=>t.trailJunction&&t.evidence.length===3));
  }
  assert.equal(server.calls.length,2);
  const {url,init}=server.calls[1];
  assert.equal(url,base+'/'+data.index.generation+'.bin');
  assert.equal(init.headers.Range,'bytes=0-'+(data.index.tiles[0][1]+data.index.tiles[1][1]-1));
  assert.equal(init.body,undefined);
  assert.equal(init.credentials,'omit');
  assert.equal(init.redirect,'error');
  assert.deepEqual(Object.keys(init.headers),['Accept-Encoding','Range']);
});

test('date-line neighbors are included without a request for the entire world',async()=>{
  const server=host(pack([fork(1,45.009,-179.995),fork(2,45.006,179.987)]));
  const result=await reader(remote(server))({anchor:{latitude:45,longitude:179.999},targetDistanceKm:5});
  assert.equal(result.length,2);
});

test('an incomplete or unusable region cannot suppress the previous snapshot and Overpass fallback',async()=>{
  const fallback=[];
  let reads=0;
  const snapshot=async()=>{reads++;return {osm3s:{timestamp_osm_base:timestamp},elements:[...west,...east]};};
  const load=reader(remote(host(pack([west]))),fallback,snapshot);
  assert.equal((await load(request)).length,2);
  assert.equal(reads,1);
  assert.deepEqual(fallback,[]);
  await load(request,{usable:()=>false});
  assert.deepEqual(fallback,['public']);
  const server=host(pack());
  await reader(remote(server),fallback)({anchor:{latitude:-35,longitude:15},targetDistanceKm:5});
  assert.equal(server.calls.length,1);
  assert.equal(fallback.length,2);
});

test('invalid, expired, future or unsorted manifests cannot trigger archive reads',async()=>{
  for(const change of [{schema:2},{generation:'../other'},{snapshot:'invalid'},
    {snapshot:new Date(now-8*86400000).toISOString()},{snapshot:new Date(now+600000).toISOString()},
    {tiles:pack().index.tiles.reverse()}]) {
    const data=pack(),fallback=[];
    Object.assign(data.index,change);
    const server=host(data);
    assert.deepEqual(await reader(remote(server),fallback)(request),[]);
    assert.equal(server.calls.length,1);
    assert.equal(fallback.length,1);
  }
  for(const value of ['relative/file','http://maps.example.org','https://user@maps.example.org','https://maps.example.org/?p=1'])
    assert.equal(junctionArchive({base:value}),undefined);
});

test('wrong ranges, short reads, a full object response or tampered chunks discard the lookup',async()=>{
  for(const modify of [(body)=>new Response(body),(body)=>new Response(body,{status:206}),
    (body,opts)=>new Response(body.subarray(0,body.length-1),opts),
    (body,opts)=>new Response(Buffer.alloc(body.length),opts),
    (body,opts)=>new Response(Buffer.alloc(body.length+1),opts)]) {
    const server=host(pack(),modify),fallback=[];
    await reader(remote(server),fallback)(request);
    assert.equal(fallback.length,1);
    assert.equal(server.calls.length,2);
  }
});

test('a later generation cannot reuse changed tile data and restrictions survive cache hits',async()=>{
  let at=now;
  const first=host(pack());
  const restricted=structuredClone(west);
  restricted[2].tags.access='private';
  const next=pack([restricted,east,fork(3,60,55)]);
  const second=host(next);
  const changing={fetchImpl:async(...args)=>(at===now?first:second).fetchImpl(...args)};
  const fallback=[];
  const cached=reader(remote(changing,()=>at),fallback);
  assert.equal((await cached(request)).length,2);
  at+=301000;
  assert.deepEqual(await cached(request),[]);
  assert.equal(second.calls.length,2);
  assert.equal(fallback.length,1);
  at+=8*86400000;
  assert.deepEqual(await cached(request),[]);
  assert.equal(fallback.length,2);
});

test('a local archive validates complete ranges and falls through on a missing or truncated file',async t=>{
  const dir=await mkdtemp(join(tmpdir(),'trail-data-'));
  t.after(()=>rm(dir,{recursive:true,force:true}));
  const {index,bytes}=pack(),fallback=[];
  const load=reader(junctionArchive({base:dir}),fallback);
  await writeFile(join(dir,'current.json'),JSON.stringify(index));
  assert.deepEqual(await load(request),[]);
  await writeFile(join(dir,index.generation+'.bin'),bytes.subarray(0,10));
  assert.deepEqual(await load(request),[]);
  await writeFile(join(dir,index.generation+'.bin'),bytes);
  assert.equal((await load(request)).length,2);
  assert.equal(fallback.length,2);
});

test('cancellation during the index read never starts a public request',async()=>{
  const controller=new AbortController(),fallback=[];
  const load=reader(remote({fetchImpl:async()=>{controller.abort();throw Error('offline');}}),fallback);
  await assert.rejects(load(request,{signal:controller.signal}),{name:'AbortError'});
  assert.equal(fallback.length,0);
});

test('a failed index refresh retains fresh cached tiles but cannot extend their source age',async()=>{
  let at=now;
  const server=host(pack()),fallback=[];
  const fetchImpl=(...args)=>at===now?server.fetchImpl(...args):Promise.reject(Error('offline'));
  const load=reader(remote({fetchImpl},()=>at),fallback);
  assert.equal((await load(request)).length,2);
  at+=301000;
  assert.equal((await load(request)).length,2);
  assert.equal(fallback.length,0);
  at+=8*86400000;
  assert.equal((await load(request)).length,0);
  assert.equal(fallback.length,1);
});

test('rejects a compressed tile that exceeds the decompression limit',async()=>{
  const data=pack([[...west,...east,{text:'a'.repeat(2*1024*1024)}]]);
  const fallback=[];
  await reader(remote(host(data)),fallback)(request);
  assert.equal(fallback.length,1);
});

test('an isolated mandatory peak keeps its identity and unknown access when the public source is down',async()=>{
  const {planDynamicResearch}=await import('../src/dynamicResearch/planner.js');
  const {createDynamicCircuitRouter}=await import('../src/dynamicResearch/circuitRouting.js');
  const {archivedNearbyTargets}=await import('../src/dynamicResearch/access.js');
  const peak={id:'osm:node:87',name:'Summit',coordinate:{latitude:45.011,longitude:10.008},
    category:'peak',source:{provider:'openstreetmap',url:'https://www.openstreetmap.org/node/87'}};
  const server=host(pack());
  const routed=[];
  const route=async({places})=>{
    routed.push(places.map(p=>p.id));
    return {accepted:true,path:{points:{coordinates:[anchor,...places.map(p=>p.coordinate),anchor].map(p=>[p.longitude,p.latitude])}},
      statistics:{distanceMeters:5000},stopVisits:places.map(p=>({placeId:p.id,targetReached:true})),limitations:[]};
  };
  const result=await planDynamicResearch({prompt:'Loop via the summit',anchor,allowJunctionLoop:true,
    intent:{routeType:'loop',activityType:'hiking',targetDistanceKm:5},
    understanding:{mustVisitPlaces:[],companions:[],wishes:[],wishKinds:['peak']}},
    {route,routeCandidates:createDynamicCircuitRouter({route}),search:async()=>[peak],
      access:async()=>{throw Error('offline');},archivedNearby:archivedNearbyTargets(remote(server)),
      interact:async()=>({steps:[{type:'function_call',name:'route_itinerary',id:'r',arguments:{placeIds:[peak.id],requiredPlaceIds:[peak.id]}}]})});
  assert.ok(routed[0].includes(peak.id)&&routed[0].includes('osm:node:1'));
  assert.equal(result.places.length,1);
  assert.equal(result.places[0].id,peak.id);
  assert.equal(result.places[0].access.state,'unknown');
  assert.equal(result.places[0].access.routingTargets,undefined);
  assert.equal(result.junctionLoop,undefined);
  assert.equal(result.counts.accessChecks,2);
});

test('corridors join complete trail ways across tiles only through usable OSM nodes',async()=>{
  for(const mode of ['shared','private','barrier','separate','street']) {
    const link={type:'way',id:555,nodes:[2,800,1],...metadata,tags:{highway:'track'}};
    if(mode==='private')link.tags.foot='no';
    if(mode==='street')link.tags.highway='residential';
    if(mode==='separate')link.nodes=[2,800,888];
    const end=mode==='barrier'?{...east[0],tags:{barrier:'fence'}}:east[0];
    const server=host(pack([[...west,link],[end,...east.slice(1),link]]));
    const lookup=archivedNearbyTargets(remote(server));
    const {network}=await lookup([{coordinate:anchor}],{corridor:true});
    const edges=network.get('osm:node:2').edges;
    assert.equal(edges.has('osm:node:1'),mode==='shared',mode);
    if(mode==='shared')assert.equal(network.get('osm:node:1').edges.get('osm:node:2'),edges.get('osm:node:1'));
  }
});

test('corridor search can follow a change of way but rejects a chain across the street axis',async()=>{
  const {connectionCosts}=await import('../src/dynamicResearch/trailNetwork.js');
  const join={type:'node',id:900,lat:45.008,lon:10.001,...metadata};
  const link=(id,nodes)=>({type:'way',id,nodes,...metadata,tags:{highway:'path'}});
  const first=link(555,[2,900]),second=link(556,[900,1]);
  const server=host(pack([[...west,first],[...east,join,first,second]]));
  const {network}=await archivedNearbyTargets(remote(server))([{coordinate:anchor}],{corridor:true});
  const project=c=>({along:(c.longitude-10)*78000,offset:200});
  const costs=connectionCosts(network,'osm:node:2',project);
  assert.ok(costs.get('osm:node:1')>1000);
  const crossing=connectionCosts(network,'osm:node:2',c=>c.latitude===join.lat?{along:78,offset:-100}:project(c));
  assert.equal(crossing.has('osm:node:1'),false);
});

import {mappedHikingStart} from '../src/dynamicResearch/hikingStarts.js';

test('optional hiking start requires a named local stop near a mapped path fork',async()=>{
  const intent={activityType:'hiking',routeType:'loop',regionQuery:'Example',desiredFeatures:['forest'],
    startSuggestion:{startLocationQuery:'Woods, Example'}};
  const env={GEOAPIFY_API_KEY:'fixture',DYNAMIC_HIKING_JUNCTIONS_ARCHIVE:base};
  const target={name:'Woods',city:'Example',lat:45.008,lon:10.002,result_type:'street',rank:{confidence:0.9}};
  const stop={name:'Oak Gate',city:'Example',lat:45.008,lon:10.002,datasource:{raw:{highway:'bus_stop'}}};
  const server=host(pack([east]));
  let queries=0;
  let locations=[target],stops=[stop];
  const fetchImpl=async(url,init)=>{
    if(url.href.startsWith(base))return server.fetchImpl(url,init);
    queries++;
    return Response.json({features:(init.method==='GET'?locations:stops).map(properties=>({properties}))});
  };
  for(const patch of [{startLocationQuery:'My home'},{desiredFeatures:[]},{durationDays:3}])
    assert.equal(await mappedHikingStart({...intent,...patch},env,{fetchImpl}),null);
  assert.equal(queries,0);
  const result=await mappedHikingStart(intent,env,{fetchImpl});
  assert.equal(result?.startSuggestion.startLocationQuery,'Oak Gate, Example');
  assert.equal(queries,2);
  assert.ok(server.calls.every(c=>!JSON.stringify(c).includes('fixture')));
  for(const patch of [{city:'Elsewhere'},{lat:45.001},{datasource:{raw:{highway:'bus_stop',access:'private'}}}]) {
    stops=[{...stop,...patch}];
    assert.equal(await mappedHikingStart(intent,env,{fetchImpl}),null);
  }
  stops=[stop];
  locations=[target,{...target,lat:45.03}];
  assert.equal(await mappedHikingStart(intent,env,{fetchImpl}),null);
  assert.equal(await mappedHikingStart(intent,env,{fetchImpl:async()=>{throw new Error('offline');}}),null);
});

test('short archive links can close a loop via an interior bridge node without creating stops',async()=>{
  const {loopRanks,connectedTurns}=await import('../src/dynamicResearch/loopTopology.js');
  const {circuitShapingPlaces}=await import('../src/dynamicResearch/circuitRouting.js');
  const node=(id,lat,lon)=>({type:'node',id,lat,lon,...metadata});
  const way=(id,nodes,highway,connectorOffsets,extra={})=>({type:'way',id,nodes,...metadata,
    tags:{highway,...extra},connectorOffsets});
  const read=async(extra={},length=40)=>{
    const elements=[...fork(1,45,10),...fork(2,45.011,10),...fork(3,45.005,10.014),
      node(4,45.0002,10.0002),node(5,45.0001,10.0001),
      way(90,[1,2],'path'),way(91,[2,3],'path'),way(92,[3,4],'path'),
      way(93,[4,5,700],'footway',[0,length,length+1]),way(94,[5,1],'steps',[0,20],extra)];
    const archive=async({assess})=>assess({osm3s:{timestamp_osm_base:timestamp},elements},now);
    const routingTargets=await reader(archive)(request);
    assert.deepEqual(routingTargets.map(t=>t.osmId),['osm:node:1','osm:node:2','osm:node:3']);
    assert.ok(routingTargets.every(t=>t.evidence.every(e=>!e.id.endsWith(':93')&&!e.id.endsWith(':94'))));
    const turns=circuitShapingPlaces([{access:{routingTargets}}],'hiking');
    const pair={stops:turns.filter(p=>p.id!=='osm:node:1')};
    const before=connectedTurns(anchor,turns);
    const rank=loopRanks(anchor,turns,[pair],5000,true).get(pair);
    assert.deepEqual(connectedTurns(anchor,turns),before);
    assert.ok(!(loopRanks(anchor,turns,[pair],5000).get(pair)>0));
    return rank;
  };
  assert.ok(await read()>0);
  for(const tags of [{access:'private'},{barrier:'gate'},{'foot:conditional':'yes @ (summer)'},{footway:'crossing'}])
    assert.ok(!(await read(tags)>0));
  assert.ok(!(await read({},121)>0));
});
