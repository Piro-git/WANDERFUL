import test from 'node:test';
import assert from 'node:assert/strict';
import {createAccessLookup,createNearbyAccessLookup,createOverpassCache,OVERPASS_CACHE_LIMITS,ACCESS_LIMITS,NEARBY_ACCESS_LIMITS} from '../src/dynamicResearch/access.js';
import {withOverpassFailover,OVERPASS_PRIMARY_WAIT_MS} from '../src/dynamicResearch/composition.js';
import {OVERPASS_SOURCE_ENDPOINTS} from '../src/ownerAccess/overpassSourceFetch.js';

const userAgent='Wanderful-Test/1.0';
const stamp='2026-11-18T07:00:00Z',base=Date.parse('2026-11-18T08:00:00Z');
const place={id:'osm:node:1',coordinate:{latitude:51.8,longitude:10.6},source:{version:1}};
const payload={osm3s:{timestamp_osm_base:stamp},elements:[{type:'node',id:1,lat:51.8,lon:10.6,tags:{},version:1,timestamp:stamp}]};
const json=body=>new Response(JSON.stringify(body),{status:200,headers:{'content-type':'application/json'}});

test('a primary Overpass at capacity is answered by the replica; other requests pass through',async()=>{
  const calls=[];
  const fetchImpl=withOverpassFailover(async url=>{calls.push(String(url));
    return String(url)===OVERPASS_SOURCE_ENDPOINTS[0]?new Response('# 502 Gateway Timeout',{status:502}):json(payload);});
  const [checked]=await createAccessLookup({fetchImpl,userAgent,now:()=>base})({places:[place],activityType:'hiking'});
  assert.equal(checked.placeId,place.id);
  assert.deepEqual(calls,OVERPASS_SOURCE_ENDPOINTS);
  await fetchImpl('https://example.org/other',{method:'GET'});
  assert.equal(calls.at(-1),'https://example.org/other');
});

test('validated answers are reused for the same query with their original fetch time',async()=>{
  let reads=0,clock=base;
  const fetchImpl=async()=>{reads++;return json(payload);};
  const cache=createOverpassCache();
  const lookup=createAccessLookup({fetchImpl,userAgent,now:()=>clock,cache});
  const first=await lookup({places:[place],activityType:'hiking'});
  clock+=60000;
  const second=await lookup({places:[place],activityType:'hiking'});
  assert.equal(reads,1);
  assert.equal(second[0].checkedAt,first[0].checkedAt,'the evidence keeps its real retrieval time');
  clock=base+OVERPASS_CACHE_LIMITS.ttlMs;
  await lookup({places:[place],activityType:'hiking'});
  assert.equal(reads,2,'expired answers are read again');
  // Without a cache every lookup reads the source.
  const uncached=createAccessLookup({fetchImpl,userAgent,now:()=>clock});
  await uncached({places:[place],activityType:'hiking'});await uncached({places:[place],activityType:'hiking'});
  assert.equal(reads,4);
});

test('an invalid answer is never cached',async()=>{
  let reads=0;
  const fetchImpl=async()=>{reads++;return json(reads===1?{...payload,remark:'runtime error: timeout'}:payload);};
  const cache=createOverpassCache();
  const lookup=createNearbyAccessLookup({fetchImpl,userAgent,now:()=>base,cache});
  await assert.rejects(lookup({places:[place],activityType:'hiking'}));
  assert.equal(cache.size,0);
  await lookup({places:[place],activityType:'hiking'});
  assert.equal(reads,2);assert.equal(cache.size,1);
});

test('a cached answer is dropped once its map snapshot is too old, even within the cache time',async()=>{
  let reads=0;
  const oldStamp=new Date(base-ACCESS_LIMITS.snapshotAgeMs+3600000).toISOString(); // 1 h left at first read
  const fetchImpl=async()=>{reads++;return json({...payload,osm3s:{timestamp_osm_base:reads===1?oldStamp:stamp},
    elements:payload.elements.map(e=>({...e,timestamp:reads===1?oldStamp:stamp}))});};
  let clock=base;const cache=createOverpassCache();
  const lookup=createAccessLookup({fetchImpl,userAgent,now:()=>clock,cache});
  await lookup({places:[place],activityType:'hiking'});
  clock+=2*3600000;
  await lookup({places:[place],activityType:'hiking'});
  assert.equal(reads,2);
});

test('a silent primary leaves the replica enough of the nearby read budget',async()=>{
  assert.ok(NEARBY_ACCESS_LIMITS.timeoutMs-OVERPASS_PRIMARY_WAIT_MS>=2000);
  const fetchImpl=withOverpassFailover((url,init)=>String(url)===OVERPASS_SOURCE_ENDPOINTS[0]
    ?new Promise((_,reject)=>init.signal.addEventListener('abort',()=>reject(new DOMException('aborted','AbortError')),{once:true}))
    :new Promise(resolve=>setTimeout(()=>resolve(json(payload)),1500)));
  const [result]=await createNearbyAccessLookup({fetchImpl,userAgent,now:()=>base})({places:[place],activityType:'hiking'});
  assert.equal(result.placeId,place.id);
});
