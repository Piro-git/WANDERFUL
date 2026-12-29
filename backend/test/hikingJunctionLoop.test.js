import test from 'node:test';
import {mkdtemp,rm,writeFile} from 'node:fs/promises';
import {tmpdir} from 'node:os';
import {join} from 'node:path';
import {connectedTurns} from '../src/dynamicResearch/loopTopology.js';
import {junctionSnapshot} from '../src/dynamicResearch/junctionSnapshot.js';
import assert from 'node:assert/strict';
import {createLoopJunctionLookup} from '../src/dynamicResearch/access.js';
import {circuitShapingPlaces,createDynamicCircuitRouter,junctionCircuits} from '../src/dynamicResearch/circuitRouting.js';
import {validateDynamicRequest} from '../src/dynamicResearch/contract.js';
import {planDynamicResearch,DYNAMIC_LIMITS} from '../src/dynamicResearch/planner.js';
import {walkGraph,walkGraphs} from '../src/dynamicResearch/walkingLoops.js';

const anchor={latitude:45,longitude:10};
const request={schemaVersion:3,parserSource:'remoteAI',prompt:'A short loop on quiet forest tracks',anchor,end:null,
  allowJunctionLoop:true,intent:{activityType:'hiking',routeType:'loop',targetDistanceKm:5,difficulty:null},
  understanding:{mustVisitPlaces:[],wishes:['forest'],companions:[]},
  constraints:{maximumDistanceKm:null,maximumDurationMinutes:null,maximumElevationGainMeters:null,hardAvoidances:[]}};
const timestamp='2026-09-10T12:00:00Z';
const junction=(id,lat,lon,tags={})=>[
  {type:'node',id,lat,lon,version:2,timestamp},
  {type:'way',id:id*10,nodes:[id+500,id,id+600],version:1,timestamp,tags:{highway:'track'}},
  {type:'way',id:id*10+1,nodes:[id,id+700],version:2,timestamp,tags:{highway:'path',...tags}}
];
const network=[...junction(1,45.011,10),...junction(2,45.006,10.013),...junction(3,44.994,10.013),...junction(4,44.989,10)];
function lookup(elements=network,observe=()=>{}) {
  return createLoopJunctionLookup({userAgent:'test',now:()=>Date.parse(timestamp),fetchImpl:async(url,init)=>{
    observe(new URLSearchParams(init.body).get('data'));
    return Response.json({osm3s:{timestamp_osm_base:timestamp},elements});
  }});
}
const options={anchor,targetDistanceKm:5};
const shape=async(elements)=>circuitShapingPlaces([{access:{routingTargets:await lookup(elements)(options)}}],'hiking');
function dependencies(route) {
  return {route,routeCandidates:createDynamicCircuitRouter({route}),loopJunctions:lookup(),
    search:async()=>[],interact:async()=>({steps:[]})};
}
function measured({places}) {
  const coordinates=[anchor,...places.map(p=>p.coordinate),anchor].map(p=>[p.longitude,p.latitude]);
  return {accepted:true,path:{points:{coordinates}},statistics:{distanceMeters:5000},limitations:[],
    stopVisits:places.map(p=>({placeId:p.id,targetReached:true}))};
}

test('junction walks require an explicit compatible client and a bounded loop target',()=>{
  assert.deepEqual(validateDynamicRequest(request),request);
  for(const intent of [{targetDistanceKm:1},{targetDistanceKm:21},{targetDistanceKm:null},{activityType:'biking'},{routeType:'pointToPoint'}])
    assert.throws(()=>validateDynamicRequest({...request,intent:{...request.intent,...intent}}));
  assert.throws(()=>validateDynamicRequest({...request,allowJunctionLoop:'true'}));
});

test('one bounded lookup keeps only genuine trail forks with fresh, unrestricted evidence',async()=>{
  const split=junction(8,45.011,10);
  split[1].nodes.shift();
  const gate={type:'node',id:709,lat:45.012,lon:10,version:1,timestamp,tags:{barrier:'gate'}};
  const elements=[...network,...junction(5,45.01,10,{access:'private'}),...junction(6,45.01,10,{'foot:conditional':'no @ (winter)'}),
    ...junction(7,45.01,10,{highway:'residential'}),...split,...junction(9,45.01,10),gate,...junction(10,46,10)];
  let query;
  const targets=await lookup(elements,q=>{query=q;})(options);
  assert.match(query,/way_cnt/);
  assert.doesNotMatch(query,/quiet|forest/);
  assert.deepEqual(targets.map(t=>t.osmId),[1,2,3,4].map(i=>'osm:node:'+i));
  assert.ok(targets.every(t=>t.evidence.length===3&&t.trailJunction));
  await assert.rejects(lookup([...network,network[0]])(options),/invalid_access_evidence/);
  const old=network.map(e=>({...e,timestamp:'2027-01-01T00:00:00Z'}));
  await assert.rejects(lookup(old)(options),/invalid_access_evidence/);
});

test('pair proposals are deterministic, non-collinear and subject to the hard maximum',async()=>{
  const mapped=await shape(network);
  const pairs=junctionCircuits(request,mapped);
  assert.ok(pairs.length>=2&&pairs.length<=3);
  assert.deepEqual(junctionCircuits(request,[...mapped].reverse()),pairs);
  assert.deepEqual(junctionCircuits(request,[mapped[0],mapped[3]]),[]);
  assert.deepEqual(junctionCircuits({...request,constraints:{maximumDistanceKm:2}},mapped),[]);
});

test('a second loop tries two different turns before reusing a busy approach',()=>{
  const centered={...request,anchor:{latitude:0,longitude:0}};
  const turns=[0,55,110,180,245].map(degrees=>{
    const angle=degrees*Math.PI/180;
    return {id:String(degrees),trailJunction:true,coordinate:{
      latitude:Math.cos(angle)*0.0106,longitude:Math.sin(angle)*0.0106
    }};
  });
  const proposals=nodes=>junctionCircuits(centered,nodes).map(pair=>pair.stops.map(p=>p.id).sort());
  // Two of the strongest triangles share the middle junction. The opposite
  // side should get a chance before a retry through that same junction.
  const dense=proposals(turns);
  assert.equal(dense.length,3);
  assert.ok(dense[0].includes('55'));
  assert.deepEqual(dense[1],['180','245']);
  assert.ok(dense[2].includes('55'));
  assert.deepEqual(proposals([...turns].reverse()),dense);
  // A sparse network can still offer two viable circuits with one shared turn.
  assert.deepEqual(proposals(turns.slice(0,3)),[dense[0],dense[2]]);
});

test('automatic circuit retries a rejected line and keeps the accepted geometry through quality review',async()=>{
  let attempts=0,reviewed,accepted;
  const deps=dependencies(async input=>{
    assert.equal(input.places.length,2);
    assert.ok(input.places.every(p=>p.routingRole==='shaping'));
    if(!attempts++)return {accepted:false,reasonCode:'excessive_backtracking'};
    accepted=measured(input);
    return accepted;
  });
  deps.reviewPlan=async context=>{
    reviewed=context;
    return {decision:'complete',summary:'Measured route.',remainingWishes:[],evidenceIds:[]};
  };
  const result=await planDynamicResearch(request,deps);
  assert.deepEqual(reviewed.selectedPlaces,[]);
  assert.deepEqual(result.path,accepted.path);
  assert.deepEqual(result.places,[]);
  assert.deepEqual(result.stopVisits,[]);
  assert.equal(result.plannerSource,'application_selection');
  assert.equal(result.junctionLoop,true);
  assert.equal(result.circuitEvidence.shapingTargets.length,2);
  assert.equal(result.counts.accessChecks,1);
  assert.equal(result.counts.routes,2);
  assert.equal(result.counts.qualityReviews,1);
});

test('a liking from the saved profile is searched for only when no loop without stops works',async()=>{
  const habit={...request,preferences:{desiredFeatures:['viewpoint'],avoidFeatures:[],targetDurationMinutes:null,distanceOrigin:'prompt',preferenceOrigin:'saved_profile'}};
  const run=async(accepted,limits)=>{
    const events=[];
    const deps=dependencies(async input=>{events.push('route');return accepted?measured(input):{accepted:false,reasonCode:'soft_distance_deviation'};});
    deps.search=async({kinds})=>{events.push('search '+kinds);return [];};
    deps.interact=async()=>{events.push('model');return {steps:[]};};
    const result=await planDynamicResearch(habit,deps,limits).catch(error=>error);
    return {events,result};
  };
  const {events,result}=await run(true);
  assert.deepEqual(events,['route']);
  assert.equal(result.junctionLoop,true);
  // A liking is no open wish of this walk.
  assert.deepEqual(result.wishCoverage.items,[]);
  const failed=await run(false,{limits:{...DYNAMIC_LIMITS,routes:3}});
  assert.equal(failed.events[0],'route');
  assert.ok(failed.events.indexOf('search viewpoint')>0);
  assert.ok(failed.events.indexOf('model')>failed.events.indexOf('search viewpoint'));
});

test('a wish for water tries a loop along it first and reports the measured share',async()=>{
  const wish={...request,understanding:{mustVisitPlaces:[],wishes:[],companions:[]},
    preferences:{desiredFeatures:['water'],avoidFeatures:[],targetDurationMinutes:null,distanceOrigin:'prompt',preferenceOrigin:'prompt'}};
  const run=async(water,share)=>{
    const events=[],deps=dependencies(async input=>{events.push('route');return measured(input);});
    // The published tiles know how much of each way runs by the water.
    const load=lookup();
    deps.loopJunctions=async(...args)=>{
      const targets=await load(...args),at=[anchor,...targets.map(t=>t.coordinate)];
      const graph=walkGraph([{nodes:at.map((c,i)=>[i?i:99,Math.round((c.longitude+180)*1e5),Math.round((c.latitude+90)*1e5)]),
        edges:at.map((_,i)=>[i,(i+1)%at.length,1000,0,5,1000,1000,water])}]);
      for(const t of targets)walkGraphs.set(t,graph);
      return targets;
    };
    deps.surroundings=async()=>({forest:0.05,water:share});
    deps.search=async({kinds})=>{events.push('search '+kinds);return [];};
    const result=await planDynamicResearch(wish,deps).catch(error=>error);
    return {events,guide:result.guide};
  };
  const wet=await run(9,0.42);
  assert.deepEqual(wet.events,['route']);
  assert.equal(wet.guide.waterPercent,42);
  assert.equal('forestPercent' in wet.guide,false);
  assert.match(wet.guide.sections.find(s=>s.kind==='finish').text,/42/);
  assert.equal((await run(0,0)).events[0],'search lake,waterfall');
});

test('failures, unavailable maps, ineligible wishes and older clients preserve ordinary selection',async()=>{
  for(const change of [{allowJunctionLoop:undefined},{understanding:undefined},{understanding:{mustVisitPlaces:['Peak']}},
    {understanding:{namedTrails:['Trail']}},{understanding:{companions:['stroller']}},{understanding:{wishKinds:['viewpoint']}},
    {preferences:{desiredFeatures:['water']}},{}]) {
    let lookups=0,turns=0;
    const deps=dependencies(async()=>assert.fail('never route an empty model proposal'));
    deps.loopJunctions=async()=>{lookups++;throw Error('offline');};
    deps.interact=async()=>{turns++;return {steps:[{type:'function_call',name:'route_itinerary',id:'r',arguments:{placeIds:[]}}]};};
    await assert.rejects(planDynamicResearch({...request,...change},deps),{code:'unread_or_unknown_place_id'});
    assert.equal(turns,1);
    assert.equal(lookups,Object.keys(change).length?0:1);
  }
});

test('route reservations leave capacity for a normal correction and cancellation stops the lookup',async()=>{
  let attempts=0,turns=0;
  const deps=dependencies(async()=>{attempts++;return {accepted:false,reasonCode:'soft_distance_deviation'};});
  deps.interact=async()=>{turns++;return {steps:[]};};
  await assert.rejects(planDynamicResearch(request,deps,{limits:{...DYNAMIC_LIMITS,routes:3}}));
  assert.equal(attempts,1);
  assert.equal(turns,1);
  const controller=new AbortController();
  deps.loopJunctions=async()=>{controller.abort();throw Error('stopped');};
  await assert.rejects(planDynamicResearch(request,deps,{signal:controller.signal}),{code:'request_cancelled'});
  assert.equal(turns,1);
});

test('a fresh local extract works during an outage, expired or oversized data falls through to the bounded reader',async t=>{
  const dir=await mkdtemp(join(tmpdir(),'loop-'));
  t.after(()=>rm(dir,{recursive:true,force:true}));
  const file=join(dir,'paths.json');
  const data={osm3s:{timestamp_osm_base:timestamp},elements:network};
  let reads=0;
  const load=createLoopJunctionLookup({userAgent:'test',now:()=>Date.parse(timestamp),snapshot:junctionSnapshot(file),
    fetchImpl:async()=>{reads++;return Response.json(data);}});
  await writeFile(file,JSON.stringify(data));
  assert.equal((await load(options)).length,4);
  assert.equal(reads,0);
  for(const payload of ['{','a'.repeat(262145),JSON.stringify({...data,osm3s:{timestamp_osm_base:'2026-09-01T00:00:00Z'}})]) {
    await writeFile(file,payload);
    assert.equal((await load(options)).length,4);
  }
  assert.equal(reads,3);
});

test('a failed optional lookup still allows an ordinary named itinerary to succeed',async()=>{
  const deps=dependencies(async input=>measured(input));
  const places=[1,2].map((id,i)=>({id:'osm:node:'+id,name:'Stop '+id,category:'viewpoint',coordinate:{latitude:45.01,longitude:10+0.01*i},
    source:{provider:'openstreetmap',url:'https://www.openstreetmap.org/node/'+id}}));
  deps.loopJunctions=async()=>{throw Error('offline');};
  deps.search=async()=>places;
  const steps=[{id:'s',name:'search_places',arguments:{kinds:['viewpoint'],radiusMeters:2500}},
    {id:'r',name:'route_itinerary',arguments:{placeIds:places.map(p=>p.id)}}];
  deps.interact=async()=>({steps:[{type:'function_call',...steps.shift()}]});
  const result=await planDynamicResearch(request,deps);
  assert.equal(result.junctionLoop,undefined);
  assert.deepEqual(result.places.map(p=>p.id),places.map(p=>p.id));
});

test('one additional corridor can remove moderate backtracking without risking the accepted route',async()=>{
  for(const retry of [true,false]) {
    let calls=0;
    const deps=dependencies(async input=>{
      if(calls++===0)return {...measured(input),metrics:{backtrackingRatio:0.21}};
      if(!retry)throw Object.assign(Error('offline'),{code:'routing_unavailable'});
      return {...measured(input),metrics:{backtrackingRatio:0}};
    });
    const result=await planDynamicResearch(request,deps);
    assert.equal(calls,2);
    assert.equal(result.metrics.backtrackingRatio,retry?0:0.21);
  }
});

test('forest loops compare two accepted circuits once and keep the first on missing evidence',async()=>{
  for(const [shares,winner] of [[[0.2,0.7],1],[[0.6,0.62],0],[[0.7,0.2],0],[null,0],[[0.2,NaN],0]]) {
    const paths=[],queries=[];
    const deps=dependencies(async input=>{
      const result=measured(input);
      result.path.details={road_class:[[0,3,'path']],surface:[[0,3,'ground']]};
      paths.push(result.path);
      return result;
    });
    deps.forestLookup=async pair=>{queries.push(pair);return shares;};
    const result=await planDynamicResearch(request,deps);
    assert.equal(paths.length,2);
    assert.deepEqual(queries,[paths]);
    assert.deepEqual(result.path,paths[winner]);
    assert.deepEqual(result.places,[]);
    assert.equal(result.counts.routes,2);
  }
});

test('forest comparison keeps two calls for corrections and tolerates a failed comparison',async()=>{
  for(const routes of [3,5]) {
    let calls=0;
    const deps=dependencies(async input=>{
      if(++calls===2)throw Object.assign(new Error('offline'),{code:'routing_unavailable'});
      return measured(input);
    });
    deps.forestLookup=async paths=>paths.map(()=>0.4);
    const result=await planDynamicResearch(request,deps,{limits:{...DYNAMIC_LIMITS,routes}});
    assert.equal(result.counts.routes,routes===3?1:2);
    assert.ok(result.junctionLoop);
  }
});

test('a configured regional forest lookup can compare circuits during an access outage',async()=>{
  const deps=dependencies(async input=>measured(input));
  const calls=[];
  deps.accessSourceState=()=>'unavailable';
  deps.localForest=true;
  deps.forestLookup=async(paths,{localOnly})=>{
    calls.push([paths.length,localOnly]);
    return [0.25,0.75];
  };
  const result=await planDynamicResearch(request,deps);
  assert.deepEqual(calls,[[2,true]]);
  assert.equal(result.counts.routes,2);
});

test('after a poor accepted loop and a rejected comparison, spare capacity can try one more route',async()=>{
  for(const [routes,expected] of [[4,2],[5,3]]) {
    let calls=0;
    const deps=dependencies(async input=>{
      calls++;
      if(calls===2)return {accepted:false,reasonCode:'excessive_backtracking'};
      return {...measured(input),metrics:{backtrackingRatio:calls===1?0.35:0.01}};
    });
    deps.forestLookup=async paths=>paths.map((_,i)=>i?0.75:0.5);
    const result=await planDynamicResearch(request,deps,{limits:{...DYNAMIC_LIMITS,routes}});
    assert.equal(calls,expected);
    assert.equal(result.metrics.backtrackingRatio,expected===3?0.01:0.35);
  }
});

test('live, cached and snapshot junctions all retain shared-node connectivity without an archive',async()=>{
  const elements=structuredClone(network);
  elements[1].nodes.push(2);
  const payload={osm3s:{timestamp_osm_base:timestamp},elements};
  let reads=0;
  const config={userAgent:'test',now:()=>Date.parse(timestamp),cache:new Map(),
    fetchImpl:async()=>{reads++;return Response.json(payload);}};
  const remote=createLoopJunctionLookup(config);
  for(const read of [remote,remote,createLoopJunctionLookup({...config,snapshot:async()=>payload})]) {
    const routingTargets=await read(options);
    const turns=circuitShapingPlaces([{access:{routingTargets}}],'hiking');
    const connected=connectedTurns({latitude:45.011,longitude:10},turns);
    assert.ok(connected.has('osm:node:2'));
    assert.equal(connected.has('osm:node:3'),false);
  }
  assert.equal(reads,1);
});
