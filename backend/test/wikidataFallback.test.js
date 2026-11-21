import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {EventEmitter} from 'node:events';
import {createWikidataNamedPlaceResolver,assertWikidataPlace,isWikidataPlaceAPI,WIKIDATA_USER_AGENT} from '../src/dynamicResearch/wikidataPlaces.js';
import {createPlaceSources,OVERPASS_PLACE_SLOT_MS} from '../src/dynamicResearch/placeSources.js';
import {createLinkedPlaceReader,linkedWikidataEvidence} from '../src/dynamicResearch/placeMedia.js';
import {createDynamicItineraryRouter} from '../src/dynamicResearch/routing.js';
import {planDynamicResearch} from '../src/dynamicResearch/planner.js';
import {unknownAccess} from '../src/dynamicResearch/access.js';
import {distanceMeters} from '../src/dynamicResearch/places.js';
import {sanitizeCampaignReplay,replayCampaignCapture} from '../src/ownerAccess/campaignReplay.js';
import {buildGraphHopperRequest} from '../src/routing/graphHopperProvider.js';
import {createVercelPrivateOwnerHandler} from '../src/ownerAccess/vercelOwnerRuntime.js';
const stamp=()=>new Date().toISOString(),anchor={latitude:57.2,longitude:-4.7};
const coordinate=(latitude=57.22,longitude=-4.68)=>({latitude,longitude,precision:0.0001,globe:'http://www.wikidata.org/entity/Q2'});
const claim=value=>({rank:'normal',mainsnak:{snaktype:'value',datavalue:{value}}});
const entity=(id='Q11',name='Fixture Ridge',point=coordinate())=>({id,type:'item',lastrevid:123,modified:'2026-01-01T00:00:00Z',labels:{en:{language:'en',value:name}},aliases:{},claims:{P625:[claim(point)],P18:[claim('Fixture.jpg')]}});
const web=(text='Fixture Ridge and Fixture Lake are named source suggestions.')=>({provider:'google_grounding',retrievedAt:stamp(),observedSearchQueries:1,blocks:[{text,citations:[{url:'https://park.example.org/read',title:'Synthetic cited page',startIndex:0,endIndex:text.length}]}],retrievedSourceURLs:['https://park.example.org/read'],searchSuggestions:[]});
const request={anchor,name:'Fixture Ridge',radiusMeters:8000,language:'en'};
const rawFixture=JSON.parse(readFileSync(new URL('./fixtures/wikidata-ilsestein-source.json',import.meta.url)));
function wikiFetch(records={Q11:entity()},search=[{id:'Q11'}]){
 const calls=[];const fetchImpl=async(url,init)=>{const u=new URL(url);calls.push(u);assert.equal(init.method,'GET');assert.equal(init.credentials,'omit');assert.equal(init.headers['User-Agent'],WIKIDATA_USER_AGENT);assert.ok(isWikidataPlaceAPI(u,init));
  return Response.json(u.searchParams.get('action')==='wbsearchentities'?{search}:{entities:Object.fromEntries(u.searchParams.get('ids').split('|').map(id=>[id,records[id]]))});};return {calls,fetchImpl};
}
async function resolveRecord(record=entity(),extra={}){const f=wikiFetch({[record.id]:record},[{id:record.id}]);return createWikidataNamedPlaceResolver(f).resolve({...request,...extra},{webResearch:web(),...extra.options});}
test('actual public Ilsestein source fixture resolves preferred P625, exact identity and original old modified time without fake OSM fields',async()=>{
 const calls=[];const r=createWikidataNamedPlaceResolver({fetchImpl:async u=>{calls.push(new URL(u));return Response.json(new URL(u).searchParams.get('action')==='wbsearchentities'?rawFixture.search:rawFixture.entities);}});
 const input={anchor:{latitude:51.86,longitude:10.68},name:'Ilsestein',radiusMeters:10000,language:'de'};
 const plain=web('Ilsestein is a source-named destination.');
 assert.equal((await r.resolve(input,{webResearch:plain})).state,'ambiguous');
 const bound=web('Ilsestein is a source-named destination.');bound.blocks[0].citations[0].url='https://www.wikidata.org/wiki/Q1659244';bound.retrievedSourceURLs=['https://www.wikidata.org/wiki/Q1659244'];
 const boundResolver=createWikidataNamedPlaceResolver({fetchImpl:async u=>Response.json(new URL(u).searchParams.get('action')==='wbsearchentities'?rawFixture.search:{entities:{Q1659244:rawFixture.entities.entities.Q1659244}})});
 const result=await boundResolver.resolve(input,{webResearch:bound});
 assert.equal(result.state,'resolved');const p=result.place,e=rawFixture.entities.entities.Q1659244;
 assert.equal(p.id,'wikidata:Q1659244');assert.equal(p.source.revision,e.lastrevid);assert.equal(p.source.updatedAt,new Date(e.modified).toISOString());
 assert.equal(p.coordinatePrecisionDegrees,0.000001);assert.ok(p.coordinatePrecisionMeters<=100);assert.equal(p.source.version,undefined);assert.equal(p.source.snapshotAt,undefined);assertWikidataPlace(p);assert.equal(calls.length,2);
 const media=linkedWikidataEvidence(rawFixture.entities,p);assert.ok(media?.imageFile);assert.equal(media.sourceURL,p.source.url);
 const rawPhoto=JSON.parse(readFileSync(new URL('./fixtures/commons-ilsestein-source.json',import.meta.url)));
 const {licensedCommonsPhoto}=await import('../src/dynamicResearch/placeMedia.js');const photo=licensedCommonsPhoto(rawPhoto,media);
 assert.equal(photo.license,'CC BY 3.0 de');assert.equal(photo.licenseURL,'https://creativecommons.org/licenses/by/3.0/de/');assert.ok(photo.credit);assert.equal(photo.placeSourceURL,p.source.url);assert.equal(new URL(photo.url).search,'');
 const poisoned=structuredClone(rawPhoto);Object.values(poisoned.query.pages)[0].imageinfo[0].extmetadata.LicenseUrl.value='https://creativecommons.org/licenses/by/3.0/';assert.equal(licensedCommonsPhoto(poisoned,media),null);
});
test('best rank is shared by coordinate and photo identity; multiple best-rank statements remain ambiguous',async()=>{
 const e=entity();e.claims.P625.unshift({...claim(coordinate(57.23,-4.69)),rank:'deprecated'});e.claims.P625.push({...claim(coordinate()),rank:'preferred'});
 e.claims.P18.push({...claim('Preferred.jpg'),rank:'preferred'});
 const result=await resolveRecord(e);assert.equal(result.state,'resolved');assert.equal(linkedWikidataEvidence({entities:{Q11:e}},result.place).imageFile,'Preferred.jpg');
 for(const rank of ['normal','preferred']){const bad=entity();bad.claims.P625=[{...claim(coordinate()),rank},{...claim(coordinate(57.21,-4.69)),rank}];assert.equal((await resolveRecord(bad)).state,'ambiguous');}
});
test('missing, deprecated, non-Earth, invalid, coarse and ambiguous coordinates cannot become routable places',async()=>{
 for(const mutate of [e=>delete e.claims.P625,e=>e.claims.P625[0].rank='deprecated',e=>e.claims.P625[0].mainsnak.snaktype='novalue',e=>e.claims.P625[0].mainsnak.datavalue.value.globe='http://www.wikidata.org/entity/Q111',e=>delete e.claims.P625[0].mainsnak.datavalue.value.precision,e=>e.claims.P625[0].mainsnak.datavalue.value.precision=1,e=>e.claims.P625[0].mainsnak.datavalue.value.latitude=91,e=>e.lastrevid=0]){
  const e=entity();mutate(e);assert.equal((await resolveRecord(e)).state,'ambiguous');
 }
 const e=entity();e.claims.P625[0].mainsnak.datavalue.value=coordinate(1,1);assert.equal((await resolveRecord(e)).state,'no_match_in_region');
 const f=wikiFetch({Q11:entity(),Q12:entity('Q12')},[{id:'Q11'},{id:'Q12'}]);assert.equal((await createWikidataNamedPlaceResolver(f).resolve(request,{webResearch:web()})).state,'ambiguous');
 const unrelated=entity();unrelated.labels.en.value='Another place';assert.equal((await resolveRecord(unrelated)).state,'no_match_in_region');
});
test('source-backed aliases are allowed; invented names, saturated discovery and failed source retrieval are never promoted',async()=>{
 const e=entity();e.labels.en.value='Canonical Ridge';e.aliases.en=[{value:'Fixture Ridge'}];assert.equal((await resolveRecord(e)).state,'resolved');
 const f=wikiFetch();assert.equal((await createWikidataNamedPlaceResolver(f).resolve(request,{webResearch:web('Unrelated text.')})).state,'no_match_in_region');assert.equal(f.calls.length,0);
 const saturated=wikiFetch({},Array.from({length:5},(_,i)=>({id:`Q${i+1}`})));assert.equal((await createWikidataNamedPlaceResolver(saturated).resolve(request,{webResearch:web()})).state,'ambiguous');assert.equal(saturated.calls.length,1);
 const unavailable=createWikidataNamedPlaceResolver({fetchImpl:async()=>new Response('',{status:503})});await assert.rejects(unavailable.resolve(request,{webResearch:web()}),{code:'provider_unavailable'});
});
test('new entity reads are serial, duplicate names reuse original evidence and caller cancellation sends nothing',async()=>{
 let active=0,maximum=0,calls=0;
 const f=wikiFetch();const r=createWikidataNamedPlaceResolver({fetchImpl:async(...args)=>{active++;maximum=Math.max(maximum,active);calls++;await new Promise(resolve=>setTimeout(resolve,2));try{return await f.fetchImpl(...args);}finally{active--;}}});
 await Promise.all([r.resolve(request,{webResearch:web()}),r.resolve({...request,radiusMeters:9000},{webResearch:web()})]);assert.equal(maximum,1);assert.equal(calls,4);
 await r.resolve(request,{webResearch:web()});assert.equal(calls,4);
 const aborted=createWikidataNamedPlaceResolver({fetchImpl:()=>assert.fail('request after caller abort')});await assert.rejects(aborted.resolve(request,{webResearch:web(),signal:AbortSignal.abort()}));
 for(const url of ['https://www.wikidata.org/w/api.php?action=edit','https://evil.example.org/w/api.php','https://www.wikidata.org/w/api.php?action=wbgetentities&ids=Q1&props=info&format=json&maxlag=5&maxage=0'])assert.equal(isWikidataPlaceAPI(new URL(url)),false);
});
const commons=()=>({query:{pages:[{title:'File:Fixture.jpg',imageinfo:[{mime:'image/jpeg',thumburl:'https://upload.wikimedia.org/wikipedia/commons/thumb/a/ab/Fixture.jpg/800px-Fixture.jpg',extmetadata:{LicenseShortName:{value:'CC BY-SA 4.0'},LicenseUrl:{value:'https://creativecommons.org/licenses/by-sa/4.0/'},Artist:{value:'Synthetic fixture author'}}}]}]}});
test('Overpass outage -> independent Wiki names -> existing strict provider geometry -> exact licensed photo and replay',async()=>{
 const points=[anchor,{latitude:57.2,longitude:-4.68},{latitude:57.22,longitude:-4.68},{latitude:57.22,longitude:-4.7},anchor];
 const records={Q11:entity(),Q12:entity('Q12','Fixture Lake',coordinate(57.22,-4.7))};let osm=0,providerCalls=0,turn=0;const events=[];
 const fetchImpl=async(url,init)=>{const u=new URL(url);if(u.hostname==='overpass-api.de'){osm++;return new Response('',{status:502});}
  if(u.pathname==='/w/api.php'&&u.hostname==='www.wikidata.org')return Response.json(u.searchParams.get('action')==='wbsearchentities'?{search:[{id:u.searchParams.get('search')==='Fixture Ridge'?'Q11':'Q12'}]}:{entities:Object.fromEntries(u.searchParams.get('ids').split('|').map(id=>[id,records[id]]))});
  if(u.hostname==='www.wikidata.org')return Response.json({entities:{[u.pathname.split('/').at(-1).replace('.json','')]:records[u.pathname.split('/').at(-1).replace('.json','')]}});
  if(u.hostname==='commons.wikimedia.org')return Response.json(commons());assert.fail('unexpected fixture URL');};
 const sources=createPlaceSources({fetchImpl,userAgent:'Offline fixture'}),media=createLinkedPlaceReader({fetchImpl,userAgent:'Offline fixture'});
 const geom=ps=>({type:'LineString',coordinates:ps.map(p=>[p.longitude,p.latitude])});
 const router=createDynamicItineraryRouter({onPrivateReplay:async e=>events.push(sanitizeCampaignReplay(e)),provider:{route:async r=>{
  providerCalls++;assert.deepEqual(r.points,[points[0],points[2],points[3],points[4]]);assert.equal(r.algorithm,undefined);
  events.push(sanitizeCampaignReplay({type:'provider_dispatch',attemptId:'00000000-0000-4000-8000-000000000001',payload:JSON.parse(buildGraphHopperRequest(r,{baseUrl:'https://graphhopper.com/api/1',apiKey:'offline-fixture'},{unsimplifiedGeometry:true}).init.body)}));
  const distance=points.slice(1).reduce((n,p,i)=>n+distanceMeters(points[i],p),0),time=Math.round(distance*1000);
  const response={provider:'graphhopper',snapped_waypoints:geom(r.points),paths:[{distance,time,ascend:100,descend:100,points:geom(points),instructions:[{text:'Synthetic',distance,time,interval:[0,4],sign:0}],details:{road_class:[[0,4,'path']],surface:[],hike_rating:[]}}]};
  events.push(sanitizeCampaignReplay({type:'provider_response',response}));return response;
 }}});
 const call=(id,name,args)=>({type:'function_call',id,name,arguments:args});
 const input={prompt:'A loop through Fixture Ridge and Fixture Lake.',locationName:'Fixture village',researchMode:'web_and_map',anchor,intent:{activityType:'hiking',routeType:'loop',targetDistanceKm:7},preferences:{desiredFeatures:['viewpoint']}};
 const result=await planDynamicResearch(input,{search:sources.search,resolve:sources.resolve,placeSourceState:sources.state,researchWeb:async()=>web(),enrich:media.enrich,photo:media.photo,
  access:async({places})=>places.map(p=>unknownAccess(p,'source_unavailable')),route:router,reviewPlan:async()=>({decision:'partial',summary:'Measured source-bound route.',remainingWishes:['Current views and access remain unverified.'],evidenceIds:['wikidata:Q11','wikidata:Q12']}),
  interact:async history=>{assert.ok(JSON.stringify(history).includes(turn===0?'categorySourceUnavailable':'wikidata:Q11'));return {steps:turn++===0?[call('n1','resolve_named_place',{name:'Fixture Ridge',radiusMeters:8000,required:true}),call('n2','resolve_named_place',{name:'Fixture Lake',radiusMeters:8000,required:true})]:[call('r','route_itinerary',{placeIds:['wikidata:Q11','wikidata:Q12'],requiredPlaceIds:['wikidata:Q11','wikidata:Q12']})]};}});
 assert.equal(result.accepted,true);assert.equal(providerCalls,1);assert.equal(osm,1);assert.equal(result.places.length,2);assert.ok(result.places.every(p=>p.photo?.license==='CC BY-SA 4.0'&&p.photo.placeSourceURL===p.source.url&&p.access.state==='unknown'));assert.equal(result.counts.resolutions,2);assert.equal((await replayCampaignCapture(events)).results[0].accepted,true);
 const p=result.places[0],changed=structuredClone(records.Q11);changed.lastrevid++;assert.equal(linkedWikidataEvidence({entities:{Q11:changed}},p),null);
 const moved=structuredClone(records.Q11);moved.claims.P625[0].mainsnak.datavalue.value.latitude+=0.0001;assert.equal(linkedWikidataEvidence({entities:{Q11:moved}},p),null);
});
test('an unresolved required target stops before any route provider call',async()=>{
 let calls=0,turns=0;const sources=createPlaceSources({userAgent:'Offline fixture',fetchImpl:async u=>new URL(u).hostname==='overpass-api.de'?new Response('',{status:502}):Response.json({search:[]})});
 await assert.rejects(planDynamicResearch({prompt:'Visit Fixture Ridge.',researchMode:'web_and_map',anchor,intent:{routeType:'loop',activityType:'hiking',targetDistanceKm:7},preferences:{desiredFeatures:['viewpoint']}},{search:sources.search,resolve:sources.resolve,placeSourceState:sources.state,researchWeb:async()=>web(),reviewPlan:async()=>assert.fail('quality before route'),interact:async()=>({steps:turns++===0?[{type:'function_call',id:'required',name:'resolve_named_place',arguments:{name:'Fixture Ridge',radiusMeters:8000,required:true}}]:[]}),route:async()=>{calls++;assert.fail('route without required identity');}}),error=>error.privatePlannerReason==='required_place_unresolved');assert.equal(calls,0);
});
function httpObjects(){const req=new EventEmitter();Object.assign(req,{method:'GET',url:'/api/private-owner/source-readyz',headers:{host:'backend-fixture.vercel.app'}});const res=new EventEmitter();Object.assign(res,{writableEnded:false,writeHead(status,headers){this.status=status;this.headers=headers;},end(body){this.body=JSON.parse(body);this.writableEnded=true;}});return {req,res};}
test('preview source-only gate validates actual free fallback before pool/epoch/provider admission; full readyz stays closed without DB configuration',async()=>{
 const e={NODE_ENV:'production',VERCEL_ENV:'preview',OWNER_ACCESS_ENABLED:'true',OWNER_ACCESS_DYNAMIC_RESEARCH_ENABLED:'true',OWNER_ACCESS_CAMPAIGN_ENABLED:'true',VERCEL_PROJECT_ID:'prj_s58Xlu24J4AkuvUIjDaX5Uc454R7',VERCEL_DEPLOYMENT_ID:'dpl_fixture',VERCEL_URL:'backend-fixture.vercel.app'};let verified=0,calls=0;
 const sourceProofReader=()=>{verified++;return {commit:'a'.repeat(40),backendTree:'b'.repeat(40),proofSHA256:'c'.repeat(64)};};
 const fetchImpl=async u=>{calls++;const url=new URL(u);if(url.hostname.includes('overpass'))return new Response('',{status:502});return Response.json(url.searchParams.get('action')==='wbsearchentities'?{search:[{id:'Q513'}]}:{entities:{Q513:entity('Q513','Mount Everest',coordinate(27.9881,86.925))}});};
 const handler=createVercelPrivateOwnerHandler({env:e,PoolClass:class{constructor(){assert.fail('DB during source-only preflight');}},sourceProofReader,fetchImpl});
 const a=httpObjects();await handler(a.req,a.res);assert.equal(a.res.status,200);assert.equal(a.res.headers['X-Wanderful-Place-Source'],'wikidata');assert.equal(verified,1);assert.equal(calls,4);
 const b=httpObjects();b.req.url='/api/private-owner/readyz';await handler(b.req,b.res);assert.equal(b.res.status,503);assert.equal(calls,4);
 const c=httpObjects();await createVercelPrivateOwnerHandler({env:{...e,VERCEL_ENV:'production'},sourceProofReader,fetchImpl})(c.req,c.res);assert.equal(c.res.status,503);assert.equal(calls,4);
});

test('Overpass discovery leaves room for replica failover and stops at its slot even when IO ignores abort; subsequent named fallback remains usable and caller abort is terminal',async t=>{
 t.mock.timers.enable({apis:['setTimeout']});let mapSignal,mapCalls=0;const f=wikiFetch();
 const sources=createPlaceSources({userAgent:'Offline fixture',fetchImpl:async(u,init)=>{if(new URL(u).hostname==='overpass-api.de'){mapCalls++;mapSignal=init.signal;return new Promise(()=>{});}return f.fetchImpl(u,init);}});
 const pending=sources.search({anchor,radiusMeters:8000,kinds:['viewpoint']});await new Promise(resolve=>setImmediate(resolve));
 t.mock.timers.tick(OVERPASS_PLACE_SLOT_MS);assert.deepEqual(await pending,[]);assert.equal(mapSignal.aborted,true);
 assert.equal((await sources.resolve(request,{webResearch:web()})).state,'resolved');assert.equal(mapCalls,1);
 const caller=createPlaceSources({userAgent:'Offline fixture',fetchImpl:()=>assert.fail('IO after caller cancellation')});await assert.rejects(caller.search({anchor,radiusMeters:8000,kinds:['viewpoint']},{signal:AbortSignal.abort()}));assert.equal(caller.state(),'mapped_discovery');
});

test('an Overpass gateway refusal (406) switches to the named fallback instead of failing the plan',async()=>{
 let osm=0;const sources=createPlaceSources({userAgent:'Offline fixture',fetchImpl:async u=>{if(new URL(u).hostname==='overpass-api.de'){osm++;return new Response('<html>406</html>',{status:406});}return Response.json({search:[]});}});
 assert.deepEqual(await sources.search({anchor,radiusMeters:6000,kinds:['viewpoint']}),[]);
 assert.equal(sources.state(),'named_fallback');
 assert.deepEqual(await sources.search({anchor,radiusMeters:6000,kinds:['peak']}),[]);
 assert.equal(osm,1);
});
