import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {createGraphHopperProvider} from '../src/routing/graphHopperProvider.js';
import {createRouteEndpoint} from '../src/routing/routeEndpoint.js';
import {createLLMFirstPlanningEndpoint} from '../src/llmPlanning/llmFirstPlanningEndpoint.js';
import {validateRouteRequest} from '../src/routing/routeValidation.js';
import {routeError} from '../src/routing/routeErrors.js';
import {PlanningCallLimitError} from '../src/dynamicResearch/callBudget.js';
import {graphHopperResponse, pointToPointRequest, loopRequest, routePath} from './routeTestSupport.js';

const env={GRAPHHOPPER_API_KEY:'offline-fixture-only',NODE_ENV:'test',ROUTE_PROVIDER_ENABLED:'true'};
const geometry=coordinates=>({type:'LineString',coordinates:coordinates.map(point=>[...point])});
function success(points, snaps=points) {
  return graphHopperResponse([routePath({points:geometry(points),snapped_waypoints:geometry(snaps)})]);
}
function providerSequence(responses, options={}) {
  const calls=[];
  const provider=createGraphHopperProvider({env,...options,fetchImpl:async(_url,init)=>{
    const index=calls.length;calls.push({body:JSON.parse(init.body),signal:init.signal});
    assert.ok(index<responses.length,'bounded fixture sequence must not be exceeded');
    const response=responses[index];
    if(typeof response==='function')return response(init);
    return Response.json(response.body,{status:response.status??400});
  }});
  return {provider,calls};
}

for(const region of ['yosemite','stubaital']) {
  const fixture=JSON.parse(readFileSync(new URL(`./fixtures/graphhopper/${region}-failures.json`,import.meta.url)));
  const points=fixture.points.map(([longitude,latitude])=>({longitude,latitude}));
  const request=validateRouteRequest(pointToPointRequest({points}));

  for(const [profile,activity,fallback] of [['hike','hiking','foot'],['hike','trailRunning','foot'],['mtb','biking','bike']]) {
    test(`${region}: unavailable internal ${profile}/${activity} falls back to ${fallback} exactly once`,async()=>{
      // Public requests still accept only foot/bike. Exercise a future/internal
      // provider profile without expanding the app's request contract.
      const preferences={activityType:activity,avoid:['majorRoads'],difficulty:null};
      const {provider,calls}=providerSequence([{body:fixture.unavailableProfile},{status:200,body:success(fixture.points)}]);
      const result=await provider.route({...request,profile,preferences});
      assert.deepEqual(calls.map(c=>c.body.profile),[profile,fallback]);
      assert.deepEqual(calls[1].body,{...calls[0].body,profile:fallback});
      assert.deepEqual(result.paths[0],success(fixture.points).paths[0]);
      assert.equal(calls[0].signal,calls[1].signal);
    });
  }

  for(const missing of ['missingStart','missingEnd'])test(`${region}: ${missing} retries provider snapping without moving source coordinates`,async()=>{
    const snapped=fixture.points.map(([lon,lat])=>[lon+0.0001,lat]);
    const expected=success(snapped,snapped);
    const {provider,calls}=providerSequence([{body:fixture[missing]},{status:200,body:expected}]);
    const result=await provider.route(request,{unsimplifiedGeometry:true});
    assert.deepEqual(calls[1].body,{...calls[0].body,snap_preventions:[]});
    assert.deepEqual(calls[1].body.points,fixture.points);
    assert.equal(calls[1].body.way_point_max_distance,0);
    assert.deepEqual(result.paths[0],expected.paths[0]);
  });

  test(`${region}: combined profile and point failures stay inside three dispatches`,async()=>{
    const {provider,calls}=providerSequence([{body:fixture.unavailableProfile},{body:fixture.missingStart},{status:200,body:success(fixture.points)}]);
    const result=await provider.route({...request,profile:'hike'});
    assert.equal(calls.length,3);assert.equal(result.provider,'graphhopper');
    assert.deepEqual(calls.map(c=>c.body.profile),['hike','foot','foot']);
    assert.deepEqual(calls[2].body.snap_preventions,[]);
  });

  test(`${region}: persistent unroutable point produces an honest app error, no route and no raw provider text`,async()=>{
    const {provider,calls}=providerSequence([{body:fixture.missingStart},{body:fixture.missingEnd}]);
    const logs=[];
    const endpoint=createRouteEndpoint({env,provider,authorizer:{authorize:async()=>({authorized:true,limitsConsumed:true,rateLimitKey:'offline-fixture'})},logger:{info:r=>logs.push(r)}});
    const result=await endpoint(pointToPointRequest({points}));
    assert.equal(calls.length,2);assert.equal(result.statusCode,422);assert.equal(result.payload.error.code,'route_not_found');
    assert.match(result.payload.error.message,/nearby mapped path or trail entrance/);
    assert.equal(result.payload.paths,undefined);
    for(const text of [JSON.stringify(result),JSON.stringify(logs)]) {
      assert.ok(!text.includes('fixture destination'));assert.ok(!text.includes('offline-fixture-only'));assert.ok(!text.includes(String(points[0].latitude)));
    }
  });

  for(const failure of ['outsideCoverage','disconnected'])test(`${region}: ${failure} is terminal without a pointless snapping retry`,async()=>{
    const {provider,calls}=providerSequence([{body:fixture[failure]}]);
    await assert.rejects(provider.route(request),{code:'route_not_found',statusCode:422});
    assert.equal(calls.length,1);
  });

  test(`${region}: absent canonical profile is an honest configuration failure without repeated identical calls`,async()=>{
    const {provider,calls}=providerSequence([{body:fixture.unavailableProfile},{body:fixture.unavailableProfile}]);
    await assert.rejects(provider.route({...request,profile:'hike'}),{code:'configuration_missing',statusCode:503});
    assert.deepEqual(calls.map(c=>c.body.profile),['hike','foot']);
  });

  for(const invalid of ['far_snap','missing_snap','wrong_count'])test(`${region}: ${invalid} cannot become a recovered route`,async()=>{
    const response=success(fixture.points);
    if(invalid==='far_snap')response.paths[0].snapped_waypoints.coordinates[0]=[fixture.points[0][0]+0.1,fixture.points[0][1]];
    if(invalid==='missing_snap')delete response.paths[0].snapped_waypoints;
    if(invalid==='wrong_count')response.paths[0].snapped_waypoints.coordinates.pop();
    const {provider,calls}=providerSequence([{body:fixture.missingStart},{status:200,body:response}]);
    await assert.rejects(provider.route(request),{code:'route_not_found',statusCode:422});
    assert.equal(calls.length,2);
  });
}

for(const [status,code] of [[401,'configuration_missing'],[403,'configuration_missing'],[429,'routing_rate_limited'],[500,'routing_unavailable']])test(`HTTP ${status} cannot trigger profile or snap retries`,async()=>{
  const {provider,calls}=providerSequence([{status,body:{message:'Unknown profile; Cannot find point 0'}}]);
  await assert.rejects(provider.route({...validateRouteRequest(pointToPointRequest()),profile:'hike'}),{code});
  assert.equal(calls.length,1);
});

test('cancellation prevents a fallback dispatch',async()=>{
  const controller=new AbortController();
  const {provider,calls}=providerSequence([()=>{controller.abort();return Response.json({message:'Cannot find point 0'},{status:400});}]);
  await assert.rejects(provider.route(validateRouteRequest(pointToPointRequest()),{signal:controller.signal}),{code:'request_cancelled'});
  assert.equal(calls.length,1);
});

test('recovery shares the original timeout and cleans it up once',async()=>{
  let expire,timers=0,cleared=0;
  const {provider,calls}=providerSequence([{body:{message:'Cannot find point 0'}},()=>{expire();return Response.json(graphHopperResponse());}],{
    setTimeoutImpl:callback=>{timers++;expire=callback;return 1;},clearTimeoutImpl:()=>{cleared++;}
  });
  await assert.rejects(provider.route(validateRouteRequest(pointToPointRequest())),{code:'route_timed_out'});
  assert.equal(timers,1);assert.equal(cleared,1);assert.equal(calls.length,2);assert.equal(calls[0].signal,calls[1].signal);
});

test('per-dispatch budget rejection during recovery is preserved without further retries',async()=>{
  const error=new PlanningCallLimitError('graphhopper');
  const {provider,calls}=providerSequence([{body:{message:'Cannot find point 0'}},()=>{throw error;}]);
  await assert.rejects(provider.route(validateRouteRequest(pointToPointRequest())),e=>e===error);
  assert.equal(calls.length,2);
});

for(const [input,output,status] of [['configuration_missing','feature_unavailable',503],['routing_rate_limited','rate_limited',429],['route_not_found','research_no_acceptable_route',422]])test(`planning endpoint maps ${input} to a clear app error`,async()=>{
  const endpoint=createLLMFirstPlanningEndpoint({
    env:{...env,LLM_FIRST_PLANNING_ENABLED:'true',INTENT_PROVIDER_ENABLED:'true'},
    authorizer:{authorize:async()=>({authorized:true,limitsConsumed:true,rateLimitKey:'offline-fixture'})},
    llmPlanGenerator:async()=>assert.fail('unexpected model dispatch'),locationGeocoder:async()=>assert.fail('unexpected geocoding'),
    provider:{route:async()=>assert.fail('unexpected routing')},
    orchestrator:async()=>{throw routeError(input);}
  });
  const result=await endpoint({schemaVersion:1,prompt:'Synthetic route',locale:'en',userLocationHint:null});
  assert.equal(result.statusCode,status);assert.equal(result.payload.error.code,output);assert.equal(result.payload.route,undefined);
});

// Preserve all algorithm fields and activity semantics during recovery; never
// downgrade a cycling route to walking or add fabricated point hints.
for(const mode of ['loop','alternative_route','bike'])test(`${mode} retains routing parameters during point recovery`,async()=>{
  const base=pointToPointRequest();
  if(mode==='loop')Object.assign(base,{routeType:'loop',algorithm:'round_trip',points:[base.points[0]],roundTrip:{distanceMeters:10000,seed:29}});
  if(mode==='alternative_route')Object.assign(base,{algorithm:'alternative_route',alternativeRoute:{maxPaths:2,maxWeightFactor:1.4,maxShareFactor:0.65}});
  if(mode==='bike')base.profile='bike';
  const points=base.points.map(p=>[p.longitude,p.latitude]);
  // Generated round-trip snaps can be far from the sole requested start.
  const pathPoints=mode==='loop'?[points[0],[points[0][0]+0.02,points[0][1]],[points[0][0]+0.02,points[0][1]+0.02],points[0]]:points;
  const snaps=mode==='loop'?pathPoints:points;
  const {provider,calls}=providerSequence([{body:{hints:[{details:'com.graphhopper.util.exceptions.PointNotFoundException'}]}},
    {status:200,body:success(pathPoints,snaps)}]);
  const result=await provider.route(validateRouteRequest(base));
  assert.deepEqual(calls[1].body,{...calls[0].body,snap_preventions:[]});
  assert.equal(result.provider,'graphhopper');assert.deepEqual(result.paths[0].points.coordinates,pathPoints);
  assert.equal(calls[1].body.point_hints,undefined);
});

test('point then profile recovery keeps the relaxed snap request and never exceeds three dispatches',async()=>{
  const request=validateRouteRequest(pointToPointRequest());
  const {provider,calls}=providerSequence([{body:{message:'Cannot find point 0'}},
    {body:{message:'Cannot find profile hike'}},{body:{message:'Cannot find point 0'}}]);
  await assert.rejects(provider.route({...request,profile:'hike'}),{code:'route_not_found'});
  assert.equal(calls.length,3);assert.deepEqual(calls[2].body.snap_preventions,[]);assert.equal(calls[2].body.profile,'foot');
});

test('disconnected foot endpoints get one nearby snap retry without moving the requested points',async()=>{
  const request=validateRouteRequest(pointToPointRequest());
  const points=request.points.map(p=>[p.longitude,p.latitude]);
  const disconnected={body:{hints:[{details:'com.graphhopper.util.exceptions.ConnectionNotFoundException'}]}};
  const context={retryDisconnectedEndpoints:true};
  const nearby=points.map(([lon,lat])=>[lon+0.0001,lat]);
  const {provider,calls}=providerSequence([disconnected,{status:200,body:success(nearby,nearby)}]);
  assert.equal((await provider.route(request,context)).provider,'graphhopper');
  assert.deepEqual(calls[1].body,{...calls[0].body,snap_preventions:[]});

  const distant=points.map(([lon,lat])=>[lon+0.005,lat]);
  const invalid=providerSequence([disconnected,{status:200,body:success(distant,distant)}]);
  await assert.rejects(invalid.provider.route(request,context),{code:'route_not_found'});
  assert.equal(invalid.calls.length,2);

  const stillDisconnected=providerSequence([disconnected,disconnected]);
  await assert.rejects(stillDisconnected.provider.route(request,context),{code:'route_not_found'});
  assert.equal(stillDisconnected.calls.length,2);
});

test('normal provider snapping remains unchanged for the adapters to validate and diagnose',async()=>{
  const request=validateRouteRequest(pointToPointRequest());
  const points=request.points.map(p=>[p.longitude,p.latitude]);
  const snapped=points.map(([lon,lat])=>[lon+0.1,lat]);
  const expected=success(points,snapped);
  const {provider,calls}=providerSequence([{status:200,body:expected}]);
  assert.deepEqual((await provider.route(request)).paths[0],expected.paths[0]);assert.equal(calls.length,1);
});

for(const endpoint of ['first','last'])test(`round-trip recovery rejects a ${endpoint} snap more than 100 m from the start`,async()=>{
  const request=validateRouteRequest(loopRequest());
  const start=request.points.map(p=>[p.longitude,p.latitude])[0];
  const snaps=[start,[start[0]+0.02,start[1]],[start[0]+0.02,start[1]+0.02],start].map(p=>[...p]);
  snaps[endpoint==='first'?0:3][0]+=0.01;
  const {provider,calls}=providerSequence([{body:{message:'Cannot find point 0'}},{status:200,body:success([start,[start[0]+0.02,start[1]],start],snaps)}]);
  await assert.rejects(provider.route(request),error=>{
    assert.equal(error.code,'route_not_found');assert.equal(error.statusCode,422);
    assert.match(error.message,/nearby mapped path or trail entrance/);return true;
  });
  assert.equal(calls.length,2);
});

test('round-trip recovery also accepts a provider response with only its start snap',async()=>{
  const request=validateRouteRequest(loopRequest());
  const start=request.points.map(p=>[p.longitude,p.latitude])[0];
  const response=success([start,[start[0]+0.02,start[1]],start],[start]);
  const {provider,calls}=providerSequence([{body:{message:'Cannot find point 0'}},{status:200,body:response}]);
  assert.deepEqual((await provider.route(request)).paths[0],response.paths[0]);assert.equal(calls.length,2);
});

for(const mode of ['pointToPoint','round_trip'])test(`${mode}: empty recovery snaps are route_not_found with access-point guidance`,async()=>{
  const request=validateRouteRequest(mode==='round_trip'?loopRequest():pointToPointRequest());
  const points=request.points.map(p=>[p.longitude,p.latitude]);
  const response=success(points.length===1?[points[0],[points[0][0]+0.02,points[0][1]],points[0]]:points,[]);
  const {provider,calls}=providerSequence([{body:{message:'Cannot find point 0'}},{status:200,body:response}]);
  await assert.rejects(provider.route(request),error=>{
    assert.equal(error.code,'route_not_found');assert.equal(error.statusCode,422);
    assert.match(error.message,/nearby routable access point/);return true;
  });assert.equal(calls.length,2);
});
