import test from 'node:test';
import assert from 'node:assert/strict';
import {selectHighlights,renderHighlights} from '../scripts/build-known-highlights.js';
import {KNOWN_HIGHLIGHT_LIMITS,parseKnownHighlights,fameScore,knownLanguages,placeFame,nearbyKnownHighlights,buildKnownHighlightQuery,
  parseKnownHighlightRecords,createKnownHighlightSearch,createArchivedSights} from '../src/dynamicResearch/knownHighlights.js';
import {createPlaceSources} from '../src/dynamicResearch/placeSources.js';
import {withKnownHighlights} from '../src/dynamicResearch/worldwidePlaces.js';
import {highlightSequences} from '../src/dynamicResearch/highlightSequences.js';
import {hikingTrip,stopLimit,tripDiscovery,tripReachMeters,corridorOptions} from '../src/dynamicResearch/hikingTrip.js';
import {validateDynamicRequest} from '../src/dynamicResearch/contract.js';
import {planDynamicResearch} from '../src/dynamicResearch/planner.js';
import {createDynamicItineraryRouter} from '../src/dynamicResearch/routing.js';
import {researchTools,RESEARCH_TOOLS} from '../src/dynamicResearch/gemini.js';
import {competingStops} from '../src/dynamicResearch/sequenceComparison.js';
import {validateConditionRecheck} from '../src/dynamicResearch/recheck.js';
import {hikingProviderFor} from '../src/routing/hikingProviders.js';

// Synthetic places around latitude 50 for the rules. One degree of longitude is about 71.5 km there.
const now=Date.parse('2026-12-24T12:00:00Z'),snapshot='2026-12-24T10:00:00Z';
const point=(longitude,latitude=50)=>({latitude,longitude});
const candidate=(id,longitude,languages=10,extra={})=>({type:'node',id,kind:'p',coordinate:point(longitude),languages,item:'Q'+id,name:'Place '+id,score:languages,...extra});
const element=(c,tags={},extra={})=>({type:c.type,id:c.id,version:3,timestamp:'2025-05-01T00:00:00Z',lat:c.coordinate.latitude,lon:c.coordinate.longitude,
  tags:{natural:'peak',name:c.name,wikidata:c.item,ele:'900',...tags},...extra});
const way=(tags={})=>({type:'way',id:99,tags:{highway:'path',...tags}});
const answer=(...elements)=>({osm3s:{timestamp_osm_base:snapshot},elements});
const names=list=>list.map(p=>p.name);

const request=(extra={},features=['hiking_providers','six_trip_stops'])=>validateDynamicRequest({
  schemaVersion:3,parserSource:'remoteAI',researchMode:'mapped_places',locale:'de',
  prompt:'3 Tage mit Freunden wandern (mehrtägige Tour mit Übernachtung)',locationName:'Start',endLocationName:'End',
  anchor:point(10),end:point(10.35),...(features?{clientFeatures:features}:{}),
  intent:{activityType:'hiking',routeType:'pointToPoint',targetDistanceKm:null,difficulty:null},
  preferences:{desiredFeatures:[],avoidFeatures:[],targetDurationMinutes:null,distanceOrigin:'planner_suggestion',preferenceOrigin:'planner_suggestion'},
  constraints:{maximumDurationMinutes:null,maximumElevationGainMeters:null,maximumDistanceKm:null,hardAvoidances:[]},
  understanding:{mustVisitPlaces:[],companions:[],wishes:[]},...extra
});
const mapped=(n,longitude,latitude=50,languages=0,category='peak',name='Hill '+n)=>({id:'osm:node:'+n,name,category,coordinate:point(longitude,latitude),
  source:{provider:'openstreetmap',url:'https://www.openstreetmap.org/node/'+n},facts:languages?[{code:'wikipedia_languages',value:languages}]:[],limitations:[]});

test('the bundled index is complete, readable and knows the owner\'s example',async()=>{
  const text=(await import('../src/dynamicResearch/knownHighlightsData.js')).default,places=parseKnownHighlights(text);
  assert.equal(places.length,text.trim().split('\n').length);
  assert.ok(places.length>=20000);
  for(const p of places) {
    assert.ok(Number.isSafeInteger(p.id)&&p.id>0&&/^[a-z]$/.test(p.kind)&&/^Q[1-9]\d*$/.test(p.item)&&p.languages>=3&&p.name,JSON.stringify(p));
    assert.ok(Math.abs(p.coordinate.latitude)<=90&&Math.abs(p.coordinate.longitude)<=180);
  }
  assert.equal(new Set(places.map(p=>p.item)).size,places.length);
  const harz={from:{latitude:51.86673,longitude:10.68318},to:{latitude:51.75276,longitude:11.03772},reachMeters:41379};
  assert.equal(nearbyKnownHighlights(places,harz)[0].name,'Brocken');
  // Every inhabited continent has places, so no region needs its own rule.
  for(const [latitude,longitude] of [[36.76,139.6],[37.74,-119.57],[-22.95,-43.2],[-3.07,37.35],[-41.0,175.6],[46.55,12.0]])
    assert.ok(nearbyKnownHighlights(places,{from:{latitude,longitude},to:{latitude,longitude},reachMeters:200000}).length,latitude+','+longitude);
});

test('the builder keeps the mapped sight itself and drops namesakes, areas, copies and unsafe names',()=>{
  const e=(id,kind,item,extra={})=>({type:'node',id,kind,item,latitude:50,longitude:10,name:'Name '+id,...extra});
  const trees={mountain:['Qpeak'],landform:['Qpeak','Qlake','Qrange'],lake:['Qlake'],range:['Qrange'],waterfall:['Qfall'],viewpoint:['Qview'],
    castle:['Qcastle','Qpalace'],palace:['Qpalace'],tower:['Qtower'],settlement:['Qtown'],administrative:[],protected:['Qpark']};
  const items=[['Q1',['Qpeak'],50,10],['Q2',['Qtown'],50,10],['Q3',['Qpeak'],50.2,10],['Q4',['Qcastle'],50,10],['Q5',['Qpalace'],50,10],
    ['Q6',['Qrange'],50,10],['Q7',['Qfall']],['Q8',['Qpeak'],50,10],['Q9',['Qpeak'],50,10],['Q10',['Qfall','Qpark'],50,10]];
  const elements=[e(1,'viewpoint','Q1'),e(2,'peak','Q1'),e(3,'peak','Q2'),e(4,'peak','Q3'),e(5,'castle','Q4'),e(6,'castle','Q5'),e(7,'peak','Q6'),
    e(8,'waterfall','Q7'),e(9,'peak','Q8'),e(10,'peak','Q9',{name:'Bad ${name}'}),e(11,'attraction','Q10'),e(12,'castle','Q4',{area:900000}),e(13,'peak','Q99')];
  const list=selectHighlights({elements,items,trees,languages:[...items.map(([q])=>[q,q==='Q8'?2:7]),['Q99',9]]});
  // 1 is the same summit as 2, 3 a town, 4 lies 22 km from its item, 6 a palace, 7 a range, 9 too little known.
  assert.deepEqual(list.map(p=>p.id).sort(),['n2','n5','n8']);
  const text=renderHighlights(list,'2026-12-24');
  assert.match(text,/ODbL 1\.0/);assert.match(text,/Wikidata, CC0/);
  const parsed=parseKnownHighlights(text.split('`')[1]);
  assert.deepEqual(parsed.map(p=>[p.type,p.id,p.kind,p.languages]).sort((a,b)=>a[1]-b[1]),[['node',2,'p',7],['node',5,'b',7],['node',8,'w',7]]);
});

test('fame grows slowly with languages and reads only its own facts',()=>{
  assert.equal(fameScore(0,'p'),0);
  assert.ok(fameScore(36,'p')>fameScore(6,'c')&&fameScore(6,'c')>fameScore(6,'p'));
  assert.ok(fameScore(20,'w')>fameScore(20,'b'));
  assert.equal(knownLanguages(mapped(1,10,50,12)),12);
  // Wikidata's own link count includes sister projects and bot-written editions.
  assert.equal(knownLanguages({facts:[{code:'wikipedia_sitelinks',value:25}]}),20);
  assert.equal(knownLanguages({facts:[{code:'wikipedia_sitelinks',value:3}]}),0);
  for(const place of [undefined,{},{facts:[{code:'wikipedia_languages',value:'9'}]}])assert.equal(placeFame(place),0);
});

test('the trip reach bounds start, place and end together, also over the date line',()=>{
  const all=[candidate(1,10.1),candidate(2,10.1,30,{coordinate:point(10.1,50.1)}),candidate(3,10.1,30,{coordinate:point(10.1,50.6)}),candidate(4,10)];
  const near=nearbyKnownHighlights(all,{from:point(10),to:point(10.2),reachMeters:30000});
  assert.deepEqual(near.map(p=>p.id),[2,1]); // best known first, far one and the start itself left out
  assert.equal(nearbyKnownHighlights(all,{from:point(10),to:point(10.2),reachMeters:30000},1).length,1);
  assert.deepEqual(nearbyKnownHighlights([candidate(5,-179.95)],{from:point(179.9),to:point(-179.8),reachMeters:30000}).map(p=>p.id),[5]);
  for(const reachMeters of [0,NaN,500000])assert.throws(()=>nearbyKnownHighlights(all,{from:point(10),to:point(10.2),reachMeters}),/invalid_place_evidence/);
});

test('one query reads every proposal with the paths beside it and takes only checked numbers',()=>{
  const query=buildKnownHighlightQuery([candidate(1,10),candidate(2,10,5,{type:'way'})]);
  assert.match(query,/^\[out:json\]\[timeout:10\]/);
  assert.match(query,/node\(1\);out meta center;way\(around:95\).*way\(2\);out meta center;way\(around:95\)/);
  assert.ok(!query.includes('Place'));
  for(const bad of [[],[candidate('1);out;',10)],[candidate(1,10,5,{type:'area'})],Array.from({length:KNOWN_HIGHLIGHT_LIMITS.candidates+1},(_,i)=>candidate(i+1,10))])
    assert.throws(()=>buildKnownHighlightQuery(bad),/invalid_place_evidence/);
});

test('a proposal needs its own identity and a walkable path before it is offered',()=>{
  const c=Array.from({length:4},(_,i)=>candidate(i+1,10+i/10,10+i));
  const read=(...elements)=>names(parseKnownHighlightRecords(answer(...elements),c,4,now));
  assert.deepEqual(read(element(c[0]),way(),element(c[1]),way({highway:'track'})),['Place 2','Place 1']);
  const [place]=parseKnownHighlightRecords(answer(element(c[0]),way()),c,4,now);
  assert.equal(place.id,'osm:node:1');assert.equal(place.source.version,3);
  assert.deepEqual(place.facts.at(-1),{code:'wikipedia_languages',value:10});
  assert.equal(place.score,undefined);
  // The way belongs to the element before it.
  assert.deepEqual(read(element(c[0]),element(c[1]),way()),['Place 2']);
  // Another identity, a moved point, no name.
  for(const changed of [element(c[0],{wikidata:'Q77'}),element(c[0],{},{lat:50.1}),element(c[0],{name:undefined})])assert.deepEqual(read(changed,way()),[]);
  for(const tags of [{highway:'motorway'},{foot:'no'},{access:'private'},{'piste:type':'downhill'},{tunnel:'yes'},{surface:'ice'},{via_ferrata_scale:'1'},
    {trail_visibility:'no'},{sac_scale:'alpine_hiking'},{sac_scale:'unknown'},{'foot:conditional':'no @ winter'}])
    assert.deepEqual(read(element(c[0]),way({sac_scale:'hiking',...tags,...(tags.sac_scale?{}:{sac_scale:undefined})})),tags.sac_scale==='alpine_hiking'?['Place 1']:[],JSON.stringify(tags));
  assert.deepEqual(names(parseKnownHighlightRecords(answer(element(c[0]),way({sac_scale:'alpine_hiking'})),c,3,now)),[]);
  for(const broken of [null,{},{elements:[],remark:'runtime error'}])assert.throws(()=>parseKnownHighlightRecords(broken,c,4,now),/invalid_response/);
});

test('a high summit counts only with a rated path, because an unrated one can be a climb',()=>{
  const c=[candidate(1,10)],read=(ele,tags)=>parseKnownHighlightRecords(answer(element(c[0],{ele}),way(tags)),c,4,now).length;
  assert.equal(read('2100',{}),1);
  assert.equal(read('2600',{}),0);
  assert.equal(read(undefined,{}),0);
  assert.equal(read('2600',{sac_scale:'demanding_mountain_hiking'}),1);
  // A high viewpoint or waterfall is no climb.
  const fall=[candidate(2,10,9,{kind:'w'})];
  assert.equal(parseKnownHighlightRecords(answer(element(fall[0],{natural:undefined,waterway:'waterfall',ele:'2600'}),way()),fall,4,now).length,1);
});

const trip={from:point(10),to:point(10.35),reachMeters:41000,maximumSac:4};
test('the search looks once more when mountains rule out most famous summits',async()=>{
  const list=Array.from({length:30},(_,i)=>candidate(i+1,10.05+i/200,60-i)),asked=[];
  const search=open=>createKnownHighlightSearch({userAgent:'Offline fixture',now:()=>now,load:async()=>list,fetchImpl:async(url,init)=>{
    assert.equal(new URL(url).hostname,'overpass-api.de');
    const ids=[...new URLSearchParams(init.body).get('data').matchAll(/node\((\d+)\)/g)].map(m=>Number(m[1]));asked.push(ids);
    return Response.json(answer(...ids.flatMap(id=>[element(list[id-1]),...(open(id)?[way()]:[])])));
  }}).search(trip);
  assert.equal((await search(()=>true)).length,24);
  assert.deepEqual(asked.map(ids=>ids.length),[24]);
  asked.length=0;
  assert.deepEqual(names(await search(id=>id===3||id>24)),['Place 3',...Array.from({length:6},(_,i)=>'Place '+(25+i))]);
  assert.deepEqual(asked.map(ids=>ids.length),[24,6]);
});

test('no proposals means no request, and a failed second look keeps the first result',async()=>{
  const options={userAgent:'Offline fixture',now:()=>now};
  assert.deepEqual(await createKnownHighlightSearch({...options,load:async()=>[],fetchImpl:async()=>assert.fail('unexpected request')}).search(trip),[]);
  const list=Array.from({length:30},(_,i)=>candidate(i+1,10.05+i/200,60-i));let calls=0;
  const found=await createKnownHighlightSearch({...options,load:async()=>list,fetchImpl:async()=>++calls===1?Response.json(answer(element(list[0]),way())):new Response('',{status:429})}).search(trip);
  assert.deepEqual(names(found),['Place 1']);assert.equal(calls,2);
  await assert.rejects(createKnownHighlightSearch({...options,load:async()=>list,fetchImpl:async()=>new Response('',{status:429})}).search(trip));
});

// Published tiles: the records, and one straight piece of way beside each place.
function tiles(list,{kind=()=>0,beside=()=>0.0005,missing=()=>false}={}) {
  const asked=[],xy=(longitude,latitude)=>[Math.round((longitude+180)*1e5),Math.round((latitude+90)*1e5)];
  const near=anchors=>list.filter(c=>anchors.some(a=>a.longitude===c.coordinate.longitude));
  return {asked,archived:createArchivedSights({
    places:async({anchors,assess})=>{asked.push(anchors.length);const found=near(anchors);
      if(found.some(missing))throw Object.assign(new Error('junction_archive_unavailable'),{code:'provider_unavailable'});
      return {osm3s:{timestamp_osm_base:snapshot},elements:assess({elements:found.map(c=>element(c))})};},
    walks:async({anchors})=>near(anchors).map(c=>{const {longitude,latitude}=c.coordinate,y=latitude+beside(c);
      return {nodes:[[c.id*10,...xy(longitude-0.004,y)],[c.id*10+1,...xy(longitude+0.004,y)]],edges:[[0,1,570,kind(c),0,1,1]]};})
  })};
}
const locally=async(list,options,fetchImpl=async()=>assert.fail('unexpected request'),request=trip)=>{
  const {archived,asked}=tiles(list,options);
  return {asked,found:await createKnownHighlightSearch({userAgent:'Offline fixture',now:()=>now,load:async()=>list,archived,fetchImpl}).search(request)};
};
test('published map tiles confirm the known sights without the public map service',async()=>{
  const list=Array.from({length:9},(_,i)=>candidate(i+1,10.05+i/50,60-i));
  const {found,asked}=await locally(list);
  assert.deepEqual(names(found),names(list));
  assert.deepEqual(asked,[4,4,1]);
  assert.deepEqual(found[0].facts.at(-1),{code:'wikipedia_languages',value:60});
  // The same rules as before: a way close by, and none that is rated too hard.
  const strict=await locally(list,{beside:c=>c.id===2?0.002:0.0005,kind:c=>c.id===3?8:c.id===4?6:0},async()=>new Response('',{status:503}));
  assert.deepEqual(names(strict.found),names(list.filter(c=>![2,3].includes(c.id))));
});

test('places the tiles do not confirm are still looked up, and an outage keeps the confirmed ones',async()=>{
  const list=Array.from({length:9},(_,i)=>candidate(i+1,10.05+i/50,60-i)),asked=[];
  const missing=c=>c.id>4;
  const online=async(url,init)=>{
    const wanted=[...new URLSearchParams(init.body).get('data').matchAll(/node\((\d+)\)/g)].map(m=>Number(m[1]));asked.push(wanted);
    return Response.json(answer(...wanted.flatMap(id=>[element(list[id-1]),way()])));
  };
  assert.deepEqual(names((await locally(list,{missing},online)).found),names(list));
  assert.deepEqual(asked,[[5,6,7,8,9]]);
  assert.deepEqual(names((await locally(list,{missing},async()=>new Response('',{status:503}))).found),names(list.slice(0,4)));
  // Nothing locally: the answer or the failure of the map service counts as before.
  await assert.rejects(locally(list,{missing:()=>true},async()=>new Response('',{status:503})));
  assert.equal(createArchivedSights({places:undefined,walks:async()=>[]}),undefined);
});

test('without the map service the best-known names are looked up elsewhere, with the same identity',async()=>{
  const list=[candidate(1,10.1,50),candidate(2,10.2,40),candidate(3,10.25,30),candidate(4,10.3,20,{kind:'w'}),candidate(5,10.15,9)],asked=[];
  const resolved=(id,ele)=>({state:'resolved',place:{id:'osm:node:'+id,name:'Place '+id,facts:ele?[{code:'mapped_elevation',value:ele}]:[]}});
  const found=await createKnownHighlightSearch({userAgent:'Offline fixture',load:async()=>list}).named(trip,async input=>{
    asked.push(input.name);
    return {'Place 1':resolved(1,1100),'Place 2':resolved(2,3400),'Place 3':resolved(77,900),'Place 4':resolved(4)}[input.name];
  });
  assert.deepEqual([...asked].sort(),['Place 1','Place 2','Place 3','Place 4']);
  assert.deepEqual(names(found),['Place 1','Place 4']); // 2 is too high without a rated path, 3 another element
  assert.equal(knownLanguages(found[0]),50);
});

test('known sights lead the discovery, replace second records and never decide whether a category was answered',async()=>{
  const known=[mapped(1,10.1,50,30)],twin=mapped(2,10.1001,50,0,'peak','Hill 1'),other=mapped(3,10.2);
  assert.deepEqual(withKnownHighlights(known,[twin,other]).map(p=>p.id),['osm:node:1','osm:node:3']);
  assert.deepEqual(withKnownHighlights([],[twin]),[twin]);
  const calls=[];
  const source=createPlaceSources({userAgent:'Offline fixture',now:()=>now,fetchImpl:async(url,init)=>{
    const u=new URL(url);calls.push(u.hostname);
    if(u.hostname!=='overpass-api.de')return new Response('',{status:503});
    const query=new URLSearchParams(init.body).get('data');
    return query.includes('around:95')?new Response('',{status:503}):Response.json({...answer(),version:0.6});
  }});
  const search={anchor:point(10),radiusMeters:20000,kinds:['peak']};
  const without=await source.search(search,{}),requests=calls.length;
  assert.deepEqual(await source.search({...search,known:{from:point(10),to:point(10),reachMeters:41000,maximumSac:4}},{}),without);
  assert.ok(calls.length>=requests);
});

test('only an app that announces it gets up to six stops, two for each day',()=>{
  const days=(n,features)=>stopLimit(request({prompt:`${n} Tage wandern (mehrtägige Tour mit Übernachtung)`},features));
  assert.deepEqual([2,3,5].map(n=>days(n)),[4,6,6]);
  assert.equal(days(3,['hiking_providers']),3);
  assert.equal(days(3,null),3);
  assert.equal(stopLimit(request({prompt:'Eine Tagestour'})),3);
  assert.throws(()=>request({},['six_trip_stops','stop_free_loop']),/invalid_request/);
  assert.throws(()=>request({intent:{activityType:'biking',routeType:'pointToPoint',targetDistanceKm:null,difficulty:null}},['six_trip_stops']),/invalid_request/);
});

test('the reach follows days, difficulty, companions and stated limits, and only trips of several days look for known sights',()=>{
  const reach=extra=>{const r=request(extra);return tripReachMeters(r,hikingTrip(r));};
  const usual=reach({});
  assert.ok(usual>41000&&usual<42000);
  assert.ok(reach({understanding:{mustVisitPlaces:[],companions:['children'],wishes:[]}})<usual);
  assert.ok(reach({intent:{...request().intent,difficulty:'hard'}})>usual);
  assert.equal(reach({constraints:{...request().constraints,maximumDistanceKm:30}}),30000);
  assert.ok(reach({intent:{...request().intent,targetDistanceKm:100}})>usual);
  const search=tripDiscovery(request(),hikingTrip(request()));
  assert.equal(search.known.reachMeters,usual);
  assert.deepEqual([search.known.from,search.known.to],[point(10),point(10.35)]);
  const day=request({prompt:'Eine Tagestour'});
  assert.equal(tripDiscovery(day,hikingTrip(day))?.known,undefined);
});

// A famous summit 8 km beside the direct line, as the Brocken lies beside Ilsenburg to Thale.
const summit=mapped(1,10.08,50.075,36,'peak','Famous summit'),fall=mapped(2,10.16,50,8,'waterfall','Known fall'),cave=mapped(3,10.24,49.99,8,'cave','Known cave');
const hills=[mapped(11,10.09),mapped(12,10.18),mapped(13,10.27)];
const compare=(places,{r=request(),failed=[],required=[],attempted=[],maximumStops=stopLimit(r)}={})=>highlightSequences(r,places,new Set(failed),new Set(required),
  new Set(attempted.map(ids=>JSON.stringify(ids))),{reachMeters:tripReachMeters(r,hikingTrip(r)),days:3,maximumStops});
test('a famous sight beside the line beats nameless hills on it',()=>{
  const all=[...hills,cave,summit,fall];
  assert.deepEqual(compare(all)[0],[summit.id,fall.id,cave.id]);
  assert.deepEqual(compare([...all].reverse()),compare(all));
  assert.ok(compare(all).every(ids=>ids.length<=6));
  assert.ok(compare(all,{maximumStops:2}).every(ids=>ids.length<=2));
  // Reach, exclusions and earlier attempts still count.
  const short=request({constraints:{...request().constraints,maximumDistanceKm:27}});
  assert.ok(compare(all,{r:short}).every(ids=>!ids.includes(summit.id)));
  assert.ok(compare(all,{failed:[summit.id]}).every(ids=>!ids.includes(summit.id)));
  assert.notDeepEqual(compare(all,{attempted:[[summit.id,fall.id,cave.id]]})[0],[summit.id,fall.id,cave.id]);
  // Without any known place the earlier comparison decides.
  assert.deepEqual(compare(hills),highlightSequences(request({},null),hills,new Set(),new Set(),new Set()));
});

test('wishes and named places come before fame',()=>{
  const lake=mapped(5,10.2,50,0,'lake','Small lake');
  const wish=request({understanding:{mustVisitPlaces:['Hill 13'],companions:[],wishes:[],wishKinds:['lake'],requiredWishKinds:['lake']}});
  for(const ids of compare([...hills,summit,fall,cave,lake],{r:wish}))assert.ok(ids.includes(lake.id)&&ids.includes('osm:node:13'));
  assert.deepEqual(compare([summit,fall],{required:['osm:node:99']}),[]);
});

test('the model sees famous sights first in each part of the line, also beside it',()=>{
  const options=corridorOptions(request(),[...hills,summit,fall,cave],new Map());
  assert.equal(options.early[0],summit.id);
  assert.equal(options.middle[0],fall.id);
  assert.equal(options.late[0],cave.id);
});

test('a smoother way never replaces a famous stop',()=>{
  const places=new Map([...hills,summit].map(p=>[p.id,p])),r=request();
  const ids=competingStops({request:r,selected:[summit],coverage:{items:[]},places,required:new Set(),failed:new Set(),checked:new Set(places.keys()),attempted:new Set(),
    trip:{reachMeters:tripReachMeters(r,hikingTrip(r)),days:3,maximumStops:6}});
  assert.ok(!ids||ids.some(p=>(p.id??p)===summit.id));
});

const calledFor=ids=>({status:'requires_action',steps:[{type:'function_call',name:'route_itinerary',id:'route',arguments:{placeIds:ids,requiredPlaceIds:[]}}]});
const five=[summit,fall,cave,mapped(4,10.3,50,8,'waterfall','Last fall'),mapped(6,10.12,50.02,8,'rock','Known rock')];
async function plan(features) {
  const seen={};
  const result=await planDynamicResearch(request({},features),{planHikingTrips:true,search:async input=>{seen.search=input;return five;},
    interact:async history=>{
      seen.history=history.filter(e=>e.type==='user_input').map(e=>JSON.parse(e.content[0].text));
      const [first]=seen.history.find(x=>x.corridorOptions).corridorOptions.suggestedSequences;
      return calledFor(first);
    },
    route:async input=>{seen.routed=input.places.map(p=>p.id);return {accepted:true,statistics:{distanceMeters:60000},limitations:[]};},
    reviewPlan:async()=>({decision:'complete',summary:'Measured.',remainingWishes:[],evidenceIds:[]})});
  return {result,seen};
}
test('the planner routes the suggested trip with more than three stops only for a new app',async()=>{
  const {result,seen}=await plan(['hiking_providers','six_trip_stops']);
  assert.ok(seen.routed.length>3&&seen.routed.length<=6);
  assert.ok(seen.routed.includes(summit.id));
  assert.deepEqual(result.places.map(p=>p.id),seen.routed);
  assert.ok(seen.search.known.reachMeters>41000);
  // The model reads the discovered places, not the internal search terms.
  assert.equal(seen.history.find(x=>x.discovery).discovery.known,undefined);
  assert.match(seen.history[0].instruction,/at most six intermediate places/);
  assert.match(seen.history.find(x=>x.corridorOptions).corridorOptions.instruction,/wikipedia_languages/);
  // The comfortable trip comes first. The famous summit stays among the suggestions.
  const old=await plan(['hiking_providers']);
  assert.ok(old.seen.routed.length<=3);
  assert.ok(old.seen.history.find(x=>x.corridorOptions).corridorOptions.suggestedSequences.some(ids=>ids.includes(summit.id)));
  assert.match(old.seen.history[0].instruction,/at most three intermediate places/);
});

test('the tool, the router, the provider and the recheck share the same limit',async()=>{
  assert.equal(researchTools(3),RESEARCH_TOOLS);
  const tool=researchTools(6).find(t=>t.name==='route_itinerary');
  assert.match(tool.description,/up to six/);
  assert.equal(tool.parameters.properties.placeIds.maxItems,6);
  assert.equal(RESEARCH_TOOLS.find(t=>t.name==='route_itinerary').parameters.properties.placeIds.maxItems,3);
  const seven=Array.from({length:7},(_,i)=>mapped(20+i,10.04+i/25));let calls=0;
  const router=createDynamicItineraryRouter({provider:{route:async()=>{calls++;throw Object.assign(new Error('stop'),{code:'route_provider_unavailable'});}}});
  const send=(places,features)=>router({request:request({},features),places},{}).catch(()=>null);
  assert.equal((await send(seven)).reasonCode,'too_many_places');
  assert.equal((await send(seven.slice(0,4),['hiking_providers'])).reasonCode,'too_many_places');
  assert.equal(calls,0);
  await send(seven.slice(0,6));
  assert.equal(calls,1);
  let sent=0;
  const geoapify=hikingProviderFor({env:{DYNAMIC_HIKING_PROVIDER:'geoapify',GEOAPIFY_API_KEY:'synthetic-geo-fixture'},request:request(),provider:{},
    fetchImpl:async()=>{sent++;return new Response('',{status:503});}});
  const line=n=>({profile:'foot',locale:'de',points:Array.from({length:n},(_,i)=>point(10+i/25))});
  await assert.rejects(geoapify.route(line(9)),/invalid|Invalid|request/);
  assert.equal(sent,0);
  await assert.rejects(geoapify.route(line(8)));
  assert.equal(sent,1);
  const recheck=n=>validateConditionRecheck({schemaVersion:4,plannedStartAt:null,geometryJSON:JSON.stringify([[10,50],[10.1,50]]),
    routePlaces:seven.slice(0,n).map(p=>({name:p.name,coordinate:p.coordinate,source:{url:p.source.url}}))});
  assert.ok(recheck(6));
  assert.throws(()=>recheck(7),/invalid_request/);
});
