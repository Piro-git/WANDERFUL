import test from 'node:test';
import assert from 'node:assert/strict';
import {mkdtemp,writeFile,rm} from 'node:fs/promises';
import {tmpdir} from 'node:os';
import {join} from 'node:path';
import {forestSnapshot,indexForest} from '../src/dynamicResearch/forestSnapshot.js';
import {createForestLookup} from '../src/dynamicResearch/forestAreas.js';
import {loopNetworks,loopRanks} from '../src/dynamicResearch/loopTopology.js';

const box=(a,b)=>[[a,50],[b,50],[b,52],[a,52],[a,50]];
const data={snapshot:'2026-12-20T00:00:00Z',type:'FeatureCollection',coverage:[9,49,12,53],features:[
  {properties:{natural:'wood'},geometry:{type:'MultiPolygon',coordinates:[[
    box(10,10.024),[[10.006,50.9],[10.018,50.9],[10.018,51.1],[10.006,51.1],[10.006,50.9]]
  ]]}},
  {properties:{landuse:'forest'},geometry:{type:'Polygon',coordinates:[box(10,10.003)]}}
]};
const path=x=>({points:{coordinates:[[x,51],[x+0.024,51]]}});
test('local forest uses the same samples, respects holes, and never mixes regional coverage',async t=>{
  const dir=await mkdtemp(join(tmpdir(),'forest-test-'));
  t.after(()=>rm(dir,{recursive:true,force:true}));
  const file=join(dir,'map.json');
  await writeFile(file,JSON.stringify(data));
  let time=Date.parse(data.snapshot),calls=0;
  const read=createForestLookup({snapshot:forestSnapshot(file),now:()=>time,fetchImpl:async()=>{
    calls++;return Response.json({remark:'offline'});
  }});
  assert.deepEqual(await read([path(10),path(11)]),[0.5,0]);
  assert.equal(await read([path(10),path(13)],{localOnly:true}),null);
  assert.equal(calls,0);
  assert.equal(await read([path(13)]),null);
  assert.equal(calls,1);
  time+=8*86400000;
  assert.equal(await read([path(10)],{localOnly:true}),null);
  await writeFile(file,'{}');
  assert.equal(await read([path(10)],{localOnly:true}),null);
  assert.equal(calls,1);
  const controller=new AbortController();
  controller.abort();
  await assert.rejects(read([path(10)],{signal:controller.signal}),{name:'AbortError'});
  assert.throws(()=>indexForest({...data,coverage:[12,49,9,53]}));
});

test('loop topology rewards a circuit over a fork with a shared approach',()=>{
  const anchor={latitude:45,longitude:10},points=['a','b','c'].map(id=>({id}));
  const graph=new Map(['start','a','b','c'].map(id=>[id,{coordinate:id==='start'?anchor:{latitude:45.01,longitude:10},edges:new Map()}]));
  for(const [x,y] of [['start','a'],['a','b'],['b','start'],['a','c']]) {
    graph.get(x).edges.set(y,1200);graph.get(y).edges.set(x,1200);
  }
  const clean={stops:points.slice(0,2)},shared={stops:[points[0],points[2]]};
  const rank=()=>loopRanks(anchor,points,[shared,clean],5000);
  assert.equal(rank().size,0);
  for(const p of points)loopNetworks.set(p,graph);
  assert.ok(rank().get(clean)>0);
  assert.equal(rank().has(shared),false);
  assert.equal(loopRanks({latitude:44,longitude:10},points,[clean],5000).size,0);
});
