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

const journey={...request,prompt:'Mehrtägige Wanderung für drei Tage über Vista',end:{latitude:51,longitude:10.001},
  intent:{activityType:'hiking',routeType:'pointToPoint'},preferences:{desiredFeatures:[]},
  understanding:{...request.understanding,mustVisitPlaces:[stop.name]}};
const partial={...original,path:path(original.path.points.coordinates,[[1,2,'residential'],[2,4,'track']])};

test('multi-day street runs stop at missing edges and uncertain gains cannot replace the original',()=>{
  const split={...original,path:path([[10,51],[10.006,51],[10.01,51],[10.016,51],[10.06,51]],
    [[0,1,'service'],[2,3,'residential'],[3,4,'track']])};
  const profile=hikingProfile(split,journey,true);
  assert.ok(profile.longest<450&&profile.bounds.maximumRun>1100);
  assert.equal(profile.weak,null);
  assert.equal(hikingProfile(partial,journey),null);
  const old=hikingProfile(partial,journey,true);
  assert.ok(old.longest>1000&&old.longest<1100);
  assert.ok(improvesHike(old,after,partial,improved,false,null));
  const unknown={...improved,path:path(improved.path.points.coordinates,[[0,1,'track']])};
  assert.equal(improvesHike(old,hikingProfile(unknown,journey,true),partial,unknown,false,null),false);
});

test('multi-day planner routes via a documented archive fork despite partial way data and a public map outage',async()=>{
  const {seen,deps}=setup({primary:partial,registered:false});
  deps.planHikingTrips=true;
  deps.accessSourceState=()=>'unavailable';
  const probes=[];
  deps.archivedNearby=async places=>{probes.push(places[0].coordinate);return [[target]];};
  const result=await planDynamicResearch(journey,deps);
  assert.equal(probes.length,1);
  assert.ok(Math.abs(probes[0].longitude-10.0125)<0.00001);
  assert.deepEqual(seen.routed,[[stop.id],[id,stop.id]]);
  assert.deepEqual(result.path,improved.path);
  assert.deepEqual(result.places.map(p=>p.id),[stop.id]);
  assert.deepEqual(result.stopVisits.map(v=>v.placeId),[stop.id]);
  assert.equal(seen.nearby.length+seen.forest.length,0);
});

test('archive outage, missing evidence, woodland requirement or tight budgets retain the checked route',async()=>{
  for(const mode of ['outage','missing','forest','routes','access']) {
    const {seen,deps}=setup({primary:partial,registered:false});
    deps.planHikingTrips=true;
    deps.accessSourceState=()=>'unavailable';
    let probes=0;
    deps.archivedNearby=async()=>{
      probes++;
      if(mode==='outage')throw Error('offline');
      return [[mode==='missing'?{...target,evidence:[]}:target]];
    };
    const limits={...DYNAMIC_LIMITS,routes:mode==='routes'?3:5,accessChecks:mode==='access'?1:3};
    const result=await planDynamicResearch(mode==='forest'?{...journey,preferences:{desiredFeatures:['forest']}}:journey,deps,{limits});
    assert.equal(probes,['outage','missing'].includes(mode)?1:0,mode);
    assert.deepEqual(result.path,partial.path);
    assert.equal(seen.routed.length,1);
  }
});

test('a long trip can bypass a half kilometre of street without a five point shift or diluting street share',()=>{
  const journeyProfile={...before,allowPartial:true,street:0.4,longest:1900,trail:0.3};
  const trial={...journeyProfile,street:0.38,longest:1100,trail:0.32};
  const measured=distanceMeters=>({statistics:{distanceMeters}});
  assert.equal(improvesHike(journeyProfile,trial,measured(40000),measured(40000),false),true);
  assert.equal(improvesHike(journeyProfile,{...trial,trail:0.5},measured(40000),measured(44000),false),false);
  assert.equal(improvesHike({...journeyProfile,allowPartial:false},trial,measured(40000),measured(40000),false),false);
});

test('multi-day hiking can replace a doubled approach even without a street weakness',async()=>{
  const trip={...request,prompt:'Dreitägige Wanderung',preferences:{desiredFeatures:[]},
    intent:{activityType:'hiking',routeType:'pointToPoint',targetDistanceKm:null},end:{latitude:51,longitude:10.04}};
  const primary={...original,geometryProvider:'geoapify',metrics:{backtrackingRatio:0.4},
    path:path([[10,51],[10.02,51],[10.02,51.01],[10.02,51],[10.04,51]],[[0,4,'track']])};
  const trial={...improved,geometryProvider:'geoapify',
    path:path([[10,51],[10.01,51.005],[10.02,51.01],[10.02,51],[10.04,51]],[[0,4,'track']])};
  const fork={...target,coordinate:{latitude:51.005,longitude:10.01}};
  fork.evidence=[{...target.evidence[0],coordinate:fork.coordinate},...target.evidence.slice(1)];
  for(const mode of ['gain','missing','rejected','budget','offline','worse-surface']) {
    const {deps,seen}=setup({primary,trial:mode==='rejected'?{accepted:false}:mode==='worse-surface'?
      {...trial,path:path(trial.path.points.coordinates,[[0,4,'residential']])}:trial,registered:false});
    deps.planHikingTrips=true;
    deps.archivedNearby=async probes=>{
      if(mode==='offline')throw Error('offline');
      return probes.map(()=>mode==='missing'?[]:[fork]);
    };
    const limits=mode==='budget'?{...DYNAMIC_LIMITS,routes:3}:DYNAMIC_LIMITS;
    const result=await planDynamicResearch(trip,deps,{limits});
    assert.deepEqual(result.path,mode==='gain'?trial.path:primary.path,mode);
    assert.deepEqual(result.stopVisits.map(v=>v.placeId),[stop.id]);
    assert.equal(seen.routed.length,['offline','missing','budget'].includes(mode)?1:2,mode);
    if(mode==='gain')assert.deepEqual(seen.routed[1],[id,stop.id]);
  }
});

test('a lower ratio cannot hide more reversed metres on a longer hike',()=>{
  const a={...original,path:path([[10,51],[10.01,51],[10,51],[10.05,51]],[[0,3,'residential']]),metrics:{backtrackingRatio:0.4}};
  const b={...improved,path:path([[10,51],[10.011,51],[10,51],[10.06,51]],[[0,3,'path']]),
    metrics:{backtrackingRatio:0.39},statistics:{...statistics,distanceMeters:5600}};
  const trip={intent:{activityType:'hiking'}};
  assert.equal(improvesHike(hikingProfile(a,trip,true),hikingProfile(b,trip,true),a,b,false,null),false);
});

test('model completion cannot confirm a forest without mapped route evidence',()=>{
  const review={decision:'complete',remainingWishes:[],evidenceIds:[]};
  const context={statistics,request,coverage:{language:'de',items:[]}};
  for(const forestShare of [null,0]) {
    const result=publicQualityReview(review,{...context,forestShare});
    assert.equal(result.decision,'partial');
    assert.match(result.remainingWishes[0],/Wald/);
  }
  assert.equal(publicQualityReview(review,{...context,forestShare:0.6}).decision,'complete');
});

import {betterForestLoop} from '../src/dynamicResearch/hikingQuality.js';

test('more woodland cannot erase a long road, pavement, reverse overlap or a distance miss',()=>{
  const loop={intent:{activityType:'hiking',routeType:'loop',targetDistanceKm:5}};
  const coordinates=[[10,45],[10,45.01],[10.02,45.01],[10.02,45],[10,45]];
  const path={points:{coordinates},details:{road_class:[[0,4,'path']],surface:[[0,4,'ground']]}};
  const base={path,statistics:{distanceMeters:5000,elevationGainMeters:100}};
  const wins=change=>betterForestLoop(loop,base,{...base,...change},[0.3,0.7]);
  assert.ok(wins({}));
  for(const details of [{road_class:[[0,4,'residential']]},{surface:[[0,4,'paved']]},{surface:[]}])
    assert.equal(wins({path:{...path,details:{...path.details,...details}}}),false);
  assert.equal(wins({statistics:{...base.statistics,distanceMeters:5500}}),false);
  assert.equal(wins({path:{...path,points:{coordinates:[...coordinates.slice(0,3),coordinates[1],coordinates[0]]}}}),false);
});

test('a few woodland samples can yield to a real circuit only for forest alone',()=>{
  const loop={intent:{activityType:'hiking',routeType:'loop',targetDistanceKm:5},understanding:{wishes:['forest']}};
  const line=(points,distanceMeters)=>({statistics:{distanceMeters},path:{points:{coordinates:points},
    details:{road_class:[[0,4,'track']],surface:[[0,4,'ground']]}}});
  const out=line([[10,51],[10.02,51],[10.04,51],[10.02,51],[10,51]],6000);
  const round=line([[10,51],[10.02,51],[10.02,51.01],[10,51.01],[10,51]],5300);
  const shares=[13/24,12/24];
  assert.ok(betterForestLoop(loop,out,round,shares));
  // Walking everything twice loses to a circuit despite up to three samples.
  assert.ok(betterForestLoop(loop,out,round,[15/24,12/24]));
  assert.equal(betterForestLoop(loop,out,round,[16/24,12/24]),false);
  assert.ok(betterForestLoop(loop,out,{...round,statistics:{distanceMeters:6100}},shares));
  assert.equal(betterForestLoop(loop,out,round,[12/24,11/24]),false);
  assert.equal(betterForestLoop({...loop,preferences:{avoidFeatures:['paved']}},out,round,shares),false);
  round.path.details.surface=[[0,4,'paved']];
  assert.equal(betterForestLoop(loop,out,round,shares),false);
});
