import test from 'node:test';
import assert from 'node:assert/strict';
import {applicationItineraries,nearbyLoopStop,APPLICATION_SELECTION_LIMITATION} from '../src/dynamicResearch/applicationSelection.js';
import {planDynamicResearch,DYNAMIC_LIMITS} from '../src/dynamicResearch/planner.js';

const anchor={latitude:51.8,longitude:10.6};
const at=(latitude,longitude)=>({latitude,longitude});
const place=(id,name,category,coordinate)=>({id:`osm:node:${id}`,name,category,coordinate,source:{provider:'openstreetmap',url:`https://www.openstreetmap.org/node/${id}`}});
const brocken=place(10,'Brocken','peak',at(51.84,10.62));
const falls=place(11,'Ilsefälle','waterfall',at(51.82,10.66));
const castle=place(12,'Plessenburg','castle',at(51.83,10.56));
const farLake=place(13,'Fernsee','lake',at(52.2,10.6));
const all=[brocken,falls,castle,farLake];
const request=(understanding={},intent={})=>({prompt:'Rundwanderung im Harz mit Wasserfall',researchMode:'mapped_places',anchor,end:null,locale:'de',
  intent:{routeType:'loop',activityType:'hiking',targetDistanceKm:18,difficulty:null,...intent},
  constraints:{maximumDistanceKm:null,maximumDurationMinutes:null,maximumElevationGainMeters:null,hardAvoidances:[]},
  preferences:{desiredFeatures:[],avoidFeatures:[],targetDurationMinutes:null,distanceOrigin:'prompt',preferenceOrigin:'prompt'},
  understanding:{mustVisitPlaces:[],companions:[],wishes:[],wishKinds:['waterfall'],...understanding}});
const names=(ids)=>ids.map(id=>all.find(p=>p.id===id).name);

test('the application proposes only researched places, wishes first, in a circuit around the start',()=>{
  const proposals=applicationItineraries({request:request({wishKinds:['castle','waterfall'],requiredWishKinds:['waterfall']},{targetDistanceKm:20}),places:all});
  // Compass order around the start: the castle lies west, the waterfall east.
  assert.deepEqual(names(proposals[0]),['Plessenburg','Ilsefälle']);
  // In an 18 km frame only the required kind fits: the preference is left out, not the requirement.
  assert.deepEqual(names(applicationItineraries({request:request({wishKinds:['castle','waterfall'],requiredWishKinds:['waterfall']}),places:all})[0]),['Ilsefälle']);
  // The smaller second proposal keeps the required kind and gives up the preference.
  assert.deepEqual(names(proposals[1]),['Ilsefälle']);
  // A place beyond the size frame is never proposed, whatever was wished.
  assert.deepEqual(applicationItineraries({request:request({wishKinds:['lake']}),places:[farLake]}),[]);
  // Without a wished kind a natural highlight is chosen; nothing is invented from an empty registry.
  assert.deepEqual(names(applicationItineraries({request:request({wishKinds:[]}),places:[castle,brocken]})[0]),['Brocken']);
  assert.deepEqual(applicationItineraries({request:request(),places:[]}),[]);
});

test('named and required destinations are kept or nothing is proposed',()=>{
  const named=request({mustVisitPlaces:['Brocken']});
  const proposals=applicationItineraries({request:named,places:all});
  assert.ok(proposals.length>0);assert.ok(proposals.every(ids=>ids.includes(brocken.id)));
  assert.deepEqual(applicationItineraries({request:named,places:[falls,castle]}),[],'a named destination that was not found');
  assert.deepEqual(applicationItineraries({request:named,places:[...all,{...brocken,id:'osm:node:99'}]}),[],'an ambiguous name');
  assert.deepEqual(applicationItineraries({request:request(),places:all,requiredPlaceIds:new Set([brocken.id]),failedPlaces:new Map([[brocken.id,'routing_failed']])}),[]);
  assert.deepEqual(applicationItineraries({request:request(),places:all.map(p=>p===falls?{...p,access:{state:'excluded'}}:p)})
    .flat().includes(falls.id),false,'an excluded place is never proposed');
  // An itinerary the planner already tried is not proposed again, in either direction.
  const first=applicationItineraries({request:request(),places:all})[0];
  assert.ok(!applicationItineraries({request:request(),places:all,attemptedKeys:new Set([JSON.stringify(first)])}).some(ids=>JSON.stringify(ids)===JSON.stringify(first)));
});

const call=(id,name,args)=>({type:'function_call',id,name,arguments:args});
const through=places=>[[anchor.longitude,anchor.latitude],...places.map(p=>[p.coordinate.longitude,p.coordinate.latitude]),[anchor.longitude,anchor.latitude]];
function fixture({interact,route,review,applicationFallback=true,fallbackRoutes}={}) {
  const seen={turns:0,routes:[],reviews:0};
  const deps={applicationFallback,...(fallbackRoutes?{fallbackRoutes}:{}),search:async()=>[brocken,falls],
    interact:async(...args)=>{seen.turns++;return (interact??(async()=>({steps:[]})))(seen,...args);},
    route:async({places})=>{seen.routes.push(places.map(p=>p.id));
      return route?route(places,seen):{accepted:true,path:{points:{coordinates:through(places)}},
        statistics:{distanceMeters:16000,durationSeconds:18000,elevationGainMeters:600},limitations:['Routes are planning aids.']};},
    reviewPlan:async context=>{seen.reviews++;return (review??(async c=>({decision:'complete',summary:'Fine.',remainingWishes:[],evidenceIds:c.selectedPlaces.map(p=>p.id)})))(context);}};
  return {seen,deps};
}

test('a model that does not finish still yields a checked route from the researched places',async()=>{
  const {seen,deps}=fixture();
  const result=await planDynamicResearch(request(),deps);
  assert.equal(result.accepted,true);assert.equal(result.plannerSource,'application_selection');
  assert.deepEqual(result.places.map(p=>p.name),['Ilsefälle']);
  assert.deepEqual(seen.routes,[[falls.id]]);assert.equal(seen.reviews,0,'no model review is claimed');
  assert.ok(result.limitations.includes(APPLICATION_SELECTION_LIMITATION));
  assert.match(result.explanation,/^Wanderful selected and ordered sourced places because the planning assistant could not finish\./);
  assert.equal(result.qualityReview.reviewedBy,'application');
  assert.deepEqual(result.wishCoverage.items.map(i=>[i.wish,i.status]),[['waterfall','on_route']]);
});

test('by default a failed research request fails exactly as before',async()=>{
  const {seen,deps}=fixture({applicationFallback:false});
  await assert.rejects(planDynamicResearch(request(),deps),{code:'model_did_not_finish_route'});
  assert.deepEqual(seen.routes,[]);
});

test('after the model used every route the application may measure its own where routes are free',async()=>{
  // The model insists on the Brocken; only the loop past the waterfall is a good one.
  const interact=async seen=>({steps:[call('r'+seen.turns,'route_itinerary',{placeIds:seen.turns%2?[brocken.id]:[brocken.id,falls.id]})]});
  const route=(places,seen)=>places.some(p=>p.id===brocken.id)?{accepted:false,reasonCode:'excessive_backtracking',statistics:{distanceMeters:17868}}
    :{accepted:true,path:{points:{coordinates:through(places)}},statistics:{distanceMeters:16000,durationSeconds:18000,elevationGainMeters:600},limitations:[]};
  const limits={...DYNAMIC_LIMITS,routes:2},before=fixture({interact,route}),after=fixture({interact,route,fallbackRoutes:3});
  await assert.rejects(planDynamicResearch(request(),before.deps,{limits}),{code:'research_no_acceptable_route'});
  assert.equal(before.seen.routes.length,2);
  const result=await planDynamicResearch(request(),after.deps,{limits});
  assert.deepEqual(result.places.map(p=>p.name),['Ilsefälle']);assert.equal(result.plannerSource,'application_selection');
  assert.equal(after.seen.routes.length,3);assert.ok(result.limitations.includes(APPLICATION_SELECTION_LIMITATION));
});

test('a loop with a planned way back starts with a wished place near the start, never with a far one',()=>{
  const near=place(20,'Bäumlersklippe','viewpoint',at(51.82,10.6)),far=place(21,'Zeterklippe','viewpoint',at(51.86,10.6)),pond=place(22,'Teich','lake',at(51.81,10.6));
  const wish=request({wishKinds:['viewpoint']},{targetDistanceKm:15}),pick=(change={},r=wish)=>nearbyLoopStop({request:r,places:[far,pond,near],...change});
  assert.equal(pick(),near.id);
  assert.equal(pick({attemptedKeys:new Set([JSON.stringify([near.id])])}),null,'6.7 km away is too far for 15 km');
  assert.equal(pick({failedPlaces:new Map([[near.id,'x']])}),null);
  assert.equal(pick({},request({wishKinds:[]},{targetDistanceKm:15})),near.id,'without a wish a natural highlight');
  // A named place, a required one or a one-way hike is left to the usual proposals.
  assert.equal(pick({},request({wishKinds:['viewpoint'],mustVisitPlaces:['Zeterklippe']},{targetDistanceKm:15})),null);
  assert.equal(pick({requiredPlaceIds:new Set([far.id])}),null);
  assert.equal(pick({},request({wishKinds:['viewpoint']},{targetDistanceKm:15,routeType:'pointToPoint'})),null);
  assert.equal(pick({},request({wishKinds:['viewpoint']},{targetDistanceKm:null})),null);
});

test('an unavailable planning model is bridged, a failed fallback keeps the original failure',async()=>{
  const outage=()=>{throw Object.assign(new Error('provider_unavailable'),{code:'provider_unavailable'});};
  const bridged=fixture({interact:outage});
  assert.equal((await planDynamicResearch(request(),bridged.deps)).plannerSource,'application_selection');
  const unroutable=fixture({interact:outage,route:()=>({accepted:false,reasonCode:'route_connection_not_found'})});
  await assert.rejects(planDynamicResearch(request(),unroutable.deps),{code:'provider_unavailable'});
  assert.ok(unroutable.seen.routes.length>=1&&unroutable.seen.routes.length<=2,'at most two application proposals');
});

test('the fallback never works around a named destination, a rejection or cancellation',async()=>{
  // The model gives up on a required destination it could not confirm.
  const unresolved=fixture({interact:async seen=>seen.turns===1
    ?{steps:[call('n','resolve_named_place',{name:'Wilseder Berg',radiusMeters:9000})]}:{steps:[]}});
  unresolved.deps.resolve=async()=>({state:'no_match_in_region'});
  await assert.rejects(planDynamicResearch(request(),unresolved.deps),{code:'research_no_acceptable_route'});
  assert.deepEqual(unresolved.seen.routes,[]);
  // A named destination that research did not find is not replaced by another stop.
  const missing=fixture();missing.deps.search=async()=>[falls];
  await assert.rejects(planDynamicResearch(request({mustVisitPlaces:['Brocken']}),missing.deps),{code:'model_did_not_finish_route'});
  assert.deepEqual(missing.seen.routes,[]);
  // The reviewer rejected what could be checked: no second opinion from the application.
  const rejected=fixture({interact:async seen=>seen.turns===1?{steps:[call('r','route_itinerary',{placeIds:[falls.id]})]}:{steps:[]},
    review:async()=>({decision:'reject',summary:'Not defensible.',remainingWishes:['waterfall'],evidenceIds:[]})});
  await assert.rejects(planDynamicResearch(request(),rejected.deps),{code:'research_no_acceptable_route'});
  assert.equal(rejected.seen.routes.length,1);
  // Cancellation stops planning.
  const controller=new AbortController();
  const cancelled=fixture({interact:async()=>{controller.abort();return {steps:[]};}});
  await assert.rejects(planDynamicResearch(request(),cancelled.deps,{signal:controller.signal}),{code:'request_cancelled'});
  assert.deepEqual(cancelled.seen.routes,[]);
});

// Reviewer reproductions with the opt-in application fallback. On main each malformed batch
// below ended planning and the fallback routed the waterfall without the prompt-only
// mandatory stop. A call with required or user-named stop semantics that never finished
// validation now keeps main's failure instead.
const malformedRequired=[
  ['resolve required true',[call('n','resolve_named_place',{name:'Raven Castle',radiusMeters:20001,required:true})],'invalid_tool_arguments'],
  ['resolve required omitted',[call('n','resolve_named_place',{name:'Raven Castle',radiusMeters:20001})],'invalid_tool_arguments'],
  ['resolve beside route_itinerary',[call('n','resolve_named_place',{name:'Raven Castle',radiusMeters:20001,required:true}),call('r','route_itinerary',{placeIds:[falls.id]})],'invalid_tool_call'],
  ['valid resolve beside route_itinerary',[call('n','resolve_named_place',{name:'Raven Castle',radiusMeters:9000}),call('r','route_itinerary',{placeIds:[falls.id]})],'invalid_tool_call'],
  ['resolve beside an invalid sibling ID',[call('n','resolve_named_place',{name:'Raven Castle',radiusMeters:20001,required:true}),call('','search_places',{radiusMeters:4000,kinds:['viewpoint']})],'invalid_tool_call'],
  ['resolve after a malformed search',[call('s','search_places',{radiusMeters:99,kinds:['viewpoint']}),call('n','resolve_named_place',{name:'Raven Castle',radiusMeters:9000})],'invalid_tool_arguments'],
  ['route with duplicate required IDs',[call('r','route_itinerary',{placeIds:[brocken.id],requiredPlaceIds:[brocken.id,brocken.id]})],'invalid_tool_arguments'],
  ['route with an extra field',[call('r','route_itinerary',{placeIds:[brocken.id],requiredPlaceIds:[brocken.id],extra:true})],'unread_or_unknown_place_id'],
  ['route with siblings',[call('r','route_itinerary',{placeIds:[brocken.id],requiredPlaceIds:[brocken.id]}),call('s','search_places',{radiusMeters:4000,kinds:['viewpoint']})],'invalid_tool_call']
];
for(const [name,steps,code] of malformedRequired)test('a malformed batch with a mandatory stop is not rescued by the fallback: '+name,async()=>{
  const {seen,deps}=fixture({interact:async s=>s.turns===1?{steps}:{steps:[]}});
  let resolutions=0;deps.resolve=async()=>{resolutions++;return {state:'no_match_in_region'};};
  await assert.rejects(planDynamicResearch(request(),deps),{code});
  assert.deepEqual([seen.routes,resolutions],[[],0]);
});

test('a malformed user-named alias lookup marked optional is not rescued by the fallback',async()=>{
  const steps=[call('n','resolve_named_place',{name:'Brocken, Harz',radiusMeters:20001,required:false})];
  const {seen,deps}=fixture({interact:async s=>s.turns===1?{steps}:{steps:[]}});
  await assert.rejects(planDynamicResearch(request({mustVisitPlaces:['Brocken','Ilsefälle']}),deps),{code:'invalid_tool_arguments'});
  assert.deepEqual(seen.routes,[]);
});

for(const [name,steps] of [
  ['optional resolve',[call('n','resolve_named_place',{name:'Cafe',radiusMeters:20001,required:false})]],
  ['malformed search after the repair turn',[call('s','search_places',{radiusMeters:99,kinds:['viewpoint']})]]
])test('a malformed batch without stop requirements keeps main fallback behaviour: '+name,async()=>{
  const {seen,deps}=fixture({interact:async()=>({steps:[{...steps[0],id:'c'+seen.turns}]})});
  const result=await planDynamicResearch(request(),deps);
  assert.equal(result.plannerSource,'application_selection');
  assert.deepEqual(seen.routes,[[falls.id]]);
  // A malformed search gets one repair turn first; an optional lookup fails at once, as on main.
  assert.equal(seen.turns,name==='optional resolve'?1:2);
});
