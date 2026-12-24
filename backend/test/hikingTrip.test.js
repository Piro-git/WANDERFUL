import {highlightSequences} from '../src/dynamicResearch/highlightSequences.js';
import test from 'node:test';
import assert from 'node:assert/strict';
import {parseIntentEndpoint} from '../src/parseIntent.js';
import {createDynamicDependencies} from '../src/dynamicResearch/composition.js';
import {validateDynamicRequest} from '../src/dynamicResearch/contract.js';
import {hikingTrip,tripDiscovery,corridorOptions} from '../src/dynamicResearch/hikingTrip.js';
import {planDynamicResearch} from '../src/dynamicResearch/planner.js';
import {buildWebResearchInput} from '../src/dynamicResearch/webResearch.js';

const prompt='Ich möchte mit ein paar Freunden in den Harz wandern gehen. Kannst du mir mal eine Route vorschlagen, auch für 3 Tage?';
// Synthetic coordinates and places for selection mechanics only.
const point=(longitude,latitude=50)=>({latitude,longitude});
const request=validateDynamicRequest({
  schemaVersion:3,parserSource:'remoteAI',researchMode:'web_and_map',locale:'de',
  prompt:prompt+' (mehrtägige Tour mit Übernachtung)',locationName:'Start',endLocationName:'End',
  anchor:point(10),end:point(10.3),
  intent:{activityType:'hiking',routeType:'pointToPoint',targetDistanceKm:null,difficulty:null},
  preferences:{desiredFeatures:[],avoidFeatures:[],targetDurationMinutes:null,distanceOrigin:'planner_suggestion',preferenceOrigin:'planner_suggestion'},
  constraints:{maximumDurationMinutes:null,maximumElevationGainMeters:null,maximumDistanceKm:null,hardAvoidances:[]},
  understanding:{mustVisitPlaces:[],companions:[],wishes:[]}
});
const place=(n,lon,category='viewpoint',lat)=>({id:'osm:node:'+n,coordinate:point(lon,lat),name:'Hill '+n,category,
  source:{provider:'openstreetmap',url:'https://www.openstreetmap.org/node/'+n}});
const places=[...Array.from({length:15},(_,i)=>place(i+1,10.03+i/1000)),place(16,10.15,'waterfall'),place(17,10.25,'peak')];
const historyParts=h=>h.filter(e=>e.type==='user_input').map(e=>JSON.parse(e.content[0].text));
const selection=ids=>({status:'requires_action',steps:[{type:'function_call',name:'route_itinerary',id:'route',arguments:{placeIds:ids,requiredPlaceIds:[]}}]});
const review=async()=>({decision:'complete',summary:'Measured.',remainingWishes:[],evidenceIds:[]});
const route=async()=>({accepted:true,statistics:{distanceMeters:27000},limitations:[]});
const env={AI_PROVIDER:'google',GOOGLE_API_KEY:'offline',DYNAMIC_RESEARCH_USER_AGENT:'Offline fixture',DYNAMIC_INTERACTIVE_WEB_RESEARCH_ENABLED:'true'};

test('region-only request invites a coherent proposal and leaves the user fields empty',async()=>{
  let input;
  const startSuggestion={startLocationQuery:'Ilsenburg, Harz',endLocationQuery:'Schierke, Harz',reason:'Vorschlag für eine Streckenwanderung.'};
  const model={activityType:'hiking',routeType:null,startLocationQuery:null,endLocationQuery:null,regionQuery:'Harz',
    durationDays:3,startSuggestion,desiredFeatures:[],avoidFeatures:[],understanding:{mustVisitPlaces:[]},confidence:0.8};
  const intent=await parseIntentEndpoint({prompt,locale:'de'},{env,fetchImpl:async(_,init)=>{
    input=JSON.parse(init.body).input;
    return Response.json({status:'completed',steps:[{type:'model_output',content:[{type:'text',text:JSON.stringify(model)}]}]});
  }});
  assert.match(input,/choose the endpoints together/);
  assert.deepEqual(intent.startSuggestion,startSuggestion);
  assert.equal(intent.durationDays,3);
  assert.equal(intent.startLocationQuery,null);
  assert.equal(intent.endLocationQuery,null);
  assert.deepEqual(intent.understanding?.mustVisitPlaces??[],[]);
});

test('both app languages, one-day override, short trips and other activities',()=>{
  for(const suffix of [' (mehrtägige Tour mit Übernachtung)',' (multi-day trip with overnight stays)'])
    assert.equal(hikingTrip({...request,prompt:prompt+suffix}).days,3);
  assert.equal(hikingTrip({...request,prompt:'Wandern im Harz für vier Tage mit Übernachtung'}).days,4);
  for(const suffix of [' (ohne Übernachtung)',' (no overnight stay)'])
    assert.notEqual(hikingTrip({...request,prompt:request.prompt+suffix}).mode,'multi_day');
  assert.equal(hikingTrip({...request,prompt:'3 Tage im Urlaub, heute eine Tagestour'}).mode,'explore');
  for(const activityType of ['biking','trailRunning'])
    assert.equal(hikingTrip({...request,intent:{...request.intent,activityType}}),null);
  const local={...request,prompt:'Walk',preferences:{...request.preferences,targetDurationMinutes:90}};
  assert.equal(hikingTrip(local).mode,'local');
  assert.equal(hikingTrip({...local,understanding:{namedTrails:['Test Trail']}}).mode,'named_trail');
  assert.equal(hikingTrip({...local,understanding:{mustVisitPlaces:['Fixed']}}),null);
});

test('explicit categories keep search capacity, exploration defaults never become wishes',()=>{
  const desired={...request,understanding:{wishKinds:['castle'],requiredWishKinds:['castle']}};
  assert.deepEqual(tripDiscovery(desired,hikingTrip(desired)).kinds,['castle']);
  const accessible={...request,understanding:{companions:['wheelchair']}};
  assert.ok(!tripDiscovery(accessible,hikingTrip(accessible)).kinds.includes('peak'));
  const loop={...request,prompt:'Suggest a hike',end:null,intent:{...request.intent,routeType:'loop'}};
  const search=tripDiscovery(loop,hikingTrip(loop));
  assert.equal(search.radiusMeters,5000);
  assert.equal(search.corridor,undefined);
  assert.ok(search.kinds.includes('waterfall'));
  assert.deepEqual(loop.preferences.desiredFeatures,[]);
});

test('corridor hints keep priority, variety and exclusions even over the date line',()=>{
  const trip={...request,anchor:point(179.85),end:point(-179.85),
    understanding:{mustVisitPlaces:['Hill 4'],wishKinds:['lake'],requiredWishKinds:['lake']},
    constraints:{maximumDistanceKm:30}};
  const found=[place(1,179.91),place(2,179.92,'lake',50.01),place(3,179.93),place(4,179.94,'rock',50.02),
    place(5,-179.99),place(6,-179.98),place(7,-179.97,'gorge'),place(8,-179.94),place(9,-179.95),
    place(10,-179.91,'peak',51),place(11,179.85),place(12,179.8)];
  found[7].access={state:'excluded'};
  const options=corridorOptions(trip,found,new Map([['osm:node:9','unreachable']]));
  assert.deepEqual(options.early,['osm:node:4','osm:node:2']);
  assert.ok(options.middle.includes('osm:node:7'));
  assert.deepEqual(options.late,[]);
});

test('public planning preloads a corridor, passes sourced options through selection and review, no web',async()=>{
  const deps=createDynamicDependencies({env:{...env,TRAILMIND_RELEASE_STAGE:'public'},webResearchEnabled:true,
    fetchImpl:async()=>assert.fail('unexpected external request')});
  assert.equal(deps.researchWeb,undefined);
  let discovery,history,routed,reviewed;
  const result=await planDynamicResearch(request,{
    planHikingTrips:deps.planHikingTrips,skipInitialWebResearch:deps.skipInitialWebResearch,phaseMaximumMs:deps.phaseMaximumMs,
    search:async input=>{discovery=input;return places;},
    interact:async h=>{
      history=historyParts(h);
      const {early,middle,late}=history.find(x=>x.corridorOptions).corridorOptions;
      return selection([early[0],middle[0],late[0]]);
    },
    route:async input=>{routed=input;return route();},
    reviewPlan:async context=>{reviewed=context;return review();}
  });
  assert.deepEqual(discovery.corridor.from,request.anchor);
  assert.deepEqual(discovery.corridor.to,request.end);
  assert.ok(discovery.kinds.includes('peak'));
  assert.equal(history[0].hikingTrip.days,3);
  assert.equal(history.find(x=>x.discovery).discovery.places.length,17);
  assert.deepEqual(routed.places.slice(1).map(p=>p.id),['osm:node:16','osm:node:17']);
  assert.deepEqual(reviewed.hikingTrip,history[0].hikingTrip);
  assert.equal(result.webResearchStatus,'unavailable');
  assert.equal(result.counts.generations,2);
  assert.equal(result.counts.searches,1);
  assert.equal(result.counts.routes,1);
  assert.equal(result.hikingTrip,undefined);
  assert.equal(result.corridorOptions,undefined);
});

test('private initial web trial uses the trip context without coordinates and can fall back to maps',async()=>{
  let web;
  const result=await planDynamicResearch(request,{planHikingTrips:true,search:async()=>places,
    researchWeb:async input=>{web=JSON.parse(buildWebResearchInput(input));throw Object.assign(new Error(),{code:'timed_out'});},
    interact:async()=>selection([places[15].id]),route,reviewPlan:review});
  assert.match(web.instruction,/walking corridor/);
  assert.deepEqual(web.routeContext,{mode:'multi_day',days:3,endName:'End'});
  assert.doesNotMatch(JSON.stringify(web),/latitude|longitude/);
  assert.equal(result.accepted,true);
  assert.equal(result.webResearchStatus,'unavailable');
  assert.equal(result.counts.generations,3);
});

test('short Tiergarten loop skips optional initial search even in an enabled trial',async()=>{
  const local={...request,prompt:'5 km durch den Tiergarten in Lüneburg',locationName:'Tiergarten',end:null,
    intent:{...request.intent,routeType:'loop',targetDistanceKm:5}};
  let web=0;
  const result=await planDynamicResearch(local,{planHikingTrips:true,researchWeb:async()=>{web++;},
    search:async()=>[places[0]],reviewPlan:review,route:async()=>({accepted:true,statistics:{distanceMeters:5000}}),
    interact:async h=>historyParts(h).some(x=>x.discovery)?selection([places[0].id]):
      h.some(x=>x.type==='function_result')?selection([places[0].id]):
      {status:'requires_action',steps:[{type:'function_call',id:'find',name:'search_places',arguments:{kinds:['viewpoint'],radiusMeters:2500}}]}});
  assert.equal(web,0);
  assert.equal(result.counts.searches,1);
  assert.equal(result.counts.qualityReviews,1);
  assert.equal(result.webResearchStatus,'unavailable');
  assert.ok(result.limitations.some(x=>x.includes('keine Webquellen geprüft')));
});

test('multi-day selection leaves the second lookup for stays on the measured route',async()=>{
  const searches=[];
  const result=await planDynamicResearch(request,{
    planHikingTrips:true,skipInitialWebResearch:true,reviewPlan:review,
    search:async input=>{searches.push(input);return searches.length===1?places:[];},
    interact:async()=>selection([places[15].id]),
    route:async()=>({accepted:true,statistics:{distanceMeters:27000},
      path:{points:{coordinates:[[10,50],[10.15,50],[10.3,50]]}}})
  });
  assert.equal(result.counts.searches,2);
  assert.ok(searches[1].kinds.includes('campsite'));
  assert.equal(result.routeStays.state,'empty');
  assert.deepEqual(result.routeStays.candidates,[]);
});

test('a suggested place without mapped identity can never reach the router',async()=>{
  let routes=0;
  await assert.rejects(planDynamicResearch(request,{
    planHikingTrips:true,skipInitialWebResearch:true,search:async()=>[],reviewPlan:review,
    interact:async()=>selection(['unverified']),route:async()=>{routes++;return route();}
  }),{code:'unread_or_unknown_place_id'});
  assert.equal(routes,0);
});

const compare=(pool,trip=request,failed=[],required=[],attempted=[])=>highlightSequences(trip,pool,
  new Set(failed),new Set(required),new Set(attempted.map(ids=>JSON.stringify(ids))));

test('whole itineraries prefer spaced, ordered highlights and keep a shorter comparison',()=>{
  const pool=[place(1,10.15),place(2,10.1501),place(3,10.075),place(4,10.225,'rock'),place(5,10.2,'peak',50.2)];
  const lists=compare(pool);
  assert.deepEqual(lists[0],[pool[2].id,pool[0].id,pool[3].id]);
  assert.equal(lists[1].length,2);
  assert.deepEqual(compare([...pool].reverse()),lists);
  assert.ok(compare(pool,request,[],[],[lists[0]]).every(ids=>JSON.stringify(ids)!==JSON.stringify(lists[0])));
  assert.deepEqual(compare(pool,{...request,constraints:{maximumDistanceKm:10}}),[]);
  assert.deepEqual(compare([pool[0],pool[1],pool[4]]),[]);
});

test('named and resolved requirements survive or suppress the comparison, including ambiguous names',()=>{
  const pool=[place(1,10.04),place(2,10.14,'lake'),place(3,10.23),place(4,10.24)];
  const trip={...request,understanding:{mustVisitPlaces:['Hill 1'],wishKinds:['lake'],requiredWishKinds:['lake']}};
  const fixed=pool[3].id;
  assert.deepEqual(compare(pool,trip,[],[fixed]),[[pool[0].id,pool[1].id,fixed]]);
  assert.deepEqual(compare(pool,trip,[pool[1].id]),[]);
  assert.deepEqual(compare(pool,trip,[],['osm:node:99']),[]);
  assert.deepEqual(compare([...pool,{...place(6,10.07),name:'Hill 1'}],trip),[]);
  pool[0].access={state:'excluded'};
  assert.deepEqual(compare(pool,trip),[]);
});

test('a single observed approach breaks a tie without vetoing a required place',()=>{
  const pool=[place(1,10.075),place(2,10.075),place(3,10.15),place(4,10.225)];
  pool[0].access={state:'documented',target:{kind:'poi',osmId:pool[0].id},evidence:[{id:'osm:way:5',nodeIds:[5,6,1]}]};
  assert.equal(compare(pool)[0][0],pool[1].id);
  assert.equal(compare(pool,request,[],[pool[0].id])[0][0],pool[0].id);
  pool[0].access.evidence[0].nodeIds.push(7);
  assert.equal(compare(pool)[0][0],pool[0].id);
});

test('multi-day selection can use the same sourced sequence when the model fails',async()=>{
  const seen=[];
  const result=await planDynamicResearch({...request,researchMode:'mapped_places'},{
    planHikingTrips:true,applicationFallback:true,search:async()=>places,
    interact:async history=>{
      const hints=historyParts(history).find(x=>x.corridorOptions).corridorOptions;
      seen.push(hints.suggestedSequences[0]);
      return {steps:[]};
    },
    route:async input=>{
      seen.push(input.places.map(p=>p.id));
      const points=[request.anchor,...input.places.map(p=>p.coordinate),request.end];
      return {...await route(),path:{points:{coordinates:points.map(p=>[p.longitude,p.latitude])}}};
    }
  });
  assert.equal(result.plannerSource,'application_selection');
  assert.equal(seen.length,2);
  assert.deepEqual(seen[0],seen[1]);
  assert.equal(seen[0].length,3);
  assert.equal(result.counts.routes,1);
});

test('multi-day comparisons handle the date line and never displace a different model choice',async()=>{
  const trip={...request,anchor:point(179.85),end:point(-179.85)};
  const pool=[place(1,179.91),place(2,179.99),place(3,-179.92)];
  assert.deepEqual(compare(pool,trip)[0],pool.map(p=>p.id));
  const result=await planDynamicResearch({...request,researchMode:'mapped_places'},{
    planHikingTrips:true,search:async()=>places,
    interact:async history=>{
      const suggestions=historyParts(history).find(x=>x.corridorOptions).corridorOptions.suggestedSequences;
      assert.deepEqual(suggestions.map(ids=>ids.length),[3,2]);
      return selection([places[0].id]);
    },
    route,reviewPlan:review
  });
  assert.deepEqual(result.places.map(p=>p.id),[places[0].id]);
  assert.equal(result.counts.routes,1);
});
