import test from 'node:test';
import assert from 'node:assert/strict';
import {fileURLToPath} from 'node:url';
import {bikeMetrics,compareSummaries,loadCases,markdownReport,researchRequest,routeMetrics,runBench,selectCases,summarize,understandingChecks} from '../evaluation/routeQualityBench/bench.js';
import {planDynamicResearch} from '../src/dynamicResearch/planner.js';
import {sanitizeIntent} from '../src/parseIntent.js';

const casesPath=fileURLToPath(new URL('../evaluation/routeQualityBench/cases.json',import.meta.url));
const anchor={latitude:51.8668,longitude:10.6787};
const caseDef={id:'offline-waterfall',prompt:'Ich will unbedingt einen Wasserfall sehen, 12 km Runde ab Ilsenburg',locale:'de',anchor,tags:['offline'],
  expect:{routeType:'loop',targetDistanceKm:12,wishKinds:['waterfall'],requiredWishKinds:['waterfall'],notAvoidFeatures:['steepClimbs']}};
// The real sanitiser turns a model answer into the intent the app receives.
const intentFor=prompt=>sanitizeIntent({activityType:'hiking',routeType:'loop',startLocationQuery:'Ilsenburg',endLocationQuery:null,regionQuery:null,
  targetDistanceKm:12,targetDurationMinutes:null,difficulty:null,desiredFeatures:['water'],avoidFeatures:[],transportMode:'walking',rawPrompt:prompt,
  parserSource:'remoteAI',confidence:0.9,understanding:{wishKinds:['waterfall'],requiredWishKinds:['waterfall']}},prompt);

test('every bench case is well formed and builds a valid research request',()=>{
  const cases=loadCases(casesPath);
  assert.ok(cases.length>=25);
  for(const c of cases)assert.doesNotThrow(()=>researchRequest(c,{routeType:c.expect.routeType??null,activityType:'hiking',startLocationQuery:'Ort',understanding:{}}),c.id);
  assert.deepEqual(selectCases(cases,{tags:['required']}).map(c=>c.id).sort(),['blackforest-triberg-must-waterfall','harz-ilsenburg-must-waterfall']);
  assert.equal(selectCases(cases,{limit:3}).length,3);
});

test('understanding checks accept extra values, tolerate everyday sizes and catch forbidden ones',()=>{
  const checks=understandingChecks(caseDef.expect,intentFor(caseDef.prompt));
  assert.ok(checks.every(c=>c.pass),JSON.stringify(checks.filter(c=>!c.pass)));
  const wrong=understandingChecks({targetDurationMinutes:210,notDesiredFeatures:['forest'],activityType:'trailRunning'},
    {activityType:'hiking',targetDurationMinutes:200,desiredFeatures:['Forest'],understanding:{}});
  assert.deepEqual(wrong.map(c=>[c.field,c.pass]),[['targetDurationMinutes',true],['notDesiredFeatures',false],['activityType',false]]);
});

const waterfall={id:'osm:node:1',name:'Ilsefälle',category:'waterfall',coordinate:{latitude:51.84,longitude:10.66},source:{provider:'openstreetmap',url:'https://www.openstreetmap.org/node/1'}};
const through=places=>[[anchor.longitude,anchor.latitude],...places.map(p=>[p.coordinate.longitude,p.coordinate.latitude]),[anchor.longitude,anchor.latitude]];
const call=(id,name,args)=>({type:'function_call',id,name,arguments:args});
const offlineDeps=()=>({search:async()=>[waterfall],
  interact:async history=>history.some(h=>h.type==='function_result')?{steps:[]}:{steps:[call('r','route_itinerary',{placeIds:[waterfall.id]})]},
  route:async({places})=>({accepted:true,path:{points:{coordinates:through(places)},details:{road_class:[[0,1,'residential'],[1,places.length+1,'path']]}},
    statistics:{distanceMeters:12600,durationSeconds:12600,elevationGainMeters:380},metrics:{backtrackingRatio:0.12},limitations:[]}),
  reviewPlan:async c=>({decision:'complete',summary:'Passt.',remainingWishes:[],evidenceIds:c.selectedPlaces.map(p=>p.id)})});

test('the bench runs the real planner and records only measurements and closed states',async()=>{
  let clock=0;const now=()=>(clock+=500);
  const failing={...caseDef,id:'offline-failure'};
  // The first case runs the real planner; the second stands in for a planner that times out.
  let planCalls=0;
  const results=await runBench([caseDef,failing],{researchMode:'mapped_places',now,
    parseIntent:async({prompt})=>intentFor(prompt),
    plan:(request,{signal})=>++planCalls===2
      ?Promise.reject(Object.assign(new Error('x'),{code:'research_timed_out',privatePlannerStage:'planner_route'}))
      :planDynamicResearch(request,offlineDeps(),{signal})});
  const [ok,failed]=results;
  assert.equal(ok.state,'routed');assert.equal(ok.parserSource,'remoteAI');
  assert.deepEqual([ok.understanding.passed,ok.understanding.total],[5,5]);
  assert.equal(ok.route.distanceKm,12.6);assert.equal(ok.route.targetDistanceDeviation,0.05);
  assert.equal(ok.route.backtrackingRatio,0.12);assert.ok(ok.route.streetShare>0&&ok.route.streetShare<1);
  assert.deepEqual(ok.route.required,{total:1,onRoute:1});assert.deepEqual(ok.route.wishKinds.onRoute,1);
  assert.equal(ok.route.plannerSource,'gemini_tools');assert.equal(ok.route.qualityDecision,'complete');
  assert.deepEqual([failed.state,failed.failureCode,failed.failureStage],['plan_failed','research_timed_out','planner_route']);
  // No geometry, coordinates or provider bodies leave the bench.
  const text=JSON.stringify(results);
  assert.ok(!text.includes('coordinates')&&!text.includes('10.66'));

  const summary=summarize(results,{label:'offline'});
  assert.equal(summary.routedRate,0.5);assert.equal(summary.requiredOnRouteRate,1);assert.equal(summary.understandingRate,1);
  assert.deepEqual(summary.failures,{'plan_failed:research_timed_out':1});
  assert.deepEqual(compareSummaries({...summary,routedRate:0.25},summary).routedRate,0.25);
  const report=markdownReport(summary,results,{delta:compareSummaries(summary,summary)});
  assert.match(report,/\| Route geliefert \| 50 % \|/);assert.match(report,/offline-failure \| plan_failed \(research_timed_out\)/);
});

test('a missing place is not guessed and an empty run reports no timing',()=>{
  assert.throws(()=>researchRequest(caseDef,{routeType:'loop',understanding:{}},{researchMode:'web_and_map'}),{code:'location_missing'});
  assert.doesNotThrow(()=>researchRequest(caseDef,{routeType:'loop',understanding:{}},{researchMode:'mapped_places'}));
  const summary=summarize([{id:'x',state:'intent_failed',failureCode:'intent_timed_out'}]);
  assert.equal(summary.medianPlanSeconds,null);assert.equal(summary.p90PlanSeconds,null);
});

test('route metrics stay unknown when the planner reports nothing',()=>{
  const m=routeMetrics({},{intent:{targetDistanceKm:null},preferences:{targetDurationMinutes:null}});
  assert.deepEqual([m.distanceKm,m.streetShare,m.backtrackingRatio,m.targetDistanceDeviation,m.qualityDecision],[null,null,null,null,null]);
});

test('the remote mode uses the personal test lane and never exposes its token',async()=>{
  const {remoteBenchClients}=await import('../evaluation/routeQualityBench/remote.js');
  const token='A'.repeat(43),calls=[];
  const fetchImpl=async(url,init)=>{calls.push({path:new URL(url).pathname,init});
    if(new URL(url).pathname==='/api/parse-intent')return Response.json(intentFor(caseDef.prompt));
    return Response.json({error:{code:'research_no_acceptable_route',message:'x'}},{status:422});};
  const clients=remoteBenchClients({origin:'https://backend.example',token},{fetchImpl});
  const [result]=await runBench([caseDef],{researchMode:'mapped_places',...clients});
  assert.deepEqual(calls.map(c=>c.path),['/api/parse-intent','/api/llm-plan-route']);
  for(const c of calls) {
    assert.equal(c.init.headers.authorization,`TrailMindRouteSession ${token}`);
    assert.match(c.init.headers['x-trailmind-request-id'],/^[0-9a-f-]{36}$/);
  }
  assert.deepEqual([result.state,result.failureCode],['plan_failed','research_no_acceptable_route']);
  assert.ok(!JSON.stringify(result).includes(token));
});

test('biking cases report the measured cycling character per bike type',()=>{
  const STEP=0.000899322;
  const path=details=>({distance:1000,ascend:20,points:{type:'LineString',coordinates:Array.from({length:11},(_,i)=>[10,50+i*STEP,100+i*2])},instructions:[{sign:2},{sign:4}],details});
  const request={intent:{activityType:'biking',targetDistanceKm:null},preferences:{targetDurationMinutes:null}};
  const road=routeMetrics({accepted:true,statistics:{distanceMeters:1000},path:path({road_class:[[0,3,'primary'],[3,10,'residential']],surface:[[0,10,'asphalt']]})},request);
  const gravel=routeMetrics({accepted:true,statistics:{distanceMeters:1000},path:path({road_class:[[0,10,'track']],surface:[[0,6,'compacted'],[6,10,'ground']]})},request);
  assert.equal(road.bike.trafficShare,0.3);assert.equal(road.bike.smoothPavedShare,1);assert.equal(road.bike.coverage.surface,1);
  assert.equal(routeMetrics({},{intent:{activityType:'hiking',targetDistanceKm:null},preferences:{}}).bike,null);
  assert.equal(bikeMetrics(null),null);
  const results=[{id:'a',tags:['biking','bike:road'],state:'routed',route:road},{id:'b',tags:['biking','bike:gravel'],state:'routed',route:gravel},
    {id:'c',tags:['biking','bike:gravel'],state:'plan_failed',failureCode:'x'},{id:'d',tags:['loop'],state:'routed',route:{...road,bike:null}}];
  const summary=summarize(results);
  assert.equal(summary.bike.cases,3);assert.equal(summary.bike.measured,2);
  assert.equal(summary.bike.byType.road.medianTrafficShare,0.3);assert.equal(summary.bike.byType.road.trafficHeavyRate,1);
  assert.equal(summary.bike.byType.gravel.medianUnpavedShare,1);assert.equal(summary.bike.byType.gravel.medianLooseUnpavedShare,0.4);
  assert.equal(summary.bike.byType.gravel.routed,1);
  const delta=compareSummaries({...summary,bike:{...summary.bike,medianTrafficShare:0.25,byType:{...summary.bike.byType,road:{...summary.bike.byType.road,medianTrafficShare:0.5}}}},summary);
  assert.equal(delta['bike.byType']??null,null);assert.equal(delta['bike.road.medianTrafficShare'],-0.2);
  assert.match(markdownReport(summary,results),/## Rad[\s\S]*\| Verkehrsreiche Straßentypen \(Median\) \| /);
  assert.ok(!summarize([{id:'h',tags:['loop'],state:'intent_failed'}]).bike);
});
