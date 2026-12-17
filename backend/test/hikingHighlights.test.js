import test from 'node:test';
import assert from 'node:assert/strict';
import {planDynamicResearch,DYNAMIC_LIMITS} from '../src/dynamicResearch/planner.js';
import {createDynamicDependencies} from '../src/dynamicResearch/composition.js';
import {includeNamedStops} from '../src/dynamicResearch/hikingHighlights.js';
import {computeWishCoverage} from '../src/dynamicResearch/wishCoverage.js';
import {validateDynamicRequest} from '../src/dynamicResearch/contract.js';

// Synthetic map identities and geometry. No live lookup.
const at=(longitude,latitude=50)=>({latitude,longitude});
const place=(n,name,category,lon,lat)=>({id:'osm:node:'+n,name,category,coordinate:at(lon,lat),
  source:{provider:'openstreetmap',url:'https://www.openstreetmap.org/node/'+n}});
const hill=place(1,'Hill','viewpoint',10.02),peak=place(2,'Summit','peak',10.06,50.006);
const falls=place(3,'Falls','waterfall',10.04),other=place(4,'Other','viewpoint',10.05);
const request=validateDynamicRequest({
  schemaVersion:3,parserSource:'remoteAI',researchMode:'web_and_map',locationName:'Start',locale:'en',
  prompt:'I want to hike from Start to End via Summit and visit a viewpoint.',
  anchor:at(10),end:at(10.08),intent:{activityType:'hiking',routeType:'pointToPoint',targetDistanceKm:9,difficulty:null},
  constraints:{maximumDistanceKm:null,maximumElevationGainMeters:null,maximumDurationMinutes:null,hardAvoidances:[]},
  understanding:{mustVisitPlaces:['Summit'],wishes:[],companions:[],wishKinds:['viewpoint']}
});
const stopCall=(stops,id='r',required=[])=>({steps:[{id,type:'function_call',name:'route_itinerary',
  arguments:{placeIds:stops.map(p=>p.id),requiredPlaceIds:required.map(p=>p.id)}}]});
const resolveCall=(name,required=false,radiusMeters=20000)=>({steps:[{id:'n',type:'function_call',name:'resolve_named_place',
  arguments:{name,required,radiusMeters}}]});
const measured=stops=>({accepted:true,statistics:{distanceMeters:8000},path:{points:{coordinates:[[10,50],
  ...stops.map(p=>[p.coordinate.longitude,p.coordinate.latitude]),[10.08,50]]}},stopVisits:stops.map(p=>({placeId:p.id}))});
const fixture=()=>({
  protectHikingHighlights:true,skipInitialWebResearch:true,search:async()=>[hill],
  resolve:async()=>({state:'resolved',place:peak}),interact:async()=>stopCall([hill]),
  route:async({places})=>measured(places),
  reviewPlan:async()=>({decision:'complete',summary:'Measured.',remainingWishes:[],evidenceIds:[]})
});
const loose={...request,prompt:'A hike with a viewpoint',understanding:{...request.understanding,mustVisitPlaces:[]}};
const open=result=>result.guide.sections.filter(s=>s.kind==='open').map(s=>s.text).join(' ');
const ids=result=>result.places.map(p=>p.id);
const wish=result=>result.wishCoverage.items.find(i=>i.type==='place');

test('interactive composition pins the user destination before the first route and keeps signed history unchanged',async()=>{
  const deps=createDynamicDependencies({env:{TRAILMIND_RELEASE_STAGE:'public',AI_PROVIDER:'google',GOOGLE_API_KEY:'offline',
    DYNAMIC_RESEARCH_USER_AGENT:'Offline fixture'},webResearchEnabled:true,fetchImpl:async()=>assert.fail()});
  const proposed=stopCall([hill]),seen=[];
  const result=await planDynamicResearch(request,{...fixture(),protectHikingHighlights:deps.protectHikingHighlights,
    interact:async history=>{seen.push(...history.map(s=>JSON.parse(s.content[0].text)));return proposed;},
    routeCandidates:async({places,requiredPlaceIds},{reserveCandidate})=>{
      assert.deepEqual(requiredPlaceIds,[peak.id]);
      assert.equal(reserveCandidate(places),true);
      return {...measured(places),selectedPlaceIds:places.map(p=>p.id)};
    }});
  assert.equal(seen.find(p=>p.namedHighlights).namedHighlights[0].place.id,peak.id);
  assert.deepEqual(proposed,stopCall([hill]));
  assert.deepEqual(ids(result),[hill.id,peak.id]);
  assert.equal(wish(result).place.role,'stop');
  assert.equal(result.qualityReview.decision,'complete');
  assert.deepEqual([result.counts.resolutions,result.counts.routes,result.counts.generations],[1,1,2]);
  assert.equal(open(result),'');
});

test('one known identity is reused including a repeated model lookup',async()=>{
  let turn=0;
  const result=await planDynamicResearch(request,{...fixture(),search:async()=>[hill,peak],
    resolve:async()=>assert.fail('duplicate lookup'),interact:async()=>turn++?stopCall([hill]):resolveCall('Summit')});
  assert.equal(result.counts.resolutions,0);
  assert.deepEqual(ids(result),[hill.id,peak.id]);
});

test('three slots retain locked stops and required categories when making room for the name',async()=>{
  const req={...request,understanding:{...request.understanding,wishKinds:['waterfall'],requiredWishKinds:['waterfall']}};
  const result=await planDynamicResearch(req,{...fixture(),search:async()=>[hill,falls,other],
    interact:async()=>stopCall([hill,falls,other],'r',[hill])});
  assert.deepEqual(ids(result),[hill.id,falls.id,peak.id]);
  assert.match(open(result),/priority over.*Other/);
  assert.equal(result.qualityReview.decision,'complete');
  assert.equal(result.wishCoverage.items.length,2);
  assert.equal(includeNamedStops(req,[hill.id,falls.id,other.id],new Set([peak.id]),new Set([hill.id,falls.id,other.id]),
    new Map([hill,peak,falls,other].map(p=>[p.id,p]))),null);
});

for(const [state,status,reason] of [['no_match_in_region','not_found','no_match'],['ambiguous','not_found','ambiguous_match'],
  ['unavailable','not_checked','source_unavailable']])test('unconfirmed name is explicit and partial: '+state,async()=>{
  const same=place(5,'Summit','peak',10.045);
  const result=await planDynamicResearch(request,{...fixture(),resolve:async()=>({state}),
    search:async()=>state==='ambiguous'?[hill,peak,same]:[hill]});
  assert.deepEqual(ids(result),[hill.id]);
  assert.equal(result.qualityReview.decision,'partial');
  assert.deepEqual([wish(result).status,wish(result).reason,wish(result).place],[status,reason,null]);
  assert.match(open(result),/Summit/);
});

test('a same-name point along the path cannot stand in for the resolved record',async()=>{
  const wrong=place(6,'Summit','peak',10.01);
  const result=await planDynamicResearch(request,{...fixture(),search:async()=>[hill,wrong,peak]});
  assert.equal(wish(result).place.id,peak.id);
  assert.deepEqual(ids(result),[hill.id,peak.id]);
});

test('an excluded map record near the line remains an unmet wish',async()=>{
  const nearby=place(7,'Summit','peak',10.03);
  const result=await planDynamicResearch(request,{...fixture(),resolve:async()=>({state:'resolved',place:nearby}),
    access:async({places})=>places.map(p=>({placeId:p.id,state:p.id===nearby.id?'excluded':'unknown',reason:'explicit_access_restriction'}))});
  assert.deepEqual(ids(result),[hill.id]);
  assert.equal(wish(result).reason,'access_excluded');
  assert.equal(result.qualityReview.decision,'partial');
});

test('unreachable mandatory stop prevents silent deletion, including application fallback',async()=>{
  await assert.rejects(planDynamicResearch(request,{...fixture(),applicationFallback:true,
    route:async()=>({accepted:false,reasonCode:'waypoint_not_reached',unreachedPlaceIds:[peak.id]})}),
    error=>error.publicResearchReason==='required_place_unreachable');
});

test('lookup cap applies before routing and the unresolved name is visible',async()=>{
  const req={...request,understanding:{...request.understanding,mustVisitPlaces:['Summit','Another Place']}};
  const result=await planDynamicResearch(req,fixture(),{limits:{...DYNAMIC_LIMITS,resolutions:1}});
  assert.equal(result.counts.resolutions,1);
  assert.equal(result.wishCoverage.items.find(i=>i.wish==='Another Place').reason,'not_searched');
  assert.equal(result.qualityReview.decision,'partial');
});

test('a failed optional circuit stop is explained in the guide, not counted as a user wish',async()=>{
  const result=await planDynamicResearch({...loose,prompt:'Ich möchte eine Wanderung mit Aussicht.',locale:'de'},{...fixture(),
    search:async()=>[hill,falls,other],interact:async()=>stopCall([hill,falls]),
    routeCandidates:async({places},{reserveCandidate})=>{
      reserveCandidate(places);
      return {...measured([hill]),selectedPlaceIds:[hill.id],circuitEvidence:{omittedPlaceIds:[falls.id]}};
    }});
  assert.match(open(result),/Falls.*nicht als Stopp erreichen/);
  assert.doesNotMatch(open(result),/Other/);
  assert.deepEqual(ids(result),[hill.id]);
  assert.equal(result.qualityReview.decision,'complete');
  assert.equal(result.wishCoverage.items.length,1);
});

test('an optional name is described only after source resolution, never from model text',async()=>{
  for(const resolved of [true,false]) {
    let n=0;
    const result=await planDynamicResearch(loose,{...fixture(),
      interact:async()=>n++?stopCall([hill]):resolveCall('Optional model text'),
      resolve:async()=>resolved?{state:'resolved',place:falls}:{state:'no_match_in_region'}});
    assert.equal(open(result).includes('Falls'),resolved);
    assert.doesNotMatch(JSON.stringify(result),/Optional model text/);
    assert.equal(result.qualityReview.decision,'complete');
  }
});

test('a later revision cannot discard the verified destination',async()=>{
  let turn=0,reviews=0;
  const routed=[];
  const result=await planDynamicResearch(request,{...fixture(),search:async()=>[hill,other],
    interact:async()=>++turn===1?stopCall([peak,hill],'first'):stopCall([other],'revision'),
    reviewPlan:async()=>({decision:++reviews===1?'revise':'complete',summary:'Measured.',remainingWishes:[],evidenceIds:[]}),
    route:async({places})=>{routed.push(places.map(p=>p.id));return measured(places);}});
  assert.equal(reviews,2);
  assert.ok(routed.every(ids=>ids.includes(peak.id)));
  assert.equal(wish(result).place.id,peak.id);
  assert.match(open(result),/Hill.*left out/);
});

test('one transient lookup failure with no discovered records leaves the source unavailable',async()=>{
  let attempts=0;
  const req={...request,understanding:{...request.understanding,wishKinds:[],mustVisitPlaces:['Hill','Falls']}};
  const result=await planDynamicResearch(req,{...fixture(),
    resolve:async()=>{attempts++;throw Object.assign(new Error(),{code:'timed_out'});},
    interact:async()=>stopCall([])});
  assert.equal(attempts,1);
  assert.equal(result.counts.resolutions,1);
  assert.deepEqual(result.wishCoverage.items.map(i=>i.reason),['source_unavailable','source_unavailable']);
  assert.equal(result.qualityReview.decision,'partial');
});

test('a tighter radius cannot silently disambiguate a user name',async()=>{
  let n=0,lookups=0;
  const result=await planDynamicResearch(request,{...fixture(),search:async()=>[hill,peak,place(9,'Summit','peak',10.2)],
    resolve:async()=>{lookups++;return {state:'ambiguous'};},
    interact:async()=>n++?stopCall([hill]):resolveCall('Summit',true,7000)});
  assert.equal(lookups,1);
  assert.equal(wish(result).reason,'ambiguous_match');
  assert.deepEqual(ids(result),[hill.id]);
});

test('a stop beyond the hard distance cap is explained without an extra route attempt',async()=>{
  const req={...request,constraints:{...request.constraints,maximumDistanceKm:9}};
  const result=await planDynamicResearch(req,{...fixture(),resolve:async()=>({state:'resolved',place:place(12,'Summit','peak',10.17)})});
  assert.equal(result.counts.routes,1);
  assert.equal(wish(result).reason,'outside_distance');
  assert.equal(result.qualityReview.decision,'partial');
});

test('hiking changes do not preselect destinations for rides',async()=>{
  const req={...request,intent:{...request.intent,activityType:'biking'}};
  const result=await planDynamicResearch(req,{...fixture(),resolve:async()=>assert.fail('unexpected hiking resolution')});
  assert.equal(result.counts.resolutions,0);
  assert.deepEqual(ids(result),[hill.id]);
});

test('aborting preselection never reaches the model or router',async()=>{
  const controller=new AbortController();
  await assert.rejects(planDynamicResearch(request,{...fixture(),
    resolve:async()=>{controller.abort();return {state:'unavailable'};},
    interact:async()=>assert.fail(),route:async()=>assert.fail()},{signal:controller.signal}),{code:'request_cancelled'});
});

test('many proposals stay inside guide bounds and preserve the original closing hints',async()=>{
  const candidates=Array.from({length:6},(_,i)=>place(100+i,String(i)+'x'.repeat(175),'peak',10.04));
  let n=0;
  const result=await planDynamicResearch(loose,{...fixture(),search:async()=>[hill,...candidates],
    interact:async()=>n++?stopCall([hill],'retry'):stopCall(candidates),
    route:async({places})=>measured(places)});
  assert.equal(result.guide.sections.at(-1).kind,'hints');
  assert.ok(result.guide.sections.length<=10);
  assert.ok(result.guide.sections.every(s=>s.text.length<=480));
  assert.match(open(result),/Other omitted suggestions/);
  assert.equal(result.counts.routes,1);
});

test('the 16-item client limit preserves every explicit category, destination and trail',()=>{
  const mustVisitPlaces=['A','Named destination','Third stop'],namedTrails=['First trail','Second trail','Third trail'];
  const wishKinds=['viewpoint','peak','waterfall','lake','castle','hut','landmark','spring'];
  const resolutionOutcomes=new Map(['A','Extra 1','Extra 2','Extra 3'].map(name=>[name,{state:'no_match_in_region',required:true}]));
  const coverage=computeWishCoverage({request:{...request,understanding:{mustVisitPlaces,namedTrails,wishKinds}},resolutionOutcomes});
  assert.equal(coverage.items.length,16);
  for(const name of [...mustVisitPlaces,...namedTrails,...wishKinds])assert.equal(coverage.items.filter(i=>i.wish===name).length,1);
  assert.equal(coverage.items.find(i=>i.wish==='A').reason,'no_match');
});
