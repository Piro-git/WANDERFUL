import test from 'node:test';
import assert from 'node:assert/strict';
import {createHash} from 'node:crypto';
import {gzipSync} from 'node:zlib';
import {createForestLookup} from '../src/dynamicResearch/forestAreas.js';
import {woodlandTiles} from '../src/dynamicResearch/woodlandTiles.js';
import {junctionArchive,placeArchive,walkArchive} from '../src/dynamicResearch/junctionArchive.js';
import {createLoopJunctionLookup} from '../src/dynamicResearch/access.js';
import {circuitShapingPlaces,junctionCircuits} from '../src/dynamicResearch/circuitRouting.js';
import {walkGraph,walkGraphs,walkingLoops} from '../src/dynamicResearch/walkingLoops.js';

const now=Date.now(),snapshot=new Date(now-30000).toISOString(),root='https://maps.example.org/junctions/';
const digest=bytes=>createHash('sha256').update(bytes).digest('hex');
const tile=(lat,lon)=>Math.floor((lat+90)*20+1e-6)*7200+Math.floor((lon+180)*20+1e-6);
function archive(schema,cells) {
  const chunks=cells.map(([,data])=>gzipSync(data)),bytes=Buffer.concat(chunks);
  return {bytes,index:{schema,snapshot,generation:digest(bytes),tiles:cells.map(([id],i)=>[id,chunks[i].length,digest(chunks[i])])}};
}
// Serve manifests, immutable binaries and an optional region catalog.
function host(files) {
  const calls=[];
  return {calls,fetchImpl:async(url,init)=>{
    const path=url.href.slice(root.length);
    calls.push(path);
    if(files[path])return Response.json(files[path].index??files[path]);
    const found=Object.entries(files).find(([name,f])=>f.bytes&&path===name.replace(/[^/]+$/,'')+f.index.generation+'.bin');
    if(!found)return new Response('missing',{status:404});
    const [a,b]=init.headers.Range.slice(6).split('-').map(Number),{bytes}=found[1];
    return new Response(bytes.subarray(a,b+1),{status:206,headers:{'Content-Range':`bytes ${a}-${b}/${bytes.length}`}});
  }};
}
// Woodland for columns below `wood`, unknown for columns from `unknown` on.
function bitmap(wood,unknown) {
  const raw=Buffer.alloc(unknown===undefined?31500:63000);
  for(let y=0;y<500;y++)for(let x=0;x<500;x++) {
    const at=y*63+(x>>3),bit=1<<(x&7);
    if(x<wood)raw[at]|=bit;
    if(unknown!==undefined&&x<unknown)raw[31500+at]|=bit;
  }
  return raw;
}
const path=(west,east)=>({points:{coordinates:[[west,50.02],[east,50.02]]}});

test('woodland tiles separate no woodland, unknown points and missing coverage',async()=>{
  const files={'woods.json':archive(3,[[tile(50,10),bitmap(250)],[tile(50,10.05),bitmap(0,250)]])};
  const {calls,fetchImpl}=host(files);
  let online=0;
  const read=createForestLookup({now:()=>now,snapshots:[woodlandTiles({base:root,fetchImpl,now:()=>now})],
    fetchImpl:async()=>{online++;return Response.json({remark:'offline'});}});
  assert.deepEqual(await read([path(10.001,10.049),path(10.03,10.07)]),[0.5,0]);
  assert.deepEqual(await read([path(10.05,10.074)],{localOnly:true}),[0]);
  // One unanswered point makes the entire comparison unknown, not treeless.
  assert.equal(await read([path(10.05,10.08)],{localOnly:true}),null);
  assert.equal(await read([path(10.09,10.13)],{localOnly:true}),null);
  assert.equal(online,0);
  assert.equal(await read([path(10.09,10.13)]),null);
  assert.equal(online,1);
  assert.equal(calls.filter(c=>c==='woods.json').length,1);
  assert.equal(calls.filter(c=>c.endsWith('.bin')).length,1);
});

test('a region catalog reads overlapping regions, tolerates one failure and stays inside its list',async()=>{
  const west=archive(3,[[tile(50,10),bitmap(500,100)]]),east=archive(3,[[tile(50,10),bitmap(200)]]);
  const cells=[140*360+190],files={
    'regions.json':{schema:1,regions:[{path:'europe/east',cells},{path:'europe/lost',cells},{path:'europe/west',cells},{path:'asia/far',cells:[5]}]},
    'europe/west/woods.json':west,'europe/east/woods.json':east};
  const {calls,fetchImpl}=host(files);
  const read=woodlandTiles({base:root+'regions.json',fetchImpl,now:()=>now});
  const keys=at=>[Array.from({length:4},()=>`50.0200,${at.toFixed(4)}`)];
  // Known to both, known to one side only.
  assert.deepEqual(await read(keys(10.005),()=>now),[1]);
  assert.deepEqual(await read(keys(10.03),()=>now),[0]);
  await assert.rejects(read(keys(20),()=>now));
  assert.ok(!calls.some(c=>c.startsWith('asia')));
  assert.equal(calls.filter(c=>c==='regions.json').length,1);
  for(const bad of ['../west','https://evil.example','/etc']) {
    const other=host({'regions.json':{schema:1,regions:[{path:bad,cells}]}});
    await assert.rejects(woodlandTiles({base:root+'regions.json',fetchImpl:other.fetchImpl})(keys(10),()=>now));
    assert.deepEqual(other.calls,['regions.json']);
  }
  assert.equal(junctionArchive({base:'http://maps.example.org/regions.json'}),undefined);
});

test('combined place names keep the older source date and one copy of a border place',async()=>{
  const element=id=>({type:'node',id,lat:50.02,lon:10.02,tags:{name:'Peak '+id}});
  const pack=ids=>archive(2,[[(140*8)*2880+190*8,JSON.stringify(ids.map(element))]]);
  const older=pack([1,2]);
  older.index.snapshot=new Date(now-86400000).toISOString();
  const cells=[140*360+190],{fetchImpl}=host({'regions.json':{schema:1,regions:[{path:'a',cells},{path:'b',cells}]},
    'a/places.json':pack([2,3]),'b/places.json':older});
  const found=await placeArchive({base:root+'regions.json',fetchImpl,now:()=>now})({anchors:[{latitude:50.02,longitude:10.02}],radius:500,assess:t=>t.elements});
  assert.deepEqual(found.elements.map(e=>e.id).sort(),[1,2,3]);
  assert.equal(found.osm3s.timestamp_osm_base,older.index.snapshot);
});

// A square of trails around the start, and a dead-end spur with tempting forks.
const anchor={latitude:50.02,longitude:10.02},E5=1e5;
const spots={1:[0,0],2:[1200,0],3:[1200,1250],4:[0,1250],5:[-900,0],6:[-1800,100],7:[-1500,-600]};
const coordinate=id=>({latitude:anchor.latitude+spots[id][1]/111195,longitude:anchor.longitude+spots[id][0]/(111195*Math.cos(anchor.latitude*Math.PI/180))});
const links=[[1,2,1250,0,9],[2,3,1250,0,9],[3,4,1250,0,9],[4,1,1250,0,9],[1,5,900,0,0],[5,6,950,0,0],[5,7,900,0,0]];
const drawn=(edges=links)=>({nodes:Object.keys(spots).map(id=>{
  const {latitude,longitude}=coordinate(id);
  return [Number(id),Math.round((longitude+180)*E5),Math.round((latitude+90)*E5)];
}),edges:edges.map(([a,b,...rest])=>[a-1,b-1,...rest])});
const turns=ids=>ids.map(id=>({id:'osm:node:'+id,coordinate:coordinate(id),trailJunction:true}));
function loops(ids,options={}) {
  const places=turns(ids),graph=walkGraph([drawn(options.edges)]);
  for(const p of places)walkGraphs.set(p,graph);
  return walkingLoops({anchor,target:5000,places,...options});
}
const names=list=>list.map(l=>l.stops.map(p=>Number(p.id.slice(9))).sort());

test('walking loops prefer a real circuit, learn from measurements and respect gentle requests',()=>{
  const best=loops([2,3,4,6,7]);
  assert.deepEqual(names(best)[0].length,2);
  assert.ok(best.every(l=>l.repeat===0&&l.meters===5000&&l.wood===1));
  assert.deepEqual(names(loops([6,7])),[]);
  assert.deepEqual(loops([2,3,4],{maximum:4500}),[]);
  // A stair replaces one side. Only a gentle request avoids it.
  const stair=links.map(l=>l[0]===3?[3,4,1250,4,9]:l);
  assert.equal(loops([2,3,4],{edges:stair}).length>0,true);
  assert.deepEqual(loops([2,3,4],{edges:stair,gentle:true}),[]);
  // A pair measured 40 % longer than drawn makes a 5 km estimate too long here.
  assert.deepEqual(loops([2,3,4],{history:[{stops:turns([2,3]),distance:7000,retrace:false}]}),[]);
  assert.deepEqual(walkingLoops({anchor,target:5000,places:turns([2,3])}),[]);
  assert.equal(walkGraph([{nodes:[[1,1,1]],edges:[[0,4,10,0,0]]}]),null);
});

test('the junction lookup attaches the network, and its failure keeps the earlier estimate',async()=>{
  const meta={version:1,timestamp:snapshot},records=[];
  for(const id of [2,3,4]) {
    const {latitude:lat,longitude:lon}=coordinate(id);
    records.push({type:'node',id,lat,lon,...meta},{type:'way',id:id*10,nodes:[id+500,id,id+600],...meta,tags:{highway:'track'}},
      {type:'way',id:id*10+1,nodes:[id,id+700],...meta,tags:{highway:'path'}});
  }
  const files={'current.json':archive(1,[[tile(50,10),JSON.stringify(records)]]),'walks.json':archive(4,[[tile(50,10),JSON.stringify(drawn())]])};
  const request={anchor,intent:{activityType:'hiking',routeType:'loop',targetDistanceKm:5},allowJunctionLoop:true,understanding:{},
    preferences:{desiredFeatures:['forest']}};
  const plan=async served=>{
    const {fetchImpl}=host(served);
    const load=createLoopJunctionLookup({userAgent:'test',now:()=>now,fetchImpl:async()=>{throw Error('offline');},
      archive:junctionArchive({base:root,fetchImpl,now:()=>now}),walks:walkArchive({base:root,fetchImpl,now:()=>now})});
    const places=circuitShapingPlaces([{access:{routingTargets:await load({anchor,targetDistanceKm:5})}}],'hiking');
    return {places,circuits:junctionCircuits(request,places)};
  };
  const full=await plan(files);
  assert.ok(walkGraphs.has(full.places[0]));
  assert.ok(full.circuits.length>0);
  assert.equal(new Set(full.circuits.map(c=>c.key)).size,full.circuits.length);
  const {['walks.json']:_,...partial}=files;
  const without=await plan(partial);
  assert.equal(without.places.length,3);
  assert.ok(!walkGraphs.has(without.places[0]));
});
