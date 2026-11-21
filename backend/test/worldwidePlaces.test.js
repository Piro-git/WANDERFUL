import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {placeCoverage,PLACE_COVERAGE_REGION_NAMES} from '../src/dynamicResearch/placeCoverage.js';
import {parseGeoapifyPlaces,parseGeoapifyNamedPlace,geoapifyPlaceSource,GEOAPIFY_KINDS} from '../src/dynamicResearch/geoapifyPlaces.js';
import {parseWikidataAreaPlaces,buildWikidataAreaQuery} from '../src/dynamicResearch/wikidataAreaPlaces.js';
import {mergePlaceRecords} from '../src/dynamicResearch/worldwidePlaces.js';
import {createPlaceSources} from '../src/dynamicResearch/placeSources.js';
import {assertWikidataPlace} from '../src/dynamicResearch/wikidataPlaces.js';
import {reconcileRouteEvidence} from '../src/dynamicResearch/evidence.js';
import {createDynamicItineraryRouter} from '../src/dynamicResearch/routing.js';
import {createDynamicDependencies} from '../src/dynamicResearch/composition.js';
import {validateConditionRecheck} from '../src/dynamicResearch/recheck.js';
import {distanceMeters} from '../src/dynamicResearch/places.js';

// Answers recorded on 2026-11-08 by scripts/local/probe-worldwide-places.js.
const recorded=JSON.parse(readFileSync(new URL('./fixtures/worldwidePlaces20261108.json',import.meta.url)));
const now=Date.parse('2026-11-08T12:00:00Z');
const at={stubai:{latitude:47.11,longitude:11.31},glenNevis:{latitude:56.78,longitude:-5.05},
  yosemite:{latitude:37.74,longitude:-119.59},ilsenburg:{latitude:51.8667,longitude:10.6833}};
const area=place=>({anchor:at[place],radiusMeters:12000});
const key='geoapify_fixture_key_0123456789';
const selfHosted={url:'https://fixture.supabase.co/',key:'sb_publishable_fixture_key_0000'};
const osmPayload=elements=>({version:0.6,osm3s:{timestamp_osm_base:'2026-11-07T20:00:00Z'},elements});

// Serves the recorded answers by the place nearest to the request and its kind.
function recordedFetch({supabase=()=>Response.json(osmPayload([])),overpass=()=>Response.json(osmPayload([])),geoapify,wikidata}={}){
  const calls=[];
  const nearest=(lat,lon)=>Object.keys(at).sort((a,b)=>distanceMeters({latitude:lat,longitude:lon},at[a])-distanceMeters({latitude:lat,longitude:lon},at[b]))[0];
  const fetchImpl=async(url,init)=>{
    const u=new URL(url);calls.push({host:u.hostname,url:u.href,init});
    if(u.hostname==='fixture.supabase.co')return supabase(JSON.parse(init.body),u);
    if(u.hostname==='api.geoapify.com'){
      const body=JSON.parse(init.body);
      if(geoapify)return geoapify(body);
      const kind=Object.keys(GEOAPIFY_KINDS).find(k=>JSON.stringify(GEOAPIFY_KINDS[k].categories)===JSON.stringify(body.categories));
      return Response.json(recorded.geoapify[nearest(body.filter.lat,body.filter.lon)][kind]??{type:'FeatureCollection',features:[]});
    }
    if(u.hostname==='query.wikidata.org'){
      const query=new URLSearchParams(init.body).get('query');
      if(wikidata)return wikidata(query);
      const [,lon,lat]=query.match(/Point\(([-0-9.]+) ([-0-9.]+)\)/);
      const kind=query.includes('wd:Q34038')?'waterfall':query.includes('wd:Q23397')?'lake':null;
      const answer=recorded.wikidata[nearest(Number(lat),Number(lon))][kind]??{head:{vars:['item']},results:{bindings:[]}};
      return new Response(JSON.stringify(answer),{headers:{'content-type':'application/sparql-results+json;charset=utf-8'}});
    }
    if(u.hostname==='overpass-api.de')return overpass(new URLSearchParams(init.body).get('data'));
    assert.fail(`unexpected fixture host ${u.hostname}`);
  };
  return {calls,fetchImpl};
}
const sources=(fetchImpl,extra={})=>createPlaceSources({fetchImpl,userAgent:'Offline fixture',now:()=>now,geoapify:{apiKey:key},...extra});

test('coverage follows the loaded Geofabrik regions and the workflow default',()=>{
  assert.equal(placeCoverage(area('ilsenburg')),'inside');
  assert.equal(placeCoverage({anchor:{latitude:51.7992,longitude:10.6156},radiusMeters:20000}),'inside'); // Brocken
  assert.equal(placeCoverage({anchor:{latitude:50.9787,longitude:11.0328},radiusMeters:15000}),'inside'); // Erfurt
  for(const place of ['stubai','glenNevis','yosemite'])assert.equal(placeCoverage(area(place)),'outside',place);
  assert.equal(placeCoverage({anchor:{latitude:51.3397,longitude:12.3731},radiusMeters:10000}),'partial'); // Leipzig, Saxony
  assert.equal(placeCoverage({anchor:{latitude:51.3127,longitude:9.4797},radiusMeters:10000}),'partial'); // Kassel, Hesse
  const workflow=readFileSync(new URL('../../.github/workflows/osm-places-refresh.yml',import.meta.url),'utf8');
  const regions=workflow.match(/inputs\.regions \|\| '([^']+)'/)[1].split(' ');
  assert.deepEqual([...regions].sort(),[...PLACE_COVERAGE_REGION_NAMES].sort(),'coverage polygons must match the loaded extracts');
});

test('Geoapify features become OSM identities with Geoapify attribution and no invented version or dates',()=>{
  const peaks=parseGeoapifyPlaces(recorded.geoapify.glenNevis.peak,area('glenNevis'),'peak',now);
  assert.ok(peaks.length>=5);
  const ben=peaks.find(p=>p.name==='Ben Nevis');
  assert.ok(ben,'Ben Nevis is in the recorded peaks');
  assert.match(ben.id,/^osm:node:[1-9][0-9]*$/);
  assert.deepEqual(Object.keys(ben.source).sort(),['attribution','distributor','distributorAttribution','license','provider','retrievedAt','url']);
  assert.equal(ben.source.provider,'openstreetmap');
  assert.equal(ben.source.url,`https://www.openstreetmap.org/${ben.id.slice(4).replace(':','/')}`);
  assert.equal(ben.source.attribution,'© OpenStreetMap contributors');
  assert.equal(ben.source.distributorAttribution,'Powered by Geoapify');
  assert.equal(ben.source.retrievedAt,new Date(now).toISOString());
  assert.ok(peaks.every(p=>p.category==='peak'&&distanceMeters(at.glenNevis,p.coordinate)<=12000));
  // Notable (wikidata-linked) peaks first, then by distance.
  const linked=peaks.findIndex(p=>!p.wikidataId);
  assert.ok(linked===-1||peaks.slice(linked).every(p=>!p.wikidataId));
  const viewpoints=parseGeoapifyPlaces(recorded.geoapify.yosemite.viewpoint,area('yosemite'),'viewpoint',now);
  assert.ok(viewpoints.some(p=>p.name==='Glacier Point'));
});

test('raw OSM tags, not Geoapify categories, decide a kind',()=>{
  // natural.water also returns rivers and untyped ponds; only water=lake is a lake.
  const water=recorded.geoapify.glenNevis.lake;
  const lakes=parseGeoapifyPlaces(water,area('glenNevis'),'lake',now);
  assert.ok(water.features.length>lakes.length);
  assert.ok(lakes.every(p=>water.features.some(f=>`osm:${({n:'node',w:'way',r:'relation'})[f.properties.datasource.raw.osm_type]}:${f.properties.datasource.raw.osm_id}`===p.id&&f.properties.datasource.raw.water==='lake')));
  const feature=structuredClone(recorded.geoapify.yosemite.viewpoint.features[0]);
  const make=change=>{const f=structuredClone(feature);change(f.properties.datasource.raw,f.properties);return {type:'FeatureCollection',features:[f]};};
  assert.equal(parseGeoapifyPlaces(make(()=>{}),area('yosemite'),'viewpoint',now).length,1);
  for(const [name,change] of Object.entries({
    wrong_tag:raw=>{raw.tourism='attraction';},unnamed:raw=>{delete raw.name;},private:raw=>{raw.access='private';},
    no_osm_id:raw=>{delete raw.osm_id;},negative_id:raw=>{raw.osm_id=-5;},other_source:(_,p)=>{p.datasource.sourcename='other';},
    outside:(_,p)=>{p.lat+=0.5;}}))assert.equal(parseGeoapifyPlaces(make(change),area('yosemite'),'viewpoint',now).length,0,name);
  assert.throws(()=>parseGeoapifyPlaces({type:'Feature'},area('yosemite'),'viewpoint',now),{code:'invalid_response'});
});

test('Geoapify named resolution needs an exact OSM name tag and an unsaturated answer',()=>{
  const glacier=recorded.geoapify.yosemite.viewpoint.features.find(f=>f.properties.name==='Glacier Point');
  const one={type:'FeatureCollection',features:[glacier]};
  const resolved=parseGeoapifyNamedPlace(one,{...area('yosemite'),name:'Glacier Point'},now);
  assert.equal(resolved.state,'resolved');assert.equal(resolved.place.category,'viewpoint');
  assert.equal(parseGeoapifyNamedPlace(one,{...area('yosemite'),name:'Glacier'},now).state,'no_match_in_region');
  const twin=structuredClone(glacier);twin.properties.datasource.raw.osm_id+=1;
  assert.equal(parseGeoapifyNamedPlace({type:'FeatureCollection',features:[glacier,twin]},{...area('yosemite'),name:'Glacier Point'},now).state,'ambiguous');
  assert.equal(parseGeoapifyNamedPlace({type:'FeatureCollection',features:Array(6).fill(glacier)},{...area('yosemite'),name:'Glacier Point'},now).state,'ambiguous');
});

test('Wikidata area records keep class, coordinate resolution and sitelink rank',()=>{
  const falls=parseWikidataAreaPlaces(recorded.wikidata.glenNevis.waterfall,area('glenNevis'),'waterfall',now);
  assert.equal(falls[0].name,'Steall Waterfall');
  assert.ok(falls.every(p=>p.category==='waterfall'&&p.coordinatePrecisionMeters<=100));
  for(const p of falls)assert.equal(assertWikidataPlace(p,{now}),true);
  // 0.001 degrees is about 170 m here: Eas an Inbhire is a recorded row but not admitted.
  assert.ok(recorded.wikidata.glenNevis.waterfall.results.bindings.some(r=>r.en?.value==='Eas an Inbhire'));
  assert.ok(!falls.some(p=>p.name==='Eas an Inbhire'));
  const yosemite=parseWikidataAreaPlaces(recorded.wikidata.yosemite.waterfall,area('yosemite'),'waterfall',now);
  assert.ok(['Yosemite Falls','Nevada Fall','Bridalveil Fall'].every(n=>yosemite.some(p=>p.name===n)));
  const sitelinks=yosemite.map(p=>p.facts.find(f=>f.code==='wikipedia_sitelinks').value);
  assert.deepEqual(sitelinks,[...sitelinks].sort((a,b)=>b-a));
  // Two entries of the same name within 300 m are one feature.
  const ilse=parseWikidataAreaPlaces(recorded.wikidata.ilsenburg.waterfall,area('ilsenburg'),'waterfall',now);
  assert.ok(ilse.some(p=>p.name==='Ilsefälle'||p.name==='Ilse Falls'||p.name==='Radaufall'));
  const names=ilse.map(p=>p.name);
  assert.ok(names.every((n,i)=>!names.slice(0,i).includes(n)||ilse.filter(p=>p.name===n).every((p,_,all)=>distanceMeters(p.coordinate,all[0].coordinate)>300)));
  assert.deepEqual(parseWikidataAreaPlaces(recorded.wikidata.stubai.waterfall,area('stubai'),'waterfall',now),[]);
});

test('Wikidata rows with conflicting coordinates, areas, other globes or no usable label are dropped',()=>{
  const base=recorded.wikidata.yosemite.waterfall.results.bindings[0];
  const answer=rows=>({head:{vars:['item']},results:{bindings:rows}});
  const parse=rows=>parseWikidataAreaPlaces(answer(rows),area('yosemite'),'waterfall',now);
  assert.equal(parse([base]).length,1);
  const moved=structuredClone(base);moved.lat.value=String(Number(base.lat.value)+0.001);
  assert.equal(parse([base,moved]).length,0,'two best-rank coordinates');
  const area_=structuredClone(base);area_.types.value+=' http://www.wikidata.org/entity/Q473972';
  assert.equal(parse([area_]).length,0,'also a protected area');
  const moon=structuredClone(base);moon.globe.value='http://www.wikidata.org/entity/Q405';
  assert.equal(parse([moon]).length,0);
  const unnamed=structuredClone(base);delete unnamed.en;delete unnamed.de;delete unnamed.mul;
  assert.equal(parse([unnamed]).length,0);
  const german=structuredClone(base);german.de={type:'literal','xml:lang':'de',value:'Yosemite-Fälle'};
  assert.equal(parseWikidataAreaPlaces(answer([german]),area('yosemite'),'waterfall',now,'de')[0].name,'Yosemite-Fälle');
  assert.throws(()=>parseWikidataAreaPlaces({results:{bindings:'x'}},area('yosemite'),'waterfall',now),{code:'invalid_response'});
  // Only validated numbers and fixed classes reach the query text.
  const query=buildWikidataAreaQuery({...area('yosemite'),kind:'castle'});
  assert.match(query,/Point\(-119\.590000 37\.740000\)/);assert.match(query,/wd:Q23413 wd:Q17715832 wd:Q751876/);
  assert.throws(()=>buildWikidataAreaQuery({...area('yosemite'),kind:'viewpoint'}),{code:'invalid_place_evidence'});
});

test('merging prefers versioned copies, drops linked or nearby namesakes and keeps per-kind shares',()=>{
  const osm={id:'osm:node:1',name:'Fixture Fall',category:'waterfall',coordinate:{latitude:47,longitude:11},wikidataId:'Q1',source:{provider:'openstreetmap'}};
  const viaGeoapify={...osm,source:{provider:'openstreetmap',distributor:'geoapify'}};
  const linked={id:'wikidata:Q1',name:'Other label',category:'waterfall',coordinate:{latitude:47.01,longitude:11},wikidataId:'Q1',source:{provider:'wikidata'}};
  const nearby={id:'wikidata:Q2',name:'fixture  fall',category:'waterfall',coordinate:{latitude:47.001,longitude:11},wikidataId:'Q2',source:{provider:'wikidata'}};
  const far={...nearby,id:'wikidata:Q3',wikidataId:'Q3',coordinate:{latitude:47.1,longitude:11}};
  const merged=mergePlaceRecords({kinds:['waterfall']},[[osm],[viaGeoapify],[linked,nearby,far]]);
  assert.deepEqual(merged.map(p=>p.id),['osm:node:1','wikidata:Q3']);
  assert.equal(merged[0].source.distributor,undefined);
  const many=Array.from({length:60},(_,i)=>({...far,id:`wikidata:Q${100+i}`,wikidataId:`Q${100+i}`,name:`Peak ${i}`,category:'peak'}));
  assert.equal(mergePlaceRecords({kinds:['peak','waterfall']},[many,[osm]]).filter(p=>p.category==='peak').length,40);
});

test('outside the copy: Geoapify and Wikidata search in parallel, with Overpass for unmapped waterfalls',async()=>{
  const f=recordedFetch();
  const s=sources(f.fetchImpl,{selfHosted});
  const places=await s.search({...area('yosemite'),kinds:['viewpoint','waterfall']});
  assert.deepEqual([...new Set(f.calls.map(c=>c.host))].sort(),['api.geoapify.com','overpass-api.de','query.wikidata.org']);
  for(const call of f.calls.filter(c=>c.host==='api.geoapify.com')){
    assert.equal(call.url,'https://api.geoapify.com/v2/places');assert.ok(!call.url.includes(key));
    assert.equal(call.init.method,'POST');assert.equal(call.init.headers['x-api-key'],key);
    const body=JSON.parse(call.init.body);
    assert.deepEqual(body.filter,{type:'circle',lon:-119.59,lat:37.74,radius:12000});
    assert.deepEqual(body.categories,['tourism.attraction.viewpoint']);assert.deepEqual(body.conditions,['named']);assert.equal(body.limit,80);
  }
  assert.equal(f.calls.filter(c=>c.host==='query.wikidata.org').length,1);
  assert.ok(places.some(p=>p.name==='Glacier Point'&&p.source.distributor==='geoapify'));
  assert.ok(places.some(p=>p.name==='Yosemite Falls'&&p.source.provider==='wikidata'));
  assert.ok(places.length<=80&&places.filter(p=>p.category==='viewpoint').length<=40);
  assert.equal(s.state(),'mapped_discovery');
});

test('inside the copy only Supabase answers, exactly as before',async()=>{
  const viewpoint={type:'node',id:911019100,version:6,timestamp:'2020-11-12T12:42:20Z',lat:51.8417948,lon:10.6577728,tags:{name:'Aussichtspunkt Paternosterklippe',tourism:'viewpoint'}};
  const f=recordedFetch({supabase:()=>Response.json(osmPayload([viewpoint]))});
  const places=await sources(f.fetchImpl,{selfHosted}).search({...area('ilsenburg'),kinds:['viewpoint','waterfall']});
  assert.deepEqual(f.calls.map(c=>c.host),['fixture.supabase.co']);
  assert.equal(places.length,1);assert.equal(places[0].source.snapshotAt,'2026-11-07T20:00:00.000Z');
  assert.equal(places[0].source.distributor,undefined);
});

test('a Supabase outage inside its area falls back to the worldwide sources',async()=>{
  const f=recordedFetch({supabase:()=>new Response('',{status:503})});
  const s=sources(f.fetchImpl,{selfHosted});
  const places=await s.search({...area('ilsenburg'),kinds:['viewpoint','waterfall']});
  assert.ok(places.some(p=>p.category==='waterfall'&&p.source.provider==='wikidata'));
  assert.ok(places.some(p=>p.category==='viewpoint'&&p.source.distributor==='geoapify'));
  assert.equal(s.state(),'mapped_discovery');
  f.calls.length=0;await s.search({...area('ilsenburg'),kinds:['peak']});
  assert.ok(!f.calls.some(c=>c.host==='fixture.supabase.co'),'a failed copy is not asked again in this request');
});

test('Wikidata waterfall coordinates do not prevent discovery of a separately mapped waterfall',async()=>{
  const {latitude:lat,longitude:lon}=at.yosemite;
  const mapped={type:'node',id:710,version:2,timestamp:'2026-11-07T20:00:00Z',lat,lon,
    tags:{name:'Fixture mapped waterfall',waterway:'waterfall'}};
  const f=recordedFetch({overpass:()=>Response.json(osmPayload([mapped]))});
  const found=await sources(f.fetchImpl).search({...area('yosemite'),kinds:['waterfall']});
  assert.equal(found[0].id,'osm:node:710');
  assert.deepEqual(found[0].coordinate,at.yosemite);
  assert.ok(found.some(p=>p.source.provider==='wikidata'));
  assert.equal(f.calls.filter(c=>c.host==='overpass-api.de').length,1);
});

test('across the border both are asked and the versioned record wins a shared identity',async()=>{
  const leipzig={latitude:51.3397,longitude:12.3731};
  const feature=structuredClone(recorded.geoapify.ilsenburg.viewpoint.features[0]);
  Object.assign(feature.properties,{lat:51.35,lon:12.3});const raw=feature.properties.datasource.raw;
  const element={type:{n:'node',w:'way',r:'relation'}[raw.osm_type],id:raw.osm_id,version:3,timestamp:'2024-01-01T00:00:00Z',lat:51.35,lon:12.3,center:{lat:51.35,lon:12.3},tags:{name:raw.name,tourism:'viewpoint'}};
  const f=recordedFetch({supabase:()=>Response.json(osmPayload([element])),geoapify:()=>Response.json({type:'FeatureCollection',features:[feature]})});
  const places=await sources(f.fetchImpl,{selfHosted}).search({anchor:leipzig,radiusMeters:10000,kinds:['viewpoint']});
  assert.deepEqual([...new Set(f.calls.map(c=>c.host))].sort(),['api.geoapify.com','fixture.supabase.co']);
  assert.equal(places.length,1);assert.equal(places[0].source.version,3);assert.equal(places[0].source.distributor,undefined);
});

test('worldwide outages leave an empty, explicitly unavailable discovery and open the circuit',async()=>{
  const f=recordedFetch({geoapify:()=>new Response('',{status:429}),wikidata:()=>new Response('',{status:429}),overpass:()=>new Response('',{status:503})});
  const s=sources(f.fetchImpl);
  assert.deepEqual(await s.search({...area('glenNevis'),kinds:['viewpoint','waterfall']}),[]);
  assert.equal(s.state(),'named_fallback');
  const before=f.calls.length;
  assert.deepEqual(await s.search({...area('glenNevis'),kinds:['peak','lake']}),[]);
  assert.equal(f.calls.length,before,'limited services are not retried within the request');
  // One failing service is a missing subset, not an outage.
  const half=recordedFetch({wikidata:()=>new Response('',{status:503})});
  const t=sources(half.fetchImpl);
  const places=await t.search({...area('glenNevis'),kinds:['peak','waterfall']});
  assert.ok(places.length>0&&places.every(p=>p.category==='peak'));assert.equal(t.state(),'mapped_discovery');
});

test('stays outside the copy are reported unavailable, not empty; caller cancellation propagates',async()=>{
  const f=recordedFetch();
  await assert.rejects(sources(f.fetchImpl).search({...area('stubai'),kinds:['alpine_hut','campsite']}),{code:'coverage_unavailable'});
  assert.equal(f.calls.length,0);
  await assert.rejects(sources(async()=>assert.fail('IO after cancellation')).search({...area('stubai'),kinds:['viewpoint']},{signal:AbortSignal.abort()}));
  await assert.rejects(sources(f.fetchImpl).search({...area('stubai'),kinds:['unknown_kind']}),{code:'invalid_place_evidence'});
});

test('inside the copy every kind it maps, castle included, is answered by the copy alone',async()=>{
  const f=recordedFetch();
  await sources(f.fetchImpl,{selfHosted}).search({...area('ilsenburg'),kinds:['viewpoint','castle']});
  const supabase=f.calls.filter(c=>c.host==='fixture.supabase.co');
  assert.equal(supabase.length,1);assert.deepEqual(JSON.parse(supabase[0].init.body).kinds,['viewpoint','castle']);
  assert.equal(f.calls.filter(c=>c.host==='api.geoapify.com').length,0);
});

test('without a Geoapify key discovery outside the copy uses public sources',async()=>{
  const f=recordedFetch();
  const legacy=createPlaceSources({fetchImpl:f.fetchImpl,userAgent:'Offline fixture',now:()=>now,selfHosted});
  assert.deepEqual(await legacy.search({...area('yosemite'),kinds:['viewpoint']}),[]);
  assert.deepEqual(f.calls.map(c=>c.host),['overpass-api.de']);
  await assert.rejects(legacy.search({...area('yosemite'),kinds:['unknown_kind']}),{code:'invalid_place_evidence'});
  assert.equal(geoapifyPlaceSource({}),null);
  assert.deepEqual(geoapifyPlaceSource({GEOAPIFY_API_KEY:` ${key} `}),{apiKey:key});
  assert.throws(()=>geoapifyPlaceSource({GEOAPIFY_API_KEY:'short'}),{message:'research_configuration_missing'});
});

test('named resolution outside the copy uses exact Geoapify names, then the grounded Wikidata resolver',async()=>{
  const glacier=recorded.geoapify.yosemite.viewpoint.features.find(x=>x.properties.name==='Glacier Point');
  const f=recordedFetch({geoapify:body=>Response.json({type:'FeatureCollection',features:body.name==='Glacier Point'?[glacier]:[]})});
  const s=sources(f.fetchImpl,{selfHosted});
  const found=await s.resolve({...area('yosemite'),name:'Glacier Point'});
  assert.equal(found.state,'resolved');assert.equal(found.place.source.distributor,'geoapify');
  assert.ok(!f.calls.some(c=>c.host==='fixture.supabase.co'));
  // No exact OSM name and no grounded web mention: no Wikidata identity is adopted.
  assert.equal((await s.resolve({...area('yosemite'),name:'Fixture Unknown Fall'},{webResearch:null})).state,'no_match_in_region');
});

test('worldwide records route and reconcile like existing sources; Geoapify access stays unknown',async()=>{
  const fall=parseWikidataAreaPlaces(recorded.wikidata.yosemite.waterfall,area('yosemite'),'waterfall',Date.now())[0];
  const point=parseGeoapifyPlaces(recorded.geoapify.yosemite.viewpoint,area('yosemite'),'viewpoint',Date.now()).find(p=>p.name==='Glacier Point');
  const geometry=points=>({type:'LineString',coordinates:points.map(p=>[p.longitude,p.latitude,1000])});
  const router=createDynamicItineraryRouter({provider:{route:async r=>{
    const distance=r.points.slice(1).reduce((n,p,i)=>n+distanceMeters(r.points[i],p),0),time=Math.round(distance*1000);
    return {provider:'graphhopper',snapped_waypoints:geometry(r.points),paths:[{distance,time,ascend:100,descend:100,points:geometry(r.points),
      instructions:[{text:'Synthetic',distance,time,interval:[0,r.points.length-1],sign:0}],details:{road_class:[[0,r.points.length-1,'path']],surface:[],hike_rating:[]}}]};
  }}});
  const places=[fall,point].map(p=>({...p,access:{schemaVersion:1,placeId:p.id,state:'unknown',reason:'source_unavailable',checkedAt:new Date().toISOString(),evidence:[],target:null}}));
  const routed=await router({request:{anchor:at.yosemite,intent:{activityType:'hiking',routeType:'loop',targetDistanceKm:null},constraints:{}},places});
  assert.equal(routed.accepted,true);
  const text='Yosemite Falls and Glacier Point are named sources.';
  const web={provider:'google_grounding',retrievedAt:new Date().toISOString(),observedSearchQueries:1,searchSuggestions:[],
    blocks:[{text,citations:[{url:point.source.url,title:'OSM',startIndex:0,endIndex:text.length}]}],retrievedSourceURLs:[point.source.url]};
  const evidence=reconcileRouteEvidence(web,{routeId:'measured-1',selectedPlaces:[fall,point],inspectedPlaces:[fall,point]});
  assert.equal(evidence.claims[0].placeId,point.id);
  // Composition does not send Geoapify records to the Overpass access check.
  const env={AI_PROVIDER:'google',GOOGLE_MODEL:'gemini-3.8-flash',GOOGLE_API_KEY:'fixture-google-key',DYNAMIC_RESEARCH_USER_AGENT:'Offline fixture',GEOAPIFY_API_KEY:key};
  const deps=createDynamicDependencies({env,fetchImpl:async()=>assert.fail('access lookup for a Geoapify record'),provider:{route:async()=>{}}});
  const [access]=await deps.access({places:[point],request:{anchor:at.yosemite}},{});
  assert.equal(access.state,'unknown');assert.equal(access.reason,'source_unavailable');
});

test('a saved route with a Wikidata stop can be rechecked',()=>{
  const body={schemaVersion:4,geometryJSON:'[[-119.59,37.74],[-119.6,37.75]]',plannedStartAt:null,
    routePlaces:[{name:'Yosemite Falls',coordinate:{latitude:37.75,longitude:-119.6},source:{url:'https://www.wikidata.org/wiki/Q180402'}}]};
  assert.equal(validateConditionRecheck(body).routePlaces[0].source.url,'https://www.wikidata.org/wiki/Q180402');
  assert.throws(()=>validateConditionRecheck({...body,routePlaces:[{...body.routePlaces[0],source:{url:'https://www.wikidata.org/wiki/Q180402?x=1'}}]}),{code:'invalid_request'});
});

test('Overpass fills a missing worldwide kind, while a failed kind stays distinct from a checked empty one', async () => {
  const waterfall={type:'node',id:1234,version:2,timestamp:'2024-01-01T00:00:00Z',
    lat:47.12,lon:11.31,tags:{name:'Fixture Falls',waterway:'waterfall'}};
  const f=recordedFetch({overpass:query=> {
    assert.match(query,/waterfall/);
    return Response.json(osmPayload([waterfall]));
  }});
  const s=sources(f.fetchImpl,{selfHosted});
  const found=await s.search({...area('stubai'),kinds:['waterfall','viewpoint']});
  assert.ok(found.some(p=>p.name==='Fixture Falls'&&p.source.version===2));
  assert.deepEqual(s.unavailableKinds(),[]);
  assert.ok(!f.calls.some(c=>c.host==='fixture.supabase.co'));
  const partial=recordedFetch({overpass:()=>new Response('',{status:503}),wikidata:()=>new Response('',{status:503})});
  const t=sources(partial.fetchImpl,{selfHosted});
  assert.ok((await t.search({...area('stubai'),kinds:['waterfall','viewpoint']})).length>0);
  assert.deepEqual(t.unavailableKinds(),['waterfall']);
  assert.equal(t.state(),'mapped_discovery');
});

test('a stale in-region copy falls through to fresh public records without reusing the stale result', async () => {
  const f=recordedFetch({supabase:()=>Response.json({osm3s:{timestamp_osm_base:'2026-01-01T00:00:00Z'},elements:[]})});
  const s=sources(f.fetchImpl,{selfHosted});
  const found=await s.search({...area('ilsenburg'),kinds:['viewpoint']});
  assert.ok(found.some(p=>p.source.distributor==='geoapify'));
  assert.equal(s.state(),'mapped_discovery');
});

test('a focused Stubai waterfall slot can answer despite a failed broader Overpass lookup',async()=>{
  const waterfall={type:'node',id:1234,version:2,timestamp:'2024-01-01T00:00:00Z',
    lat:47.12,lon:11.31,tags:{name:'Fixture Falls',waterway:'waterfall'}};
  const request={...area('stubai'),kinds:['lake','waterfall']};
  for(const records of [[waterfall],[]]) {
    const f=recordedFetch({geoapify:()=>new Response(null,{status:503}),wikidata:()=>new Response(null,{status:503}),
      overpass:query=>query.includes('["waterway"="waterfall"]')&&!query.includes('["water"="lake"]')
        ?Response.json(osmPayload(records)):new Response(null,{status:503})});
    const s=sources(f.fetchImpl,{selfHosted});
    const found=await s.search(request,{focusWaterfall:true});
    assert.deepEqual(found.map(p=>p.id),records.map(p=>`osm:node:${p.id}`));
    assert.ok(!s.unavailableKinds().includes('waterfall'));
    assert.equal(f.calls.filter(c=>c.host==='overpass-api.de').length,2);
    await s.search(request,{focusWaterfall:true});
    assert.equal(f.calls.filter(c=>c.host==='overpass-api.de').length,2,'the focused slot is used once per request');
  }
  const f=recordedFetch({overpass:()=>new Response(null,{status:503}),wikidata:()=>new Response(null,{status:503})});
  const s=sources(f.fetchImpl,{selfHosted});
  await s.search(request,{focusWaterfall:true});
  assert.ok(s.unavailableKinds().includes('waterfall'),'a failed focused query supplies no coverage');
});

test('worldwide sources honor a one-way corridor and select the requested language when sourced', () => {
  const request={...area('yosemite'),language:'de',corridor:{from:{latitude:37.74,longitude:-119.60},
    to:{latitude:37.74,longitude:-119.58},widthMeters:500}};
  const feature=structuredClone(recorded.geoapify.yosemite.viewpoint.features[0]);
  const raw=feature.properties.datasource.raw;
  raw['name:de']='Aussicht im Test';
  Object.assign(feature.properties,{lat:37.741,lon:-119.59});
  const payload={type:'FeatureCollection',features:[feature]};
  assert.equal(parseGeoapifyPlaces(payload,request,'viewpoint',now)[0].name,'Aussicht im Test');
  feature.properties.lat=37.78;
  assert.deepEqual(parseGeoapifyPlaces(payload,request,'viewpoint',now),[]);
  const missing=structuredClone(recorded.wikidata.yosemite.waterfall.results.bindings[0]);
  delete missing.lat;
  delete missing.lon;
  assert.deepEqual(parseWikidataAreaPlaces({head:{vars:['item']},results:{bindings:[missing]}},{anchor:{latitude:0,longitude:0},radiusMeters:1000},'waterfall',now),[]);
});

test('an outage during worldwide named resolution stays distinct from an answered miss', async () => {
  const both=recordedFetch({overpass:()=>new Response('',{status:503}),geoapify:()=>new Response('',{status:503})});
  const s=sources(both.fetchImpl,{selfHosted});
  assert.equal((await s.resolve({...area('stubai'),name:'Fixture Falls'})).state,'unavailable');
  const one=recordedFetch({geoapify:()=>new Response('',{status:503})});
  assert.equal((await sources(one.fetchImpl,{selfHosted}).resolve({...area('stubai'),name:'Fixture Falls'})).state,'no_match_in_region');
});
