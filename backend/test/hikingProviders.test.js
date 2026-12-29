import assert from 'node:assert/strict';
import test from 'node:test';
import {createLLMFirstPlanningEndpoint} from '../src/llmPlanning/llmFirstPlanningEndpoint.js';
import {hikingProviderFor, routingName,settleHeights} from '../src/routing/hikingProviders.js';
import {createDynamicDependencies} from '../src/dynamicResearch/composition.js';
import {validateDynamicRequest} from '../src/dynamicResearch/contract.js';
import {createDynamicItineraryRouter} from '../src/dynamicResearch/routing.js';
import {buildGuideFacts, deterministicGuideSections} from '../src/dynamicResearch/guideStory.js';
import {distanceMeters} from '../src/dynamicResearch/places.js';

const points = [[-4.7,57.2],[-4.68,57.21],[-4.7,57.22],[-4.72,57.21],[-4.7,57.2]]
  .map(([longitude,latitude]) => ({longitude,latitude}));
const request = validateDynamicRequest({schemaVersion:3, parserSource:'remoteAI', prompt:'Offline hike', locale:'de',
  anchor:points[0], end:null, clientFeatures:['hiking_providers'],
  intent:{activityType:'hiking',routeType:'loop',difficulty:null,targetDistanceKm:6},
  constraints:{maximumDistanceKm:null,maximumElevationGainMeters:null,maximumDurationMinutes:null,hardAvoidances:[]}});
const places = points.slice(1,-1).map((coordinate,i) => ({coordinate,id:'osm:node:'+(i+1)}));
const provider = {route:async () => assert.fail('Unexpected GraphHopper call')};
const envFor = id => ({AI_PROVIDER:'google', GOOGLE_MODEL:'gemini-3.8-flash', GOOGLE_API_KEY:'synthetic',
  DYNAMIC_RESEARCH_USER_AGENT:'Wanderful offline fixture', DYNAMIC_HIKING_PROVIDER:id,
  OPENROUTESERVICE_API_KEY:'synthetic-ors', GEOAPIFY_API_KEY:'synthetic-geo-fixture'});
const select = (id,fetchImpl) => hikingProviderFor({env:envFor(id), request, provider, fetchImpl});
const query = {profile:'foot',points,locale:'de'};

// Provider-shaped fixtures for the same route. Geoapify splits a maneuver into
// two surface intervals and restarts its vertex indices on each leg.
function fixture(id, stops = points) {
  const coordinates = stops.map(({longitude,latitude},i) => [longitude,latitude,i%2 ? 80 : 50]);
  const lengths = stops.slice(1).map((point,i) => distanceMeters(point,stops[i]));
  const total = lengths.reduce((a,b) => a+b,0);
  const duration = lengths.length * 1000;
  if (id === 'openrouteservice') {
    const segments = lengths.map((distance,i) => ({steps:[
      {type:11,way_points:[i,i+1],instruction:'Losgehen',name:'Weg',distance,duration:1000},
      {type:10,way_points:[i+1,i+1],instruction:'Ankunft',distance:0,duration:0}
    ]}));
    return {features:[{geometry:{type:'LineString',coordinates},properties:{
      summary:{distance:total,duration},ascent:60,descent:60,segments,way_points:stops.map((_,i)=>i),
      extras:{surface:{values:[[0,lengths.length,10]]},waytype:{values:[[0,lengths.length,4]]},
        traildifficulty:{values:[[0,lengths.length,1]]}}
    }}]};
  }
  const lines = lengths.map((_,i) => {
    const a=coordinates[i], b=coordinates[i+1];
    return [a.slice(0,2),[(a[0]+b[0])/2,(a[1]+b[1])/2],b.slice(0,2)];
  });
  const legs = lengths.map((distance,i) => ({elevation:[coordinates[i][2],65,coordinates[i+1][2]],steps:[
    {from_index:0,to_index:1,instruction:{type:'StartAt',text:'Losgehen'},distance:distance/2,time:500,surface:'gravel',road_class:'service_other'},
    {from_index:1,to_index:2,distance:distance/2,time:500,surface:'dirt',road_class:'service_other'},
    {from_index:2,to_index:2,instruction:{type:'DestinationReached',text:'Ankunft'},distance:0,time:0}
  ]}));
  return {features:[{geometry:{type:'MultiLineString',coordinates:lines},properties:{legs,distance:total,time:duration}}]};
}

test('small height errors no longer count as ascent, real climbs and both ends stay',()=>{
  // 10 km, a point every 20 m, and an error of up to 4 m on each height.
  const walk=height=>Array.from({length:501},(_,i)=>[10+i*20/71474,50,height(i*20)]);
  const wobble=m=>4*Math.sin(m*1.7);
  const slope=settleHeights(walk(m=>200+m*0.05)),noisy=settleHeights(walk(m=>200+m*0.05+wobble(m)));
  assert.ok(Math.abs(slope.ascend-500)<1&&slope.descend===0);
  const raw=walk(m=>200+m*0.05+wobble(m)).reduce((sum,p,i,all)=>sum+(i?Math.max(0,p[2]-all[i-1][2]):0),0);
  assert.ok(raw>900);
  assert.ok(Math.abs(noisy.ascend-500)<25);
  assert.equal(noisy.coordinates[0][2],200);
  assert.equal(noisy.coordinates.at(-1)[2],700+wobble(10000));
  assert.ok(Math.abs(noisy.ascend-noisy.descend-(noisy.coordinates.at(-1)[2]-200))<1e-6);
  // Five hills of 100 m: each loses only its very top and bottom.
  const hills=settleHeights(walk(m=>300-50*Math.cos(m*Math.PI/1000)));
  assert.ok(hills.ascend>485&&hills.ascend<=500);
  assert.deepEqual(hills.coordinates.map(p=>p.slice(0,2)),walk(()=>0).map(p=>p.slice(0,2)));
  // Repeated points, two points and the date line.
  assert.deepEqual(settleHeights([[10,50,5],[10,50,9]]),{coordinates:[[10,50,5],[10,50,9]],ascend:4,descend:0});
  assert.ok(Math.abs(settleHeights([[179.999,0,0],[-179.999,0,50],[-179.99,0,0]]).ascend-50)<25);
  assert.throws(()=>settleHeights([[10,50,5],[10.1,50]]),{code:'routing_unavailable'});
});
test('only capable hiking clients select an alternative, with a closed server configuration', () => {
  const env = envFor('openrouteservice');
  for (const options of [{env:{}},{callBudget:{}},{onPrivateReplay:()=>{}},
    {request:{...request,clientFeatures:undefined}},...['biking','trailRunning'].map(activityType=>({request:{...request,intent:{activityType}}})),
    ...['wheelchair','stroller'].map(c=>({request:{...request,understanding:{companions:[c]}}}))]) {
    assert.equal(hikingProviderFor({env,request,provider,...options}),provider);
  }
  for(const id of ['other','openrouteservice','geoapify']) {
    assert.throws(()=>hikingProviderFor({env:{DYNAMIC_HIKING_PROVIDER:id},request,provider}),{code:'configuration_missing'});
  }
  assert.throws(()=>validateDynamicRequest({...request,clientFeatures:['hiking_providers','stop_free_loop']}));
  assert.throws(()=>validateDynamicRequest({...request,intent:{...request.intent,activityType:'biking'}}));
  assert.throws(()=>validateDynamicRequest({...request,provider:'geoapify'}));
});

test('only a hike on openrouteservice gets the application fallback and its own routes by default',()=>{
  const of=(id,change={},ask=request)=>{const {applicationFallback,fallbackRoutes}=createDynamicDependencies({env:{...envFor(id),...change},request:ask,provider,fetchImpl:async()=>assert.fail()});
    return [applicationFallback,fallbackRoutes];};
  assert.deepEqual(of('openrouteservice'),[true,2]);
  assert.deepEqual(of('openrouteservice',{DYNAMIC_RESEARCH_APPLICATION_FALLBACK:'disabled'}),[false,2]);
  assert.deepEqual(of('geoapify'),[false,undefined]);
  assert.deepEqual(of('geoapify',{DYNAMIC_RESEARCH_APPLICATION_FALLBACK:'enabled'}),[true,undefined]);
  assert.deepEqual(of('openrouteservice',{},{...request,intent:{...request.intent,activityType:'biking'}}),[false,undefined]);
});

for (const id of ['openrouteservice','geoapify']) {
  test(id+' uses the hiking profile, real leg offsets, locale, heights, stops and source', async () => {
    let calls=0, sent;
    const deps=createDynamicDependencies({env:envFor(id),request,provider,fetchImpl:async(url,init)=>{
      calls++;
      sent={url,init};
      return Response.json(fixture(id));
    }});
    const result=await deps.route({request,places});
    assert.equal(calls,1);
    assert.equal(sent.init.redirect,'error');
    if(id==='openrouteservice') {
      assert.equal(sent.url.href,'https://api.heigit.org/openrouteservice/v2/directions/foot-hiking/geojson');
      assert.equal(sent.init.headers.Authorization,'synthetic-ors');
      const body=JSON.parse(sent.init.body);
      assert.equal(body.language,'de');
      assert.deepEqual(body.coordinates,points.map(p=>[p.longitude,p.latitude]));
      assert.equal(body.elevation,true);
      assert.equal(body.instructions,true);
    } else {
      assert.equal(sent.url.origin,'https://api.geoapify.com');
      assert.equal(sent.url.pathname,'/v1/routing');
      assert.equal(sent.url.searchParams.get('mode'),'hike');
      assert.equal(sent.url.searchParams.get('lang'),'de');
      assert.equal(sent.url.searchParams.get('waypoints'),points.map(p=>[p.latitude,p.longitude].join(',')).join('|'));
    }
    assert.equal(result.accepted,true,result.reasonCode);
    assert.equal(result.geometryProvider,id);
    // Two climbs of 30 m, slightly rounded off where the heights are averaged.
    const gain=result.statistics.elevationGainMeters;
    assert.ok(gain>56&&gain<60);
    // openrouteservice ignores the climb, so its time follows the hiking formula.
    const flat=result.statistics.distanceMeters/4000,climb=gain/300+gain/500;
    const seconds=id==='geoapify'?4000:(Math.max(flat,climb)+Math.min(flat,climb)/2)*3600;
    assert.ok(Math.abs(result.statistics.durationSeconds-seconds)<1);
    assert.equal(result.waypointChecks.length,5);
    assert.equal(result.path.instructions[1].sign,5);
    assert.equal(result.path.instructions.at(-1).sign,4);
    assert.ok(Math.abs(result.path.instructions[0].time-seconds*250)<2);
    assert.deepEqual(result.path.instructions[2].interval,id==='geoapify'?[2,4]:[1,2]);
    assert.equal(result.path.details.surface[0][2],'gravel');
    const facts=buildGuideFacts({...result,request,coverage:{language:'de',items:[]}});
    assert.equal(facts.providers[0],id);
    assert.equal(facts.ways?.trailPercent,id==='geoapify'?undefined:100);
    const guide=JSON.stringify(deterministicGuideSections(facts));
    assert.ok(guide.includes(routingName(id)));
    assert.equal(guide.includes('DIN 33466'),id==='openrouteservice');
    assert.doesNotMatch(guide+JSON.stringify(result),/GraphHopper|synthetic/i);
  });

  test(id+' handles direct hikes and applies common hard limits and waypoint checks',async()=>{
    const route=createDynamicItineraryRouter({provider:select(id,async()=>Response.json(fixture(id)))});
    const direct=createDynamicItineraryRouter({provider:select(id,async()=>Response.json(fixture(id,points.slice(0,2))))});
    const result=await direct({request:{...request,end:points[1],intent:{...request.intent,routeType:'pointToPoint',targetDistanceKm:null}},places:[]});
    assert.equal(result.accepted,true,result.reasonCode);
    for(const constraints of [{maximumElevationGainMeters:20},{maximumDurationMinutes:10},{maximumDistanceKm:2}]) {
      assert.equal((await route({request:{...request,constraints},places})).reasonCode,'hard_constraint_exceeded');
    }
    const avoid=await route({request:{...request,constraints:{hardAvoidances:['majorRoads']}},places});
    assert.equal(avoid.accepted,id==='openrouteservice');
    const moved=structuredClone(places);
    moved[0].coordinate.longitude+=0.01;
    assert.equal((await route({request,places:moved})).accepted,false);
    const mixed=createDynamicItineraryRouter({provider:{id,route:async()=>({...await select(id,async()=>Response.json(fixture(id))).route(query),provider:'graphhopper'})}});
    assert.equal((await mixed({request,places})).reasonCode,'invalid_provider_provenance');
  });

  test(id+' rejects malformed geometry, incomplete elevations and missing instructions',async()=>{
    const mutations=id==='openrouteservice' ? [
      f=>f.properties.way_points[1]=0, f=>delete f.properties.summary.distance,
      f=>f.geometry.coordinates[1].pop(), f=>f.properties.segments[0].steps=[]
    ] : [
      f=>f.geometry.coordinates[1][0][0]+=0.1, f=>f.properties.legs[0].elevation.pop(),
      f=>f.properties.legs[0].steps[1].from_index=0, f=>f.properties.legs[0].steps=[]
    ];
    for(const mutate of mutations) {
      const data=fixture(id);
      mutate(data.features[0]);
      await assert.rejects(select(id,async()=>Response.json(data)).route(query),{code:'routing_unavailable'});
    }
  });

  test(id+' bounds provider responses, honors cancellation and keeps errors credential-free',async()=>{
    for(const [status,code] of [[401,'configuration_missing'],[429,'routing_rate_limited'],[500,'routing_unavailable']]) {
      await assert.rejects(select(id,async()=>new Response('private error',{status})).route(query),{code});
    }
    await assert.rejects(select(id,async()=>new Response('x',{headers:{'content-length':'3000000'}})).route(query),{code:'routing_unavailable'});
    await assert.rejects(select(id,async()=>assert.fail()).route(query,{signal:AbortSignal.abort()}),{code:'request_cancelled'});
    await assert.rejects(select(id,async url=>{throw new Error('synthetic '+url);}).route(query),error=>{
      assert.equal(error.code,'routing_unavailable');
      assert.doesNotMatch(error.stack+JSON.stringify(error),/synthetic|apiKey/);
      return true;
    });
  });
}

test('one planning endpoint keeps the selected hiking service scoped to each request',async()=>{
  const env = {...envFor('openrouteservice'),NODE_ENV:'test',LLM_FIRST_PLANNING_ENABLED:'true',
    INTENT_PROVIDER_ENABLED:'true',ROUTE_PROVIDER_ENABLED:'true',DYNAMIC_RESEARCH_ENABLED:'true',
    DYNAMIC_RESEARCH_BUDGET_APPROVAL_ID:'offline-fixture-only',DYNAMIC_RESEARCH_DAILY_REQUEST_LIMIT:'2',
    ROUTE_GLOBAL_MAX_COST:'24',APP_ATTEST_INSTALLATION_MAX_COST:'24',
    ROUTE_GLOBAL_WINDOW_SECONDS:'86400',APP_ATTEST_INSTALLATION_WINDOW_SECONDS:'86400',
    DYNAMIC_RESEARCH_ROUTE_VARIANTS:'disabled'};
  delete env.GEOAPIFY_API_KEY;
  const calls=[];
  const ids=places.map(p=>p.id);
  const fetchImpl=async(url,init)=>{
    const u=new URL(url);
    if(u.hostname==='overpass-api.de') {
      return Response.json({osm3s:{timestamp_osm_base:new Date().toISOString()},
        elements:places.map(({coordinate},i)=>({type:'node',id:i+1,version:1,timestamp:'2020-01-01T00:00:00Z',
          lat:coordinate.latitude,lon:coordinate.longitude,tags:{name:'Fixture '+(i+1),tourism:'viewpoint'}}))});
    }
    if(u.hostname==='generativelanguage.googleapis.com'){
      const review=JSON.parse(init.body).tools.some(t=>t.name==='review_route_quality');
      return Response.json({status:'requires_action',steps:[{type:'function_call',id:review?'quality':'route',
        name:review?'review_route_quality':'route_itinerary',arguments:review?
          {decision:'partial',summary:'Measured loop.',remainingWishes:['Access remains unverified.'],evidenceIds:ids}:
          {placeIds:ids}}]});
    }
    if(u.hostname==='api.heigit.org'){
      calls.push('openrouteservice');
      return Response.json(fixture('openrouteservice'));
    }
    throw new Error('Unmocked upstream');
  };
  const endpoint=createLLMFirstPlanningEndpoint({env,fetchImpl,authorizer:{authorize:async()=>({
    authorized:true,limitsConsumed:true,rateLimitKey:'offline',release:async()=>{}})},
    provider:{route:async q=>{
      calls.push('graphhopper');
      const response=await select('openrouteservice',async()=>Response.json(fixture('openrouteservice'))).route(q);
      return {...response,provider:'graphhopper'};
    }}});
  const body={...request,prompt:'A loop with viewpoints.',locale:'en'};
  for(const id of ['openrouteservice','graphhopper']){
    if(id==='graphhopper')delete body.clientFeatures;
    const result=await endpoint(body);
    assert.equal(result.statusCode,200,JSON.stringify(result.payload.error));
    assert.equal(result.payload.route.geometryProvider,id);
    assert.equal(result.payload.route.guide.providers[0],id);
    assert.deepEqual(result.payload.route.places.map(p=>p.id),ids);
    assert.equal(result.payload.route.qualityReview.decision,'partial');
  }
  assert.deepEqual(calls,['openrouteservice','graphhopper']);
});

test('wrong provider profiles or missing evidence cannot stand in for a valid hike',async()=>{
  for (const id of ['openrouteservice','geoapify']) {
    const data=fixture(id);
    if(id==='openrouteservice')data.metadata={query:{profile:'driving-car'}};
    else data.features[0].properties.mode='drive';
    await assert.rejects(select(id,async()=>Response.json(data)).route(query),{code:'routing_unavailable'});
    await assert.rejects(select(id,async()=>assert.fail()).route({...query,profile:'bike'}),{code:'invalid_request'});
  }
});

test('missing network points stay explicit and difficult trails do not qualify as easy',async()=>{
  const missing=select('openrouteservice',async()=>Response.json({error:{code:2010}},{status:404}));
  const failed=await createDynamicItineraryRouter({provider:missing})({request,places});
  assert.equal(failed.reasonCode,'route_point_not_found');
  const data=fixture('openrouteservice');
  data.features[0].properties.extras.traildifficulty.values=[[0,4,3]];
  const route=createDynamicItineraryRouter({provider:select('openrouteservice',async()=>Response.json(data))});
  const result=await route({request:{...request,intent:{...request.intent,difficulty:'easy'}},places});
  assert.equal(result.reasonCode,'difficulty_evidence_conflict');
});

test('both hiking adapters reject a loop made entirely of a path and its reverse',async()=>{
  const stops=[points[0],points[1],points[2],points[1],points[0]];
  for(const id of ['openrouteservice','geoapify']){
    const route=createDynamicItineraryRouter({provider:select(id,async()=>Response.json(fixture(id,stops)))});
    const result=await route({request,places:places.map((p,i)=>({...p,coordinate:stops[i+1]}))});
    assert.equal(result.accepted,false);
    assert.equal(result.reasonCode,'excessive_backtracking');
  }
});

test('a partially classified route cannot be described as entirely on roads',()=>{
  const facts=buildGuideFacts({request,geometryProvider:'geoapify',coverage:{language:'en',items:[]},
    path:{points:{coordinates:points.map(p=>[p.longitude,p.latitude,50])},details:{road_class:[[0,3,'residential']]}},
    statistics:{distanceMeters:6500,durationSeconds:4000}});
  assert.equal(facts.ways,null);
});

test('Geoapify preserves continuous geometry across missing step rows without filling missing facts',async()=>{
  const data=fixture('geoapify');
  const f=data.features[0], leg=f.properties.legs[1];
  leg.steps.splice(1,1);
  const route=createDynamicItineraryRouter({provider:select('geoapify',async()=>Response.json(data))});
  const result=await route({request,places});
  assert.equal(result.accepted,true,result.reasonCode);
  assert.equal(result.path.points.coordinates.length,9);
  assert.deepEqual(result.path.instructions[2].interval,[2,3]);
  assert.deepEqual(result.path.instructions[3].interval,[4,4]);
  assert.equal(result.path.details.surface.some(([a,b])=>a<=3&&b>=4),false);
  assert.equal(result.waypointChecks.length,5);
});

for(const id of ['geoapify','openrouteservice'])test(id+' validates all seven positions but announces only three highlights',async()=>{
  const stops=Array.from({length:7},(_,i)=>({latitude:51,longitude:10+i*0.015}));
  const trip={...request,prompt:'Three-day hike',anchor:stops[0],end:stops[6],intent:{...request.intent,routeType:'pointToPoint',targetDistanceKm:null}};
  const internal=stops.slice(1,-1).map((coordinate,i)=>{
    const id='osm:node:'+(i+1);
    return {coordinate,id,...([1,2].includes(i)?{routingRole:'shaping',trailJunction:true,source:{provider:'openstreetmap'},
      access:{state:'unknown',evidence:[{id,coordinate}]}}:{})};
  });
  let calls=0;
  const route=createDynamicItineraryRouter({provider:select(id,async(url,init)=>{
    calls++;
    assert.equal(id==='geoapify'?url.searchParams.get('waypoints').split('|').length:JSON.parse(init.body).coordinates.length,7);
    return Response.json(fixture(id,stops));
  })});
  const input={request:trip,places:internal};
  assert.equal((await route(input)).reasonCode,'too_many_places');
  for(const places of [internal.map(p=>({...p,routingRole:undefined})),internal.map(p=>({...p,access:null})),
    [...internal,internal[1]]])assert.equal((await route({...input,places},{hikingCorridor:true})).reasonCode,'too_many_places');
  assert.equal(calls,0);
  const r=await route(input,{hikingCorridor:true});
  assert.equal(r.accepted,true,r.reasonCode);
  assert.equal(r.waypointChecks.length,7);
  assert.equal(r.path.instructions.filter(i=>i.sign===5).length,3);
  assert.equal(r.path.instructions.at(-1).sign,4);
  const shifted=internal.map((p,i)=>i===1?{...p,coordinate:{...p.coordinate,latitude:51.01}}:p);
  assert.equal((await route({...input,places:shifted},{hikingCorridor:true})).accepted,false);
});

test('a few metres of state road keep an openrouteservice hike, construction does not',async()=>{
  const routed=async waytype=>{
    const answer=fixture('openrouteservice');
    answer.features[0].properties.extras.waytype.values=waytype;
    return createDynamicItineraryRouter({provider:select('openrouteservice',async()=>Response.json(answer))})({request,places});
  };
  const result=await routed([[0,1,1],[1,4,4]]);
  assert.equal(result.accepted,true,result.reasonCode);
  assert.deepEqual(result.path.details.road_class,[[0,1,'primary'],[1,4,'path']]);
  assert.equal((await routed([[0,1,10],[1,4,4]])).accepted,false);
});

test('loops can use another service than tours',async()=>{
  const env={...envFor('openrouteservice'),DYNAMIC_HIKING_LOOP_PROVIDER:'geoapify'};
  const tour={...request,intent:{...request.intent,routeType:'pointToPoint'}};
  assert.equal(hikingProviderFor({env,request,provider}).id,'geoapify');
  assert.equal(hikingProviderFor({env,request:tour,provider}).id,'openrouteservice');
  assert.equal(hikingProviderFor({env:{...env,DYNAMIC_HIKING_LOOP_PROVIDER:''},request,provider}).id,'openrouteservice');
  assert.equal(hikingProviderFor({env:{...env,DYNAMIC_HIKING_LOOP_PROVIDER:'graphhopper'},request,provider}),provider);
});

test('openrouteservice follows a planned loop through extra points that stay internal',async()=>{
  const turns=[1,3].map((i,k)=>({...places[i-1],routingRole:'shaping',trailJunction:true,id:'osm:node:'+(k+1),source:{provider:'openstreetmap'}}));
  // The first point bends the line, the second lies halfway on a straight leg.
  const half={longitude:(points[3].longitude+points[4].longitude)/2,latitude:(points[3].latitude+points[4].latitude)/2};
  const pins=[[],[points[2]],[half]],whole=[...points.slice(0,4),half,points[4]];
  const sent=[];
  const routed=id=>createDynamicItineraryRouter({provider:select(id,async(url,init)=>{
    const count=id==='geoapify'?url.searchParams.get('waypoints').split('|').length:JSON.parse(init.body).coordinates.length;
    sent.push(count);
    return Response.json(fixture(id,count===6?whole:[points[0],points[1],points[3],points[4]]));
  })})({request:{...request,intent:{...request.intent,targetDistanceKm:null}},places:turns,loopPins:()=>pins});
  const result=await routed('openrouteservice');
  assert.equal(result.accepted,true,result.reasonCode);
  assert.equal(result.waypointChecks.length,4);
  assert.deepEqual(result.stopVisits.map(v=>v.placeId),turns.map(p=>p.id));
  // No turn of ours is announced as reached. Only where the way bends is there a new instruction.
  assert.deepEqual(result.path.instructions.map(i=>[i.sign,i.interval]),[[0,[0,1]],[0,[1,2]],[0,[2,3]],[0,[3,5]],[4,[5,5]]]);
  const sum=key=>result.path.instructions.reduce((total,i)=>total+i[key],0);
  assert.ok(Math.abs(sum('distance')-result.path.distance)<1);
  assert.ok(Math.abs(sum('time')-result.path.time)<=6);
  assert.equal(JSON.stringify(result).includes('snapped_waypoints'),false);
  // Geoapify charges for every point and gets the two turns only.
  await routed('geoapify');
  assert.deepEqual(sent,[6,4]);
  // A request never exceeds the 25 points a route may have.
  await assert.rejects(select('openrouteservice',async()=>assert.fail()).route({...query,points:Array(27).fill(points[0])},
    {shapingIndices:Array.from({length:24},(_,i)=>i)}),{code:'invalid_request'});
});
