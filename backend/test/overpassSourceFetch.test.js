import test from 'node:test';
import assert from 'node:assert/strict';
import {createOverpassSourceFetch,OVERPASS_SOURCE_ENDPOINTS} from '../src/ownerAccess/overpassSourceFetch.js';
import {createDynamicPlaceSearch} from '../src/dynamicResearch/places.js';
const primary=OVERPASS_SOURCE_ENDPOINTS[0],mirror=OVERPASS_SOURCE_ENDPOINTS[1];
const init={method:'POST',headers:{Accept:'application/json','Content-Type':'application/x-www-form-urlencoded','User-Agent':'Offline fixture'},body:'data=synthetic-no-location'};
test('actual observed gateway 502 switches once; exact source query and forwarded caller cancellation survive',async()=>{
 const calls=[],controller=new AbortController(),response=Response.json({elements:[]});
 const fetchSource=createOverpassSourceFetch({fetchImpl:async(url,input)=>{
  calls.push(String(url));assert.equal(input.body,init.body);assert.equal(input.signal.aborted,controller.signal.aborted);
  assert.equal(input.credentials,'omit');assert.equal(input.redirect,'error');
  assert.deepEqual([...new Headers(input.headers).keys()].sort(),['accept','content-type','user-agent']);
  return calls.length===1?new Response('Synthetic observed gateway status',{status:502}):response;
 }});
 assert.equal(await fetchSource(primary,{...init,signal:controller.signal}),response);
 assert.equal(await fetchSource(primary,{...init,signal:controller.signal}),response);
 assert.deepEqual(calls,[primary,mirror,mirror]);
});
test('mirror failures terminate; other errors, transport uncertainty and cancellation do not switch',async()=>{
 for(const status of [400,401,403,404,429,500]){
  const calls=[];const f=createOverpassSourceFetch({fetchImpl:async u=>{calls.push(String(u));return new Response('',{status});}});
  assert.equal((await f(primary,init)).status,status);assert.deepEqual(calls,[primary]);
 }
 const calls=[];const f=createOverpassSourceFetch({fetchImpl:async u=>{calls.push(String(u));return new Response('',{status:503});}});
 assert.equal((await f(primary,init)).status,503);assert.deepEqual(calls,[primary,mirror]);
 let uncertain=0;const transport=createOverpassSourceFetch({fetchImpl:async()=>{uncertain++;throw TypeError('Synthetic transport failure');}});
 await assert.rejects(transport(primary,init));assert.equal(uncertain,1);
 let cancelled=0;const controller=new AbortController();
 const abort=createOverpassSourceFetch({fetchImpl:async()=>{cancelled++;controller.abort();return new Response('',{status:502});}});
 await assert.rejects(abort(primary,{...init,signal:controller.signal}),{name:'AbortError'});assert.equal(cancelled,1);
});
test('unreviewed targets or credential headers never dispatch',async()=>{
 let calls=0;const f=createOverpassSourceFetch({fetchImpl:()=>{calls++;assert.fail('unapproved dispatch');}});
 for(const url of [mirror,primary+'?key=private','http://overpass-api.de/api/interpreter','https://unreviewed.invalid/api/interpreter'])await assert.rejects(f(url,init));
 for(const header of ['Authorization','Cookie','x-goog-api-key'])await assert.rejects(f(primary,{...init,headers:{...init.headers,[header]:'synthetic-private'}}));
 await assert.rejects(f(primary,{...init,method:'GET'}));assert.equal(calls,0);
});
test('failover still requires real fresh OSM identity, coordinates and provenance',async()=>{
 const now=Date.parse('2026-10-21T12:00:00Z'),request={anchor:{latitude:57.2,longitude:-4.7},radiusMeters:3000,kinds:['viewpoint']};
 for(const stale of [false,true]){
  const urls=[];const source=createOverpassSourceFetch({fetchImpl:async u=>{
   urls.push(String(u));if(urls.length===1)return new Response('',{status:502});
   return Response.json({osm3s:{timestamp_osm_base:stale?'2020-01-01T00:00:00Z':'2026-10-21T11:00:00Z'},elements:[{type:'node',id:123,version:2,timestamp:'2024-01-01T00:00:00Z',lat:57.201,lon:-4.7,tags:{name:'Synthetic lookout',tourism:'viewpoint',wikimedia_commons:'File:Synthetic.jpg'}}]});
  }});
  const search=createDynamicPlaceSearch({fetchImpl:source,userAgent:'Offline source fixture',now:()=>now});
  if(stale)await assert.rejects(search(request),{code:'invalid_place_evidence'});
  else{const [p]=await search(request);assert.equal(p.id,'osm:node:123');assert.equal(p.source.provider,'openstreetmap');assert.equal(p.source.license,'ODbL-1.0');assert.equal(p.source.version,2);assert.equal(p.commonsFile,'Synthetic.jpg');assert.deepEqual(p.coordinate,{latitude:57.201,longitude:-4.7});}
  assert.deepEqual(urls,[primary,mirror]);
 }
});
