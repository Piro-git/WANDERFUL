import test from 'node:test';
import assert from 'node:assert/strict';
import {randomUUID} from 'node:crypto';
import {ownerDynamicPlanningConfiguration,createOwnerDynamicPlanningEndpoints} from '../src/ownerAccess/ownerDynamicPlanning.js';
import {digest} from '../src/ownerAccess/campaignManifest.js';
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
const request={prompt:'A twelve kilometre loop from the offline fixture village with a source-backed stop.',anchor,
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
function fixture({singleRound=false,missingRequired=false,knownRequired=false,rejectRoute=false,rejectQuality=false,exclude=false,resolutionState}={}){
 const seen={google:1,turns:0,resolutions:0,routes:0,reviews:0,selection:null}; // includes one intent request
 const charge=n=>{seen.google+=n;assert.ok(seen.google<=(singleRound?8:9),'no Google correction reserve remains');};
 const deps={
  researchWeb:async(_input,options)=>{charge(2);options.reserveGeneration();return web;},
  search:async()=>[],placeSourceState:()=> singleRound?'named_fallback':'mapped_discovery',
  interact:async()=>{
   charge(1);seen.turns++;
   if(singleRound){assert.equal(seen.turns,1);return {steps:[call('known','resolve_named_place',{name:place.name,radiusMeters:6000,required:knownRequired})]};}
   if(seen.turns===1)return {steps:[call('search','search_places',{radiusMeters:6000,kinds:['viewpoint']})]};
   if(seen.turns===2)return {steps:[
    call('missing-a','resolve_named_place',{name:'Missing optional A',radiusMeters:6000,required:missingRequired}),
    call('known','resolve_named_place',{name:place.name,radiusMeters:6000,required:knownRequired}),
    call('missing-b','resolve_named_place',{name:'Missing optional B',radiusMeters:6000,required:false})]};
   throw Error('an unnecessary third paid model turn was requested');
  },
  resolve:async input=>{seen.resolutions++;return resolutionState?{state:resolutionState}:input.name===place.name?{state:'resolved',place:structuredClone(place)}:{state:'no_match_in_region'};},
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
 const options={limits:singleRound?{...limits,generations:7}:limits,onPrivateReplay:async event=>{if(event.type==='selection')seen.selection=event;}};
 return {seen,deps,options};
}

test('C10 regression: one disclosed identity after three resolutions routes without a third model turn, using nine Google calls including intent',async()=>{
 const f=fixture();const result=await planDynamicResearch(request,f.deps,f.options);
 assert.equal(f.seen.turns,2);assert.equal(f.seen.resolutions,3);assert.equal(f.seen.routes,1);assert.equal(f.seen.reviews,1);
 assert.equal(f.seen.google,9);assert.equal(result.counts.generations,8);assert.equal(result.counts.resolutions,3);
 assert.deepEqual(f.seen.selection.placeIds,[place.id]);assert.deepEqual(result.places[0].coordinate,place.coordinate);
 // The requested viewpoint kind was searched and not mapped: an honest partial, never "complete".
 assert.equal(result.qualityReview.decision,'partial');assert.equal(result.places[0].photo,null);
 assert.deepEqual(result.wishCoverage.items.map(i=>[i.wish,i.status,i.reason]),[['viewpoint','not_found','not_mapped_in_search_area']]);
});
test('the sole known mandatory destination remains required on the existing route path',async()=>{
 const f=fixture({knownRequired:true});await planDynamicResearch(request,f.deps,f.options);
 assert.deepEqual(f.seen.selection.requiredPlaceIds,[place.id]);assert.equal(f.seen.google,9);
});
test('an unresolved mandatory destination is planned around and disclosed, never invented',async()=>{
 const f=fixture({missingRequired:true});
 const result=await planDynamicResearch(request,f.deps,f.options);
 assert.equal(f.seen.routes,1);assert.equal(f.seen.reviews,1);assert.deepEqual(result.places.map(p=>p.id),[place.id]);
 assert.deepEqual(result.wishCoverage.items.filter(i=>i.type==='place').map(i=>[i.wish,i.status,i.reason,i.place]),[['Missing optional A','not_found','no_match',null]]);
 assert.equal(result.qualityReview.decision,'partial');
 assert.ok(result.qualityReview.remainingWishes.includes('Missing optional A: not found in the map data'));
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

for(const failure of ['no_match_in_region','ambiguous','excluded','geometry','quality'])test(`one-turn application path preserves rejection: ${failure}`,async()=>{
 const f=fixture({singleRound:true,resolutionState:['no_match_in_region','ambiguous'].includes(failure)?failure:undefined,
  exclude:failure==='excluded',rejectRoute:failure==='geometry',rejectQuality:failure==='quality'});
 await assert.rejects(planDynamicResearch(request,f.deps,f.options),{code:'research_no_acceptable_route'});
 assert.equal(f.seen.turns,1);assert.ok(f.seen.google<=8);
 assert.equal(f.seen.routes,['geometry','quality'].includes(failure)?1:0);
 assert.equal(f.seen.reviews,failure==='quality'?1:0);
});

// Full production Owner -> endpoint -> dependency-factory composition. Only the
// durable repository and external HTTP responses are synthetic. No live capture
// or paid-provider acceptance is inferred from these fictional source records.
for(const validLicense of [true,false])test(`Owner campaign cap7 returns through the complete composition with eight total Google calls; photoLicense=${validLicense}`,async()=>{
 const started=Date.now(),expiry=new Date(started+1_200_000).toISOString(),events=[],replay=[],logs=[];
 const counts={google:0,graphhopper:0,intent:0,selection:0,web:0,conditions:0,quality:0,photo:0,public:0};
 const configuration=ownerDynamicPlanningConfiguration({NODE_ENV:'production',OWNER_ACCESS_ENABLED:'true',OWNER_ACCESS_DYNAMIC_RESEARCH_ENABLED:'true',
  OWNER_ACCESS_CAMPAIGN_ENABLED:'true',OWNER_ACCESS_CAMPAIGN_ID:'workflow-offline-one-turn-fixture',VERCEL_ENV:'preview',VERCEL_URL:'owner.example.com',
  VERCEL_PROJECT_ID:'prj_s58Xlu24J4AkuvUIjDaX5Uc454R7',VERCEL_DEPLOYMENT_ID:'dpl_offlinefixture',
  OWNER_ACCESS_KEY_ID:Buffer.alloc(32,1).toString('base64url'),DYNAMIC_RESEARCH_USER_AGENT:'Offline owner composition fixture',
  AI_PROVIDER:'google',GOOGLE_MODEL:'gemini-3.8-flash',GOOGLE_API_KEY:'synthetic-google-fixture',GRAPHHOPPER_API_KEY:'synthetic-gh-fixture'},
  {now:started,activationExpiresAt:expiry,sourceIdentity:{commit:'a'.repeat(40),backendTree:'b'.repeat(40),proofSHA256:'c'.repeat(64)}});
 assert.equal(configuration.providerEnv.DYNAMIC_RESEARCH_MAX_GENERATIONS,'7');
 assert.equal(configuration.providerEnv.DYNAMIC_RESEARCH_MAX_CURRENT_INFORMATION_GENERATIONS,'3');
 const issued={activityType:'hiking',routeType:'loop',startLocationQuery:request.locationName,endLocationQuery:null,regionQuery:null,
  targetDistanceKm:12,targetDurationMinutes:null,difficulty:null,desiredFeatures:['viewpoint'],avoidFeatures:[],mustHaveExperiences:[],preferredExperiences:[],maxElevationGainMeters:null,transportMode:'walking',
  rawPrompt:request.prompt,parserSource:'remoteAI',confidence:0.9,
  understanding:{summary:null,mustVisitPlaces:[],companions:[],wishes:[],wishKinds:[],requiredWishKinds:[],namedTrails:[],maximumDistanceKm:null,maximumDurationMinutes:null,maximumElevationGainMeters:null}};
 const repository={isDurable:true,
  async authorizeSession(input){events.push(['authorize',input]);return {leaseId:randomUUID(),installationId:'owner:offline_fixture',remainingCost:0,campaignStage:'http'};},
  async consumePlanningProviderAttempt(input){events.push(['reserve',input.provider]);counts[input.provider]++;
   assert.ok(counts.google<=8,'remaining campaign Google cap');assert.ok(counts.graphhopper<=3,'per-phase GraphHopper cap');return randomUUID();},
  async releaseLease(){events.push(['release']);},async campaignAttemptOutcome(){},
  async appendCampaignReplay({event}){replay.push(event);},
  async finishCampaign(value){events.push(['finish',value]);return value.intentVerified?{intentResultSHA256:digest(value.issuedIntent)}:{};}
 };
 const claim=value=>({rank:'normal',mainsnak:{snaktype:'value',datavalue:{value}}});
 const entity={id:'Q123456',type:'item',lastrevid:place.source.revision,modified:place.source.updatedAt,labels:{en:{language:'en',value:place.name}},
  claims:{P625:[claim({...place.coordinate,precision:place.coordinatePrecisionDegrees,globe:'http://www.wikidata.org/entity/Q2'})],P18:[claim('Fixture.jpg')]}};
 const points=[anchor,place.coordinate,{latitude:57.24,longitude:-4.74},{latitude:57.2,longitude:-4.74},anchor];
 const geom=ps=>({type:'LineString',coordinates:ps.map(p=>[p.longitude,p.latitude])});
 const distance=points.slice(1).reduce((n,p,i)=>n+distanceMeters(points[i],p),0),time=Math.round(distance/1.2*1000);
 const endpoint=createOwnerDynamicPlanningEndpoints({repository,configuration,now:()=>started,logger:{info:row=>logs.push(row)},
  publicFetchImpl:async url=>{counts.public++;assert.equal(new URL(url).href,place.source.url);
   const r=new Response(`<html><head><title>Offline source</title></head><body><main><p>${place.name}. This synthetic page makes no verified access or safety claims.</p></main></body></html>`,{headers:{'content-type':'text/html'}});
   Object.defineProperty(r,'url',{value:new URL(url).href});return r;},
  fetchImpl:async(url,init={})=>{
   const u=new URL(url);
   if(u.hostname==='generativelanguage.googleapis.com'){
    assert.deepEqual(events.at(-1),['reserve','google']);const input=JSON.parse(init.body);
    if(u.pathname.endsWith(':generateContent')){counts.web++;const text=place.name+' is a source-backed named place.';
     return Response.json({candidates:[{finishReason:'STOP',content:{role:'model',parts:[{text}]},
      groundingMetadata:{webSearchQueries:['Offline fixture village'],searchEntryPoint:{renderedContent:'<div>Offline attribution</div>'},
       groundingChunks:[{web:{uri:place.source.url,title:place.name}}],groundingSupports:[{segment:{partIndex:0,startIndex:0,endIndex:text.length,text},groundingChunkIndices:[0]}]},
      urlContextMetadata:{urlMetadata:[{retrievedUrl:place.source.url,urlRetrievalStatus:'URL_RETRIEVAL_STATUS_SUCCESS'}]}}]});
    }
    if(input.response_format){counts.intent++;return Response.json({status:'completed',steps:[{type:'model_output',content:[{type:'text',text:JSON.stringify(issued)}]}]});}
    if(input.tools.some(t=>t.name==='extract_local_conditions')){counts.conditions++;return Response.json({steps:[call('conditions','extract_local_conditions',{notices:[]})]});}
    if(input.tools.some(t=>t.name==='review_route_quality')){counts.quality++;const reviewContext=JSON.parse(input.input[0].content[0].text);
     assert.ok(JSON.stringify(reviewContext).includes(request.prompt));assert.equal(reviewContext.canRevise,false);
     return Response.json({steps:[call('review','review_route_quality',{decision:'partial',summary:'Offline measured-route review.',remainingWishes:['Current access remains unverified.'],evidenceIds:[place.id]})]});}
    counts.selection++;assert.equal(counts.selection,1,'no second selection request');
    assert.deepEqual(input.tools.map(t=>t.name),['resolve_named_place','route_itinerary']);
    const capacity=input.input.map(e=>{try{return JSON.parse(e.content?.[0]?.text);}catch{return null;}}).find(v=>v?.selectionCapacity)?.selectionCapacity;
    assert.equal(capacity?.remainingSelectionTurns,1);assert.equal(capacity.singleResolvedNameApplicationRoute,true);
    assert.match(capacity.instruction,/Preserve every required destination/);assert.match(capacity.instruction,/at most ONE/);
    assert.ok(!JSON.stringify(input.input).includes(place.id),'complete resolved record was not sent to selection model');
    return Response.json({status:'requires_action',steps:[call('select-name','resolve_named_place',{name:place.name,radiusMeters:6000,required:true})]});
   }
   if(['overpass-api.de','overpass.private.coffee'].includes(u.hostname))return new Response('Synthetic source outage',{status:502});
   if(u.hostname==='www.wikidata.org'){
    if(u.searchParams.get('action')==='wbsearchentities')return Response.json({search:[{id:entity.id}]});
    return Response.json({entities:{Q123456:entity}});
   }
   if(u.hostname==='commons.wikimedia.org')return Response.json({query:{pages:[{title:'File:Fixture.jpg',imageinfo:[{mime:'image/jpeg',thumbmime:'image/jpeg',
    thumburl:'https://upload.wikimedia.org/wikipedia/commons/thumb/a/ab/Fixture.jpg/800px-Fixture.jpg',extmetadata:{Artist:{value:'Synthetic author'},
    LicenseShortName:{value:validLicense?'CC BY-SA 4.0':'Unverified'},LicenseUrl:{value:'https://creativecommons.org/licenses/by-sa/4.0/'}}}]}]}});
   if(u.hostname==='graphhopper.com'){
    assert.equal(counts.graphhopper,1);assert.deepEqual(JSON.parse(init.body).points,geom([anchor,place.coordinate,anchor]).coordinates);
    return Response.json({snapped_waypoints:geom([anchor,place.coordinate,anchor]),paths:[{distance,time,ascend:100,descend:100,points:geom(points),
     instructions:[{text:'Offline provider geometry',distance,time,interval:[0,points.length-1],sign:0}],details:{road_class:[[0,points.length-1,'path']],surface:[],hike_rating:[]}}]});
   }
   if(u.hostname==='upload.wikimedia.org'){counts.photo++;assert.equal(init.method,'HEAD');return new Response(null,{headers:{'content-type':'image/jpeg'}});}
   assert.fail('unexpected external fixture request: '+u.origin+u.pathname);
  }
 });
 const context=()=>({headers:{authorization:'TrailMindRouteSession '+Buffer.alloc(32,2).toString('base64url'),'x-trailmind-request-id':randomUUID()}});
 const parsed=await endpoint.parseIntent({prompt:request.prompt,locale:'en'},context());assert.equal(parsed.statusCode,200,JSON.stringify(parsed.payload));
 assert.equal(parsed.payload.parserSource,'remoteAI');assert.equal(parsed.payload.campaignIntentReceipt.intentResultSHA256,digest(issued));
 const body={schemaVersion:3,...request,end:null,parserSource:parsed.payload.parserSource,intent:{activityType:parsed.payload.activityType,routeType:parsed.payload.routeType,targetDistanceKm:parsed.payload.targetDistanceKm,difficulty:parsed.payload.difficulty},
  preferences:{desiredFeatures:parsed.payload.desiredFeatures,avoidFeatures:parsed.payload.avoidFeatures,targetDurationMinutes:parsed.payload.targetDurationMinutes,distanceOrigin:'prompt',preferenceOrigin:'prompt'},
  constraints:{maximumDistanceKm:null,maximumDurationMinutes:null,maximumElevationGainMeters:null,hardAvoidances:[]}};
 const response=await endpoint.plan(body,context());assert.equal(response.statusCode,200,JSON.stringify({payload:response.payload,counts,logs}));
 assert.equal(response.payload.route.counts.generations,7);assert.equal(response.payload.route.geometryProvider,'graphhopper');
 assert.equal(response.payload.route.statistics.distanceMeters,distance);assert.equal(response.payload.campaignReceipt.pass,validLicense);
 assert.equal(response.payload.campaignReceipt.acceptance.sourceAndGeometryValidated,true);
 assert.deepEqual({...counts,public:undefined},{google:8,graphhopper:1,intent:1,selection:1,web:4,conditions:1,quality:1,photo:validLicense?1:0,public:undefined});
 assert.ok(counts.public>=1);const selected=replay.find(e=>e.type==='selection');
 assert.deepEqual(selected.applicationSelection,{reason:'finalization_reserve_only',modelSelectedName:true,modelDisclosed:false});
 assert.deepEqual(selected.requiredPlaceIds,[place.id]);assert.deepEqual(selected.placeIds,[place.id]);
});


test('one remaining selection turn never chooses among multiple resolved required destinations',async()=>{
 const f=fixture({singleRound:true});
 f.deps.interact=async()=>{f.seen.google++;f.seen.turns++;assert.equal(f.seen.turns,1);return {steps:[
  call('first','resolve_named_place',{name:place.name,radiusMeters:6000,required:true}),
  call('second','resolve_named_place',{name:'Second required fixture stop',radiusMeters:6000,required:true})]};};
 f.deps.resolve=async input=>({state:'resolved',place:{...structuredClone(place),...(input.name===place.name?{}:{id:'wikidata:Q123457',wikidataId:'Q123457',name:input.name})}});
 await assert.rejects(planDynamicResearch(request,f.deps,f.options),e=>e.code==='research_no_acceptable_route'&&e.privatePlannerReason==='selection_route_reserve');
 assert.equal(f.seen.turns,1);assert.equal(f.seen.routes,0);assert.equal(f.seen.reviews,0);
});
test('one-turn application choice never drops an unresolved required sibling',async()=>{
 const f=fixture({singleRound:true});
 f.deps.interact=async()=>{f.seen.google++;f.seen.turns++;return {steps:[
  call('known','resolve_named_place',{name:place.name,radiusMeters:6000,required:false}),
  call('missing','resolve_named_place',{name:'Missing required fixture stop',radiusMeters:6000,required:true})]};};
 // No model turn remains to plan around the missing destination; nothing is routed silently.
 await assert.rejects(planDynamicResearch(request,f.deps,f.options),e=>e.code==='research_no_acceptable_route');
 assert.equal(f.seen.turns,1);assert.equal(f.seen.routes,0);assert.equal(f.seen.reviews,0);
});
