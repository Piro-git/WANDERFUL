import test from 'node:test';
import assert from 'node:assert/strict';
import {createForestLookup} from '../src/dynamicResearch/forestAreas.js';
import {hikingProfile,improvesHike,detourStops} from '../src/dynamicResearch/hikingQuality.js';
import {DYNAMIC_LIMITS,planDynamicResearch} from '../src/dynamicResearch/planner.js';
import {publicQualityReview} from '../src/dynamicResearch/quality.js';
const stamp='2026-10-10T12:00:00Z';
const path=(coordinates,road_class=[])=>({points:{coordinates},details:{road_class}});
const straight=path([[10,51],[10.001,51],[10.024,51]]);
function lookup(edit=()=>{}) {
  const calls=[];
  const read=createForestLookup({userAgent:'Wanderful offline test',now:()=>Date.parse(stamp),fetchImpl:async(url,init)=>{
    const data=new URLSearchParams(init.body).get('data');
    calls.push(data);
    const elements=Array.from(data.matchAll(/is_in\(([-.\d]+),([-.\d]+)\)/g),m=>
      ({type:'count',id:0,tags:{total:Number(m[2])<10.012?'2':'0'}}));
    const payload={osm3s:{timestamp_osm_base:stamp},elements};
    edit(payload);
    return Response.json(payload);
  }});
  return {calls,read};
}

test('map lookup samples distance, deduplicates common positions and counts overlapping woods once',async()=>{
  const {calls,read}=lookup();
  assert.deepEqual(await read([straight,path([[10.024,51],[10,51]])]),[0.5,0.5]);
  assert.equal(calls.length,1);
  assert.equal(calls[0].match(/out count;/g).length,24);
  assert.match(calls[0],/is_in\(51.0000,10.0005\)/);
  assert.match(calls[0],/area\.a\["natural"="wood"\]/);
  assert.match(calls[0],/way\.a\["landuse"="forest"\]/);
  assert.doesNotMatch(calls[0],/10\.0000\)|10\.0240\)/);
  assert.equal(await read([straight,straight,straight]),null);
  assert.equal(await read([path([[12,3],[12,3]])]),null);
  assert.equal(calls.length,1);
});
test('partial, malformed and stale Overpass answers cannot establish a forest percentage',async()=>{
  for(const edit of [p=>p.elements.pop(),p=>p.elements[0].tags.total='-1',p=>p.remark='timeout',
    p=>delete p.osm3s,p=>p.osm3s.timestamp_areas_base='2025-01-01',p=>p.osm3s.timestamp_osm_base='2026-12-01']) {
    assert.equal(await lookup(edit).read([straight]),null);
  }
});

const request={prompt:'Eine Wanderung mit Wald und Aussicht',locale:'de',anchor:{latitude:51,longitude:10},end:null,
  intent:{routeType:'loop',activityType:'hiking',targetDistanceKm:5},preferences:{desiredFeatures:['forest','quiet']},
  understanding:{wishKinds:['viewpoint'],wishes:[],companions:[]}};
const stop={id:'osm:node:1',category:'viewpoint',name:'Vista',coordinate:{latitude:51.01,longitude:10.02},
  source:{provider:'openstreetmap',url:'https://www.openstreetmap.org/node/1'}};
const coordinate={latitude:50.998,longitude:10.01};
const id='osm:node:900';
const target={osmId:id,coordinate,activityType:'hiking',relationship:'shared_node_on_trail_paths',trailJunction:true,
  evidence:[{id,coordinate},...[1,2].map(n=>({id:'osm:way:'+n,nodeIds:[900,n],highway:'path'}))]
    .map(e=>({...e,version:1,snapshotAt:stamp}))};
const statistics={distanceMeters:5000,elevationGainMeters:45,durationSeconds:3600};
const original={accepted:true,statistics,metrics:{backtrackingRatio:0},limitations:[],
  path:path([[10,51],[10.005,51],[10.02,51],[10.02,51.01],[10,51]],[[0,1,'service'],[1,2,'residential'],[2,4,'track']])};
const improved={...original,path:path([[10,51],[10.01,50.998],[10.02,51.01],[10,51]],[[0,3,'path']])};
const before=hikingProfile(original,request),after=hikingProfile(improved,request);

test('the longest continuous street run spans class changes, never gaps or unknown classes',()=>{
  assert.ok(before.longest>1300&&before.longest<1500);
  assert.ok(Math.abs(before.weak.coordinate.longitude-10.01)<0.00001);
  assert.equal(after.trail,1);
  assert.equal(after.weak,null);
  for(const rows of [[[0,1,'service'],[2,4,'track']],[[0,4,'other']],[[0,3,'path'],[1,4,'track']]]) {
    assert.equal(hikingProfile({...original,path:path(original.path.points.coordinates,rows)},request),null);
  }
});
test('street or trail gains cannot buy worse wishes, distance, ascent, excessive time or new unknowns',()=>{
  const wins=(changes={},trial=improved,shares=[0.25,0.5])=>improvesHike({...before,gainPerKm:10},{...after,gainPerKm:10,...changes},original,trial,true,shares);
  assert.ok(wins());
  for(const changes of [{street:null},{builtWays:null},{repeat:0.1},{gainPerKm:11},{deviation:0.1},{trail:0.1}])assert.equal(wins(changes),false);
  assert.equal(wins({},improved,[0.5,0.25]),false);
  assert.equal(wins({},improved,null),false);
  assert.equal(wins({},{...improved,statistics:{...statistics,durationSeconds:4800}}),false);
  assert.equal(wins({},{...improved,statistics:{...statistics,distanceMeters:6000}}),false);
  assert.equal(improvesHike(before,before,original,original,true,[0.25,0.29]),false);
  assert.equal(improvesHike(before,before,original,original,true,[0.25,0.5]),true);
});
test('only sourced junctions off the path qualify, keeping the stop order and excluding previous attempts',()=>{
  const propose=(t,attempted=new Set())=>detourStops({registered:[{access:{routingTargets:[t]}}],selected:[stop],
    request,measured:original,weak:before.weak,attempted});
  const candidate=propose(target);
  assert.deepEqual(candidate.stops.map(p=>p.id),[id,stop.id]);
  assert.equal(propose(target,new Set([candidate.key])),null);
  assert.equal(propose({...target,evidence:target.evidence.slice(0,2)}),null);
  assert.equal(propose({...target,evidence:target.evidence.map(e=>({...e,access:'private'}))}),null);
  const onPath={...coordinate,latitude:51};
  assert.equal(propose({...target,coordinate:onPath,evidence:[{...target.evidence[0],coordinate:onPath},...target.evidence.slice(1)]}),null);
});

function setup({shares=[0.25,0.75],trial=improved,primary=original,registered=true}={}) {
  const seen={routed:[],forest:[],nearby:[]};
  const deps={
    interact:async()=>({steps:[{type:'function_call',name:'route_itinerary',id:'r',arguments:{placeIds:[stop.id],requiredPlaceIds:[stop.id]}}]}),
    search:async()=>[stop],
    access:async()=>[{placeId:stop.id,state:'unknown',reason:'connection_not_documented',evidence:[],target:null,routingTargets:registered?[target]:[]}],
    nearbyAccess:async({places})=>{seen.nearby.push(places);return places.map(p=>({placeId:p.id,routingTargets:p.id==='quality'?[target]:[]}));},
    route:async({places})=>{
      seen.routed.push(places.map(p=>p.id));
      const result=seen.routed.length===1?primary:trial;
      if(result instanceof Error)throw result;
      return {...result,stopVisits:places.map(p=>({placeId:p.id,targetReached:true}))};
    },
    forestLookup:async paths=>{seen.forest.push(paths);if(shares instanceof Error)throw shares;return shares?.slice(0,paths.length);}
  };
  return {seen,deps};
}
const text=result=>result.guide.sections.map(s=>s.text).join(' ');
test('planner chooses a better re-routed hike, samples once and keeps the shaping point out of the guide',async()=>{
  const {seen,deps}=setup();
  const result=await planDynamicResearch(request,deps);
  assert.deepEqual(seen.routed,[[stop.id],[id,stop.id]]);
  assert.deepEqual(seen.forest,[[original.path,improved.path]]);
  assert.deepEqual(result.path,improved.path);
  assert.deepEqual(result.stopVisits.map(v=>v.placeId),[stop.id]);
  assert.deepEqual(result.places.map(p=>p.id),[stop.id]);
  assert.match(text(result),/75 % Waldanteil laut OpenStreetMap/);
  assert.match(text(result),/ruhige Wege/);
  assert.doesNotMatch(text(result),/prüfbar: Wald/);
  assert.equal(result.counts.routes,2);
  assert.ok(result.guide.providers.includes('openstreetmap'));
});
test('rejected, missing, out-of-area or less wooded replacements keep the original and its own estimate',async()=>{
  for(const options of [{shares:[0.25,0.1]},{trial:new Error('outage')},{trial:{accepted:false}},
    {trial:{...improved,path:path([[10,51],[11,51],[10,51]],[[0,2,'path']])}},{trial:{...improved,path:straight}}]) {
    const {deps}=setup(options);
    const result=await planDynamicResearch(request,deps);
    assert.deepEqual(result.path,original.path);
    assert.match(text(result),/25 % Waldanteil/);
  }
});
test('failed or empty woodland evidence stays unknown, quiet paths remain unchecked',async()=>{
  for(const shares of [new Error('timeout'),[0,0],null,[0.5],[-1,1]]) {
    const {deps}=setup({shares});
    const result=await planDynamicResearch(request,deps);
    assert.doesNotMatch(text(result),/Waldanteil/);
    assert.match(text(result),/prüfbar: Wald, ruhige Wege/);
  }
  const review=publicQualityReview(null,{statistics,request,coverage:{language:'de',items:[]},forestShare:0.75});
  assert.deepEqual(review.remainingWishes,['Ohne Kartenprüfung: ruhige Wege']);
});
test('spare route and map budgets are respected, strong paths need no detour',async()=>{
  for(const [primary,routes] of [[original,3],[improved,5]]) {
    const {deps,seen}=setup({primary});
    const result=await planDynamicResearch(request,deps,{limits:{...DYNAMIC_LIMITS,routes}});
    assert.equal(seen.routed.length,1);
    assert.match(text(result),/25 % Waldanteil/);
  }
  const {deps,seen}=setup();
  await planDynamicResearch(request,deps,{limits:{...DYNAMIC_LIMITS,accessChecks:1}});
  assert.equal(seen.routed.length,1);
  assert.equal(seen.forest.length,0);
});
test('bikes, companions on wheels and an unavailable source bypass hiking improvements',async()=>{
  for(const [req,outage] of [[{...request,intent:{...request.intent,activityType:'biking'}},false],
    [{...request,understanding:{...request.understanding,companions:['stroller']}},false],[request,true]]) {
    const {deps,seen}=setup();
    if(outage)deps.accessSourceState=()=>'unavailable';
    await planDynamicResearch(req,deps);
    assert.equal(seen.routed.length,1);
    assert.equal(seen.forest.length,0);
  }
});
test('point-to-point detours search at the weak street and need no woodland lookup without a forest wish',async()=>{
  const {deps,seen}=setup({registered:false});
  const end={latitude:51,longitude:10.001};
  const result=await planDynamicResearch({...request,end,intent:{...request.intent,routeType:'pointToPoint'},preferences:{desiredFeatures:['quiet']}},deps);
  assert.deepEqual(seen.nearby,[[{id:'quality',coordinate:{latitude:51,longitude:10.01}}]]);
  assert.equal(seen.forest.length,0);
  assert.deepEqual(seen.routed,[[stop.id],[id,stop.id]]);
  assert.deepEqual(result.path,improved.path);
});
test('caller cancellation still interrupts optional sampling',async()=>{
  const {deps}=setup({primary:improved});
  const controller=new AbortController();
  deps.forestLookup=async()=>{controller.abort();return [0.6];};
  await assert.rejects(planDynamicResearch(request,deps,{signal:controller.signal}),{code:'request_cancelled'});
});
test('recorded Brocken geometry has a contiguous road section despite low total street share',async()=>{
  const {readFileSync}=await import('node:fs');
  const {brocken}=JSON.parse(readFileSync(new URL('./fixtures/guideStory20261109.json',import.meta.url)));
  const profile=hikingProfile(brocken.route,brocken.request);
  assert.ok(profile.street>0.09&&profile.street<0.10);
  assert.ok(profile.longest>570&&profile.longest<575);
  assert.ok(profile.weak);
  assert.equal(profile.forest,undefined);
});
