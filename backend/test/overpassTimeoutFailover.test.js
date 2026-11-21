import test from 'node:test';
import assert from 'node:assert/strict';
import {createOverpassSourceFetch,assertOverpassSourceReady,OVERPASS_SOURCE_ENDPOINTS} from '../src/ownerAccess/overpassSourceFetch.js';
import {createPrivatePlanningLogger} from '../src/ownerAccess/privatePlanningDiagnostics.js';
const [primary,replica]=OVERPASS_SOURCE_ENDPOINTS;
const init={method:'POST',body:'data=synthetic-public-read',headers:{Accept:'application/json','Content-Type':'application/x-www-form-urlencoded','User-Agent':'Offline timeout fixture'}};
const healthy=()=>Response.json({osm3s:{timestamp_osm_base:new Date().toISOString()},elements:[]});
const flush=async()=>{for(let i=0;i<80;i++)await Promise.resolve();};
const advance=async(t,ms)=>{t.mock.timers.tick(ms);await flush();};
const logFixture=()=>{const rows=[];const logger=createPrivatePlanningLogger({info:x=>rows.push(x)});return {rows,observe:x=>logger.info({...x,body:'SYNTHETIC_PRIVATE_MARKER',url:'SYNTHETIC_PRIVATE_MARKER'})};};
test('health primary timeout aborts before replica200; abort-ignoring late success cannot alter health logs',async t=>{
 t.mock.timers.enable({apis:['setTimeout']});const {rows,observe}=logFixture();let releasePrimary,primarySignal;const calls=[];
 const work=assertOverpassSourceReady({userAgent:'Offline health fixture',onPrivateHealth:observe,fetchImpl:async(url,input)=>{
  calls.push(String(url));if(calls.length===1){primarySignal=input.signal;return new Promise(resolve=>{releasePrimary=resolve;});}
  assert.equal(primarySignal.aborted,true);assert.equal(input.signal.aborted,false);return healthy();
 }});
 await flush();assert.deepEqual(calls,[primary]);await advance(t,3000);assert.equal(await work,true);assert.deepEqual(calls,[primary,replica]);
 assert.deepEqual(rows.map(({durationMs,...r})=>r),[{event:'owner_source_health',endpoint:'primary',outcome:'timeout'},{event:'owner_source_health',endpoint:'replica',httpStatus:200}]);
 releasePrimary(healthy());await flush();assert.equal(rows.length,2);assert.ok(!JSON.stringify(rows).includes('SYNTHETIC_PRIVATE_MARKER'));
});
test('only confirmed transient connection errors switch once; TLS, unknown,4xx,429,redirect and invalid data never switch',async()=>{
 for(const code of ['ECONNRESET','EAI_AGAIN']){
  const calls=[];let firstSignal;const source=createOverpassSourceFetch({fetchImpl:async(url,input)=>{calls.push(String(url));if(calls.length===1){firstSignal=input.signal;throw Object.assign(TypeError('Synthetic transport failure'),{cause:{code}});}assert.equal(firstSignal.aborted,true);return healthy();}});
  assert.equal((await source(primary,init)).status,200);assert.deepEqual(calls,[primary,replica]);
 }
 for(const failure of [400,403,404,429,302,'invalidJSON','TLS','unknown']){
  const calls=[];await assert.rejects(assertOverpassSourceReady({userAgent:'Offline health fixture',fetchImpl:async url=>{
   calls.push(String(url));if(failure==='TLS')throw Object.assign(TypeError('Synthetic certificate failure'),{cause:{code:'CERT_HAS_EXPIRED'}});
   if(failure==='unknown')throw TypeError('Synthetic unclassified failure');
   return new Response('not valid OSM JSON',{status:typeof failure==='number'?failure:200});
  }}));assert.deepEqual(calls,[primary]);
 }
});
test('caller abort cancels the primary race and prevents every replica dispatch',async t=>{
 t.mock.timers.enable({apis:['setTimeout']});const controller=new AbortController(),{rows,observe}=logFixture();let calls=0,child;
 const work=assertOverpassSourceReady({signal:controller.signal,userAgent:'Offline health fixture',onPrivateHealth:observe,fetchImpl:async(_url,input)=>{calls++;child=input.signal;return new Promise(()=>{});}});
 const rejected=assert.rejects(work,{code:'cancelled'});await flush();controller.abort();await rejected;assert.equal(child.aborted,true);await advance(t,30000);assert.equal(calls,1);
 assert.deepEqual(rows.map(({durationMs,...r})=>r),[{event:'owner_source_health',endpoint:'primary',outcome:'aborted'}]);
 let preAbortedCalls=0;await assert.rejects(assertOverpassSourceReady({signal:AbortSignal.abort(),userAgent:'Offline health fixture',fetchImpl:async()=>{preAbortedCalls++;return healthy();}}),{code:'cancelled'});assert.equal(preAbortedCalls,0);
});
test('health10s and normal30s are whole-read ceilings including the primary slice, even when both fetches ignore abort',async t=>{
 t.mock.timers.enable({apis:['setTimeout']});
 for(const health of [true,false]){
  const {rows,observe}=logFixture(),calls=[],signals=[];let settled=false;
  const fetchImpl=async(url,input)=>{calls.push(String(url));signals.push(input.signal);return new Promise(()=>{});};
  const source=health?null:createOverpassSourceFetch({fetchImpl,onPrivateHealth:observe});
  const work=health?assertOverpassSourceReady({fetchImpl,userAgent:'Offline fixture',onPrivateHealth:observe}):source(primary,init);
  work.then(()=>{settled=true;},()=>{settled=true;});const rejected=assert.rejects(work,{code:'timed_out'});await flush();
  const slice=health?3000:8000,total=health?10000:30000;await advance(t,slice);assert.deepEqual(calls,[primary,replica]);assert.equal(signals[0].aborted,true);
  await advance(t,total-slice-1);assert.equal(settled,false);await advance(t,1);await rejected;await flush();assert.equal(settled,true);assert.equal(signals[1].aborted,true);assert.equal(calls.length,2);
  assert.deepEqual(rows.map(({durationMs,...r})=>r),[{event:'owner_source_health',endpoint:'primary',outcome:'timeout'},{event:'owner_source_health',endpoint:'replica',outcome:'timeout'}]);
 }
});
test('a primary read that times out after a concurrent read switched still gets its one replica attempt',async t=>{
 t.mock.timers.enable({apis:['setTimeout']});const calls=[];let releaseSlow;
 const source=createOverpassSourceFetch({primaryTimeoutMs:2500,totalTimeoutMs:8000,fetchImpl:async(url,input)=>{
  calls.push(String(url));
  if(String(url)===replica)return healthy();
  // The first primary read stays silent; the second answers 502 at once.
  if(calls.length===1)return new Promise(resolve=>{releaseSlow=resolve;});
  return new Response('busy',{status:502});
 }});
 const slow=source(primary,init);await flush();
 const fast=await source(primary,init);assert.equal(fast.status,200);assert.deepEqual(calls,[primary,primary,replica]);
 await advance(t,2500);assert.equal((await slow).status,200);assert.deepEqual(calls,[primary,primary,replica,replica]);
 releaseSlow?.(healthy());
});
test('a primary read that answers 502 or drops its connection after a concurrent read switched still gets its one replica attempt',async()=>{
 for(const late of ['502','ECONNRESET']){
  const calls=[];let releaseSlow;
  const source=createOverpassSourceFetch({primaryTimeoutMs:2500,totalTimeoutMs:8000,fetchImpl:async(url)=>{
   calls.push(String(url));
   if(String(url)===replica)return healthy();
   // The first primary read answers late; the second answers 502 at once and switches.
   if(calls.length===1)return new Promise((resolve,reject)=>{releaseSlow=()=>late==='502'?resolve(new Response('busy',{status:502})):reject(Object.assign(TypeError('Synthetic transport failure'),{cause:{code:late}}));});
   return new Response('busy',{status:502});
  }});
  const slow=source(primary,init);await flush();
  assert.equal((await source(primary,init)).status,200);assert.deepEqual(calls,[primary,primary,replica]);
  releaseSlow();assert.equal((await slow).status,200,late);assert.deepEqual(calls,[primary,primary,replica,replica],late);
 }
});
test('a read that started on the replica after the switch never falls back to the primary',async()=>{
 const calls=[];
 const source=createOverpassSourceFetch({primaryTimeoutMs:2500,totalTimeoutMs:8000,fetchImpl:async(url)=>{
  calls.push(String(url));
  return String(url)===replica?new Response('busy',{status:503}):new Response('busy',{status:502});
 }});
 assert.equal((await source(primary,init)).status,503);assert.deepEqual(calls,[primary,replica]);
 assert.equal((await source(primary,init)).status,503);assert.deepEqual(calls,[primary,replica,replica]);
});
