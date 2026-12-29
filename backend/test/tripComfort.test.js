import test from 'node:test';
import assert from 'node:assert/strict';
import {comfortableEffort,comfortableReach,fartherTrip,fewestStops,openTripLength,outline,shorterTrip,tripEffort} from '../src/dynamicResearch/tripComfort.js';
import {highlightSequences} from '../src/dynamicResearch/highlightSequences.js';
import {hikingTrip,tripReachMeters} from '../src/dynamicResearch/hikingTrip.js';
import {planDynamicResearch} from '../src/dynamicResearch/planner.js';
import {distanceMeters} from '../src/dynamicResearch/places.js';

// Offline fixtures. The router walks straight lines, stretched by a winding factor.
const point=(longitude,latitude=50)=>({longitude,latitude});
const mapped=(id,longitude,latitude=50,languages=0,category='peak',name='Hill '+id)=>({id:'osm:node:'+id,name,coordinate:point(longitude,latitude),category,
  facts:languages?[{code:'wikipedia_languages',value:languages}]:[],source:{provider:'openstreetmap',url:'https://www.openstreetmap.org/node/'+id}});
const request=(extra={})=>({prompt:'3 Tage wandern (mehrtägige Tour mit Übernachtung)',anchor:point(10),end:point(10.35),clientFeatures:['hiking_providers','six_trip_stops'],
  intent:{activityType:'hiking',routeType:'pointToPoint',targetDistanceKm:null,difficulty:null},preferences:{desiredFeatures:[],avoidFeatures:[],targetDurationMinutes:null,distanceOrigin:'saved_profile'},
  constraints:{maximumDistanceKm:null,maximumDurationMinutes:null},understanding:{mustVisitPlaces:[],companions:[],wishes:[]},...extra});
const intent=extra=>({intent:{...request().intent,...extra}});
// Like the Harz: a famous summit far beside the line, known sights near it.
const summit=mapped(1,10.04,50.095,36,'peak','Famous summit'),castle=mapped(2,10.12,50.01,12,'castle','Known castle'),cave=mapped(3,10.18,50,8,'cave','Known cave'),
  rock=mapped(4,10.29,50.005,6,'rock','Known rock'),fall=mapped(5,10.14,49.965,6,'waterfall','Known fall');
const all=[summit,castle,cave,rock,fall],ids=list=>list.map(p=>p.id),checked=new Set(ids(all)),trip={days:3,maximumStops:6,reachMeters:41379};
const options=extra=>({request:request(),selected:[summit,fall,cave,rock],pinned:new Set(),places:all,checked,trip,...extra});

test('only an open length asks for comfortable days',()=>{
  const reach=r=>comfortableReach(r,tripReachMeters(r,hikingTrip(r)));
  assert.ok(reach(request())>35000&&reach(request())<35500);
  assert.equal(comfortableEffort(request(),3),66000);
  assert.ok(comfortableEffort(request({understanding:{companions:['children']}}),3)<50000);
  for(const r of [request(intent({difficulty:'hard'})),request({...intent({targetDistanceKm:60}),preferences:{distanceOrigin:'prompt'}}),
    request({preferences:{targetDurationMinutes:900}}),request({understanding:{namedTrails:['Example trail']}})]) {
    assert.equal(openTripLength(r),false);assert.equal(comfortableEffort(r,3),null);assert.equal(comfortableReach(r,40000),40000);
  }
  assert.equal(openTripLength(request({...intent({targetDistanceKm:60}),preferences:{distanceOrigin:'planner_suggestion'}})),true);
  assert.equal(comfortableEffort(request(),1),null);
  // Never below what the endpoints need.
  const far=request({end:point(10.55)});
  assert.ok(reach(far)>=distanceMeters(far.anchor,far.end));
  assert.equal(tripEffort({statistics:{distanceMeters:50000,elevationGainMeters:1000}}),60000);
  assert.equal(tripEffort({statistics:{distanceMeters:50000}}),50000);
  assert.equal(tripEffort({}),null);
  assert.deepEqual([[1,3],[2,3],[5,3],[5,2],[4,undefined]].map(([n,days])=>fewestStops(Array(n).fill(0),days)),[1,2,3,2,2]);
});

test('a shorter trip passes other known sights and keeps every commitment',()=>{
  const shorter=shorterTrip(options({budget:27600,minimum:3}));
  assert.ok(shorter.length>=3&&!shorter.includes(summit)&&shorter.includes(castle));
  assert.ok(outline(request(),shorter)<=27600);
  const pinned=shorterTrip(options({budget:27600,minimum:2,pinned:new Set([summit.id])}));
  assert.ok(pinned.includes(summit)&&pinned.length>=2&&pinned.length<4);
  assert.equal(shorterTrip(options({budget:27600,minimum:2,pinned:new Set(ids([summit,fall,cave,rock]))})),null);
  // Unchecked, failed and already measured trips are never proposed.
  assert.ok(!shorterTrip(options({budget:27600,minimum:2,checked:new Set(ids([summit,fall,cave,rock]))})).includes(castle));
  assert.ok(!shorterTrip(options({budget:27600,minimum:2,failed:new Set([castle.id])})).includes(castle));
  assert.notDeepEqual(ids(shorterTrip(options({budget:27600,minimum:3,attempted:new Set([JSON.stringify(ids(shorter))])}))??[]),ids(shorter));
  assert.equal(shorterTrip(options({selected:[cave],budget:10000,minimum:1})),null);
});

test('the longer option adds the best-known sight only when the comfortable trip misses it',()=>{
  const near=[castle,cave,rock];
  assert.ok(fartherTrip(options({selected:near})).includes(summit));
  assert.equal(fartherTrip(options()),null);
  assert.equal(fartherTrip(options({selected:near,failed:new Set([summit.id])})),null);
  assert.equal(fartherTrip(options({selected:near,trip:{...trip,reachMeters:28000}})),null);
});

test('a stated length leads the suggestions, also without known sights',()=>{
  const lists=(places,aimMeters)=>highlightSequences(request(),places,new Set(),new Set(),new Set(),{...trip,...(aimMeters?{aimMeters}:{})});
  const length=list=>outline(request(),list.map(id=>[...all,...hills].find(p=>p.id===id)));
  const hills=[mapped(11,10.08,50.03),mapped(12,10.15,49.96),mapped(13,10.2,50.04),mapped(14,10.27,49.97),mapped(15,10.3)];
  for(const [places,aim] of [[all,31000],[hills,33000]]) {
    assert.ok(Math.abs(length(lists(places)[0])-aim)>5000);
    assert.ok(Math.abs(length(lists(places,aim)[0])-aim)<1000);
  }
});

test('one known sight does not carry a trip alone, but it stays in it',()=>{
  const hill=mapped(21,10.08),lake=mapped(22,10.27,50,0,'lake');
  const [first]=highlightSequences(request(),[cave,hill,lake],new Set(),new Set(),new Set(),trip);
  assert.deepEqual(first,[hill.id,cave.id,lake.id]);
  // With a known sight for every day nothing is added.
  const [dense]=highlightSequences(request(),[castle,cave,rock,hill,lake],new Set(),new Set(),new Set(),trip);
  assert.ok(![hill.id,lake.id].some(id=>dense.includes(id)));
});

// The model always takes the trip over the summit.
async function plan({r=request(),winding=1.5,route,places=all,choose=[summit,fall,cave,rock],required=[],deps={}}={}) {
  const calls=[],hints=[];let reviewed;
  const measure=stops=>{
    const points=[r.anchor,...stops.map(p=>p.coordinate),r.end],coordinates=[];
    points.slice(1).forEach((p,i)=>{for(let k=i?1:0;k<=20;k++)coordinates.push([points[i].longitude+(p.longitude-points[i].longitude)*k/20,points[i].latitude+(p.latitude-points[i].latitude)*k/20]);});
    return {accepted:true,geometryProvider:'openrouteservice',path:{points:{type:'LineString',coordinates}},limitations:[],metrics:{backtrackingRatio:0},
      statistics:{distanceMeters:Math.round(outline(r,stops)*winding),durationSeconds:50000,elevationGainMeters:stops.includes(summit)||stops.some(p=>p.id===summit.id)?1600:900},
      stopVisits:stops.map(p=>({placeId:p.id,targetKind:'poi',targetReached:true}))};
  };
  const result=await planDynamicResearch(r,{planHikingTrips:true,routeVariants:true,search:async()=>places,
    interact:async history=>{
      const list=history.filter(e=>e.type==='user_input').map(e=>JSON.parse(e.content[0].text)).filter(x=>x.corridorOptions).at(-1)?.corridorOptions.suggestedSequences;
      hints.push(list);
      return {steps:[{type:'function_call',name:'route_itinerary',id:'r'+hints.length,arguments:{placeIds:choose==='first'?list[0]:ids(choose),requiredPlaceIds:required}}]};
    },
    route:async input=>{calls.push(ids(input.places));return route?.(input.places,measure,calls.length)??measure(input.places);},
    reviewPlan:async context=>{reviewed=ids(context.selectedPlaces);return {decision:'complete',summary:'Measured.',remainingWishes:[],evidenceIds:[]};},...deps});
  return {result,calls,hints,reviewed};
}

test('a trip too long for its days gives way to a comfortable one and stays as the longer option',async()=>{
  const {result,calls,reviewed,hints}=await plan();
  assert.deepEqual(calls[0],ids([summit,fall,cave,rock]));
  assert.ok(calls.length<=3);
  assert.equal(calls.filter(c=>c.includes(summit.id)).length,1,'the longer option needs no second measurement');
  assert.ok(result.places.length>=3&&!ids(result.places).includes(summit.id));
  assert.deepEqual(reviewed,ids(result.places),'the reviewer sees the trip that is delivered');
  assert.ok(tripEffort(result)<=66000);
  const [longer]=result.alternatives;
  assert.equal(result.alternatives.length,1);
  assert.deepEqual(ids(longer.places),calls[0]);
  assert.ok(longer.labels.includes('longer')&&longer.qualityReviewed===false);
  // Comfortable suggestions come first, the full reach last.
  assert.ok(!hints[0][0].includes(summit.id)&&hints[0].at(-1).includes(summit.id));
});

test('a comfortable first choice offers the famous sight as the longer option',async()=>{
  const {result,calls}=await plan({choose:'first'});
  assert.ok(!calls[0].includes(summit.id));
  assert.deepEqual(ids(result.places),calls[0]);
  assert.ok(ids(result.alternatives[0].places).includes(summit.id));
  assert.ok(result.alternatives[0].labels.includes('longer'));
});

test('current information about the first trip does not remove an option that runs elsewhere',async()=>{
  const checkedAt=new Date().toISOString(),areas=[];
  const report=(id,area)=>({area,checkedAt,notices:[],sources:[{id,name:id,url:null,authority:'unknown',state:'checked',checkedAt}]});
  const {result}=await plan({choose:'first',deps:{phaseMaximumMs:{currentInformation:14000,quality:15000},conditions:async({area})=>report('regional',area),
    currentInformation:async({area})=>{areas.push(area);return report('generic-local-research',area);}}});
  assert.equal(areas.length,1);
  assert.ok(summit.coordinate.latitude>areas[0][3],'the summit lies outside the researched corridor');
  const [longer]=result.alternatives;
  assert.ok(ids(longer.places).includes(summit.id));
  // The option says itself that this research covered another trip.
  const source=v=>v.localConditions.sources.find(s=>s.id==='generic-local-research').state;
  assert.equal(source(longer),'not_checked');
  assert.equal(source(result),'checked');
});

test('the first trip stays when the user fixed it, stated a length or nothing better was measured',async()=>{
  const chosen=ids([summit,fall,cave,rock]);
  const named=await plan({r:request({understanding:{mustVisitPlaces:['Famous summit'],companions:[],wishes:[]}})});
  assert.ok(ids(named.result.places).includes(summit.id));
  const stated=await plan({r:request({...intent({targetDistanceKm:55}),preferences:{distanceOrigin:'prompt'}})});
  assert.deepEqual(ids(stated.result.places),chosen);
  assert.ok(stated.result.alternatives.every(v=>v.places.length>=3));
  const hard=await plan({r:request(intent({difficulty:'hard'}))});
  assert.deepEqual(ids(hard.result.places),chosen);
  for(const other of [()=>({accepted:false,reasonCode:'routing_failure'}),()=>{throw Error('offline');},
    (stops,measure)=>({...measure(stops),geometryProvider:'geoapify'}),
    (stops,measure)=>{const m=measure(stops);m.stopVisits[0].targetReached=false;return m;},
    (stops,measure)=>{const m=measure(stops);m.statistics.distanceMeters=69000;return m;}]) {
    const {result}=await plan({route:(stops,measure,call)=>call===1?undefined:other(stops,measure)});
    assert.deepEqual(ids(result.places),chosen);
  }
});

test('a trip that already fits its days is never exchanged',async()=>{
  const {result,calls}=await plan({winding:1.2});
  assert.deepEqual(ids(result.places),calls[0]);
  assert.ok(ids(result.places).includes(summit.id));
});

test('after a missed length the measured winding corrects the next suggestion',async()=>{
  const r=request({...intent({targetDistanceKm:45}),preferences:{distanceOrigin:'prompt'}});
  const length=list=>outline(r,list.map(id=>all.find(p=>p.id===id)));
  const {calls,hints}=await plan({r,winding:1.1,choose:'first',
    route:(stops,measure,call)=>{const m=measure(stops);return call===1?{accepted:false,reasonCode:'soft_distance_deviation',statistics:m.statistics}:m;}});
  assert.ok(hints.length>=2&&calls.length>=2);
  assert.ok(length(hints[1][0])>length(hints[0][0]),'paths wind less here, so the outline grows');
});
