import test from 'node:test';
import assert from 'node:assert/strict';
import {planDynamicResearch,DYNAMIC_LIMITS} from '../src/dynamicResearch/planner.js';
import {createDynamicItineraryRouter} from '../src/dynamicResearch/routing.js';
import {createGraphHopperProvider} from '../src/routing/graphHopperProvider.js';
import {createLinkedPlaceReader} from '../src/dynamicResearch/placeMedia.js';
import {createGenericConditionLookup} from '../src/dynamicResearch/genericConditions.js';
import {createGeminiQualityReview} from '../src/dynamicResearch/quality.js';
import {distanceMeters} from '../src/dynamicResearch/places.js';
import {checkAcceptancePhotos,routeAcceptanceEvidence} from '../src/ownerAccess/routeAcceptanceEvidence.js';

// Synthetic dependency responses reproduce the observed C10 counter shape.
// Provider bodies and the real resolved identity were not present in its capture.
const anchor={latitude:57.2,longitude:-4.7};
const request={prompt:'A twelve kilometre loop with a source-backed stop.',anchor,
 researchMode:'web_and_map',locationName:'Offline fixture village',
 intent:{routeType:'loop',activityType:'hiking',targetDistanceKm:12},
 preferences:{desiredFeatures:['viewpoint']},constraints:{hardAvoidances:[]}};
const place={id:'wikidata:Q123456',name:'Offline sourced stop',category:'named_place',
 coordinate:{latitude:57.24,longitude:-4.69},coordinateKind:'entity_coordinate',wikidataId:'Q123456',
 coordinatePrecisionDegrees:0.00001,coordinatePrecisionMeters:2,
 source:{provider:'wikidata',url:'https://www.wikidata.org/wiki/Q123456',license:'CC0',
 attribution:'Wikidata contributors',revision:123,updatedAt:'2026-10-01T00:00:00.000Z',retrievedAt:new Date().toISOString()}};
const web={provider:'google_grounding',retrievedAt:'2026-10-21T00:00:00Z',observedSearchQueries:1,
 blocks:[{text:'An independently sourced place.',citations:[{url:place.source.url,title:'Offline fixture',startIndex:0,endIndex:31}]}],
 retrievedSourceURLs:[place.source.url],searchSuggestions:['<div>Offline attribution</div>']};
const call=(id,name,args)=>({type:'function_call',id,name,arguments:args});
const limits={...DYNAMIC_LIMITS,generations:8,routes:3};
function fixture({missingRequired=false,knownRequired=false,rejectRoute=false,rejectQuality=false,exclude=false}={}){
 const seen={google:1,turns:0,resolutions:0,routes:0,reviews:0,selection:null}; // includes one intent request
 const charge=n=>{seen.google+=n;assert.ok(seen.google<=9,'no Google correction reserve remains');};
 const deps={
  researchWeb:async(_input,options)=>{charge(2);options.reserveGeneration();return web;},
  search:async()=>[],placeSourceState:()=> 'named_fallback',
  interact:async()=>{
   charge(1);seen.turns++;
   if(seen.turns===1)return {steps:[call('search','search_places',{radiusMeters:6000,kinds:['viewpoint']})]};
   if(seen.turns===2)return {steps:[
    call('missing-a','resolve_named_place',{name:'Missing optional A',radiusMeters:6000,required:missingRequired}),
    call('known','resolve_named_place',{name:place.name,radiusMeters:6000,required:knownRequired}),
    call('missing-b','resolve_named_place',{name:'Missing optional B',radiusMeters:6000,required:false})]};
   throw Error('an unnecessary third paid model turn was requested');
  },
  resolve:async input=>{seen.resolutions++;return input.name===place.name?{state:'resolved',place:structuredClone(place)}:{state:'no_match_in_region'};},
  ...(exclude?{access:async()=>[{placeId:place.id,state:'excluded',reason:'fixture_exclusion'}]}:{}),
  route:async({places,request:original})=>{
   seen.routes++;assert.deepEqual(places.map(p=>p.coordinate),[place.coordinate]);assert.deepEqual(original,request);
   return rejectRoute?{accepted:false,reasonCode:'hard_constraint_exceeded'}:{accepted:true,
    path:{points:{coordinates:[[-4.7,57.2],[-4.69,57.21],[-4.68,57.205],[-4.7,57.2]]}},
    statistics:{distanceMeters:12000,durationSeconds:10800,elevationGainMeters:300},limitations:['Offline measured-route fixture only.']};
  },
  currentInformation:async({area},options)=>{
   charge(3);for(let i=0;i<3;i++)assert.equal(options.reserveGeneration(),true);
   return {area,checkedAt:'2026-10-21T00:00:00Z',notices:[],sources:[]};
  },
  reviewPlan:async context=>{
   charge(1);seen.reviews++;assert.deepEqual(context.request,request);
   return {decision:rejectQuality?'reject':'complete',summary:'Offline quality fixture.',remainingWishes:[],evidenceIds:[place.id]};
  }
 };
 const options={limits,onPrivateReplay:async event=>{if(event.type==='selection')seen.selection=event;}};
 return {seen,deps,options};
}

test('C10 regression: one disclosed identity after three resolutions routes without a third model turn, using nine Google calls including intent',async()=>{
 const f=fixture();const result=await planDynamicResearch(request,f.deps,f.options);
 assert.equal(f.seen.turns,2);assert.equal(f.seen.resolutions,3);assert.equal(f.seen.routes,1);assert.equal(f.seen.reviews,1);
 assert.equal(f.seen.google,9);assert.equal(result.counts.generations,8);assert.equal(result.counts.resolutions,3);
 assert.deepEqual(f.seen.selection.placeIds,[place.id]);assert.deepEqual(result.places[0].coordinate,place.coordinate);
 assert.equal(result.qualityReview.decision,'complete');assert.equal(result.places[0].photo,null);
});
test('the sole known mandatory destination remains required on the existing route path',async()=>{
 const f=fixture({knownRequired:true});await planDynamicResearch(request,f.deps,f.options);
 assert.deepEqual(f.seen.selection.requiredPlaceIds,[place.id]);assert.equal(f.seen.google,9);
});
test('an unresolved mandatory destination still fails before routing or quality',async()=>{
 const f=fixture({missingRequired:true});
 await assert.rejects(planDynamicResearch(request,f.deps,f.options),e=>e.code==='research_no_acceptable_route'&&e.privatePlannerReason==='required_place_unresolved');
 assert.equal(f.seen.routes,0);assert.equal(f.seen.reviews,0);
});
test('automatic selection cannot bypass geometry rejection',async()=>{
 const f=fixture({rejectRoute:true});await assert.rejects(planDynamicResearch(request,f.deps,f.options),{code:'research_no_acceptable_route'});
 assert.equal(f.seen.routes,1);assert.equal(f.seen.reviews,0);assert.equal(f.seen.turns,2);
});
test('automatic selection cannot bypass full-request quality rejection',async()=>{
 const f=fixture({rejectQuality:true});await assert.rejects(planDynamicResearch(request,f.deps,f.options),{code:'research_no_acceptable_route'});
 assert.equal(f.seen.reviews,1);assert.equal(f.seen.turns,2);assert.equal(f.seen.google,9);
});
test('an excluded identity is never automatically routed',async()=>{
 const f=fixture({exclude:true});await assert.rejects(planDynamicResearch(request,f.deps,f.options));
 assert.equal(f.seen.routes,0);assert.equal(f.seen.reviews,0);
});

for(const validLicense of [true,false])test(`nine-call transition uses existing GraphHopper, conditions, quality and photo validators; validLicense=${validLicense}`,async()=>{
 const f=fixture();let gh=0,head=0,conditionReads=0,extractions=0,qualityCalls=0;
 const points=[anchor,place.coordinate,{latitude:57.24,longitude:-4.74},{latitude:57.2,longitude:-4.74},anchor];
 const geom=ps=>({type:'LineString',coordinates:ps.map(p=>[p.longitude,p.latitude])});
 const distance=points.slice(1).reduce((n,p,i)=>n+distanceMeters(points[i],p),0),time=Math.round(distance/1.2*1000);
 const provider=createGraphHopperProvider({env:{GRAPHHOPPER_API_KEY:'offline-provider-fixture'},fetchImpl:async(url,init)=>{
  assert.equal(new URL(url).hostname,'graphhopper.com');assert.equal(init.method,'POST');gh++;
  const body=JSON.parse(init.body);assert.deepEqual(body.points,geom([anchor,place.coordinate,anchor]).coordinates);
  return Response.json({snapped_waypoints:geom([anchor,place.coordinate,anchor]),paths:[{distance,time,ascend:100,descend:100,points:geom(points),
   instructions:[{text:'Offline provider geometry',distance,time,interval:[0,points.length-1],sign:0}],details:{road_class:[[0,points.length-1,'path']],surface:[],hike_rating:[]}}]});
 }});
 const router=createDynamicItineraryRouter({provider});f.deps.route=async(...args)=>{const measured=await router(...args);assert.equal(measured.accepted,true,JSON.stringify(measured));return measured;};
 const claim=value=>({rank:'normal',mainsnak:{snaktype:'value',datavalue:{value}}});
 const media=createLinkedPlaceReader({userAgent:'Offline transition fixture',fetchImpl:async url=>{
  const u=new URL(url);
  if(u.hostname==='www.wikidata.org')return Response.json({entities:{Q123456:{id:'Q123456',type:'item',lastrevid:place.source.revision,modified:place.source.updatedAt,
   claims:{P625:[claim({...place.coordinate,precision:place.coordinatePrecisionDegrees,globe:'http://www.wikidata.org/entity/Q2'})],P18:[claim('Fixture.jpg')]}}}});
  assert.equal(u.hostname,'commons.wikimedia.org');
  return Response.json({query:{pages:[{title:'File:Fixture.jpg',imageinfo:[{mime:'image/jpeg',thumbmime:'image/jpeg',thumburl:'https://upload.wikimedia.org/wikipedia/commons/thumb/a/ab/Fixture.jpg/800px-Fixture.jpg',
   extmetadata:{Artist:{value:'Synthetic offline fixture author'},LicenseShortName:{value:validLicense?'CC BY-SA 4.0':'Unverified'},LicenseUrl:{value:'https://creativecommons.org/licenses/by-sa/4.0/'}}}]}]}});
 }});
 f.deps.enrich=media.enrich;f.deps.photo=media.photo;
 f.deps.currentInformation=createGenericConditionLookup({userAgent:'Offline transition fixture',
  researchWeb:async(_input,options)=>{f.seen.google+=2;options.reserveGeneration();return web;},
  extractConditions:async()=>{f.seen.google++;extractions++;return {notices:[]};},
  publicFetchImpl:async url=>{conditionReads++;const r=new Response('<html><head><title>Offline source</title></head><body><main><p>Offline sourced stop. This synthetic current-information page makes no verified outdoor or safety claims.</p></main></body></html>',{headers:{'content-type':'text/html'}});Object.defineProperty(r,'url',{value:new URL(url).href});return r;}
 });
 f.deps.reviewPlan=createGeminiQualityReview({apiKey:'offline-quality-fixture',model:'gemini-3.8-flash',fetchImpl:async(_url,init)=>{
  f.seen.google++;qualityCalls++;assert.equal(JSON.parse(init.body).tools[0].name,'review_route_quality');
  return Response.json({steps:[call('review','review_route_quality',{decision:'partial',summary:'Offline measured-route review.',remainingWishes:['Current access remains unverified.'],evidenceIds:[place.id]})]});
 }});
 const route=await planDynamicResearch(request,f.deps,f.options),payload={schemaVersion:3,state:'routed',route};
 const photos=await checkAcceptancePhotos(payload,{fetchImpl:async(url,init)=>{head++;assert.equal(init.method,'HEAD');assert.equal(new URL(url).hostname,'upload.wikimedia.org');return new Response(null,{status:200,headers:{'content-type':'image/jpeg'}});}});
 const checked=routeAcceptanceEvidence(payload,{intent:{parserSource:'remoteAI'},planElapsedMs:1000,photoChecks:photos});
 assert.equal(route.counts.generations,8);assert.equal(f.seen.google,9);assert.equal(f.seen.turns,2);assert.equal(gh,1);
 assert.equal(conditionReads,1);assert.equal(extractions,1);assert.equal(qualityCalls,1);assert.equal(head,validLicense?1:0);
 assert.equal(checked.acceptance.sourceAndGeometryValidated,true);assert.equal(checked.pass,validLicense);
 assert.equal(route.geometryProvider,'graphhopper');assert.equal(route.statistics.distanceMeters,distance);
 assert.equal(route.places[0].photo?.license,validLicense?'CC BY-SA 4.0':undefined);
});
