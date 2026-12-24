import test from 'node:test';
import assert from 'node:assert/strict';
import {circuitShapingPlaces} from '../src/dynamicResearch/circuitRouting.js';
import {betterTrailway} from '../src/dynamicResearch/hikingQuality.js';
import {DYNAMIC_LIMITS,planDynamicResearch} from '../src/dynamicResearch/planner.js';
import {createTrailwayLookup,trailwayForks} from '../src/dynamicResearch/trailways.js';
import {walkGraph} from '../src/dynamicResearch/walkingLoops.js';

// Start 1, highlight 2 and destination 3 lie on a road. Trails run beside it:
// 1-4-5-2 and 2-6-3, each a little longer than the road.
const origin={latitude:50.02,longitude:10.02},E5=1e5,east=111195*Math.cos(origin.latitude*Math.PI/180);
const spots={1:[0,0],2:[4000,0],3:[8000,0],4:[800,500],5:[3000,500],6:[6000,500]};
const at=id=>({latitude:origin.latitude+spots[id][1]/111195,longitude:origin.longitude+spots[id][0]/east});
const ROAD=3,TRAIL=0;
const network=(trail=1,kind=TRAIL)=>({nodes:Object.keys(spots).map(id=>[Number(id),Math.round((at(id).longitude+180)*E5),Math.round((at(id).latitude+90)*E5)]),
  edges:[[1,2,4000,ROAD],[2,3,4000,ROAD],[1,4,950,kind],[4,5,2200,kind],[5,2,1120,kind],[2,6,2070,kind],[6,3,2070,kind]]
    .map(([a,b,m,k])=>{const meters=Math.round(k===ROAD?m:m*trail);return [a-1,b-1,meters,k,k===ROAD?0:9,meters,meters];})});
const points=[at(1),at(2),at(3)];
const find=(tile=network(),options={})=>trailwayForks(walkGraph([tile]),{points,usable:()=>true,...options});

test('forks lead the router from a road onto the trail beside it, each on its own leg',()=>{
  const found=find();
  assert.deepEqual(new Set(found.forks.map(f=>f.leg)),new Set([0,1]));
  assert.ok(found.forks.find(f=>f.leg===0&&[4,5].some(n=>f.id.toString().endsWith(String(n)))));
  assert.ok(found.forks.find(f=>f.leg===1&&f.id.toString().endsWith('6')));
  assert.equal(found.before.meters,8000);
  assert.equal(found.after.streets,0);
  assert.ok(found.after.meters<8000*1.12);
  assert.ok(find(network(),{maximum:1}).forks.length===1);
});
test('no proposal without checked forks, a real gain, a similar length or a suitable grade',()=>{
  assert.equal(find(network(),{usable:()=>false}),null);
  assert.equal(find(network(1.6)),null);
  assert.equal(find(network(1,ROAD)),null);
  assert.equal(find(network(1,7),{maximumSac:2}),null);
  assert.ok(find(network(1,7),{maximumSac:4}));
  assert.equal(trailwayForks(walkGraph([network()]),{points:[at(1),{latitude:51,longitude:11}],usable:()=>true}),null);
});

const stamp='2026-12-20T12:00:00Z';
const fork=n=>{
  const id='osm:node:'+n,coordinate=at(n);
  return {osmId:id,coordinate,activityType:'hiking',relationship:'shared_node_on_trail_paths',trailJunction:true,
    evidence:[{id,coordinate},...[1,2].map(k=>({id:'osm:way:'+n+k,nodeIds:[n,n*10+k],highway:'path'}))].map(e=>({...e,version:1,snapshotAt:stamp}))};
};
const soon=Date.parse(stamp)+3600000;
// The checked junction records as the map archive serves them.
const elements=[4,5,6].flatMap(n=>{
  const {latitude:lat,longitude:lon}=at(n),meta={version:2,timestamp:stamp};
  return [{type:'node',id:n,lat,lon,...meta},{type:'way',id:n*10,nodes:[n+500,n,n+600],...meta,tags:{highway:'track'}},
    {type:'way',id:n*10+1,nodes:[n,n+700],...meta,tags:{highway:'path'}}];
});
test('the lookup reads overlapping map areas along the way and returns checked forks',async()=>{
  const read=[],archive=async({anchors,assess})=>assess({version:0.6,osm3s:{timestamp_osm_base:stamp},elements},soon);
  const walks=(tile,fits=()=>true)=>async({anchors,radius})=>{read.push({anchors,radius});return fits(radius)?[tile]:[{nodes:Array(70000).fill([0,0,0]),edges:[]}];};
  const found=await createTrailwayLookup({walks:walks(network()),archive})({points,maximumSac:2,gentle:false});
  assert.ok(found.forks.length>=2);
  for(const {leg,place} of found.forks) {
    assert.ok([0,1].includes(leg));
    assert.equal(place.trailJunction,true);
    assert.ok(place.access.evidence.some(e=>e.id===place.id));
  }
  assert.ok(read.every(r=>r.radius===4000&&r.anchors.length<=3));
  assert.deepEqual(read[0].anchors[0],points[0]);
  read.length=0;
  assert.ok(await createTrailwayLookup({walks:walks(network(),r=>r<4000),archive})({points,maximumSac:2}));
  assert.deepEqual([...new Set(read.map(r=>r.radius))],[4000,2500]);
  assert.equal(await createTrailwayLookup({walks:walks(network()),archive:async({assess})=>assess({version:0.6,osm3s:{timestamp_osm_base:stamp},elements:[]},soon)})({points,maximumSac:2}),null);
  read.length=0;
  assert.equal(await createTrailwayLookup({walks:walks(network()),archive})({points:[at(1),{latitude:52,longitude:12}],maximumSac:2}),null);
  assert.equal(read.length,0);
  assert.equal(createTrailwayLookup({walks:null,archive}),undefined);
  assert.equal(createTrailwayLookup({walks:walks(network()),archive:null}),undefined);
});

const [a,b,c,d]=[[10,51],[10.02,51],[10.02,51.01],[10.04,51.01]];
const route=(coordinates,road_class,statistics={})=>({accepted:true,geometryProvider:'geoapify',limitations:[],metrics:{backtrackingRatio:0},
  statistics:{distanceMeters:4600,elevationGainMeters:100,durationSeconds:4000,...statistics},path:{points:{coordinates},details:{road_class}}});
const byRoad=route([a,b,c,d],[[0,3,'secondary']]);
const byTrail=(statistics,rows=[[0,3,'path']])=>route([a,[10.01,51.003],c,d],rows,statistics);
test('the measured trail may be a little longer, never steeper without bound, less documented or doubled',()=>{
  assert.ok(betterTrailway(byRoad,byTrail()));
  assert.ok(betterTrailway(byRoad,byTrail({distanceMeters:5200,elevationGainMeters:165,durationSeconds:4700})));
  assert.ok(betterTrailway(byRoad,byTrail({},[])));
  for(const worse of [{distanceMeters:5400},{elevationGainMeters:180},{durationSeconds:4900},{elevationGainMeters:undefined}])
    assert.equal(betterTrailway(byRoad,byTrail(worse)),false);
  assert.equal(betterTrailway(byRoad,byTrail({elevationGainMeters:120}),{gentle:true}),false);
  assert.equal(betterTrailway(byRoad,byTrail({},[[0,3,'residential']])),false);
  assert.equal(betterTrailway(byRoad,route([a,b,c,b,c,d],[[0,5,'path']])),false);
  assert.equal(betterTrailway(byRoad,byTrail(),{forest:[0.5,0.3]}),false);
  assert.ok(betterTrailway(byRoad,byTrail(),{forest:[0.5,0.5]}));
});

const stop={id:'osm:node:2',category:'viewpoint',name:'Vista',coordinate:at(2),source:{provider:'openstreetmap',url:'https://www.openstreetmap.org/node/2'}};
const request={prompt:'Wanderung über Vista',locale:'de',anchor:at(1),end:at(3),intent:{activityType:'hiking',routeType:'pointToPoint',targetDistanceKm:null},
  preferences:{desiredFeatures:[]},understanding:{wishKinds:['viewpoint'],wishes:[],companions:[]}};
const drawn=ids=>ids.map(id=>[at(id).longitude,at(id).latitude]);
const straight=route(drawn([1,2,3]),[[0,2,'secondary']],{distanceMeters:8000,durationSeconds:7000});
const trails=route(drawn([1,4,5,2,6,3]),[[0,5,'path']],{distanceMeters:8400,durationSeconds:7400});
const forks=[4,6].map((n,leg)=>({leg,place:circuitShapingPlaces([{access:{routingTargets:[fork(n)]}}],'hiking')[0]}));
async function plan({first=straight,trial=trails,lookup=async()=>({forks}),change={},forest,limits=DYNAMIC_LIMITS,model=true}={}) {
  const seen={routed:[],asked:[],options:[]};
  const result=await planDynamicResearch({...request,...change},{
    applicationFallback:!model,
    interact:async()=>model?({steps:[{type:'function_call',name:'route_itinerary',id:'r',arguments:{placeIds:[stop.id],requiredPlaceIds:[stop.id]}}]}):({steps:[]}),
    search:async()=>[stop],
    access:async()=>[{placeId:stop.id,state:'unknown',reason:'connection_not_documented',evidence:[],target:null,routingTargets:[]}],
    ...(forest?{localForest:true,forestLookup:async(paths,{localOnly})=>localOnly?forest.slice(0,paths.length):null}:{}),
    trailways:async input=>{seen.asked.push(input);return lookup();},
    route:async({places},options)=>{
      seen.routed.push(places.map(p=>p.id));seen.options.push(options);
      const measured=seen.routed.length===1?first:trial;
      if(measured instanceof Error)throw measured;
      return {...measured,stopVisits:places.map(p=>({placeId:p.id,targetReached:true}))};
    }
  },{limits});
  return {seen,result};
}
test('the planner joins the chosen highlights along trails and shows only the highlights',async()=>{
  const {seen,result}=await plan();
  assert.deepEqual(seen.asked[0].points,[at(1),at(2),at(3)]);
  assert.deepEqual([seen.asked[0].maximumSac,seen.asked[0].gentle],[2,false]);
  assert.deepEqual(seen.routed,[[stop.id],['osm:node:4',stop.id,'osm:node:6']]);
  assert.equal(seen.options[1].hikingCorridor,true);
  assert.deepEqual(result.path,trails.path);
  assert.deepEqual(result.places.map(p=>p.id),[stop.id]);
  assert.deepEqual(result.stopVisits.map(v=>v.placeId),[stop.id]);
});
const wooded={preferences:{desiredFeatures:['forest']}};
test('a requested forest is compared as well',async()=>{
  assert.deepEqual((await plan({change:wooded,forest:[0.3,0.6]})).result.path,trails.path);
});
test('a failed, rejected or worse measurement and a missing map keep the first route',async()=>{
  for(const options of [{trial:Error('outage')},{trial:{accepted:false}},{trial:{...trails,geometryProvider:'openrouteservice'}},
    {trial:{...trails,statistics:{...trails.statistics,distanceMeters:9900}}},{trial:{...trails,path:{...trails.path,details:{...trails.path.details,hike_rating:[[0,2,3]]}}}},
    {change:wooded,forest:[0.6,0.3]},{change:wooded},{lookup:async()=>null},{lookup:async()=>{throw Error('offline');}}]) {
    const {result}=await plan(options);
    assert.deepEqual(result.path,straight.path);
    assert.deepEqual(result.places.map(p=>p.id),[stop.id]);
  }
});
test('loops, bikes and a tight routing budget never ask for trails',async()=>{
  for(const options of [{change:{end:null,intent:{...request.intent,routeType:'loop',targetDistanceKm:8}}},
    {change:{intent:{...request.intent,activityType:'biking'}}},{limits:{...DYNAMIC_LIMITS,routes:3}}]) {
    const {seen}=await plan(options);
    assert.equal(seen.asked.length,0);
  }
});
test('a route refused only for walking the same way twice is rescued by trails',async()=>{
  const first={accepted:false,reasonCode:'excessive_backtracking'};
  const {seen,result}=await plan({first});
  assert.deepEqual(seen.routed,[[stop.id],['osm:node:4',stop.id,'osm:node:6']]);
  assert.deepEqual(result.path,trails.path);
  assert.deepEqual(result.places.map(p=>p.id),[stop.id]);
  const other=await plan({first:{...first,reasonCode:'excessive_detour'}}).catch(error=>error);
  assert.ok(other instanceof Error);
});
test('the fallback without a model joins its highlights along trails too',async()=>{
  const {seen,result}=await plan({model:false});
  assert.equal(result.plannerSource,'application_selection');
  assert.deepEqual(seen.routed,[[stop.id],['osm:node:4',stop.id,'osm:node:6']]);
  assert.deepEqual(result.path,trails.path);
  assert.deepEqual(result.places.map(p=>p.id),[stop.id]);
  for(const options of [{trial:Error('outage')},{lookup:async()=>{throw Error('offline');}}])
    assert.deepEqual((await plan({...options,model:false})).result.path,straight.path);
});
test('openrouteservice follows signposted trails itself and gets no extra forks',async()=>{
  for(const model of [true,false]) {
    const first={...straight,geometryProvider:'openrouteservice'};
    const {seen,result}=await plan({first,trial:{...trails,geometryProvider:'openrouteservice'},model});
    assert.equal(seen.asked.length,0);
    assert.deepEqual(result.path,straight.path);
  }
});
