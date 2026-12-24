import test from 'node:test';
import assert from 'node:assert/strict';
import {readFile} from 'node:fs/promises';
import {initialPlaceSearch,spatialSelectionHints} from '../src/dynamicResearch/selectionHints.js';
import {planDynamicResearch,DYNAMIC_LIMITS} from '../src/dynamicResearch/planner.js';
import {createDynamicItineraryRouter} from '../src/dynamicResearch/routing.js';
import {safeWaypointFailure} from '../src/llmPlanning/waypointFailureEvidence.js';
import {safePrivateProgress,createPrivatePlanningLogger} from '../src/ownerAccess/privatePlanningDiagnostics.js';
import {routeAcceptanceEvidence,checkAcceptancePhotos} from '../src/ownerAccess/routeAcceptanceEvidence.js';
import {validateDynamicRequest} from '../src/dynamicResearch/contract.js';
const fixture=JSON.parse(await readFile(new URL('../../TrailMindTests/Fixtures/dynamic-research-offline.json',import.meta.url))).route;
const places=fixture.places.map(p=>({...p,category:'viewpoint',source:{...p.source},wikidataId:'Q1'}));
const request=validateDynamicRequest({schemaVersion:3,parserSource:'remoteAI',prompt:'A loop via the explicitly requested Named Ridge.',anchor:{latitude:57.2,longitude:-4.7},end:null,
 intent:{activityType:'hiking',routeType:'loop',targetDistanceKm:6,difficulty:null},
 constraints:{maximumDistanceKm:null,maximumDurationMinutes:null,maximumElevationGainMeters:null,hardAvoidances:[]},
 preferences:{desiredFeatures:['viewpoint'],avoidFeatures:[],targetDurationMinutes:null,distanceOrigin:'prompt',preferenceOrigin:'prompt'}});
const call=(id,name,args)=>({type:'function_call',id,name,arguments:args});
const routing=(id='r',ids=places.map(p=>p.id))=>({steps:[call(id,'route_itinerary',{placeIds:ids})]});
const accepted={accepted:true,statistics:{distanceMeters:6000}};
const texts=h=>h.flatMap(x=>x.content??x.result??[]).filter(x=>x.type==='text').map(x=>{try{return JSON.parse(x.text);}catch{return null;}}).filter(Boolean);
const web={provider:'google_grounding',retrievedAt:'2026-10-13T00:00:00Z',observedSearchQueries:1,
 blocks:[{text:'Mapped ridge source.',citations:[{url:'https://park.example.org/ridge',title:'Source',startIndex:0,endIndex:20}]}],retrievedSourceURLs:['https://park.example.org/ridge'],searchSuggestions:['<div>Fixture attribution</div>']};

test('explicit structured categories only; mixed categories deduplicate and unknown preferences do not disappear',()=>{
 assert.deepEqual(initialPlaceSearch(request),{radiusMeters:3000,kinds:['viewpoint']});
 const mixed={...request,preferences:{...request.preferences,desiredFeatures:['Viewpoint','water','lake','forest','viewpoint']}};
 assert.deepEqual(initialPlaceSearch(mixed),{radiusMeters:3000,kinds:['lake','viewpoint','waterfall']});
 assert.deepEqual(mixed.preferences.desiredFeatures,['Viewpoint','water','lake','forest','viewpoint']);
 for(const patch of [{preferences:undefined},{preferences:{desiredFeatures:['forest','quiet','sunset']}},{preferences:{desiredFeatures:['Forest','Quiet route','Sunset']}}])assert.equal(initialPlaceSearch({...request,...patch}),null);
 // Without a requested length a loop uses the activity default (hiking 10 km).
 assert.deepEqual(initialPlaceSearch({...request,intent:{...request.intent,targetDistanceKm:null}}),{radiusMeters:5000,kinds:['viewpoint']});
 assert.equal(initialPlaceSearch({...request,intent:{...request.intent,targetDistanceKm:100}}).radiusMeters,20000);
 assert.equal(initialPlaceSearch({...request,intent:{...request.intent,routeType:'pointToPoint'}}).radiusMeters,3000);
});

test('one selection turn receives complete prefetched source evidence, original wishes and unchanged constraints',async()=>{
 let model=0,search=0,routes=0;
 const result=await planDynamicResearch(request,{search:async args=>{search++;assert.deepEqual(args,{anchor:request.anchor,radiusMeters:3000,kinds:['viewpoint']});return structuredClone(places);},
 interact:async history=>{model++;const input=texts(history),discovery=input.find(x=>x.discovery).discovery;
 assert.equal(input[0].prompt,request.prompt);assert.deepEqual(input[0].constraints,request.constraints);
 assert.deepEqual(discovery.places.map(({straightLineDistanceFromStartMeters,...p})=>p),places);
 assert.match(input.find(x=>x.spatialSelection).spatialSelection.instruction,/Preserve explicitly requested named highlights/);
 return routing();},route:async()=>{routes++;return accepted;}},{limits:{...DYNAMIC_LIMITS,generations:1,toolCalls:2}});
 assert.deepEqual({model,search,routes},{model:1,search:1,routes:1});
 assert.equal(result.counts.generations,1);assert.equal(result.counts.searches,1);assert.equal(result.counts.toolCalls,2);
});

test('identical category discovery reuses records without another lookup or search allowance',async()=>{
 let turn=0,search=0;
 const result=await planDynamicResearch(request,{search:async()=>{search++;return places;},interact:async history=>{
 if(++turn===1)return {steps:[call('again','search_places',{radiusMeters:3000,kinds:['viewpoint']})]};
 const reused=texts(history).find(x=>x.reusedDiscovery);assert.ok(reused);assert.ok(reused.places.length);
 return routing();},route:async()=>accepted},{limits:{...DYNAMIC_LIMITS,searches:1}});
 assert.equal(search,1);assert.equal(result.counts.searches,1);assert.equal(result.counts.generations,2);
});

test('important source-named place missing from category discovery remains resolvable and selected',async()=>{
 const named={...places[2],id:'osm:node:900',name:'Named Ridge',category:'named_place'};let turn=0,resolved=0;
 const result=await planDynamicResearch(request,{search:async()=>places.slice(0,2),resolve:async args=>{assert.equal(args.name,'Named Ridge');resolved++;return {state:'resolved',place:named};},
 interact:async history=>++turn===1?{steps:[call('name','resolve_named_place',{name:'Named Ridge',radiusMeters:5000})]}:routing('with-name',[places[0].id,named.id]),
 route:async({places:selected})=>{assert.equal(selected.at(-1).name,'Named Ridge');return accepted;}});
 assert.equal(resolved,1);assert.deepEqual(result.places.map(p=>p.id),[places[0].id,named.id]);
});

test('absent categories retain model search, and a P2P can use a direct route without invented interests',async()=>{
 for(const routeType of ['loop','pointToPoint']){
 const req={...request,preferences:undefined,end:routeType==='pointToPoint'?places[1].coordinate:null,intent:{...request.intent,routeType}};let turn=0,search=0;
 const result=await planDynamicResearch(req,{search:async()=>{search++;return places;},interact:async()=>{
 if(routeType==='loop'&&++turn===1)return {steps:[call('search','search_places',{radiusMeters:3000,kinds:['viewpoint']})]};
 return routing('r',routeType==='loop'?[places[0].id]:[]);},route:async()=>accepted});
 assert.equal(search,routeType==='loop'?1:0);assert.equal(result.places.length,routeType==='loop'?1:0);
 }
});

test('invalid bootstrap sources and aborted lookup cannot enter model context or spend routing',async()=>{
 const controller=new AbortController();let model=0;
 const deps={search:async()=>{controller.abort();return places;},interact:async()=>{model++;return routing();},route:async()=>assert.fail('late route')};
 await assert.rejects(planDynamicResearch(request,deps,{signal:controller.signal}),{code:'request_cancelled'});assert.equal(model,0);
 await assert.rejects(planDynamicResearch(request,{...deps,search:async()=>[{id:'invented',coordinate:request.anchor}]}),{code:'invalid_place_evidence'});assert.equal(model,0);
});

test('bootstrap lookup obeys existing timer even if dependency ignores abort; late result is discarded',async t=>{
 t.mock.timers.enable({apis:['setTimeout']});let resolve,model=0,diagnostic;
 const started=Promise.withResolvers();
 const pending=planDynamicResearch(request,{search:()=>new Promise(r=>{resolve=r;started.resolve();}),interact:async()=>{model++;return routing();},route:async()=>assert.fail('late route')},
 {limits:{...DYNAMIC_LIMITS,deadlineMs:1000},onPrivateDiagnostic:d=>{diagnostic=d;}});
 const rejection=assert.rejects(pending,{code:'research_timed_out'});
 await started.promise;t.mock.timers.tick(1001);await rejection;
 resolve(places);await Promise.resolve();assert.equal(model,0);assert.ok(diagnostic.privatePlannerPhaseDurations.search>=0);
});

test('interactive planner overlaps independent discovery and delivers the measured route after optional web timeout',async t=>{
 t.mock.timers.enable({apis:['setTimeout']});
 const webStarted=Promise.withResolvers(),searchStarted=Promise.withResolvers(),conditionsStarted=Promise.withResolvers();
 const result=planDynamicResearch({...request,researchMode:'web_and_map',locationName:'Fixture start'},{
  phaseMaximumMs:{web:20},
  researchWeb:async(_input,{signal})=>{webStarted.resolve(signal);return new Promise(()=>{});},
  search:async()=>{searchStarted.resolve();return places;},
  conditions:async({area})=>{conditionsStarted.resolve();return {area,checkedAt:new Date().toISOString(),notices:[],sources:[]};},
  interact:async history=>{assert.equal(texts(history).filter(x=>x.discovery).length,1);return routing();},
  route:async()=>accepted,
  reviewPlan:async()=>({decision:'complete',summary:'Measured route.',remainingWishes:[],evidenceIds:[]})
 });
 const [webSignal]=await Promise.all([webStarted.promise,searchStarted.promise,conditionsStarted.promise]);
 t.mock.timers.tick(21);
 const route=await result;
 assert.equal(webSignal.aborted,true);
 assert.equal(route.webResearchStatus,'unavailable');
 assert.equal(route.statistics.distanceMeters,6000);
 assert.equal(route.qualityReview.reviewedBy,'quality_model');
});

test('interactive walking loop tries a distinct sourced circuit before another model turn',async()=>{
 let turns=0;
 const attempts=[];
 const nearby=places.map(p=>({...p,coordinate:{
  latitude:request.anchor.latitude+(p.coordinate.latitude-request.anchor.latitude)*0.7,
  longitude:request.anchor.longitude+(p.coordinate.longitude-request.anchor.longitude)*0.7
 }}));
 const result=await planDynamicResearch(request,{
  phaseMaximumMs:{web:20000},search:async()=>nearby,
  interact:async()=>{assert.equal(++turns,1);return routing('initial',nearby.slice(0,2).map(p=>p.id));},
  route:async({places:selected})=>{
   attempts.push(selected.map(p=>p.id));
   return attempts.length===1?{accepted:false,reasonCode:'excessive_backtracking'}:accepted;
  }
 });
 assert.equal(result.accepted,true);
 assert.equal(attempts.length,2);
 assert.ok(attempts[1].includes(places[2].id));
});

test('spatial hints are bounded, antimeridian-safe and never an exclusion or ordering mandate',()=>{
 const many=Array.from({length:80},(_,i)=>({...places[0],id:`osm:node:${i+1}`,coordinate:{latitude:10,longitude:i? -179.99:179.99}}));
 const hints=spatialSelectionHints({...request,anchor:{latitude:10,longitude:179.98}},many);
 assert.equal(hints.candidates.length,12);assert.equal(hints.pairs.length,66);assert.equal(hints.omittedFromTable,68);
 assert.ok(hints.pairs[0][2]<3000);assert.ok(hints.candidates[0].bearingFromStartDegrees<100);
 assert.match(hints.instruction,/Collinear highlights may form a valid loop/);
 assert.equal(hints.candidates[0].accessState,'unknown');assert.equal(hints.candidates[0].excluded,undefined);
 const entrance={...many[0],access:{state:'documented',target:{kind:'entrance'}}};
 assert.equal(spatialSelectionHints(request,[entrance]).candidates[0].targetKind,'documented_entrance');
});

test('collinear highlights still pass actual routing around a distinct-return loop',async()=>{
 const a={latitude:0,longitude:0},b={latitude:0,longitude:0.01},c={latitude:0,longitude:0.02},d={latitude:0.005,longitude:0.02},e={latitude:0.005,longitude:0};
 const coordinates=[a,b,c,d,e,a];const selected=[b,c].map((coordinate,i)=>({...places[i],coordinate}));
 const {distanceMeters}=await import('../src/dynamicResearch/places.js');
 const distance=coordinates.slice(1).reduce((s,p,i)=>s+distanceMeters(coordinates[i],p),0),time=Math.round(distance*1000);
 const path={distance,time,ascend:10,descend:10,points:{type:'LineString',coordinates:coordinates.map(p=>[p.longitude,p.latitude])},instructions:[{text:'Fixture',distance,time,interval:[0,5],sign:0}],details:{surface:[],road_class:[[0,5,'path']],hike_rating:[]}};
 const router=createDynamicItineraryRouter({provider:{route:async()=>({provider:'graphhopper',paths:[path],snapped_waypoints:{type:'LineString',coordinates:[a,b,c,a].map(p=>[p.longitude,p.latitude])}})}});
 const req={...request,anchor:a,intent:{...request.intent,targetDistanceKm:6}};
 const result=await planDynamicResearch(req,{search:async()=>selected,interact:async()=>routing('r',selected.map(p=>p.id)),route:async input=>{const measured=await router(input);assert.equal(measured.accepted,true,JSON.stringify(measured));return measured;}});
 assert.equal(result.accepted,true);assert.equal(result.metrics.backtrackingRatio,0);
});

test('numeric waypoint and turn diagnostics cross both closed log boundaries without IDs, coordinates or text',()=>{
 const evidence={index:1,count:3,role:'stop',measurement:'source_to_path',distanceMeters:101,thresholdMeters:100};
 const extra={id:'PRIVATE',coordinate:{latitude:51,longitude:10},prompt:'PRIVATE'};
 const progress=safePrivateProgress({privatePlannerAttempts:[{attempt:1,accepted:false,durationMs:4,reasonCode:'waypoint_not_reached',waypointEvidence:{...evidence,...extra},...extra}],privatePlannerTurns:[{turn:1,durationMs:10.1,...extra}]});
 const out=[];createPrivatePlanningLogger({info:v=>out.push(v)}).info({event:'llm_first_planning_completed',...progress,...extra});
 assert.deepEqual(out[0].diagnosticRouteAttempts[0].waypointEvidence,evidence);assert.deepEqual(out[0].diagnosticModelTurns,[{turn:1,durationMs:10}]);assert.ok(!JSON.stringify(out).includes('PRIVATE'));assert.ok(!JSON.stringify(out).includes('coordinate'));
 for(const patch of [{index:8},{count:9},{role:'start'},{measurement:'invented'},{distanceMeters:Infinity},{distanceMeters:99},{thresholdMeters:151}])assert.equal(safeWaypointFailure({...evidence,...patch},'waypoint_not_reached'),null);
});

test('instrumented full-path synthetic probe includes real fixture geometry, mandatory phases and reachable licensed image',async t=>{
 let time=0,diag,model=0;const advance=ms=>{time+=ms;};
 const photo={url:'https://upload.wikimedia.org/wikipedia/commons/a/aa/Fixture.jpg',credit:'Fixture author',licenseURL:'https://creativecommons.org/licenses/by/4.0/',placeSourceURL:'https://commons.wikimedia.org/wiki/File:Fixture.jpg'};
 const router=createDynamicItineraryRouter({provider:{route:async()=>{advance(2000);return {provider:'graphhopper',paths:[fixture.path],snapped_waypoints:fixture.path.points};}}});
 const req={...request,researchMode:'web_and_map',locationName:'Fixture village'};
 const route=await planDynamicResearch(req,{
 researchWeb:async(input,{reserveGeneration})=>{advance(20000);reserveGeneration();return web;},
 search:async()=>{advance(1000);return places;},
 interact:async h=>{model++;advance(10000);assert.deepEqual(texts(h).find(x=>x.groundedResearch).groundedResearch,web.blocks);return routing();},
 route:router,
 currentInformation:async({area},{reserveGeneration})=>{for(let i=0;i<3;i++)assert.ok(reserveGeneration());advance(25000);return {area,checkedAt:'2026-10-13T00:00:00Z',notices:[],sources:[]};},
 reviewPlan:async context=>{advance(5000);assert.ok(context.webResearch.routeEvidence);assert.equal(context.selectedPlaces.length,3);return {decision:'complete',summary:'Fixture measured loop.',remainingWishes:['Access remains unverified.'],evidenceIds:places.map(p=>p.id)};},
 enrich:async()=>({imageFile:'Fixture.jpg'}),photo:async()=>{advance(100);return photo;}
 },{now:()=>time,onPrivateDiagnostic:d=>{diag=safePrivateProgress(d);},limits:{...DYNAMIC_LIMITS,generations:11,routes:2}});
 const payload={schemaVersion:3,state:'routed',route};
 const photoChecks=await checkAcceptancePhotos(payload,{fetchImpl:async()=>{advance(100);return new Response(null,{status:200,headers:{'content-type':'image/jpeg'}});}});
 const verdict=routeAcceptanceEvidence(payload,{intent:{parserSource:'remoteAI'},planElapsedMs:time,photoChecks});
 assert.equal(verdict.pass,true);assert.equal(model,1);assert.equal(route.counts.generations,7);assert.equal(route.counts.currentInformationGenerations,3);assert.equal(route.counts.qualityReviews,1);
 assert.deepEqual(diag.diagnosticModelTurns,[{turn:1,durationMs:10000}]);assert.equal(diag.diagnosticPhaseDurations.web,20000);assert.equal(diag.diagnosticPhaseDurations.currentInformation,25000);
 assert.equal(diag.diagnosticRouteAttempts[0].accepted,true);assert.deepEqual(route.path.points,fixture.path.points);
 assert.ok(!JSON.stringify(payload).includes('diagnosticModelTurns'));
 t.diagnostic(JSON.stringify({kind:'synthetic_injected_phase_costs_not_live',planAndPhotosMs:time,modelTurns:model,generations:route.counts.generations,counts:route.counts,phases:diag.diagnosticPhaseDurations,photos:photoChecks.length,pass:verdict.pass}));
});

for(const query of [{radiusMeters:1000,kinds:['viewpoint','lake','waterfall']},{radiusMeters:3000,kinds:['viewpoint']}])test('bounded initial search does not suppress a different query: '+JSON.stringify(query),async()=>{
 const req={...request,preferences:{...request.preferences,desiredFeatures:['viewpoint','water']}};
 const outer=Array.from({length:78},(_,i)=>({...places[0],id:`osm:node:${1000+i}`,coordinate:{latitude:57.22,longitude:-4.7},category:['viewpoint','lake','waterfall'][Math.floor(i/26)]}));
 const additional={...places[0],id:'osm:node:999',coordinate:request.anchor};let searches=0,turns=0;
 const result=await planDynamicResearch(req,{search:async args=>{searches++;if(searches===1)return outer;
 assert.equal(args.radiusMeters,query.radiusMeters);assert.deepEqual(args.kinds,query.kinds);return [additional];},
 interact:async history=>++turns===1?{steps:[call('narrow','search_places',query)]}:routing('r',[additional.id]),
 route:async({places:selected})=>{assert.equal(selected[0].id,additional.id);return accepted;}},{limits:{...DYNAMIC_LIMITS,searches:2}});
 assert.equal(searches,2);assert.equal(result.counts.searches,2);assert.equal(result.places[0].id,additional.id);
});

test('category order does not turn an identical prefetched query into another lookup',async()=>{
 const req={...request,preferences:{...request.preferences,desiredFeatures:['viewpoint','water']}};let searches=0,turn=0;
 const result=await planDynamicResearch(req,{search:async()=>{searches++;return places;},interact:async()=>++turn===1?{steps:[call('same','search_places',{radiusMeters:3000,kinds:['waterfall','viewpoint','lake']})]}:routing(),route:async()=>accepted},{limits:{...DYNAMIC_LIMITS,searches:1}});
 assert.equal(searches,1);assert.equal(result.counts.searches,1);
});

test('hiking reserves search and pair-table space for requirements and distinct requested highlights',()=>{
 const understanding={wishKinds:['viewpoint','peak','hut','castle','cave','lake','waterfall'],requiredWishKinds:['waterfall'],mustVisitPlaces:['Named Ridge']};
 const hike={...request,understanding};
 assert.deepEqual(initialPlaceSearch(hike).kinds,['castle','cave','hut','peak','viewpoint','waterfall']);
 const cluster=Array.from({length:15},(_,i)=>({...places[0],id:`osm:node:${i+1}`,name:`View ${i}`}));
 const extra=(id,name,category,access)=>({...places[0],id,name,category,access});
 const registry=[...cluster,extra('a','Closed','waterfall',{state:'excluded'}),extra('b','Falls','waterfall'),
   extra('c','Named Ridge','peak'),extra('d','Lake','lake')];
 const ids=req=>spatialSelectionHints(req,registry).candidates.map(p=>p.placeId);
 assert.deepEqual(ids(hike).slice(0,4),['c','b',cluster[0].id,'d']);
 assert.ok(!ids(hike).includes('a'));
 assert.deepEqual(ids({...hike,intent:{...hike.intent,activityType:'biking'}}),cluster.slice(0,12).map(p=>p.id));
});
