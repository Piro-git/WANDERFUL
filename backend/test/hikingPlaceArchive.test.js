import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {planDynamicResearch} from '../src/dynamicResearch/planner.js';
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

test('a resolved requested waterfall is handed to routing and checked against a recorded hike',async()=>{
  const {brocken:{request,route}}=JSON.parse(readFileSync(new URL('./fixtures/guideStory20261109.json',import.meta.url)));
  const [cliff,falls]=route.places;
  const item=point(Number(falls.id.split(':').at(-1)),falls.name,falls.coordinate.latitude,falls.coordinate.longitude);
  item.tags={name:falls.name,waterway:'waterfall'};
  const server=origin([item]);
  const input={...request,parserSource:'remoteAI',researchMode:'web_and_map',constraints:{hardAvoidances:[]},
    prompt:'Von Ilsenburg über die Ilsefälle auf den Brocken mit Aussichtspunkt.',
    understanding:{mustVisitPlaces:[falls.name],companions:[],wishes:[],wishKinds:['viewpoint']}};
  const env={AI_PROVIDER:'google',GOOGLE_API_KEY:'offline',DYNAMIC_RESEARCH_USER_AGENT:'Offline fixture',
    DYNAMIC_HIKING_PLACES_ARCHIVE:base};
  const deps=createDynamicDependencies({env,request:input,fetchImpl:server.fetchImpl});
  let turn=0,stops;
  const result=await planDynamicResearch(input,{
    skipInitialWebResearch:true,resolve:deps.resolve,protectHikingHighlights:deps.protectHikingHighlights,
    search:async()=>[cliff],
    interact:async()=>({steps:[turn++===0?
      {id:'lookup',type:'function_call',name:'resolve_named_place',arguments:{name:falls.name,radiusMeters:20000,required:true}}:
      {id:'plan',type:'function_call',name:'route_itinerary',arguments:{placeIds:[cliff.id,falls.id],requiredPlaceIds:[falls.id]}}]}),
    route:async({places})=>{
      stops=places.map(p=>p.id);
      return {accepted:true,path:route.path,statistics:route.statistics,stopVisits:route.stopVisits};
    },
    reviewPlan:async()=>({decision:'complete',summary:'Offline fixture.',remainingWishes:[],evidenceIds:[]})
  });
  assert.deepEqual(stops,[cliff.id,falls.id]);
  assert.equal(result.counts.resolutions,1);
  const wish=result.wishCoverage.items.find(item=>item.type==='place');
  assert.equal(wish.status,'on_route');
  assert.equal(wish.place.id,falls.id);
  assert.ok(wish.place.distanceFromRouteMeters<=20);
});

test('healthy regional results win, including ambiguity, and an outage can use the name archive',async()=>{
  for(const [items,state,id] of [
    [[point(31,'Brocken')],'resolved','osm:node:31'],
    [[point(31,'Brocken'),point(32,'Brocken',51.81)],'ambiguous',undefined],
    [null,'resolved','osm:node:12']]) {
    const server=origin([peak]);
    const sources=createPlaceSources({userAgent:'Test fixture',now:()=>now,
      selfHosted:{url:'https://fixture.supabase.co/',key:'fixture'},
      fetchImpl:async url=>{
        assert.equal(url.hostname,'fixture.supabase.co');
        if(!items)return new Response('',{status:503});
        return Response.json({osm3s:{timestamp_osm_base:iso(now-1000)},elements:items});
      }});
    const result=await sources.resolve(input,{archivedPlaces:server.resolve,hiking:true});
    assert.equal(result.state,state);
    assert.equal(result.place?.id,id);
    assert.equal(server.calls.length,items?0:2);
  }
});

test('a same-name electrical cabinet cannot stand in for the Tiergarten reserve',async()=>{
  const query={...input,anchor:{latitude:53.21,longitude:10.42},name:'Tiergarten'};
  const area='Lüneburger Ilmenauniederung mit Tiergarten';
  const way=(id,tags)=>({type:'way',id,version:1,timestamp:peak.timestamp,
    center:{lat:53.21,lon:10.42},tags});
  const reserve=way(1,{name:area,leisure:'nature_reserve'});
  for(const tag of [{power:'substation'},{man_made:'street_cabinet'}]) {
    const cabinet=way(2,{name:query.name,...tag});
    const server=origin([cabinet,reserve]);
    assert.equal(await server.resolve(query),null);
    assert.equal((await server.resolve({...query,name:area})).place.id,'osm:way:1');
    const sources=createPlaceSources({userAgent:'Test fixture',now:()=>now,
      fetchImpl:async()=>Response.json({osm3s:{timestamp_osm_base:iso(now-1000)},elements:[cabinet]})});
    assert.equal((await sources.resolve(query)).state,'no_match_in_region');
  }
});

test('route highlights use checked node tiles and skip private or discontinued records',async()=>{
  const {createHighlightLookup}=await import('../src/dynamicResearch/nearbyHighlights.js');
  const restricted=point(13,'Closed'),closed=point(14,'Former');
  restricted.tags.foot='private';closed.tags.disused='yes';
  const {fetchImpl}=origin([peak,restricted,closed]);
  const lookup=createHighlightLookup({base,fetchImpl,now:()=>now});
  const found=await lookup([[10.61,51.8],[10.63,51.8]]);
  assert.deepEqual(found.map(p=>p.id),['osm:node:12']);
  assert.equal(found[0].source.version,2);
});

test('a client with trail highlights also gets described sights and ponds, never a victim\'s memorial',async()=>{
  const {createHighlightLookup}=await import('../src/dynamicResearch/nearbyHighlights.js');
  const named=(id,name,tags,more={})=>({...point(id,name),...more,tags:{name,...tags}});
  const area={type:'way',lat:undefined,lon:undefined,center:{lat:51.8,lon:10.62}};
  const {fetchImpl}=origin([named(21,'Old tower',{historic:'yes',man_made:'tower',wikidata:'Q1'}),named(22,'Pond',{natural:'water'},area),
    named(23,'Resident',{historic:'memorial',wikidata:'Q2'}),named(24,'House',{historic:'house'}),named(25,'Inn',{amenity:'restaurant'})]);
  const lookup=createHighlightLookup({base,fetchImpl,now:()=>now}),line=[[10.61,51.8],[10.63,51.8]];
  assert.deepEqual((await lookup(line,{wide:true})).map(p=>[p.name,p.category]).sort(),[['Inn','food'],['Old tower','landmark'],['Pond','lake']]);
  assert.deepEqual(await lookup(line),[]);
});
