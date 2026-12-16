import test from 'node:test';
import {fileURLToPath} from 'node:url';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {execFileSync} from 'node:child_process';
import {buildPlaceSearch,buildNamedPlaceSearch,parsePlaces,parseNamedPlace,createDynamicPlaceSearch,createNamedPlaceResolver,
  placeNameKey,placeNameMatch,withinEdits,distanceToSegmentMeters,placeProminence,placeKindTags,PLACE_SEARCH_KINDS,PLACE_LIMITS} from '../src/dynamicResearch/places.js';
import {initialPlaceSearch} from '../src/dynamicResearch/selectionHints.js';
import {createWikidataNamedPlaceResolver} from '../src/dynamicResearch/wikidataPlaces.js';
import {planDynamicResearch,DYNAMIC_LIMITS} from '../src/dynamicResearch/planner.js';
import {validateDynamicRequest} from '../src/dynamicResearch/contract.js';
import {RESEARCH_TOOLS} from '../src/dynamicResearch/gemini.js';

// Records as mapped in the self-hosted OSM copy (snapshot 2026-11-04), tags
// reduced to the kept allow-list. Town anchors are approximate test inputs.
const now=Date.parse('2026-11-07T10:00:00Z'),osm3s={timestamp_osm_base:'2026-11-04T21:21:03Z'};
const node=(id,version,timestamp,lat,lon,tags)=>({type:'node',id,version,timestamp,lat,lon,tags});
const way=(id,version,timestamp,lat,lon,tags)=>({type:'way',id,version,timestamp,center:{lat,lon},tags});
const harz={
 brocken:node(26862634,55,'2026-01-10T13:13:15Z',51.7991251,10.6156365,{name:'Brocken',image:'https://upload.wikimedia.org/wikipedia/commons/f/f2/Brocken_vom_Torfhaus.jpg','name:de':'Brocken',natural:'peak',wikidata:'Q155721'}),
 ilsefaelle:node(1250209992,3,'2026-10-30T17:54:05Z',51.8312616,10.6376672,{name:'Ilsefälle',tourism:'attraction',waterway:'waterfall',wikidata:'Q33155101'}),
 ilsesteinPeak:node(2837845783,7,'2022-08-23T10:15:29Z',51.8468317,10.6618539,{name:'Ilsestein',image:'https://upload.wikimedia.org/wikipedia/commons/9/94/Ilsenstein.jpg',natural:'peak',wikidata:'Q1659244'}),
 ilsesteinBareRock:way(530861268,2,'2018-01-27T15:12:04Z',51.8468279,10.6613797,{name:'Ilsestein',natural:'bare_rock'}),
 ilsesteinRock:node(283526600,13,'2026-09-22T15:39:36Z',51.8468853,10.6612964,{name:'Ilsestein',natural:'rock',tourism:'attraction',historic:'memorial'}),
 ilsesteinView:node(5927169123,3,'2019-10-12T12:16:30Z',51.8468731,10.6614154,{name:'Ilsestein',tourism:'viewpoint'}),
 ilsesteinCliff:way(503232537,3,'2020-02-01T14:21:28Z',51.8468072,10.6612956,{name:'Ilsestein',natural:'cliff'}),
 bismarckRock:node(3009825178,4,'2025-03-01T10:08:50Z',51.8154798,10.6039575,{name:'Bismarckklippe',natural:'rock',wikidata:'Q31552292'}),
 bismarckView:node(5454275801,4,'2025-02-12T21:52:16Z',51.8154748,10.6039020,{name:'Bismarckklippe',tourism:'viewpoint'}),
 ilsenburgBlick:node(7394285644,3,'2022-10-29T17:36:13Z',51.8426189,10.6591836,{name:'Ilsenburg-Blick',tourism:'viewpoint'}),
 brockenblickNorth:node(706551207,4,'2022-12-11T09:54:30Z',51.8766759,10.6144978,{name:'Brockenblick',tourism:'viewpoint'}),
 sichtAufBrocken:node(3493399857,2,'2015-09-05T15:44:52Z',51.8434572,10.5716670,{name:'Sicht auf Brocken',tourism:'viewpoint'}),
 brockenkinderKnown:node(2824826780,3,'2015-06-26T14:30:03Z',51.79065,10.6496694,{name:'Brockenkinder',image:'https://upload.wikimedia.org/wikipedia/commons/3/3f/Brockenkinder.jpg',natural:'peak',wikidata:'Q2144040'}),
 brockenkinder:node(947968138,16,'2025-06-20T10:37:10Z',51.7909608,10.6485492,{name:'Brockenkinder',natural:'peak'}),
};
const thale={
 hexentanzplatzView:node(282668243,7,'2024-09-08T14:09:57Z',51.7332975,11.0244493,{name:'Hexentanzplatz',tourism:'viewpoint',wikidata:'Q896729'}),
 hexentanzplatzPeak:node(2838508671,1,'2014-05-05T20:25:12Z',51.7310278,11.026375,{name:'Hexentanzplatz',image:'https://upload.wikimedia.org/wikipedia/commons/b/b8/Blick_zum_Hexentanzplatz.jpg',natural:'peak',wikidata:'Q896729'}),
 prinzensicht:node(631766293,6,'2024-09-08T13:27:18Z',51.7344879,11.0065723,{name:'Prinzensicht',tourism:'viewpoint',wikidata:'Q2110692'}),
 wilhelmsblickKnown:node(5734671195,4,'2024-04-19T20:37:00Z',51.7231461,10.9660937,{name:'Wilhelmsblick',tourism:'viewpoint',wikidata:'Q2043150'}),
 wilhelmsblickEast:node(1332308089,4,'2020-10-21T19:17:36Z',51.7372836,11.0338184,{name:'Wilhelmsblick',tourism:'viewpoint'}),
 weisserHirsch:node(313990756,10,'2025-09-21T09:43:14Z',51.7169437,10.9779383,{name:'Weißer Hirsch',tourism:'viewpoint'}),
 rosstrappe:node(4428816611,5,'2025-05-17T08:31:08Z',51.7351876,11.0181775,{name:'Rosstrappe',tourism:'attraction',wikidata:'Q2171383'}),
 rosstrappeCliffElsewhere:node(365537632,5,'2018-05-26T22:02:53Z',51.6999487,10.5101581,{name:'Roßtrappe',natural:'cliff',wikidata:'Q54257915'}),
 steinkoepfeSouth:node(2838510635,2,'2018-07-31T19:10:42Z',51.7114167,11.0362222,{name:'Steinköpfe',natural:'peak',wikidata:'Q31306160'}),
 steinkoepfeWest:node(2838510636,2,'2020-07-23T15:20:56Z',51.7415,10.9905833,{name:'Steinköpfe',natural:'peak',wikidata:'Q31306148'}),
};
const heide={
 wilsederView:node(742231390,6,'2017-09-06T20:35:25Z',53.1678028,9.9390268,{name:'Wilseder Berg',image:'https://commons.wikimedia.org/wiki/File:Wilseder_Berg_006.jpg?uselang=de',tourism:'viewpoint',wikidata:'Q2582532'}),
 wilsederPeak:node(1799968979,8,'2025-05-10T12:01:10Z',53.1676186,9.9397859,{name:'Wilseder Berg',image:'https://commons.wikimedia.org/wiki/File:Wilseder_Berg_006.jpg?uselang=de',natural:'peak',tourism:'attraction',wikidata:'Q2582532'}),
};
const ilsenburg={latitude:51.8667,longitude:10.6833},brockenSummit={latitude:51.7991251,longitude:10.6156365};
const thaleTown={latitude:51.7497,longitude:11.0426},treseburg={latitude:51.7163,longitude:10.9711},undeloh={latitude:53.1950,longitude:9.9750};
const payload=elements=>({version:0.6,osm3s,elements:structuredClone(elements)});
const named=(anchor,name,radiusMeters=8000)=>({anchor,name,radiusMeters});
const ilsenburgToBrocken={anchor:ilsenburg,end:brockenSummit,intent:{activityType:'hiking',routeType:'pointToPoint',targetDistanceKm:null,difficulty:null},
 constraints:{maximumDistanceKm:null},preferences:{desiredFeatures:['Views','Water']}};

test('old app labels, raw values and understanding wish kinds start the category search',()=>{
 const loop={anchor:ilsenburg,end:null,intent:{activityType:'hiking',routeType:'loop',targetDistanceKm:12,difficulty:null},constraints:{maximumDistanceKm:null}};
 // Problem 1: older apps send display labels; newer ones raw values.
 assert.deepEqual(initialPlaceSearch({...loop,preferences:{desiredFeatures:['Views']}}),{radiusMeters:6000,kinds:['viewpoint']});
 assert.deepEqual(initialPlaceSearch({...loop,preferences:{desiredFeatures:['viewpoint','water']}}).kinds,['lake','viewpoint','waterfall']);
 assert.deepEqual(initialPlaceSearch({...loop,preferences:{desiredFeatures:['Water','Quiet route','Forest','Sunset']}}).kinds,['lake','waterfall']);
 for(const desiredFeatures of [['Forest','Quiet route','Sunset'],['quiet','forest'],[]])assert.equal(initialPlaceSearch({...loop,preferences:{desiredFeatures}}),null);
 // Wish kinds from the understanding step, also without any feature chip.
 assert.deepEqual(initialPlaceSearch({...loop,understanding:{wishKinds:['waterfall','castle','spring']}}).kinds,['castle','spring','waterfall']);
 // Overnight kinds belong to the route-stays search; a hut wish still finds huts.
 assert.deepEqual(initialPlaceSearch({...loop,understanding:{wishKinds:['campsite','alpine_hut']}}).kinds,['hut']);
 // Explicit wishes outrank chips when more than six kinds are wanted.
 const many=initialPlaceSearch({...loop,understanding:{wishKinds:['castle','cave','gorge','rock','food','swimming']},preferences:{desiredFeatures:['Views','Water']}});
 assert.deepEqual(many.kinds,['castle','cave','food','gorge','rock','swimming']);
 // Malformed input never invents kinds.
 for(const wishKinds of [['Castle"];out;'],[42],'castle'])assert.equal(initialPlaceSearch({...loop,understanding:{wishKinds}}),null);
 assert.equal(initialPlaceSearch({...loop,preferences:{desiredFeatures:'Views'}}),null);
});

test('without a length a loop searches the activity default and one-way routes search their corridor',()=>{
 const loop={anchor:ilsenburg,end:null,intent:{activityType:'biking',routeType:'loop',targetDistanceKm:null,difficulty:null},constraints:{maximumDistanceKm:null},preferences:{desiredFeatures:['Views']}};
 assert.equal(initialPlaceSearch(loop).radiusMeters,12500);
 assert.equal(initialPlaceSearch({...loop,constraints:{maximumDistanceKm:8}}).radiusMeters,4000);
 // Problem 2: Ilsenburg -> Brocken, 8.8 km apart, assumes a 1.4x trail detour.
 const corridor=initialPlaceSearch(ilsenburgToBrocken);
 assert.deepEqual(corridor.corridor,{from:ilsenburg,to:brockenSummit,widthMeters:4329});
 assert.equal(corridor.radiusMeters,8748);
 assert.ok(Math.abs(corridor.anchor.latitude-51.83291255)<1e-9&&Math.abs(corridor.anchor.longitude-10.64946825)<1e-9);
 buildPlaceSearch(corridor);
 // A stated length widens or narrows the band; it never exceeds 5 km or the 20 km source radius.
 assert.equal(initialPlaceSearch({...ilsenburgToBrocken,intent:{...ilsenburgToBrocken.intent,targetDistanceKm:9}}).corridor.widthMeters,1414);
 assert.equal(initialPlaceSearch({...ilsenburgToBrocken,intent:{...ilsenburgToBrocken.intent,targetDistanceKm:5}}).corridor.widthMeters,4329);
 assert.equal(initialPlaceSearch({...ilsenburgToBrocken,intent:{...ilsenburgToBrocken.intent,targetDistanceKm:30}}).corridor.widthMeters,5000);
 const far=initialPlaceSearch({...ilsenburgToBrocken,end:{latitude:51.2,longitude:10.6}});
 assert.equal(far.radiusMeters,PLACE_LIMITS.maximumRadiusMeters);buildPlaceSearch(far);
 // Start and end at the same spot is a loop around the start.
 assert.deepEqual(initialPlaceSearch({...ilsenburgToBrocken,end:{latitude:51.8668,longitude:10.6834}}),{radiusMeters:5000,kinds:['lake','viewpoint','waterfall']});
});

test('the Ilsenburg -> Brocken corridor keeps the Ilse valley highlights and drops viewpoints 5 km aside',()=>{
 const request=initialPlaceSearch(ilsenburgToBrocken);
 const places=parsePlaces(payload(Object.values(harz)),request,now);
 const names=places.map(p=>p.name);
 for(const name of ['Ilsefälle','Ilsestein','Bismarckklippe','Ilsenburg-Blick'])assert.ok(names.includes(name),name);
 for(const name of ['Brockenblick','Sicht auf Brocken'])assert.ok(!names.includes(name),name);
 // Better-known first: the Wikidata-linked waterfall leads the obscure viewpoints.
 assert.equal(places[0].name,'Ilsefälle');assert.equal(places[0].category,'waterfall');
 assert.equal(Math.round(distanceToSegmentMeters(places[0].coordinate,ilsenburg,brockenSummit)),593);
});

test('known places outrank closer obscure ones before the per-kind limit cuts',()=>{
 const request={anchor:thaleTown,radiusMeters:8000,kinds:['viewpoint'],corridor:{from:thaleTown,to:treseburg,widthMeters:3000}};
 const order=parsePlaces(payload(Object.values(thale)),request,now).map(p=>p.name);
 // Linked viewpoints first, each tier nearest the Thale -> Treseburg line first.
 assert.deepEqual(order,['Prinzensicht','Hexentanzplatz','Wilhelmsblick','Weißer Hirsch','Wilhelmsblick']);
 assert.equal(parsePlaces(payload(Object.values(thale)),request,now)[2].id,'osm:node:5734671195');
 assert.equal(placeProminence(thale.hexentanzplatzView.tags),5);assert.equal(placeProminence(thale.weisserHirsch.tags),1);
 // Six kinds leave 13 per kind: twenty obscure viewpoints at the start cannot hide one known far away.
 const crowd=Array.from({length:20},(_,i)=>node(9000+i,1,'2024-01-01T00:00:00Z',51.7497+i*0.0001,11.0426,{name:`Bank ${i}`,tourism:'viewpoint'}));
 const six={anchor:thaleTown,radiusMeters:8000,kinds:['viewpoint','peak','waterfall','lake','castle','cave']};
 const kept=parsePlaces(payload([...crowd,thale.wilhelmsblickKnown]),six,now);
 assert.equal(kept.length,13);assert.equal(kept[0].id,'osm:node:5734671195');
 assert.deepEqual(kept.slice(1).map(p=>p.name),Array.from({length:12},(_,i)=>`Bank ${i}`));
});

test('new highlight kinds map to fixed OSM tags in queries and parsing',()=>{
 assert.deepEqual(PLACE_SEARCH_KINDS,['viewpoint','peak','waterfall','lake','hut','landmark','castle','cave','gorge','rock','food','swimming','spring']);
 const query=buildPlaceSearch({anchor:thaleTown,radiusMeters:5000,kinds:['castle']});
 for(const part of ['["historic"="castle"]["name"][~"^(wikidata|wikipedia)$"~"."]','["historic"="ruins"]["name"][!"wikidata"][!"wikipedia"]','out meta center 40;','out meta center 80;'])
  assert.ok(query.includes(part),part);
 const request={anchor:ilsenburg,radiusMeters:8000,kinds:['rock','food','spring','castle']};
 const elements=[harz.bismarckRock,harz.ilsesteinCliff,
  node(4377867834,8,'2026-08-20T16:31:30Z',51.8492107,10.6622382,{name:'Waldhotel Am Ilsestein',amenity:'restaurant'}),
  node(835403905,9,'2022-08-23T15:32:10Z',51.8500728,10.6658897,{name:'Prinzess-Ilse-Quelle',natural:'spring',wikidata:'Q2110703'}),
  way(188587125,5,'2024-09-07T17:06:25Z',51.8600505,10.678682,{name:'Schloss Ilsenburg',access:'permissive',historic:'castle',wikidata:'Q137882'}),
  node(1,1,'2024-01-01T00:00:00Z',51.86,10.68,{name:'Unrelated hotel',tourism:'hotel'})];
 const byName=Object.fromEntries(parsePlaces(payload(elements),request,now).map(p=>[p.name,p.category]));
 assert.deepEqual(byName,{'Bismarckklippe':'rock','Ilsestein':'rock','Waldhotel Am Ilsestein':'food','Prinzess-Ilse-Quelle':'spring','Schloss Ilsenburg':'castle'});
 assert.throws(()=>buildPlaceSearch({...request,kinds:['restaurant']}));
 assert.throws(()=>buildPlaceSearch({...request,corridor:{from:ilsenburg,to:brockenSummit,widthMeters:100}}));
 assert.throws(()=>buildPlaceSearch({...request,corridor:{from:ilsenburg,to:{latitude:'0);out;',longitude:0},widthMeters:1000}}));
});

test('the planner and the model tool accept the new kinds',()=>{
 const tool=RESEARCH_TOOLS.find(t=>t.name==='search_places');
 assert.deepEqual(tool.parameters.properties.kinds.items.enum,PLACE_SEARCH_KINDS);
});

test('spelling-tolerant name keys match the SQL mirror (checked against Postgres 17 on 2026-11-07)',()=>{
 const sql={'Ilsefälle':['ilsefall','ilsefall'],'Ilse-Wasserfall':['ilsefall','ilsefall'],'Der Brocken':['brocken','brocken'],
  'Roßtrappe':['rosstrappe','rosstrappe'],'Rosstrappe':['rosstrappe','rosstrappe'],'Wilseder Berg':['wilsederberg','wilsederberg'],
  'Radau-Wasserfall':['radaufall','radaufall'],'Burg Ilsestein':['burgilsestein','burgilsestein'],'Café Zur Klippe':['cafezurklippe','cafezurklippe'],
  'São Tomé Falls':['saotomefall','saotomefall'],'Ünterföhring':['uenterfoehring','unterfohring'],'Bismarck–Klippe':['bismarckklippe','bismarckklippe'],
  'HWN 006 - Obere Ilsefälle (Bremer Hütte)':['hwn006obereilsefaellebremerhuette','hwn006obereilsefallebremerhutte'],'富士山':['富士山','富士山']};
 for(const [name,[transliterated,plain]] of Object.entries(sql))assert.deepEqual([placeNameKey(name,true),placeNameKey(name,false)],[transliterated,plain],name);
 assert.deepEqual([withinEdits('ilsestein','ilsenstein',1),withinEdits('ilsestein','ilsenstien',1),withinEdits('bismarckklippe','bismarkklipe',2),withinEdits('','ab',1),withinEdits('abc','',3)],[true,false,true,false,true]);
 assert.equal(distanceToSegmentMeters({latitude:51.8312616,longitude:10.6376672},ilsenburg,brockenSummit),592.965910556195);
 const tags={name:'Ilsefälle'};
 assert.equal(placeNameMatch('Ilsefälle',tags),'exact');
 for(const name of ['ilsefälle','Ilsefaelle','Ilsefalle','Ilse-Fälle','Ilsefall','Ilse Wasserfall','Ilse Falls'])assert.equal(placeNameMatch(name,tags),'spelling',name);
 assert.equal(placeNameMatch('Ilsefäle',{name:'Ilsestein'}),null);
 assert.equal(placeNameMatch('Ilsenstein',{name:'Ilsestein'}),'typo');
 // Short names must match exactly or by spelling; a different word is no typo.
 assert.equal(placeNameMatch('Ilsa',{name:'Ilse'}),null);
 assert.equal(placeNameMatch('Brockenblick',{name:'Brocken'}),null);
 assert.equal(placeNameMatch('Wernigerode',{name:'Wernigeröder Bank'}),null);
});

test('Wilseder Berg: two same-name nodes 55 m apart with one Wikidata identity resolve as one place',()=>{
 const result=parseNamedPlace(payload([heide.wilsederView,heide.wilsederPeak]),named(undeloh,'Wilseder Berg'),now);
 assert.equal(result.state,'resolved');
 assert.equal(result.place.id,'osm:node:742231390');assert.equal(result.place.category,'viewpoint');
 assert.deepEqual(result.place.aliasIds,['osm:node:1799968979']);
 assert.equal(result.place.nameMatch,undefined);
 assert.match(result.place.limitations.at(-1),/2 mapped records with this name within 55 m are treated as one place/);
});

test('Ilsestein mapped five times and Bismarckklippe twice resolve to their best-known record',()=>{
 const ilsestein=[harz.ilsesteinBareRock,harz.ilsesteinRock,harz.ilsesteinView,harz.ilsesteinCliff,harz.ilsesteinPeak];
 const exact=parseNamedPlace(payload(ilsestein),named(ilsenburg,'Ilsestein'),now);
 assert.equal(exact.state,'resolved');assert.equal(exact.place.id,'osm:node:2837845783');assert.equal(exact.place.category,'peak');
 assert.equal(exact.place.aliasIds.length,4);
 // A small typo finds the same place and says so.
 const typo=parseNamedPlace(payload(ilsestein),named(ilsenburg,'Ilsenstein'),now);
 assert.equal(typo.place.id,'osm:node:2837845783');assert.deepEqual(typo.place.nameMatch,{requestedName:'Ilsenstein',kind:'typo'});
 assert.equal(typo.place.name,'Ilsestein');assert.match(typo.place.limitations.join(' '),/requested spelling "Ilsenstein"; the mapped name is "Ilsestein"/);
 const bismarck=parseNamedPlace(payload([harz.bismarckView,harz.bismarckRock]),named(ilsenburg,'Bismarck-Klippe',12000),now);
 assert.equal(bismarck.place.id,'osm:node:3009825178');assert.equal(bismarck.place.category,'rock');assert.equal(bismarck.place.nameMatch.kind,'spelling');
 // Brockenkinder: two peak nodes 85 m apart, only one linked to Wikidata.
 const kinder=parseNamedPlace(payload([harz.brockenkinder,harz.brockenkinderKnown]),named(ilsenburg,'Brockenkinder',12000),now);
 assert.equal(kinder.place.id,'osm:node:2824826780');
});

test('Roßtrappe finds the mapped Rosstrappe; distinct same-name places stay ambiguous',()=>{
 const rosstrappe=parseNamedPlace(payload([thale.rosstrappe]),named(thaleTown,'Roßtrappe'),now);
 assert.equal(rosstrappe.state,'resolved');assert.equal(rosstrappe.place.name,'Rosstrappe');assert.equal(rosstrappe.place.wikidataId,'Q2171383');
 assert.deepEqual(rosstrappe.place.nameMatch,{requestedName:'Roßtrappe',kind:'spelling'});
 // A spelling variant 36 km away lies outside the search circle; inside it, it is a second place.
 assert.equal(parseNamedPlace(payload([thale.rosstrappe,thale.rosstrappeCliffElsewhere]),named(thaleTown,'Rosstrappe',20000),now).place.id,'osm:node:4428816611');
 const wide={anchor:{latitude:51.72,longitude:10.76},name:'Rosstrappe',radiusMeters:20000};
 assert.equal(parseNamedPlace(payload([thale.rosstrappe,thale.rosstrappeCliffElsewhere]),wide,now).state,'ambiguous');
 // Two Wilhelmsblick viewpoints 4.7 km apart, two Steinköpfe peaks with different Wikidata identities.
 assert.equal(parseNamedPlace(payload([thale.wilhelmsblickKnown,thale.wilhelmsblickEast]),named(thaleTown,'Wilhelmsblick'),now).state,'ambiguous');
 assert.equal(parseNamedPlace(payload([thale.steinkoepfeSouth,thale.steinkoepfeWest]),named(thaleTown,'Steinköpfe'),now).state,'ambiguous');
 // Hexentanzplatz: viewpoint and peak 290 m apart, one Wikidata identity.
 const hexen=parseNamedPlace(payload([thale.hexentanzplatzPeak,thale.hexentanzplatzView]),named(thaleTown,'Hexentanzplatz'),now);
 assert.equal(hexen.state,'resolved');assert.equal(hexen.place.id,'osm:node:2838508671');
 // Different Wikidata identities are never merged, however close.
 const twin={...structuredClone(thale.hexentanzplatzView),id:99,tags:{name:'Hexentanzplatz',tourism:'viewpoint',wikidata:'Q1'}};
 assert.equal(parseNamedPlace(payload([thale.hexentanzplatzView,twin]),named(thaleTown,'Hexentanzplatz'),now).state,'ambiguous');
 // Exact and spelling matches outrank typos; a full answer may hide more identities.
 const exactWins=parseNamedPlace(payload([harz.ilsesteinPeak,{...structuredClone(harz.ilsenburgBlick),tags:{name:'Ilsesteln',tourism:'viewpoint'}}]),named(ilsenburg,'Ilsestein'),now);
 assert.equal(exactWins.place.id,'osm:node:2837845783');
 const full=Array.from({length:PLACE_LIMITS.maximumNamedPlaces},(_,i)=>({...structuredClone(harz.ilsesteinView),id:100+i}));
 assert.equal(parseNamedPlace(payload(full),named(ilsenburg,'Ilsestein'),now).state,'ambiguous');
});

test('self-hosted requests send the corridor and ask for spelling-tolerant names',async()=>{
 const source={url:'https://fixture.supabase.co/',key:'sb_publishable_fixture_key_0000'},bodies=[];
 const fetchImpl=async(url,init)=>{bodies.push({url:String(url),body:JSON.parse(init.body)});
  return Response.json(payload(String(url).endsWith('osm_place_resolve')?[thale.rosstrappe]:Object.values(harz)));};
 const search=createDynamicPlaceSearch({fetchImpl,userAgent:'Fixture/1.0',now:()=>now,selfHosted:source});
 const corridor=initialPlaceSearch(ilsenburgToBrocken);
 const found=await search(corridor);
 assert.deepEqual(Object.keys(bodies[0].body).sort(),['corridor_meters','east','kinds','line_from_lat','line_from_lon','line_to_lat','line_to_lon','north','per_kind','south','west']);
 assert.deepEqual([bodies[0].body.line_from_lat,bodies[0].body.line_to_lon,bodies[0].body.corridor_meters],[51.8667,10.6156365,4329]);
 assert.ok(!found.some(p=>p.name==='Brockenblick'));
 const resolve=createNamedPlaceResolver({fetchImpl,userAgent:'Fixture/1.0',now:()=>now,selfHosted:source});
 const resolved=await resolve(named(thaleTown,'Roßtrappe'));
 assert.equal(bodies[1].body.fuzzy,true);assert.equal(bodies[1].body.place_name,'Roßtrappe');assert.equal(resolved.place.name,'Rosstrappe');
 // Overpass gets the exact name and its German transliteration as literals only.
 const query=buildNamedPlaceSearch(named(thaleTown,'Roßtrappe'));
 assert.ok(query.includes('["name"="Roßtrappe"]')&&query.includes('["name"="Rosstrappe"]')&&query.endsWith('out meta center 12;'));
});

test('Wikidata accepts a spelling variant of a grounded name, never another label',async()=>{
 const claim=value=>({rank:'normal',mainsnak:{snaktype:'value',datavalue:{value}}});
 const entity=label=>({id:'Q2171383',type:'item',lastrevid:5,modified:'2026-01-01T00:00:00Z',labels:{de:{language:'de',value:label}},aliases:{},
  claims:{P625:[claim({latitude:51.7351876,longitude:11.0181775,precision:0.0001,globe:'http://www.wikidata.org/entity/Q2'})]}});
 const text='Die Roßtrappe ist ein Felsen über dem Bodetal.';
 const web={provider:'google_grounding',retrievedAt:new Date().toISOString(),observedSearchQueries:1,blocks:[{text,citations:[{url:'https://park.example.org/read',title:'Synthetic cited page',startIndex:0,endIndex:text.length}]}],retrievedSourceURLs:['https://park.example.org/read'],searchSuggestions:[]};
 const resolver=label=>createWikidataNamedPlaceResolver({fetchImpl:async url=>Response.json(new URL(url).searchParams.get('action')==='wbsearchentities'?{search:[{id:'Q2171383'}]}:{entities:{Q2171383:entity(label)}})});
 const request={anchor:thaleTown,name:'Roßtrappe',radiusMeters:8000,language:'de'};
 assert.equal((await resolver('Rosstrappe').resolve(request,{webResearch:web})).state,'resolved');
 assert.equal((await resolver('Roßtrappenberg').resolve(request,{webResearch:web})).state,'no_match_in_region');
});

test('a one-way plan searches the corridor once and lets the model ask for castles',async()=>{
 const request=validateDynamicRequest({schemaVersion:3,parserSource:'remoteAI',prompt:'Von Ilsenburg auf den Brocken, mit Wasserfall.',anchor:ilsenburg,end:brockenSummit,
  intent:{activityType:'hiking',routeType:'pointToPoint',targetDistanceKm:null,difficulty:null},
  constraints:{maximumDistanceKm:null,maximumDurationMinutes:null,maximumElevationGainMeters:null,hardAvoidances:[]},
  preferences:{desiredFeatures:['Water'],avoidFeatures:[],targetDurationMinutes:null,distanceOrigin:'prompt',preferenceOrigin:'prompt'}});
 const searches=[];let turn=0;
 const result=await planDynamicResearch(request,{
  search:async args=>{searches.push(structuredClone(args));return parsePlaces(payload(Object.values(harz)),args,now);},
  interact:async()=>++turn===1?{steps:[{type:'function_call',id:'castle',name:'search_places',arguments:{radiusMeters:5000,kinds:['castle']}}]}
   :{steps:[{type:'function_call',id:'r',name:'route_itinerary',arguments:{placeIds:['osm:node:1250209992']}}]},
  route:async()=>({accepted:true,statistics:{distanceMeters:12700}})},{limits:{...DYNAMIC_LIMITS,searches:2}});
 assert.equal(searches.length,2);
 assert.deepEqual(searches[0].kinds,['lake','waterfall']);assert.equal(searches[0].corridor.widthMeters,4329);
 assert.notDeepEqual(searches[0].anchor,ilsenburg);
 assert.deepEqual(searches[1],{anchor:ilsenburg,radiusMeters:5000,kinds:['castle']});
 assert.deepEqual(result.places.map(p=>p.name),['Ilsefälle']);
});

test('extract pipeline and SQL allow-list use the same kinds as places.js',()=>{
 const transform=fileURLToPath(new URL('../../scripts/osm-places/transform.py',import.meta.url));
 let kinds;
 try {
  kinds=JSON.parse(execFileSync('python3',['-I','-c','import ast,json,sys;src=open(sys.argv[1]).read();tree=ast.parse(src);'+
   'node=[n for n in tree.body if isinstance(n,ast.Assign) and n.targets[0].id=="KINDS"][0];print(json.dumps(ast.literal_eval(node.value)))',transform],{encoding:'utf8'}));
 } catch(error){if(error.code==='ENOENT')return;throw error;}
 const all=[...PLACE_SEARCH_KINDS,'alpine_hut','wilderness_hut','campsite','emergency_shelter'];
 assert.deepEqual(Object.keys(kinds),all);
 for(const kind of all)assert.deepEqual(kinds[kind],placeKindTags(kind),kind);
 const sql=readFileSync(new URL('../../supabase/migrations/20261107120000_osm_places_ranking_v2.sql',import.meta.url),'utf8');
 const allowed=sql.match(/allowed constant text\[\] := array\[([^\]]+)\]/)[1].match(/'([a-z_]+)'/g).map(x=>x.slice(1,-1));
 assert.deepEqual(allowed,all);
 const extract=readFileSync(new URL('../../scripts/osm-places/extract.sh',import.meta.url),'utf8');
 for(const filter of ['nwr/natural','nwr/historic','nwr/amenity=shelter,restaurant,cafe,biergarten','bathing_place,swimming_area'])assert.ok(extract.includes(filter),filter);
});

test('transform.py assigns the new kinds, keeps bathing places and the Wikipedia link',()=>{
 const transform=fileURLToPath(new URL('../../scripts/osm-places/transform.py',import.meta.url));
 const feature=(id,tags,coordinates=[10.6612964,51.8468853])=>JSON.stringify({type:'Feature',geometry:{type:'Point',coordinates},
  properties:{'@type':'node','@id':id,'@version':1,'@timestamp':'2026-01-01T00:00:00Z',...tags}});
 const input=[feature(1,{name:'Ilsestein',natural:'rock',tourism:'attraction',historic:'memorial',wikipedia:'de:Ilsestein'}),
  feature(2,{name:'Burgruine Fixture',historic:'ruins'}),feature(3,{name:'Badestelle Fixture',leisure:'bathing_place'}),
  feature(4,{name:'Fixture Gasthaus',amenity:'restaurant',cuisine:'german'}),feature(5,{name:'Fixture Hotel',tourism:'hotel'})].join('\n');
 let rows;
 try{rows=execFileSync('python3',['-I',transform],{input,encoding:'utf8'}).trim().split('\n');}
 catch(error){if(error.code==='ENOENT')return;throw error;}
 // CSV columns: type,id,version,timestamp,lat,lon,kinds,names,tags (kinds as a quoted Postgres array).
 const parsed=rows.map(line=>line.match(/^node,(\d+),[^,]*,[^,]*,[^,]*,[^,]*,"\{""([a-z_]+)""\}"/)).map(m=>[Number(m[1]),m[2]]);
 assert.deepEqual(parsed,[[1,'rock'],[2,'castle'],[3,'swimming'],[4,'food']]);
 assert.ok(rows[0].includes('""wikipedia"": ""de:Ilsestein""'));assert.ok(!rows[3].includes('cuisine'));
});

test('before the database migration a rejected call is retried once in the previous RPC form',async()=>{
 const source={url:'https://fixture.supabase.co/',key:'sb_publishable_fixture_key_0000'};
 // Previous RPCs: 6 search / 5 resolve parameters, ten kinds, exact names, at most 6 records.
 const previousRpc=elements=>{const calls=[];return {calls,fetchImpl:async(url,init)=>{
  const body=JSON.parse(init.body);calls.push(body);
  const legacy=String(url).endsWith('osm_place_resolve')?Object.keys(body).length===5:Object.keys(body).length===6&&body.kinds.every(k=>!['castle','cave','gorge','rock','food','swimming','spring'].includes(k));
  if(!legacy)return Response.json({code:'PGRST202',message:'Could not find the function'},{status:404});
  return Response.json(payload(String(url).endsWith('osm_place_resolve')?elements.filter(e=>Object.values(e.tags).includes(body.place_name)):elements));}};};
 const corridorSearch=previousRpc(Object.values(harz));
 const found=await createDynamicPlaceSearch({...corridorSearch,userAgent:'Fixture/1.0',now:()=>now,selfHosted:source})(initialPlaceSearch(ilsenburgToBrocken));
 assert.equal(corridorSearch.calls.length,2);assert.equal(corridorSearch.calls[1].corridor_meters,undefined);
 assert.equal(found[0].name,'Ilsefälle');assert.ok(!found.some(p=>p.name==='Brockenblick'));
 const resolver=previousRpc([heide.wilsederView,heide.wilsederPeak]);
 const wilseder=await createNamedPlaceResolver({...resolver,userAgent:'Fixture/1.0',now:()=>now,selfHosted:source})(named(undeloh,'Wilseder Berg'));
 assert.deepEqual(resolver.calls.map(c=>c.fuzzy),[true,undefined]);assert.equal(wilseder.state,'resolved');
 // The previous resolve RPC stops at 6 records, so 6 may hide another identity.
 const six=previousRpc(Array.from({length:6},(_,i)=>({...structuredClone(harz.ilsesteinView),id:100+i})));
 assert.equal((await createNamedPlaceResolver({...six,userAgent:'Fixture/1.0',now:()=>now,selfHosted:source})(named(ilsenburg,'Ilsestein'))).state,'ambiguous');
 // New kinds cannot be asked in the previous form: the rejection stands.
 const castles=previousRpc([]);
 await assert.rejects(createDynamicPlaceSearch({...castles,userAgent:'Fixture/1.0',now:()=>now,selfHosted:source})({anchor:ilsenburg,radiusMeters:5000,kinds:['castle']}),{code:'provider_rejected'});
 assert.equal(castles.calls.length,1);
});
