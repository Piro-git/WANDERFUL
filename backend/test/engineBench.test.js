import test from 'node:test';
import assert from 'node:assert/strict';
import {mkdtempSync,readdirSync,rmSync} from 'node:fs';
import {tmpdir} from 'node:os';
import {join} from 'node:path';
import {fileURLToPath} from 'node:url';
import {engineReport,engineRequest,loadEngineCases,overpassRecording,runEngineCase,selectEngineCases,summarizeEngine} from '../evaluation/engineBench/engineBench.js';
import {distanceMeters} from '../src/dynamicResearch/places.js';

const casesPath=fileURLToPath(new URL('../evaluation/engineBench/cases.json',import.meta.url));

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
