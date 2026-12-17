import test from 'node:test';
import assert from 'node:assert/strict';
import {createHash} from 'node:crypto';
import {gzipSync} from 'node:zlib';
import {createDynamicDependencies} from '../src/dynamicResearch/composition.js';
import {createArchivedPlaceResolver} from '../src/dynamicResearch/archivedPlaces.js';
import {createGeoapifyPlaceSource} from '../src/dynamicResearch/geoapifyPlaces.js';
import {createPlaceSources} from '../src/dynamicResearch/placeSources.js';

const base='https://maps.example.org/junctions/';
const now=Date.now();
const iso=ms=>new Date(ms).toISOString();
const input={anchor:{latitude:51.87,longitude:10.68},name:'Brocken',radiusMeters:20000,required:true};
const point=(id,name,lat=51.8,lon=10.62)=>({type:'node',id,lat,lon,tags:{name,natural:'peak'},
  version:2,timestamp:iso(now-100000)});
const peak=point(12,'Brocken');
const digest=bytes=>createHash('sha256').update(bytes).digest('hex');
const cell=({lat,lon})=>(Math.floor(lat*8)+720)*2880+Math.floor(lon*8)+1440;
function origin(points,{age=5000,schema=2,broken=false}={}) {
  const groups=new Map();
  for(const p of points) {
    const key=cell(p.center??p);
    if(!groups.has(key))groups.set(key,[]);
    groups.get(key).push(p);
  }
  const chunks=[],tiles=[],calls=[];
  for(const [key,items] of [...groups].sort(([a],[b])=>a-b)) {
    const chunk=gzipSync(JSON.stringify(items));
    chunks.push(chunk);
    tiles.push([key,chunk.length,digest(chunk)]);
  }
  const binary=Buffer.concat(chunks);
  const manifest={schema,snapshot:iso(now-age),generation:digest(binary),tiles};
  if(broken)binary[binary.length-1]^=1;
  const fetchImpl=async(url,init)=>{
    calls.push({url:url.href,headers:init.headers});
    if(url.href===base+'places.json')return Response.json(manifest);
    assert.equal(url.href,base+manifest.generation+'.bin');
    const [,lo,hi]=init.headers.Range.match(/^bytes=(\d+)-(\d+)$/).map(Number);
    return new Response(binary.subarray(lo,hi+1),{status:206,headers:{'Content-Range':'bytes '+lo+'-'+hi+'/'+binary.length}});
  };
  return {calls,fetchImpl,resolve:createArchivedPlaceResolver({base,fetchImpl,now:()=>now})};
}

test('spatial lookup matches a summit without forwarding the name, caches only map data',async()=>{
  const server=origin([point(1,'Brockenblick'),peak,point(3,'Ilsefälle')]);
  const answer=await server.resolve(input);
  assert.equal(answer.state,'resolved');
  assert.equal(answer.place.id,'osm:node:12');
  assert.equal(answer.place.category,'peak');
  assert.equal(answer.place.source.version,2);
  assert.equal(answer.place.source.snapshotAt,iso(now-5000));
  assert.equal((await server.resolve({...input,name:'Ilsefaelle'})).place.name,'Ilsefälle');
  assert.equal(await server.resolve({...input,name:'Brocke'}),null);
  assert.equal(server.calls.length,2);
  assert.doesNotMatch(JSON.stringify(server.calls),/Brocken|Ilse|51\.87|10\.68/);
});

test('same name across tiles stays ambiguous unless mapped identities co-locate',async()=>{
  const west=point(1,'Brocken',51.8,10.6249);
  const east=point(2,'Brocken',51.8,10.6251);
  assert.notEqual(cell(west),cell(east));
  const answer=await origin([west,east]).resolve(input);
  assert.equal(answer.state,'resolved');
  assert.equal(answer.place.aliasIds.length,1);
  assert.equal((await origin([west,{...east,lon:10.7}]).resolve(input)).state,'ambiguous');
  assert.equal((await origin([west,{...east,lon:10.7}],{broken:true}).resolve(input)),null);
  assert.equal((await origin(Array.from({length:12},(_,i)=>point(i+1,'Brocken'))).resolve(input)).state,'ambiguous');
});

test('way centers, language aliases and exact circular distances survive the tile filter',async()=>{
  const way={type:'way',id:7,version:1,timestamp:peak.timestamp,center:{lat:51.87,lon:10.68},
    tags:{name:'The Summit','name:de':'Brocken',natural:'peak'}};
  const server=origin([way,peak]);
  const answer=await server.resolve({...input,radiusMeters:1000});
  assert.equal(answer.place.id,'osm:way:7');
  assert.equal(answer.place.coordinateKind,'mapped_center');
  assert.equal((await server.resolve(input)).state,'ambiguous');
});

test('missing, closed, corrupt, future, stale and wrong-schema data give no confirmation',async()=>{
  for(const options of [{broken:true},{age:8*86400000},{age:-310000},{schema:1}])
    assert.equal(await origin([peak],options).resolve(input),null);
  for(const tags of [{access:'private'},{access:'no'},{abandoned:'yes'},{disused:'yes'}])
    assert.equal(await origin([{...peak,tags:{...peak.tags,...tags}}]).resolve(input),null);
  assert.equal(await origin([point(3,'Brocken',40)]).resolve(input),null);
  assert.equal(createArchivedPlaceResolver({base:'http://maps.example.org'}),undefined);
});

test('cancellation and invalid input never trigger a provider retry',async()=>{
  const server=origin([peak]);
  const sources=createPlaceSources({userAgent:'Test fixture',fetchImpl:server.fetchImpl});
  await assert.rejects(sources.resolve(input,{signal:AbortSignal.abort(),archivedPlaces:server.resolve}),{name:'AbortError'});
  await assert.rejects(sources.resolve({...input,radiusMeters:20001}),{code:'invalid_place_evidence'});
  assert.equal(server.calls.length,0);
});

const feature=(name,id)=>({type:'Feature',properties:{name,lat:51.8,lon:10.62,
  datasource:{sourcename:'openstreetmap',raw:{name,osm_type:'n',osm_id:id,natural:'peak'}}}});
const noise=Array.from({length:6},(_,i)=>feature('Brockenblick '+i,i+1));
const collection=features=>Response.json({type:'FeatureCollection',features});

test('one hiking page can find the exact seventh hit, but rejects full pages and competing names',async()=>{
  for(const [features,state] of [[[...noise,feature('Brocken',12)],'resolved'],[noise,'no_match_in_region'],
    [[...noise,feature('Brocken',12),feature('Brocken',13)],'ambiguous'],
    [[...noise,...noise,...noise,feature('Brocken',12),feature('Kleiner Brocken',13)],'ambiguous']]) {
    const calls=[];
    const provider=createGeoapifyPlaceSource({apiKey:'fixture',fetchImpl:async(_,init)=>{
      calls.push(JSON.parse(init.body).limit);return collection(features);
    }});
    const result=await provider.resolve(input,{hiking:true});
    assert.equal(result.state,state);
    assert.deepEqual(calls,[20]);
  }
});

test('only interactive hikes use the optional archive, other profiles keep the old page size',async()=>{
  const env={AI_PROVIDER:'google',GOOGLE_API_KEY:'offline',DYNAMIC_RESEARCH_USER_AGENT:'Offline fixture',
    GEOAPIFY_API_KEY:'geoapify_fixture_key_0123456789',DYNAMIC_HIKING_PLACES_ARCHIVE:base};
  for(const [activityType,interactivePlanning,broken,limits] of [
    ['hiking',true,false,[]],['hiking',true,true,[20]],['biking',true,false,[6]],['hiking',false,false,[6]]]) {
    const server=origin([peak],{broken});
    const calls=[];
    const deps=createDynamicDependencies({env,request:{intent:{activityType}},interactivePlanning,fetchImpl:async(url,init)=>{
      if(url.hostname==='api.geoapify.com'){
        calls.push(JSON.parse(init.body).limit);
        return collection([feature('Brocken',14)]);
      }
      return server.fetchImpl(url,init);
    }});
    const result=await deps.resolve(input);
    assert.equal(result.place.id,limits.length?'osm:node:14':'osm:node:12');
    assert.deepEqual(calls,limits);
    assert.equal(server.calls.length,interactivePlanning&&activityType==='hiking'?2:0);
  }
});
