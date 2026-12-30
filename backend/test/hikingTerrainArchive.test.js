import test from 'node:test';
import assert from 'node:assert/strict';
import {createHash} from 'node:crypto';
import {gzipSync} from 'node:zlib';
import {createForestLookup,createSurroundingsLookup,longestStretches} from '../src/dynamicResearch/forestAreas.js';
import {watersideTiles,woodlandTiles} from '../src/dynamicResearch/woodlandTiles.js';
import {createLoopSights} from '../src/dynamicResearch/loopSights.js';
import {junctionArchive,placeArchive,walkArchive} from '../src/dynamicResearch/junctionArchive.js';
import {createLoopJunctionLookup} from '../src/dynamicResearch/access.js';
import {allowsJunctionLoop,circuitShapingPlaces,createDynamicCircuitRouter,junctionCircuits,loopWish} from '../src/dynamicResearch/circuitRouting.js';
import {joinNetwork,markSights,plausibleLoop,walkGraph,walkGraphs,walkingLoops} from '../src/dynamicResearch/walkingLoops.js';
import {automaticSacLimit,highestSac,ratedSections,withMappedDifficulty} from '../src/dynamicResearch/pathDifficulty.js';
import {betterForestLoop} from '../src/dynamicResearch/hikingQuality.js';
import {distanceMeters} from '../src/dynamicResearch/places.js';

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

test('a measured route tells its shares in the woods and by the water, each only when known',async()=>{
  // Woods up to 10.025, water from 10 to 10.01, nothing known about water behind 10.04.
  const files={'woods.json':archive(3,[[tile(50,10),bitmap(250)]]),'water.json':archive(7,[[tile(50,10),bitmap(100,400)]])};
  const {fetchImpl}=host(files),options={base:root,fetchImpl,now:()=>now};
  const read=createSurroundingsLookup({woods:woodlandTiles(options),water:watersideTiles(options),now:()=>now});
  const {forest,water}=await read(path(10,10.0399));
  assert.ok(Math.abs(forest-0.627)<0.02&&Math.abs(water-0.251)<0.02,`${forest} ${water}`);
  const beyond=await read(path(10.001,10.049));
  assert.ok(beyond.forest>0.4);
  assert.equal(beyond.water,null);
  assert.deepEqual(await read(path(10.06,10.08)),{forest:null,water:null,stretches:[]});
  assert.equal(await read({points:{coordinates:[]}}),null);
  assert.equal(createSurroundingsLookup({}),undefined);
  const {stretches}=await read(path(10,10.0399));
  assert.deepEqual(stretches.map(s=>s.kind).sort(),['forest','water']);
  assert.ok(stretches.every(s=>s.toMeters-s.fromMeters>=400&&s.fromMeters>=0));
});

test('stretches close short gaps, leave out short ones and keep the longest three in walking order',()=>{
  const marks=text=>[...text].map(c=>c==='#');
  // One mark every 50 m.
  const at=text=>longestStretches(marks(text),text.length*50).map(s=>[s.fromMeters,s.toMeters]);
  assert.deepEqual(at('..########...########....####....'),[[100,1050]]);
  assert.deepEqual(at('########....#######....########'),[[0,400],[1150,1550]]);
  assert.deepEqual(at('#########....########....##########....###########'),[[0,450],[1250,1750],[1950,2500]]);
  assert.deepEqual(at('........'),[]);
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
const level=list=>list.map(([a,b,meters,kind,wood,out=meters,back=meters])=>[a,b,meters,kind,wood,out,back]);
const links=level([[1,2,1250,0,9],[2,3,1250,0,9],[3,4,1250,0,9],[4,1,1250,0,9],[1,5,900,0,0],[5,6,950,0,0],[5,7,900,0,0]]);
const drawn=(edges=links)=>({nodes:Object.keys(spots).map(id=>{
  const {latitude,longitude}=coordinate(id);
  return [Number(id),Math.round((longitude+180)*E5),Math.round((latitude+90)*E5)];
}),edges:edges.map(([a,b,...rest])=>[a-1,b-1,...rest])});
// The binary columns the builder writes for one tile.
function packed({nodes,edges}) {
  const head=Buffer.alloc(8),column=(rows,at,size,write)=>{
    const out=Buffer.alloc(rows.length*size);
    rows.forEach((row,i)=>out[write](at(row),i*size));
    return out;
  };
  head.writeUInt32LE(nodes.length);head.writeUInt32LE(edges.length,4);
  return Buffer.concat([head,column(nodes,n=>n[0],8,'writeDoubleLE'),column(nodes,n=>n[1],4,'writeUInt32LE'),column(nodes,n=>n[2],4,'writeUInt32LE'),
    column(edges,e=>e[0],4,'writeUInt32LE'),column(edges,e=>e[1],4,'writeUInt32LE'),column(edges,e=>e[2],2,'writeUInt16LE'),
    column(edges,e=>e[3]*10+e[4],1,'writeUInt8'),column(edges,e=>e[5],2,'writeUInt16LE'),column(edges,e=>e[6],2,'writeUInt16LE'),
    ...[7,8].filter(k=>edges[0]?.length>k).map(k=>column(edges,e=>e[k],1,'writeUInt8'))]);
}
const turns=ids=>ids.map(id=>({id:'osm:node:'+id,coordinate:coordinate(id),trailJunction:true}));
function loops(ids,options={}) {
  const places=turns(ids),graph=walkGraph([drawn(options.edges)]);
  for(const p of places)walkGraphs.set(p,graph);
  return walkingLoops({anchor,target:5000,places,...options});
}
test('the walking reader restores the packed columns and refuses a cut tile',async()=>{
  const whole=drawn(onGround({2:9})),serve=(raw,schema=5)=>walkArchive({base:root,now:()=>now,fetchImpl:host({'walks.json':archive(schema,[[tile(50,10),raw]])}).fetchImpl})({anchors:[anchor],radius:300});
  assert.deepEqual(await serve(packed(whole)),[whole]);
  // The newer format adds the share beside water.
  const wet={...whole,edges:whole.edges.map((e,i)=>[...e,i])};
  assert.deepEqual(await serve(packed(wet),6),[wet]);
  assert.deepEqual(walkGraph([wet]).edges.map(e=>Math.round(e.water*9)),[0,1,2,3,4,5,6]);
  assert.ok(walkGraph([whole]).edges.every(e=>e.water===0));
  // Then the share beside a road with traffic. Older tiles know only the roads themselves.
  const loud={...wet,edges:wet.edges.map((e,i)=>[...e,9-i])};
  assert.deepEqual(await serve(packed(loud),8),[loud]);
  assert.deepEqual(walkGraph([loud]).edges.map(e=>Math.round(e.traffic*9)),[9,8,7,6,5,4,3]);
  assert.deepEqual(walkGraph([{...whole,edges:[[0,1,900,3,0,900,900],[1,2,900,0,0,900,900]]}]).edges.map(e=>e.traffic),[1,0]);
  await assert.rejects(serve(packed(whole),4));
  await assert.rejects(serve(packed(whole).subarray(0,-1)));
});
const names=list=>list.map(l=>l.stops.map(p=>Number(p.id.slice(9))).sort());

test('walking loops prefer a real circuit, learn from measurements and respect gentle requests',()=>{
  const best=loops([2,3,4,6,7]);
  assert.deepEqual(names(best)[0].length,2);
  assert.ok(best.every(l=>l.repeat===0&&l.meters===5000&&l.wood===1));
  assert.deepEqual(names(loops([6,7])),[]);
  assert.deepEqual(loops([2,3,4],{maximum:4500}),[]);
  // A stair replaces one side. Only a gentle request avoids it.
  const stair=links.map(l=>l[0]===3?[3,4,1250,4,9,1292,1292]:l);
  assert.equal(loops([2,3,4],{edges:stair}).length>0,true);
  assert.deepEqual(loops([2,3,4],{edges:stair,gentle:true}),[]);
  // A pair measured 40 % longer than drawn makes a 5 km estimate too long here.
  assert.deepEqual(loops([2,3,4],{history:[{stops:turns([2,3]),distance:7000,retrace:false}]}),[]);
  assert.deepEqual(walkingLoops({anchor,target:5000,places:turns([2,3])}),[]);
  assert.equal(walkGraph([{nodes:[[1,1,1]],edges:[[0,4,10,0,0,10,10]]}]),null);
  // The earlier format had no costs. It must not be read as level ground.
  assert.equal(walkGraph([{nodes:[[1,1,1],[2,2,2]],edges:[[0,1,10,0,0]]}]),null);
});

test('walking loops foresee a detour around a climb and leave out rated paths',()=>{
  // The direct way from 3 to 4 is so steep that the router walks back over 2 and 1.
  const steep=links.map(l=>l[0]===3?[3,4,1250,0,9,8000,1250]:l);
  const list=loops([3,4],{edges:steep});
  assert.deepEqual(list.map(l=>l.stops.map(p=>p.id.slice(9))),[['4','3']]);
  assert.equal(list[0].repeat,0);
  const rated=kind=>links.map(l=>l[0]===3?[3,4,1250,kind,9,1300,1300]:l);
  assert.equal(loops([2,3,4],{edges:rated(5)}).length>0,true);
  assert.deepEqual(loops([2,3,4],{edges:rated(5),maximumSac:1}),[]);
  assert.deepEqual(loops([2,3,4],{edges:rated(6)}),[]);
  assert.equal(loops([2,3,4],{edges:rated(6),maximumSac:3}).length>0,true);
});

test('a planned loop offers points on its own straight ways and junctions between bent ones',()=>{
  const [best]=loops([2,3,4]);
  const route=[anchor,...best.stops.map(p=>p.coordinate),anchor],pins=best.pins();
  assert.equal(pins.length,3);
  assert.ok(pins.flat().length>=2);
  // The square has one connection per side, so each pin is the middle of a side.
  const metres=p=>[(p.longitude-anchor.longitude)*111195*Math.cos(anchor.latitude*Math.PI/180),(p.latitude-anchor.latitude)*111195];
  for(const [x,y] of pins.flat().map(metres))assert.ok([[600,0],[1200,625],[600,1250],[0,625]].some(([u,v])=>Math.hypot(x-u,y-v)<3),`${x} ${y}`);
  assert.equal(route.length,pins.length+1);
  // The same sides 150 m longer than the straight line could run anywhere.
  const bent=links.map(([a,b,m,...rest])=>[a,b,m+150,...rest]);
  // Only the junction between two such ways is certain to lie on the plan.
  const [wide]=loops([2,3,4],{edges:bent,target:5600}),on=wide.pins();
  const corners=[2,3,4].map(coordinate).filter(c=>!wide.stops.some(p=>p.coordinate.latitude===c.latitude&&p.coordinate.longitude===c.longitude));
  assert.equal(on.flat().length,1);
  assert.ok(corners.some(c=>Math.hypot(...metres(c).map((v,i)=>v-metres(on.flat()[0])[i]))<3));
});

test('a dense city network still gets loops from fewer turns, and never more than 21 points',()=>{
  // 110 x 110 streets, 100 m apart. All 96 turns would need twice the budget.
  const size=110,middle=size/2,node=(x,y)=>y*size+x,east=1/(111195*Math.cos(anchor.latitude*Math.PI/180));
  const at=(x,y)=>({latitude:anchor.latitude+(y-middle)*100/111195,longitude:anchor.longitude+(x-middle)*100*east});
  const nodes=[],edges=[];
  for(let y=0;y<size;y++)for(let x=0;x<size;x++) {
    const p=at(x,y);
    nodes.push([node(x,y)+1,Math.round((p.longitude+180)*E5),Math.round((p.latitude+90)*E5)]);
    if(x+1<size)edges.push([node(x,y),node(x+1,y),100,0,5,100,100]);
    if(y+1<size)edges.push([node(x,y),node(x,y+1),100,0,5,100,100]);
  }
  const graph=walkGraph([{nodes,edges}]),places=[];
  for(let y=5;y<size;y+=4)for(let x=5;x<size;x+=4)places.push({id:'osm:node:'+(node(x,y)+1),coordinate:at(x,y),trailJunction:true});
  for(const p of places)walkGraphs.set(p,graph);
  const found=walkingLoops({anchor,target:14000,places});
  assert.ok(found.length>0);
  for(const loop of found) {
    const pins=loop.pins().flat();
    assert.ok(pins.length>=15&&pins.length<=21,String(pins.length));
    assert.ok(Math.abs(loop.meters-14000)<=2800);
  }
});

// Two circuits of 5 km: 2, 3 and 4 in the east, 6 and 7 in the west.
const pair=(east,west)=>[...[[1,2],[2,3],[3,4],[4,1]].map(([a,b])=>[a,b,1250,...east]),...[[1,6,1900],[6,7,1200],[7,1,1900]].map(l=>[...l,...west])]
  .map(([a,b,m,kind,wood,water=0])=>[a,b,m,kind,wood,m,m,water]);
const side=(edges,options)=>names(loops([2,3,4,6,7],{edges,...options}))[0][0]<5?'east':'west';

test('woods and the water lead a loop out of town, and a wish decides between them',()=>{
  const TRAIL=0,PAVED=1,STREET=2;
  // Without any wish: green ways before pavements and streets.
  assert.equal(side(pair([PAVED,0],[TRAIL,9])),'west');
  assert.equal(side(pair([STREET,0],[TRAIL,0])),'west');
  // A river counts like the woods.
  assert.equal(side(pair([TRAIL,0],[TRAIL,0,9])),'west');
  assert.equal(side(pair([PAVED,0],[PAVED,0,9])),'west');
  const both=pair([TRAIL,9,0],[TRAIL,0,9]);
  assert.equal(side(both,{wish:{water:true}}),'west');
  assert.equal(side(both,{wish:{forest:true}}),'east');
  // A habit from the profile chooses between equals, but does not lead into town.
  assert.equal(side(both,{wish:{water:true,habit:true}}),'west');
  assert.equal(side(pair([TRAIL,9,0],[STREET,0,9]),{wish:{water:true,habit:true}}),'east');
});

test('the planned way leaves the street where a green way is a little longer',()=>{
  // From 1 to 2 along a street, or 300 m longer through the woods.
  const edges=[[1,2,1250,2,0],[1,2,1550,0,9],[2,3,1250,0,9],[3,4,1250,0,9],[4,1,1250,0,9]].map(([a,b,m,...way])=>[a,b,m,...way,m,m]);
  const [green]=loops([2,3,4],{edges,target:5300}),[short]=loops([2,3,4],{edges,target:5300,detour:0});
  assert.equal(green.street,0);
  assert.ok(short.street>0.2);
  assert.ok(Math.abs(green.meters-5300)<1);
});

test('a path beside a road with traffic is no better than the road, and a closed road is quiet',()=>{
  const TRAIL=0,STREET=2,ROAD=3,beside=(list,east,west)=>list.map((e,i)=>[...e,i<4?east:west]);
  const equal=pair([TRAIL,9],[TRAIL,9]);
  assert.equal(side(beside(equal,9,0)),'west');
  assert.equal(side(beside(equal,0,9)),'east');
  // Even a quiet street in the open is nicer than a wooded path along a main road.
  assert.equal(side(beside(pair([TRAIL,9],[STREET,0]),9,0)),'west');
  assert.equal(side(beside(pair([ROAD,9],[TRAIL,0]),0,9)),'east');
  // From 1 to 2 beside the road, or 500 m longer away from it.
  const edges=[[1,2,1250,0,9,9],[1,2,1750,0,9,0],[2,3,1250,0,9,0],[3,4,1250,0,9,0],[4,1,1250,0,9,0]].map(([a,b,m,kind,wood,loud])=>[a,b,m,kind,wood,m,m,0,loud]);
  assert.equal(loops([2,3,4],{edges,target:5500})[0].traffic,0);
});

test('a loop that would come back the same way gets another way back, held by pins',()=>{
  // The way home over 2 is 300 m shorter than the one over 4.
  const edges=level([[1,2,1250,0,9],[2,3,1250,0,9],[3,4,1500,0,9],[4,1,1300,0,9]]);
  const [loop]=loops([2,3],{edges,target:5300});
  assert.equal(loop.repeat,0);
  assert.equal(loop.meters,5300);
  assert.equal(loop.legs().flat().length,4);
  const near=(p,id)=>distanceMeters(p,coordinate(id))<700;
  assert.ok(loop.pins().flat().some(p=>near(p,4)));
  // Without another way there is no loop.
  assert.deepEqual(loops([2,3],{edges:edges.slice(0,2),target:5000}),[]);
});

test('sights beside the way decide between equal loops and never against the woods',()=>{
  const at=(id,kind)=>({kind,...coordinate(id)}),TRAIL=0,STREET=2;
  const chosen=(edges,sights,wish={})=>{
    const places=turns([2,3,4,6,7]),graph=walkGraph([drawn(edges)]);
    markSights(graph,sights);
    for(const p of places)walkGraphs.set(p,graph);
    return names(walkingLoops({anchor,target:5000,places,wish}))[0][0]<5?'east':'west';
  };
  const equal=pair([TRAIL,5],[TRAIL,5]);
  assert.equal(chosen(equal,[at(7,'viewpoint')]),'west');
  assert.equal(chosen(equal,[at(3,'viewpoint')]),'east');
  assert.equal(chosen(equal,[at(7,'viewpoint'),at(3,'castle'),at(2,'rock')],{kinds:['viewpoint'],habit:true}),'west');
  assert.equal(chosen(pair([TRAIL,9],[STREET,0]),[at(7,'viewpoint'),at(6,'viewpoint')],{kinds:['viewpoint'],habit:true}),'east');
});

test('named sights come from the published places, without closed or unnamed ones',async()=>{
  const place=(id,tags)=>({type:'node',id,lat:50.02,lon:10.02,tags});
  const cell=(140*8)*2880+190*8,{fetchImpl}=host({'places.json':archive(2,[[cell,JSON.stringify([place(1,{name:'Blick',tourism:'viewpoint'}),
    place(2,{tourism:'viewpoint'}),place(3,{name:'Zu',natural:'peak',access:'private'}),place(4,{name:'Café',amenity:'cafe'}),
    {type:'way',id:5,center:{lat:50.021,lon:10.02},tags:{name:'Burg',historic:'ruins'}}])]])});
  const read=createLoopSights({base:root,fetchImpl,now:()=>now});
  assert.deepEqual((await read({anchor,radius:500})).map(s=>s.kind),['viewpoint','castle']);
  assert.equal(createLoopSights({}),undefined);
});

test('a start beside a path that leads nowhere joins the network behind it',()=>{
  const nodes=[...drawn().nodes],[id,x,y]=nodes[0];
  nodes.push([98,x+20,y+20],[99,x+60,y+20]);
  const graph=walkGraph([{nodes,edges:[...drawn().edges,[7,8,30,0,0,30,30]]}]);
  const joined=joinNetwork(graph,{latitude:anchor.latitude+20/E5,longitude:anchor.longitude+30/E5});
  assert.ok(joined.every(([node])=>node<7));
});

test('what someone usually likes shapes a loop without forcing a stop into it',()=>{
  const wishes=(preferences,understanding={})=>({anchor,intent:{activityType:'hiking',routeType:'loop',targetDistanceKm:5},allowJunctionLoop:true,
    understanding,preferences:{avoidFeatures:[],...preferences}});
  const habit=wishes({desiredFeatures:['viewpoint','water'],preferenceOrigin:'saved_profile'});
  assert.equal(allowsJunctionLoop(habit),true);
  assert.equal(allowsJunctionLoop(wishes({desiredFeatures:['viewpoint'],preferenceOrigin:'prompt'})),false);
  assert.equal(allowsJunctionLoop({...habit,understanding:{wishKinds:['lake']}}),false);
  assert.deepEqual(loopWish(habit),{forest:false,water:true,habit:true,kinds:['viewpoint']});
  assert.deepEqual(loopWish(wishes({desiredFeatures:['forest'],preferenceOrigin:'saved_profile'},{wishes:['Wasser']})),{forest:true,water:true,habit:false,kinds:[]});
  // A wish for water needs a loop that keeps to it. A habit does not.
  const circuits=(edges,request)=>{
    const places=turns([2,3,4]),graph=walkGraph([drawn(edges)]);
    for(const p of places)walkGraphs.set(p,graph);
    return junctionCircuits(request,places).length;
  };
  const wet=pair([0,5,9],[0,5]),dry=pair([0,5],[0,5]),wish=wishes({desiredFeatures:['water'],preferenceOrigin:'prompt'});
  assert.deepEqual([circuits(wet,wish)>0,circuits(dry,wish),circuits(dry,habit)>0],[true,0,true]);
});

test('a start between two junctions joins its way and counts that part of it',()=>{
  const middle={...anchor,longitude:(coordinate(1).longitude+coordinate(2).longitude)/2};
  const [best]=loops([3,4],{anchor:middle});
  assert.equal(Math.round(best.meters),5000);
  assert.equal(best.repeat,0);
  // A winding way has no shape in the tiles, so its middle cannot be joined.
  assert.deepEqual(loops([3,4],{anchor:middle,edges:links.map(l=>l[0]===1&&l[1]===2?[1,2,1900,...l.slice(3)]:l)}),[]);
});

test('of two equal loops the one without a near tie on the way home comes first',()=>{
  // Home from 3 is 2400 m, going back over 2 is 2500 m. Turning at 3 first avoids it.
  const edges=level([[1,2,1000,0,9],[2,3,1500,0,9],[3,1,2400,0,9]]);
  assert.deepEqual(loops([2,3],{edges})[0].stops.map(p=>p.id.slice(9)),['3','2']);
});

test('a loop that costs far more than its length is still found, but an easier one goes first',()=>{
  // Two circuits of 5 km. The first takes 2.3 times its length in effort.
  const hard=[[1,2],[2,3],[3,4],[4,1]].map(([a,b])=>[a,b,1250,0,9,2875,2875]);
  const easy=level([[1,6,1900,0,9],[6,7,1200,0,9],[7,1,1900,0,9]]);
  assert.equal(loops([2,3,4],{edges:hard}).length>0,true);
  const list=names(loops([2,3,4,6,7],{edges:[...hard,...easy]}));
  assert.deepEqual(list[0],[6,7]);
  assert.equal(list.some(stops=>stops[0]<5),true);
});

test('an estimate the network can refute is not worth a call',()=>{
  const places=turns([2,3,4,5,6,7]),graph=walkGraph([drawn(links.map(l=>l[0]===4?[4,1,1200,0,9,1200,1200]:l))]);
  for(const p of places)walkGraphs.set(p,graph);
  const plausible=ids=>plausibleLoop({anchor,target:5000,stops:ids.map(id=>places.find(p=>p.id==='osm:node:'+id))});
  assert.deepEqual([[2,3],[6,7],[5,6]].map(plausible),[true,false,false]);
  // Without a network there is nothing to refute.
  assert.equal(plausibleLoop({anchor,target:5000,stops:turns([6,7])}),true);
});

test('a measured loop without any road record can still replace one that walks back',()=>{
  const route=(ids,road_class,extra={})=>{
    const path={...drawnPath(ids),details:{surface:[[0,2*ids.length-2,'dirt']],road_class,hike_rating:[]}};
    return {path,geometryProvider:'geoapify',statistics:{distanceMeters:5000,durationSeconds:5000,elevationGainMeters:100},...extra};
  };
  const request={activity:'hiking',intent:{routeType:'loop',targetDistanceKm:5},preferences:{desiredFeatures:['forest'],avoidFeatures:[]},understanding:{wishes:[]}};
  const back=route([1,2,3,2,1],[[0,1,'tertiary']]),round=route([1,2,3,4,1],[]);
  assert.equal(betterForestLoop(request,back,round,[1,1]),true);
  assert.equal(betterForestLoop(request,round,back,[1,1]),false);
  // A missing record is not the same as an empty one.
  const {road_class,...details}=round.path.details;
  assert.equal(betterForestLoop(request,back,{...round,path:{...round.path,details}},[1,1]),false);
});

const drawnPath=ids=>({points:{type:'LineString',coordinates:ids.flatMap((id,i)=>{
  const {latitude,longitude}=coordinate(id),point=[Number(longitude.toFixed(6)),Number(latitude.toFixed(6)),0];
  if(!i)return [point];
  const last=coordinate(ids[i-1]);
  return [[(longitude+last.longitude)/2,(latitude+last.latitude)/2,0],point];
})},details:{surface:[],road_class:[],hike_rating:[]}});
const onGround=(kinds={})=>links.map(l=>[l[0],l[1],l[0]>3?1250:Math.round(distanceMeters(coordinate(l[0]),coordinate(l[1]))),kinds[l[0]]??0,...l.slice(4)]);

test('a measured line gets only the ratings of the ways it follows',async()=>{
  const path=drawnPath([1,2,3,4]),graph=walkGraph([drawn(onGround({2:7,5:9}))]);
  const found=ratedSections(path,graph);
  assert.deepEqual(found.sections,[[2,4,4]]);
  assert.ok(found.followed>0.99);
  // Same corners, but a different length: this is another way, so it stays unknown.
  const longer=onGround({2:7}).map(l=>l[0]===2?[2,3,1700,...l.slice(3)]:l);
  assert.deepEqual(ratedSections(path,walkGraph([drawn(longer)])).sections,[]);
  const files={'walks.json':archive(5,[[tile(50,10),packed(drawn(onGround({2:7})))]])},{fetchImpl}=host(files);
  const provider=id=>({id,route:async()=>({provider:id,paths:[structuredClone(path)]})}),options={base:root,fetchImpl,now:()=>now};
  const [rated]=(await withMappedDifficulty(provider('geoapify'),options).route({})).paths;
  assert.deepEqual(rated.details.hike_rating,[[2,4,4]]);
  assert.equal(highestSac(rated),4);
  const other=provider('graphhopper');
  assert.equal(withMappedDifficulty(other,options),other);
  const [missing]=(await withMappedDifficulty(provider('geoapify'),{...options,fetchImpl:host({}).fetchImpl}).route({})).paths;
  assert.deepEqual(missing.details.hike_rating,[]);
});

test('the rating limit for automatic loops follows the request',()=>{
  const limit=(intent,extra={})=>automaticSacLimit({intent,...extra});
  assert.deepEqual([limit({difficulty:'easy'}),limit({}),limit({difficulty:'moderate'}),limit({difficulty:'hard'}),
    limit({difficulty:'hard'},{preferences:{avoidFeatures:['steepClimbs']}})],[1,2,2,3,1]);
});

test('the junction lookup attaches the network, and its failure keeps the earlier estimate',async()=>{
  const drawnAt=(fresh=[])=>[2,3,4].flatMap(id=>{
    const {latitude:lat,longitude:lon}=coordinate(id),meta={version:fresh.includes(id)?1:2,timestamp:snapshot};
    return [{type:'node',id,lat,lon,...meta},{type:'way',id:id*10,nodes:[id+500,id,id+600],...meta,tags:{highway:'track'}},
      {type:'way',id:id*10+1,nodes:[id,id+700],...meta,tags:{highway:'path'}}];
  });
  const mapped=fresh=>archive(1,[[tile(50,10),JSON.stringify(drawnAt(fresh))]]);
  const files={'current.json':mapped(),'walks.json':archive(5,[[tile(50,10),packed(drawn())]])};
  const request={anchor,intent:{activityType:'hiking',routeType:'loop',targetDistanceKm:5},allowJunctionLoop:true,understanding:{},
    preferences:{desiredFeatures:['forest']}};
  const plan=async served=>{
    const {fetchImpl}=host(served);
    const load=createLoopJunctionLookup({userAgent:'test',now:()=>now,fetchImpl:async()=>{throw Error('offline');},
      archive:junctionArchive({base:root,fetchImpl,now:()=>now}),walks:walkArchive({base:root,fetchImpl,now:()=>now})});
    const registered=[{access:{routingTargets:await load({anchor,targetDistanceKm:5})}}],places=circuitShapingPlaces(registered,'hiking');
    return {registered,places,circuits:junctionCircuits(request,places)};
  };
  const full=await plan(files);
  assert.ok(walkGraphs.has(full.places[0]));
  assert.ok(full.circuits.length>0);
  assert.equal(new Set(full.circuits.map(c=>c.key)).size,full.circuits.length);
  // The router gets the planned way along with the two turns. An estimate has none.
  const asked=async({registered})=>{
    let input;
    const route=async value=>{input=value;return {accepted:false,reasonCode:'route_connection_not_found'};};
    await createDynamicCircuitRouter({route})({request,places:[],registeredPlaces:registered},{remainingCandidates:3,reserveCandidate:()=>true});
    return input;
  };
  assert.equal((await asked(full)).loopPins().length,3);
  // Routers update later than the map. A fork drawn a moment ago is no turn yet,
  // unless there would be nothing else to turn at.
  const ids=({circuits})=>new Set(circuits.flatMap(c=>c.stops.map(p=>p.id)));
  assert.ok(ids(full).has('osm:node:3'));
  assert.ok(!ids(await plan({...files,'current.json':mapped([3])})).has('osm:node:3'));
  assert.ok(ids(await plan({...files,'current.json':mapped([2,3,4])})).has('osm:node:3'));
  const {['walks.json']:_,...partial}=files;
  const without=await plan(partial);
  assert.equal(without.places.length,3);
  assert.ok(!walkGraphs.has(without.places[0]));
  assert.equal('loopPins' in await asked(without),false);
});
