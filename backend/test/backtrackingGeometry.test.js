import {enforceRoutedConstraints} from '../src/llmPlanning/researchLedItinerary.js';
import test from 'node:test';
import assert from 'node:assert/strict';
import {readFile} from 'node:fs/promises';
import {performance} from 'node:perf_hooks';
import {reverseRuns,measureBacktracking,measureRepeatedPath,safeBacktrackingEvidence} from '../src/llmPlanning/backtrackingGeometry.js';
import {evaluateLLMRouteCandidateV1} from '../src/llmPlanning/llmFirstPlanningOrchestrator.js';
import {createDynamicItineraryRouter} from '../src/dynamicResearch/routing.js';
const R=6371000,degree=180/Math.PI/R;
const p=(x,y)=>({latitude:y*degree,longitude:x*degree});
const A=p(0,0),B=p(100,0),C=p(1100,0),D=p(1100,1000),E=p(100,1000);
const square=[A,p(1000,0),p(1000,1000),p(0,1000),A],connector=[A,B,C,D,E,B,A],outBack=[A,p(1000,0),A];
const dense=(points,counts)=>[points[0],...points.slice(1).flatMap((b,i)=>Array.from({length:counts[i]},(_,j)=>({latitude:points[i].latitude+(b.latitude-points[i].latitude)*(j+1)/counts[i],longitude:points[i].longitude+(b.longitude-points[i].longitude)*(j+1)/counts[i]})))];
const distance=(a,b)=>{const r=Math.PI/180,dlat=(b.latitude-a.latitude)*r,dlon=(b.longitude-a.longitude)*r;const v=Math.sin(dlat/2)**2+Math.cos(a.latitude*r)*Math.cos(b.latitude*r)*Math.sin(dlon/2)**2;return R*2*Math.atan2(Math.sqrt(v),Math.sqrt(1-v));};
const length=points=>points.slice(1).reduce((s,p,i)=>s+distance(points[i],p),0);
const geometry=points=>({type:'LineString',coordinates:points.map(p=>[p.longitude,p.latitude])});
function response(points,waypoints=points){const d=length(points),time=Math.round(d/1.2*1000);return {provider:'graphhopper',paths:[{distance:d,time,ascend:120,descend:120,points:geometry(points),instructions:[{text:'Offline fixture',distance:d,time,interval:[0,points.length-1],sign:0}],details:{surface:[],road_class:[],hike_rating:[]}}],snapped_waypoints:geometry(waypoints)};}
const intent={routeType:'loop',activityType:'hiking',targetDistanceKm:null,difficulty:null};
function evaluate(points,waypoints=points,routeType='loop'){return evaluateLLMRouteCandidateV1({intent:{...intent,routeType},routeRequest:{profile:'foot',routeType,points:waypoints},requestedWaypoints:waypoints,providerResponse:response(points,waypoints)});}
const variants=[
 ['loop sparse',square,0,true],['loop dense',dense(square,[100,100,100,100]),0,true],
 ['out-and-back sparse',outBack,1,false],['out-and-back dense',dense(outBack,[100,100]),1,false],['out-and-back asymmetric',dense(outBack,[100,1]),1,false],
 ['connector sparse',connector,200/length(connector),true],['connector dense only',dense(connector,[100,1,1,1,1,100]),200/length(connector),true],['connector uniform',dense(connector,[10,100,100,100,100,10]),200/length(connector),true],
 ['parallel 30m sparse',[A,p(1000,0),p(1000,30),p(0,30),A],0,true],
 ['parallel 30m dense',dense([A,p(1000,0),p(1000,30),p(0,30),A],[100,3,100,3]),0,true],
 ['parallel 60m',[A,p(1000,0),p(1000,60),p(0,60),A],0,true],
 ['point crossing',[A,p(1000,1000),p(0,1000),p(1000,0),A],0,true]
];
for(const [name,points,expected,accepted] of variants)test(name+' is invariant under reversal and duplicate vertices',()=>{
 for(const route of [points,[...points].reverse(),points.flatMap(p=>[p,p,p]),[...points].reverse().flatMap(p=>[p,p])]) {
  const metric=measureBacktracking(route);assert.equal(metric.complete,true);assert.ok(Math.abs(metric.ratio-expected)<1e-6,JSON.stringify(metric));
  const verdict=evaluate(route);assert.equal(verdict.accepted,accepted,JSON.stringify(verdict));
  if(!accepted){assert.equal(verdict.reasonCode,'excessive_backtracking');assert.ok(verdict.backtrackingEvidence.ratio>0.45);assert.equal(verdict.statistics,undefined);}
 }
});
test('overlapping intervals count each traversal only once even with three visits',()=>{
 const route=[A,p(1000,0),A,p(1000,0)];const metric=measureBacktracking(route);
 assert.ok(Math.abs(metric.ratio-1)<1e-8);assert.ok(Math.abs(metric.repeatedLengthMeters-3000)<1e-5);
});
test('P2P threshold remains .35, with rejected evidence at .4 and acceptance at one third',()=>{
 for(const [end,accepted] of [[p(0,3000),false],[p(0,4000),true]]) {
  const points=[A,p(1000,0),A,end],result=evaluate(points,points,'pointToPoint');assert.equal(result.accepted,accepted);
  if(!accepted)assert.equal(result.backtrackingEvidence.threshold,0.35);
 }
});
test('hard repeatedPath rejects short shared connectors and same-direction repeated circuits',async()=>{
 for(const [path,waypoints] of [[connector,[A,C,D,E,A]],[[...square,...square.slice(1)],square]]) {
  assert.equal(evaluate(path,waypoints).accepted,true);
  const result=await createDynamicItineraryRouter({provider:{route:async()=>response(path,waypoints)}})({request:{intent,anchor:A,constraints:{hardAvoidances:['repeatedPath']}},places:waypoints.slice(1,-1).map((coordinate,i)=>({id:`fixture:${i}`,coordinate}))});
  assert.equal(result.reasonCode,'repeated_path_excluded');
  assert.throws(()=>enforceRoutedConstraints({normalizedIntent:{activity:'hiking',maximumElevationGainMeters:null,distanceRangeKm:null}},{profile:'foot',routeType:'loop',points:waypoints},response(path,waypoints),{maximumDistanceKm:null,maximumDurationMinutes:null,hardAvoidances:['repeatedPath']}),{message:'repeated path excluded'});
 }
 assert.ok(measureRepeatedPath(square).ratio<1e-12);
});
test('same arcs across the dateline and near poles keep the reverse length',()=>{
 for(const [a,b] of [[{latitude:70,longitude:179.99},{latitude:70,longitude:-179.99}],[{latitude:89.99,longitude:0},{latitude:89.99,longitude:90}]])assert.ok(Math.abs(measureBacktracking([a,b,a]).ratio-1)<1e-6);
});
test('numerical overlap tolerance does not merge distinct 10cm parallel arcs',()=>{
 assert.equal(measureBacktracking([A,p(1000,0),p(1000,0.1),p(0,0.1),A]).ratio,0);
});
test('existing published offline fixture still passes the actual router',async()=>{
 const fixture=JSON.parse(await readFile(new URL('../../TrailMindTests/Fixtures/dynamic-research-offline.json',import.meta.url),'utf8')).route;
 const coordinates=fixture.path.points.coordinates.map(p=>({longitude:p[0],latitude:p[1]}));
 const result=await createDynamicItineraryRouter({provider:{route:async()=>({provider:'graphhopper',paths:[fixture.path],snapped_waypoints:geometry(coordinates)})}})({request:{intent,anchor:coordinates[0]},places:coordinates.slice(1,-1).map((coordinate,i)=>({id:`fixture:${i}`,coordinate}))});
 assert.equal(result.accepted,true);assert.equal(result.metrics.backtrackingRatio,0);assert.equal(result.statistics.distanceMeters,fixture.path.distance);
});
test('invalid, nonfinite, inconsistent and unbounded evidence is closed and stripped',()=>{
 const valid={metricVersion:'reverse_arc_length_v2',ratio:0.5,threshold:0.45,totalLengthMeters:1000,repeatedLengthMeters:500};
 assert.deepEqual(safeBacktrackingEvidence({...valid,coordinates:'SECRET',elevation:999999}),valid);
 for(const patch of [{ratio:NaN},{ratio:Infinity},{ratio:1.1},{ratio:0.2},{threshold:0.99},{totalLengthMeters:0},{repeatedLengthMeters:-1},{repeatedLengthMeters:1001},{metricVersion:'SECRET'}])assert.equal(safeBacktrackingEvidence({...valid,...patch}),null);
});
test('large legitimate geometry completes with bounded indexed work; overload fails closed',t=>{
 const route=Array.from({length:10001},(_,i)=>p(i*10,Math.sin(i/100)*10));
 const start=performance.now(),result=measureBacktracking(route),elapsed=performance.now()-start;
 assert.equal(result.complete,true);assert.equal(result.ratio,0);assert.ok(result.work.comparisons<=1000000);
 t.diagnostic(JSON.stringify({fixture:'10001 points / 100km',elapsedMs:elapsed,...result.work}));
 const pathological=Array.from({length:20001},(_,i)=>p(i%2,0));
 const began=performance.now(),blocked=measureBacktracking(pathological);
 assert.deepEqual(blocked,{complete:false,reasonCode:'backtracking_evidence_unavailable'});
 t.diagnostic(JSON.stringify({fixture:'20001 repeated 1m traversals',elapsedMs:performance.now()-began,result:blocked.reasonCode}));
 assert.equal(evaluate([...pathological,p(1000,0),A]).reasonCode,'backtracking_evidence_unavailable');
 assert.equal(measureBacktracking(Array(200001).fill(A)).complete,false);
});

test('great-circle collinear subdivision at ordinary latitudes preserves a partial overlap',()=>{
 const a={latitude:57.2,longitude:10},b={latitude:57.21,longitude:10.02};
 const toVec=p=>{const lat=p.latitude*Math.PI/180,lon=p.longitude*Math.PI/180;return [Math.cos(lat)*Math.cos(lon),Math.cos(lat)*Math.sin(lon),Math.sin(lat)];};
 const av=toVec(a),bv=toVec(b),theta=distance(a,b)/R;
 const interp=f=>{const v=av.map((x,i)=>(x*Math.sin((1-f)*theta)+bv[i]*Math.sin(f*theta))/Math.sin(theta));return {latitude:Math.atan2(v[2],Math.hypot(v[0],v[1]))*180/Math.PI,longitude:Math.atan2(v[1],v[0])*180/Math.PI};};
 const base=[a,b,interp(0.5)],split=[a,...Array.from({length:137},(_,i)=>interp((i+1)/137)),interp(0.5)];
 for(const points of [base,split,[...split].reverse(),split.flatMap(p=>[p,p])])assert.ok(Math.abs(measureBacktracking(points).ratio-2/3)<1e-6);
});


test('bounded incomplete reverse-arc measurement preserves the earlier waypoint rejection',()=>{
 const overloaded=[...Array.from({length:20001},(_,i)=>p(i%2,0)),p(1000,0),A];
 const verdict=evaluate(overloaded,[A,p(500,200),A]);
 assert.equal(verdict.accepted,false);assert.equal(verdict.reasonCode,'waypoint_not_reached');
 assert.equal(verdict.backtrackingEvidence,undefined);
});

test('simultaneous waypoint/backtracking evidence requires valid provenance, geometry and statistics',()=>{
 const waypoints=[A,p(500,200),p(1000,0),A];
 for(const mutate of [r=>{r.provider='unverified';},r=>{r.paths[0].distance*=10;},r=>{r.paths[0].points.coordinates=[];}]){
  const providerResponse=response(outBack,waypoints);mutate(providerResponse);
  const verdict=evaluateLLMRouteCandidateV1({intent,routeRequest:{profile:'foot',routeType:'loop',points:waypoints},requestedWaypoints:waypoints,providerResponse});
  assert.equal(verdict.accepted,false);assert.equal(verdict.backtrackingEvidence,undefined);
 }
});

test('reverse runs locate summit turns across differently sampled edges and ignore crossings',()=>{
  const points=[p(0,0),p(1000,0),p(1000,900),p(1000,300),p(1000,0),p(2000,0)];
  const {runs,meters}=reverseRuns(points);
  assert.equal(runs.length,1);
  assert.ok(Math.abs(runs[0].start-1000)<0.01);
  assert.ok(Math.abs(runs[0].end-2800)<0.01);
  assert.equal(meters,measureBacktracking(points).repeatedLengthMeters);
  assert.deepEqual(reverseRuns([p(0,0),p(500,500),p(500,0),p(0,500)]).runs,[]);
  assert.equal(reverseRuns([]),null);
});
