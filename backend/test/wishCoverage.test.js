import test from 'node:test';
import assert from 'node:assert/strict';
import {computeWishCoverage,guideText,openWishLines,promptLanguage,publicWishCoverage,requestedWishKinds,sameName,surroundingWish,wishRevision} from '../src/dynamicResearch/wishCoverage.js';
import {remainingUnchecked,uncheckedWishes} from '../src/dynamicResearch/guideStory.js';
import {publicQualityReview} from '../src/dynamicResearch/quality.js';
import {planDynamicResearch,DYNAMIC_LIMITS} from '../src/dynamicResearch/planner.js';

const anchor={latitude:51.8,longitude:10.6};
const at=(latitude,longitude)=>({latitude,longitude});
const place=(id,name,category,coordinate)=>({id:`osm:node:${id}`,name,category,coordinate,source:{provider:'openstreetmap',url:`https://www.openstreetmap.org/node/${id}`}});
// A measured ~5 km rectangle north-east of the start.
const path=[[10.6,51.8],[10.6,51.81],[10.62,51.81],[10.62,51.8],[10.6,51.8]];
const waterfall=place(1,'Ilsefälle','waterfall',at(51.81,10.61));
const viewpoint=place(2,'Paternosterklippe','viewpoint',at(51.8104,10.615)); // ~45 m off the path
const castle=place(3,'Plessenburg','castle',at(51.818,10.61));               // ~0.9 km off, could still fit
const lake=place(4,'Fernsee','lake',at(52.0,10.6));                           // far beyond the size frame
const request={prompt:'Ich möchte eine Rundwanderung ab Ilsenburg mit Wasserfall, Aussicht, Burg, See, Einkehr und Höhle',locale:'en',anchor,end:null,
  intent:{routeType:'loop',activityType:'hiking',targetDistanceKm:5},constraints:{maximumDistanceKm:null},
  understanding:{mustVisitPlaces:['Ilsefälle','Wilseder Berg'],companions:[],wishes:['Einkehr'],namedTrails:['Heinrich-Heine-Weg'],
    wishKinds:['waterfall','viewpoint','castle','lake','food','cave']}};

test('every wish gets one honest state from mapped records and the measured geometry',()=>{
  const coverage=computeWishCoverage({request,selectedPlaces:[waterfall],path,places:[waterfall,viewpoint,castle,lake],
    searchedKinds:new Set(['waterfall','viewpoint','castle','lake','food']),
    resolutionOutcomes:new Map([['Wilseder Berg',{state:'ambiguous',required:true}]]),statistics:{distanceMeters:5000}});
  const rows=Object.fromEntries(coverage.items.map(i=>[i.wish,[i.status,i.reason,i.place?.name??null,i.place?.role??null]]));
  assert.deepEqual(rows,{
    waterfall:['on_route',null,'Ilsefälle','stop'],
    viewpoint:['on_route',null,'Paternosterklippe','passed'],
    castle:['not_on_route','not_included','Plessenburg','candidate'],
    lake:['not_on_route','outside_distance','Fernsee','candidate'],
    food:['not_found','not_mapped_in_search_area',null,null],
    cave:['not_checked','not_searched',null,null],
    'Ilsefälle':['on_route',null,'Ilsefälle','stop'],
    'Wilseder Berg':['not_found','ambiguous_match',null,null],
    'Heinrich-Heine-Weg':['not_checked','trail_not_checked',null,null]});
  const fall=coverage.items.find(i=>i.wish==='waterfall').place;
  // Along the measured path: 1.11 km north, then half of the 1.38 km eastern leg.
  assert.ok(Math.abs(fall.alongRouteMeters-1800)<30,String(fall.alongRouteMeters));assert.equal(fall.distanceFromRouteMeters,0);
  assert.ok(Math.abs(coverage.items.find(i=>i.wish==='viewpoint').place.distanceFromRouteMeters-45)<5);
  assert.equal(coverage.language,'de');
  // Candidate IDs are planner-internal; the public view keeps only the evidence.
  assert.ok(coverage.items.find(i=>i.wish==='castle').candidateIds.length);
  assert.ok(!JSON.stringify(publicWishCoverage(coverage)).includes('candidateIds'));
});

test('the guide text and open wishes use only names, categories and measurements',()=>{
  const coverage=computeWishCoverage({request,selectedPlaces:[waterfall],path,places:[waterfall,viewpoint,castle,lake],
    searchedKinds:new Set(['waterfall','viewpoint','castle','lake','food']),statistics:{distanceMeters:5000}});
  const text=guideText(coverage,{statistics:{distanceMeters:5012,elevationGainMeters:212},routeType:'loop'});
  assert.match(text,/^Rundtour mit 5,0 km und 212 Höhenmetern \(gemessen\)\. Auf der Route: Ilsefälle \(Wasserfall\) bei km 1,8, Paternosterklippe \(Aussichtspunkt\) bei km 2,1, ca\. 4\d m abseits\./);
  assert.match(text,/Burg oder Schloss \(Plessenburg gefunden, aber nicht in diese Route einbezogen\)/);
  assert.match(text,/Einkehr \(bei der Kartensuche nicht gefunden\)/);
  assert.match(text,/Heinrich-Heine-Weg \(Wegverlauf wird nicht geprüft\)/);
  assert.match(text,/keine Garantie für Aussicht, Zugang oder Sicherheit/);
  assert.ok(text.length<=600);
  // The named destination is a requirement, so it leads the open wishes.
  assert.deepEqual(openWishLines(coverage).slice(0,3),['Wilseder Berg: nicht geprüft','Burg oder Schloss: Plessenburg gefunden, aber nicht in diese Route einbezogen','See: Fernsee gefunden, aber zu weit für den Längenrahmen dieser Tour']);
  const english=computeWishCoverage({request:{...request,prompt:'A loop from Keswick with a waterfall please',understanding:{mustVisitPlaces:[],wishKinds:['waterfall','food']}},
    selectedPlaces:[waterfall],path,places:[waterfall],searchedKinds:new Set(['waterfall','food']),statistics:{distanceMeters:5000}});
  assert.equal(guideText(english,{statistics:{distanceMeters:5000},routeType:'loop'}),
    'Loop of 5.0 km (measured). On the route: Ilsefälle (waterfall) at km 1.8. Still open: place to eat (not found in the map search). Mapped places do not guarantee views, access or safety; check weather and trail conditions before you start.');
});

test('an explicit unmet wish turns a reviewer "complete" into an honest partial',()=>{
  const coverage=computeWishCoverage({request,selectedPlaces:[waterfall],path,places:[waterfall],searchedKinds:new Set(['food']),statistics:{distanceMeters:5000}});
  const review=publicQualityReview({decision:'complete',summary:'Model prose that is never shown.',remainingWishes:[],evidenceIds:[waterfall.id]},{statistics:{distanceMeters:5000},coverage,request});
  assert.equal(review.decision,'partial');assert.ok(review.remainingWishes.includes('Einkehr: bei der Kartensuche nicht gefunden'));
  assert.doesNotMatch(JSON.stringify(review),/Model prose/);assert.deepEqual(review.evidenceIds,[waterfall.id]);
  // Without a usable review the route is still delivered with the application's assessment.
  const fallback=publicQualityReview(null,{statistics:{distanceMeters:5000},coverage,request});
  assert.equal(fallback.reviewedBy,'application');assert.equal(fallback.decision,'partial');
  const satisfied={...request,understanding:{mustVisitPlaces:[],wishKinds:['waterfall']}};
  const met=computeWishCoverage({request:satisfied,selectedPlaces:[waterfall],path,places:[waterfall],statistics:{distanceMeters:5000}});
  assert.deepEqual(publicQualityReview(null,{statistics:{distanceMeters:5000},coverage:met,request:satisfied}).remainingWishes,[]);
  assert.equal(publicQualityReview(null,{statistics:{distanceMeters:5000},coverage:met,request:satisfied}).decision,'complete');
});

test('names match only after spelling folding, never by containment',()=>{
  assert.ok(sameName('Ilsefälle','Ilsefaelle'));assert.ok(sameName('Roßtrappe','Rosstrappe'));assert.ok(sameName('die Ilsefälle','Ilsefälle'));
  assert.ok(!sameName('Brocken','Kleiner Brocken'));assert.ok(!sameName('Berg','Wilseder Berg'));
  // Older apps send labels; "water" is ambiguous and never becomes a kind.
  assert.deepEqual(requestedWishKinds({preferences:{desiredFeatures:['Views','Water','waterfall']}}),['viewpoint','waterfall']);
  assert.equal(promptLanguage({prompt:'Wanderung über den Brocken'}),'de');
  assert.equal(promptLanguage({prompt:'A hike to the lake'}),'en');
  assert.equal(promptLanguage({prompt:'Brocken',locale:'de'}),'de');
});

test('the repair inserts the closest fitting candidate and keeps required stops',()=>{
  const coverage=computeWishCoverage({request:{...request,understanding:{mustVisitPlaces:[],wishKinds:['castle']}},selectedPlaces:[waterfall],path,
    places:[waterfall,castle],searchedKinds:new Set(['castle']),statistics:{distanceMeters:5000}});
  const hint=wishRevision(coverage,{request,selectedPlaces:[waterfall],places:[waterfall,castle],requiredPlaceIds:new Set([waterfall.id])});
  assert.deepEqual(hint.insertedPlaceIds,[castle.id]);assert.deepEqual(hint.tooFarPlaceIds,[]);
  assert.deepEqual(new Set(hint.suggestedPlaceIds),new Set([waterfall.id,castle.id]));
  // A full itinerary of required stops has no room; nothing is dropped to make room.
  const full=[waterfall,viewpoint,lake].map(p=>p.id);
  const none=wishRevision(coverage,{request,selectedPlaces:[waterfall,viewpoint,lake],places:[waterfall,viewpoint,lake,castle],requiredPlaceIds:new Set(full)});
  assert.equal(none.suggestedPlaceIds,null);
  // A straight-line itinerary longer than the size frame cannot fit on any path.
  const tight=computeWishCoverage({request:{...request,intent:{...request.intent,targetDistanceKm:4},understanding:{mustVisitPlaces:[],wishKinds:['castle']}},
    selectedPlaces:[waterfall],path,places:[waterfall,{...castle,coordinate:at(51.8,10.635)}],searchedKinds:new Set(['castle']),statistics:{distanceMeters:5000}});
  const far=wishRevision(tight,{request,selectedPlaces:[waterfall],places:[waterfall,{...castle,coordinate:at(51.8,10.635)}],requiredPlaceIds:new Set()});
  assert.deepEqual([far.suggestedPlaceIds,far.tooFarPlaceIds],[null,[castle.id]]);
  assert.equal(wishRevision({items:[]},{request,selectedPlaces:[],places:[],requiredPlaceIds:new Set()}),null);
});

test('a stated requirement is marked, repaired first and may displace a stop that only serves a preference',()=>{
  const cave=place(5,'Steinkirche','cave',at(51.8,10.61));
  const wishes={mustVisitPlaces:[],wishKinds:['waterfall','viewpoint','cave','castle']};
  const stops=[waterfall,viewpoint,cave],all=[...stops,castle];
  const cover=understanding=>computeWishCoverage({request:{...request,understanding},selectedPlaces:stops,path,places:all,
    searchedKinds:new Set(wishes.wishKinds),statistics:{distanceMeters:5000}});
  const revise=coverage=>wishRevision(coverage,{request,selectedPlaces:stops,places:all,requiredPlaceIds:new Set()});

  // As a preference the castle finds no room: every stop already serves a wish.
  const optional=cover(wishes);
  assert.ok(optional.items.every(i=>i.required===undefined));
  assert.equal(revise(optional).suggestedPlaceIds,null);

  // As a requirement it takes the place of one preference stop; three stops stay the limit.
  const required=cover({...wishes,requiredWishKinds:['castle']});
  assert.deepEqual(required.items.filter(i=>i.required).map(i=>i.wish),['castle']);
  const hint=revise(required);
  assert.deepEqual(hint.insertedPlaceIds,[castle.id]);
  assert.equal(hint.suggestedPlaceIds.length,3);assert.ok(hint.suggestedPlaceIds.includes(castle.id));
  // The open requirement is named first, and the marker reaches the app.
  assert.match(openWishLines(required)[0],/^Burg oder Schloss/);
  assert.equal(publicWishCoverage(required).items.find(i=>i.wish==='castle').required,true);

  // A stop that serves another requirement never gives way.
  const both=cover({...wishes,requiredWishKinds:['castle','waterfall','viewpoint','cave']});
  assert.equal(revise(both).suggestedPlaceIds,null);
  // A kind that is not among the wishes cannot be required.
  assert.ok(cover({...wishes,wishKinds:['waterfall'],requiredWishKinds:['castle']}).items.every(i=>i.required===undefined));
});

// Planner integration: Brocken plus a waterfall, as in the owner's example.
const brocken=place(10,'Brocken','peak',at(51.84,10.62));
const radau=place(11,'Ilsefälle','waterfall',at(51.82,10.66));
const brockenRequest={prompt:'Ich möchte im Harz über den Brocken wandern und noch einen Wasserfall sehen',researchMode:'mapped_places',anchor,end:null,locale:'de',
  intent:{routeType:'loop',activityType:'hiking',targetDistanceKm:15,difficulty:null},constraints:{maximumDistanceKm:null,maximumDurationMinutes:null,maximumElevationGainMeters:null,hardAvoidances:[]},
  preferences:{desiredFeatures:['water'],avoidFeatures:[],targetDurationMinutes:null,distanceOrigin:'prompt',preferenceOrigin:'prompt'},
  understanding:{mustVisitPlaces:['Brocken'],companions:[],wishes:[],wishKinds:['waterfall']}};
const call=(id,name,args)=>({type:'function_call',id,name,arguments:args});
const throughStops=places=>[[anchor.longitude,anchor.latitude],...places.map(p=>[p.coordinate.longitude,p.coordinate.latitude]),[anchor.longitude,anchor.latitude]];
function brockenFixture({review,repair}={}) {
  const seen={turns:0,routes:[]};
  const deps={search:async()=>[brocken,radau],
    interact:async()=>{seen.turns++;
      if(seen.turns===1)return {steps:[call('s','search_places',{radiusMeters:9000,kinds:['peak','waterfall']})]};
      if(seen.turns===2)return {steps:[call('r1','route_itinerary',{placeIds:[brocken.id]})]};
      throw new Error('the application repairs the wish without another model turn');},
    route:async({places})=>{seen.routes.push(places.map(p=>p.id));
      if(places.length>1&&repair)return repair;
      return {accepted:true,path:{points:{coordinates:throughStops(places)}},
      statistics:{distanceMeters:places.length===1?9000:14100,durationSeconds:18000,elevationGainMeters:880}};},
    reviewPlan:review??(async context=>({decision:'complete',summary:'Fine.',remainingWishes:[],evidenceIds:context.selectedPlaces.map(p=>p.id)}))};
  return {seen,deps};
}

test('a discovered waterfall missing from the first measured route is added before completion',async()=>{
  const f=brockenFixture();
  const result=await planDynamicResearch(brockenRequest,f.deps);
  assert.equal(f.seen.routes.length,2);assert.deepEqual(new Set(f.seen.routes[1]),new Set([brocken.id,radau.id]));
  assert.equal(f.seen.turns,2);assert.equal(result.counts.routes,2);
  assert.deepEqual(new Set(result.places.map(p=>p.id)),new Set([brocken.id,radau.id]));
  const rows=result.wishCoverage.items.map(i=>[i.type,i.wish,i.status,i.place?.name]);
  assert.deepEqual(rows,[['kind','waterfall','on_route','Ilsefälle'],['place','Brocken','on_route','Brocken']]);
  assert.ok(result.wishCoverage.items.every(i=>Number.isFinite(i.place.alongRouteMeters)));
  assert.equal(result.qualityReview.decision,'complete');assert.equal(result.qualityReview.reviewedBy,'quality_model');
  // The summary is the short guide story: every stop in order with its km, then the totals.
  assert.match(result.qualityReview.summary,/Bei km \d+,\d erreichst du den Wasserfall Ilsefälle\./);
  assert.match(result.qualityReview.summary,/Bei km \d+,\d erreichst du den Gipfel Brocken\./);
  assert.match(result.qualityReview.summary,/Nach 14,1 km und insgesamt 880 m bergauf bist du zurück am Start\./);
  assert.deepEqual(result.guide.sections.map(s=>s.kind),['start','stop','stop','finish','hints']);
  assert.equal(result.guide.narratedBy,'application');
});

test('a failed repair never loses the accepted route and says why the wish is missing',async()=>{
  for(const [repair,reason] of [[{accepted:false,reasonCode:'soft_distance_deviation',statistics:{distanceMeters:30000}},'outside_distance'],
    [{accepted:false,reasonCode:'waypoint_not_reached',unreachedPlaceIds:[radau.id]},'routing_failed'],
    [Object.assign(new Error('provider'),{code:'provider_unavailable'}),'not_included']]) {
    const f=brockenFixture({repair});
    if(repair instanceof Error)f.deps.route=async({places})=>{f.seen.routes.push(places.map(p=>p.id));if(places.length>1)throw repair;
      return {accepted:true,path:{points:{coordinates:throughStops(places)}},statistics:{distanceMeters:9000,durationSeconds:9000,elevationGainMeters:700}};};
    const result=await planDynamicResearch(brockenRequest,f.deps);
    assert.equal(f.seen.routes.length,2);assert.deepEqual(result.places.map(p=>p.id),[brocken.id]);assert.equal(result.statistics.distanceMeters,9000);
    const fall=result.wishCoverage.items.find(i=>i.wish==='waterfall');
    assert.deepEqual([fall.status,fall.reason,fall.place.name],['not_on_route',reason,'Ilsefälle']);
    assert.equal(result.qualityReview.decision,'partial');
  }
});

test('the wish repair is skipped when no route attempt remains, and the gap is disclosed',async()=>{
  const f=brockenFixture();
  const result=await planDynamicResearch(brockenRequest,f.deps,{limits:{...DYNAMIC_LIMITS,routes:1}});
  assert.equal(f.seen.routes.length,1);
  const fall=result.wishCoverage.items.find(i=>i.wish==='waterfall');
  assert.deepEqual([fall.status,fall.reason,fall.place.name],['not_on_route','not_included','Ilsefälle']);
  assert.equal(result.qualityReview.decision,'partial');
  assert.ok(result.qualityReview.remainingWishes.includes('Wasserfall: Ilsefälle gefunden, aber nicht in diese Route einbezogen'));
});

test('a reviewer without a usable answer never loses the accepted route',async()=>{
  for(const failure of [Object.assign(new Error('invalid_quality_review'),{code:'invalid_quality_review',privateResearchValidationReason:'quality_no_function_call'}),
    Object.assign(new Error('provider'),{code:'provider_unavailable'})]) {
    let diagnostic;
    const f=brockenFixture({review:async()=>{throw failure;}});
    const result=await planDynamicResearch(brockenRequest,f.deps,{onPrivateDiagnostic:v=>{diagnostic=v;}});
    assert.equal(result.accepted,true);assert.equal(result.qualityReview.reviewedBy,'application');
    assert.equal(result.qualityReview.decision,'complete');assert.deepEqual(result.qualityReview.remainingWishes,[]);
    assert.equal(diagnostic.privateQualityFallback,failure.privateResearchValidationReason??failure.code);
  }
  // An invalid model assurance is dropped in the same way; its text never reaches the result.
  const f=brockenFixture({review:async()=>({decision:'complete',summary:'Die Route ist garantiert sicher.',remainingWishes:[],evidenceIds:[]})});
  const result=await planDynamicResearch(brockenRequest,f.deps);
  assert.equal(result.qualityReview.reviewedBy,'application');assert.doesNotMatch(JSON.stringify(result),/garantiert sicher/);
});

test('cancellation still stops planning during the review',async()=>{
  const controller=new AbortController();
  const f=brockenFixture({review:async()=>{controller.abort();throw Object.assign(new Error('cancelled'),{code:'cancelled'});}});
  await assert.rejects(planDynamicResearch(brockenRequest,f.deps,{signal:controller.signal}),{code:'request_cancelled'});
});

test('the guide story never costs the route: a narrator that fails, times out or invents keeps the application text',async()=>{
  const narrated=[];
  const told=async input=>{narrated.push(input);return {sections:input.draft.map(t=>t.replace(/^Die Tour beginnt am Startpunkt\./,'Los geht es am Startpunkt.'))};};
  const good=brockenFixture();good.deps.narrateGuide=told;
  const result=await planDynamicResearch(brockenRequest,good.deps);
  assert.equal(result.guide.narratedBy,'model');assert.match(result.guide.sections[0].text,/^Los geht es am Startpunkt\./);
  assert.equal(narrated.length,1);assert.equal(Object.hasOwn(narrated[0].facts,'open'),false);
  for(const narrate of [async()=>{throw new Error('provider_unavailable');},async()=>({sections:['Der Weg ist sicher.']}),
    async input=>({sections:input.draft.map(t=>t.replace('14,1 km','15 km'))}),async()=>new Promise(()=>{})]) {
    const f=brockenFixture();f.deps.narrateGuide=narrate;
    const started=Date.now();
    const fallback=await planDynamicResearch(brockenRequest,f.deps);
    assert.ok(Date.now()-started<9000);
    assert.equal(fallback.accepted,true);assert.equal(fallback.guide.narratedBy,'application');
    assert.match(fallback.guide.sections[0].text,/^Die Tour beginnt am Startpunkt\./);
    assert.equal(fallback.qualityReview.decision,'complete');
  }
  // Lanes with a fixed provider call budget never spend a turn on narration.
  const budgeted=brockenFixture();let calls=0;budgeted.deps.narrateGuide=async()=>{calls++;return null;};
  budgeted.deps.callBudget={run:(stage,work)=>work(),canCorrect:()=>true,selectionContext:()=>null,assertLookupAllowed:()=>{},snapshot:()=>({used:{},limits:{}})};
  const plain=await planDynamicResearch(brockenRequest,budgeted.deps);
  assert.equal(calls,0);assert.equal(plain.guide.narratedBy,'application');
});

test('a successful waterfall repair must not bypass a named highlight passed on the first path',async()=>{
  const ridge=place(12,'Named Ridge','peak',at(51.82,10.61));
  const f=brockenFixture({repair:{accepted:true,path:{points:{coordinates:[[10.6,51.8],[10.66,51.82],[10.62,51.84],[10.6,51.84],[10.6,51.8]]}},
    statistics:{distanceMeters:14100,durationSeconds:18000,elevationGainMeters:880}}});
  f.deps.search=async()=>[brocken,radau,ridge];
  const result=await planDynamicResearch({...brockenRequest,understanding:{...brockenRequest.understanding,mustVisitPlaces:['Brocken',ridge.name]}},f.deps);
  assert.equal(f.seen.routes.length,2);
  assert.deepEqual(result.places.map(p=>p.id),[brocken.id]);
  assert.equal(result.wishCoverage.items.find(i=>i.wish===ridge.name).place.role,'passed');
  assert.equal(result.wishCoverage.items.find(i=>i.wish==='waterfall').status,'not_on_route');
});

test('excluded, failed or wrongly identified nearby places cannot confirm a wish',()=>{
  const coverage=(p,options)=>computeWishCoverage({request,path,places:[p],...options}).items.find(i=>i.wish===waterfall.name);
  assert.equal(coverage({...waterfall,access:{state:'excluded'}}).reason,'access_excluded');
  assert.equal(coverage(waterfall,{failedPlaces:new Map([[waterfall.id,'unreachable']])}).status,'not_on_route');
  const resolution=outcome=>({resolutionOutcomes:new Map([[waterfall.name,outcome]])});
  assert.equal(coverage(waterfall,resolution({state:'ambiguous'})).reason,'ambiguous_match');
  assert.notEqual(coverage(waterfall,resolution({state:'resolved',placeId:'osm:node:99'})).status,'on_route');
});

test('one named castle satisfies both the named stop and required category within three slots',()=>{
  const closer=place(19,'Other castle','castle',at(51.812,10.61));
  const hike={...request,intent:{...request.intent,targetDistanceKm:10},
    understanding:{mustVisitPlaces:[castle.name],wishKinds:['castle'],requiredWishKinds:['castle']}};
  const selectedPlaces=[waterfall,viewpoint],places=[...selectedPlaces,closer,castle];
  const coverage=computeWishCoverage({request:hike,path,selectedPlaces,places});
  assert.equal(coverage.items[0].candidateIds[0],closer.id);
  for(const stops of [selectedPlaces,[waterfall]]) {
    const repair=wishRevision(coverage,{request:hike,selectedPlaces:stops,places,requiredPlaceIds:new Set(stops.map(p=>p.id))});
    assert.deepEqual(repair.insertedPlaceIds,[castle.id]);
  }
});

test('plain phrases for woods and water are measured, named or finer wishes stay open',()=>{
  for(const text of ['Wald','durch den Wald','im Wald','viel Wald','through the woods'])assert.equal(surroundingWish(text),'forest',text);
  for(const text of ['Wasser','am Wasser','am Wasser entlang','along the water'])assert.equal(surroundingWish(text),'water',text);
  for(const text of ['ruhiger Wald','quiet shaded forest','an der Ilmenau','Wasserfall','Waldcafé','Trinkwasser',''])assert.equal(surroundingWish(text),null,text);
  const request={preferences:{desiredFeatures:['forest','water']},understanding:{wishes:['durch den Wald','am Wasser entlang','an der Ilmenau']}};
  assert.deepEqual(uncheckedWishes(request,'de'),['Wald','Wasser','an der Ilmenau']);
  assert.deepEqual(remainingUnchecked(uncheckedWishes(request,'de'),0.9,0.4),['an der Ilmenau']);
  assert.deepEqual(remainingUnchecked(uncheckedWishes(request,'de'),0.9,null),['Wasser','an der Ilmenau']);
});
