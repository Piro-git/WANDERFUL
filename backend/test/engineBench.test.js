import test from 'node:test';
import assert from 'node:assert/strict';
import {mkdtempSync,readdirSync,rmSync} from 'node:fs';
import {tmpdir} from 'node:os';
import {join} from 'node:path';
import {fileURLToPath} from 'node:url';
import {engineReport,engineRequest,loadEngineCases,overpassRecording,runEngineBench,runEngineCase,selectEngineCases,summarizeEngine,surfaceKnownShare,worstRegion} from '../evaluation/engineBench/engineBench.js';
import {distanceMeters} from '../src/dynamicResearch/places.js';

const casesPath=fileURLToPath(new URL('../evaluation/engineBench/cases.json',import.meta.url));
const worldPath=fileURLToPath(new URL('../evaluation/engineBench/cases-world.json',import.meta.url));

test('every shipped engine case builds a valid research request',()=>{
  const cases=loadEngineCases(casesPath);
  assert.ok(cases.length>=10);
  for(const c of cases) {
    const request=engineRequest(c);
    assert.equal(request.intent.routeType,c.routeType);
    assert.equal(request.researchMode,'mapped_places');
  }
  assert.deepEqual(selectEngineCases(cases,{ids:['heide-luneburg-loop-10']}).map(c=>c.id),['heide-luneburg-loop-10']);
});

test('Overpass answers are recorded once and replayed offline at their recording time',async()=>{
  const directory=mkdtempSync(join(tmpdir(),'engine-bench-'));
  try {
    let online=0;
    const fetchImpl=async()=>{online++;return new Response('{"elements":[]}',{status:200});};
    const first=overpassRecording({directory,caseId:'case-a',mode:'record',fetchImpl,now:()=>1000});
    const body={method:'POST',body:'data=query'};
    assert.equal(await (await first.fetch('https://overpass.example/api',body)).text(),'{"elements":[]}');
    assert.equal(online,1);assert.deepEqual(readdirSync(directory),['case-a.json']);
    const replay=overpassRecording({directory,caseId:'case-a',mode:'replay',fetchImpl,now:()=>999999});
    assert.equal(await (await replay.fetch('https://overpass.example/api',body)).text(),'{"elements":[]}');
    assert.equal(online,1);assert.equal(replay.clock(),1000);assert.equal(replay.state.source,'replay');
    // An answer that was never recorded is an outage on replay, never a live read.
    await assert.rejects(replay.fetch('https://overpass.example/api',{method:'POST',body:'data=other'}),{code:'provider_unavailable'});
    assert.equal(online,1);
    // Failed answers are passed on but not stored.
    const failing=overpassRecording({directory,caseId:'case-b',mode:'record',fetchImpl:async()=>new Response('busy',{status:504}),now:()=>5});
    assert.equal((await failing.fetch('https://overpass.example/api',body)).status,504);
    assert.deepEqual(readdirSync(directory),['case-a.json']);assert.equal(failing.state.failures,1);
  } finally {rmSync(directory,{recursive:true,force:true});}
});

// A synthetic loop on mapped paths; the fake provider draws straight lines through the
// requested points (fixture geometry, not a provider response).
const points=[{latitude:57.2,longitude:-4.7},{latitude:57.21,longitude:-4.68},{latitude:57.22,longitude:-4.7},{latitude:57.21,longitude:-4.72},{latitude:57.2,longitude:-4.7}];
const fakeProvider={route:async request=>{
  const coordinates=request.points.map(p=>[p.longitude,p.latitude]);
  const distance=request.points.slice(1).reduce((total,p,i)=>total+distanceMeters(request.points[i],p),0);
  const last=coordinates.length-1;
  return {provider:'graphhopper',snapped_waypoints:{type:'LineString',coordinates},paths:[{distance,time:Math.round(distance/1.2*1000),ascend:80,descend:80,
    points:{type:'LineString',coordinates},instructions:[{text:'Continue',distance,time:Math.round(distance/1.2*1000),interval:[0,last],sign:0}],
    details:{road_class:[[0,1,'residential'],[1,last,'path']],surface:[[0,1,'asphalt'],[1,last,'ground']],hike_rating:[]}}]};
}};
const syntheticCase={id:'synthetic-loop',activityType:'hiking',routeType:'loop',targetDistanceKm:6,anchor:points[0],
  stops:points.slice(1,-1).map((coordinate,i)=>({id:`osm:node:${i+1}`,name:`Stop ${i+1}`,coordinate}))};

test('an engine case routes through the real router and reports measured shares when Overpass is down',async()=>{
  const overpassFetch=async()=>{throw Object.assign(new Error('down'),{code:'provider_unavailable'});};
  const result=await runEngineCase(syntheticCase,{provider:fakeProvider,overpassFetch,userAgent:'engine-bench-test/0.1',clock:()=>Date.parse('2026-11-20T08:00:00Z')});
  assert.equal(result.state,'routed');
  assert.equal(result.routeCalls,1);
  assert.deepEqual(result.lookups,{access:'unavailable',nearby:'not_needed'});
  assert.ok(result.streetShare>0&&result.streetShare<0.5);
  assert.equal(result.streetShare,result.builtWaysShare);
  assert.equal(result.keptStops,3);
  const summary=summarizeEngine([result],{label:'test',startedAt:'2026-11-20T08:00:00Z'});
  assert.equal(summary.routed,1);assert.equal(summary.medianStreetShare,result.streetShare);
  const report=engineReport(summary,[result],{baseline:{...summary,label:'before',perCase:{'synthetic-loop':{state:'rejected',streetShare:0.5}}}});
  assert.match(report,/rejected → routed/);assert.match(report,/50 % → /);
});

test('a rejected engine case keeps its reason and the attempts it measured',async()=>{
  const result=await runEngineCase({...syntheticCase,targetDistanceKm:30},{provider:fakeProvider,
    overpassFetch:async()=>new Response('busy',{status:504}),userAgent:'engine-bench-test/0.1'});
  assert.equal(result.state,'rejected');assert.equal(result.reasonCode,'soft_distance_deviation');
  assert.equal(result.distanceKm,null);assert.equal(result.attempts.length,result.routeCalls);
});

test('the world suite covers seven regions with valid cases, and every case names its region',()=>{
  const world=loadEngineCases(worldPath),germany=loadEngineCases(casesPath);
  const regions=new Set(world.map(c=>c.region));
  assert.equal(regions.size,7);assert.ok(!regions.has('europe-germany'));
  for(const region of regions)assert.ok(world.filter(c=>c.region===region).length>=5,region);
  for(const c of [...world,...germany]){assert.ok(c.region&&c.landscape,c.id);assert.equal(engineRequest(c).intent.routeType,c.routeType);}
  assert.ok(germany.every(c=>c.region==='europe-germany'));
  assert.equal(new Set([...world,...germany].map(c=>c.id)).size,world.length+germany.length);
  assert.throws(()=>loadEngineCases(fileURLToPath(new URL('data:,',import.meta.url))));
});

test('the summary compares regions by their weakest and reports recorded surfaces',()=>{
  const r=(id,region,state,street,surface)=>({id,region,state,reasonCode:state==='routed'?null:'excessive_backtracking',streetShare:street,builtWaysShare:street,
    backtrackingRatio:0.1,targetDeviation:0.05,surfaceKnownShare:surface,routeCalls:2,shapingHints:region==='asia'?0:3,shapingTargets:0,distanceKm:5,lookups:{access:'checked',nearby:'checked'}});
  const results=[r('a','europe','routed',0.2,0.9),r('b','europe','routed',0.3,0.8),r('c','asia','routed',0.1,0.3),r('d','asia','rejected',null,null)];
  const summary=summarizeEngine(results,{startedAt:'2026-11-21T00:00:00Z'});
  assert.deepEqual(Object.keys(summary.byRegion),['asia','europe']);
  assert.equal(summary.byRegion.asia.routedShare,0.5);assert.equal(summary.byRegion.asia.shapingHintCases,0);
  assert.equal(summary.byRegion.europe.medianSurfaceKnownShare,0.85);
  assert.equal(summary.worstRegion,'asia');
  // Equal routed shares: the region with more street is weaker.
  assert.equal(worstRegion({x:{routedShare:1,medianStreetShare:0.1},y:{routedShare:1,medianStreetShare:0.4}}),'y');
  assert.equal(worstRegion({x:{routedShare:1}}),null);
  const report=engineReport(summary,results,{baseline:{...summary,byRegion:{asia:{...summary.byRegion.asia,routed:0}}}});
  assert.match(report,/## By region/);assert.match(report,/Weakest region: asia/);assert.match(report,/\| asia \| 0\/2 → 1\/2 \|/);
  // A suite without regions keeps the old summary shape.
  assert.equal(summarizeEngine([{...results[0],region:null}]).byRegion,undefined);
});

test('the recorded-surface share counts only route length with a surface from OpenStreetMap',()=>{
  const coordinates=[[0,0],[0,0.001],[0,0.002],[0,0.004]];
  assert.ok(Math.abs(surfaceKnownShare({points:{coordinates},details:{surface:[[0,1,'asphalt'],[1,2,'missing'],[2,3,'ground']]}})-0.75)<1e-6);
  assert.equal(surfaceKnownShare({points:{coordinates},details:{}}),null);
  assert.equal(surfaceKnownShare({points:{coordinates},details:{surface:[[0,9,'asphalt']]}}),null);
});

test('a bench run stops after the case that spent the last credits',async()=>{
  const cases=loadEngineCases(casesPath).slice(0,3);let seen=0;
  const results=await runEngineBench(cases,{provider:{route:async()=>{throw Object.assign(new Error('limited'),{code:'routing_rate_limited'});}},
    overpassFetch:async()=>{throw new Error('offline');},userAgent:'engine-bench-test/0.1',stopAfter:()=>++seen>=2});
  assert.equal(results.length,2);assert.equal(results[0].region,'europe-germany');
});

test('Overpass "off" is an outage even where answers are stored',async()=>{
  const directory=mkdtempSync(join(tmpdir(),'engine-off-'));
  try {
    const live=overpassRecording({directory,caseId:'c',mode:'record',fetchImpl:async()=>new Response('{"elements":[]}',{status:200}),now:()=>1});
    await live.fetch('https://overpass.example/api',{method:'POST',body:'q'});
    const off=overpassRecording({directory,caseId:'c',mode:'off',fetchImpl:async()=>{throw new Error('must not go online');}});
    await assert.rejects(off.fetch('https://overpass.example/api',{method:'POST',body:'q'}),{code:'provider_unavailable'});
    assert.equal(off.state.source,'off');assert.equal(off.state.failures,1);
  } finally {rmSync(directory,{recursive:true,force:true});}
});
