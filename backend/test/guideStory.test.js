import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {buildGuideFacts,deterministicGuideSections,verifyGuideNarration,routeGuide,guideSummary,narrationInput} from '../src/dynamicResearch/guideStory.js';
import {applySurroundings} from '../src/dynamicResearch/hikingQuality.js';
import {computeWishCoverage} from '../src/dynamicResearch/wishCoverage.js';
import {createLinkedPlaceReader,linkedWikidataEvidence} from '../src/dynamicResearch/placeMedia.js';
import {mappedElevationFact} from '../src/dynamicResearch/places.js';
import {validateDynamicRequest} from '../src/dynamicResearch/contract.js';

// Recorded planner answer (Ilsenburg → Brocken, 2026-11-09), recorded Wikidata
// entities and a clearly synthetic Yosemite path; see the fixture note.
const fixture=JSON.parse(readFileSync(new URL('./fixtures/guideStory20261109.json',import.meta.url)));
const wikidata=q=>({entities:{[q]:fixture.wikidata[q]}});
const reader=createLinkedPlaceReader({userAgent:'Wanderful offline test',fetchImpl:async url=>{
  const q=/EntityData\/(Q\d+)\.json$/.exec(new URL(url).pathname)?.[1];
  return q&&fixture.wikidata[q]?Response.json(wikidata(q)):new Response('missing',{status:404});}});

async function brocken() {
  const {request,route}=fixture.brocken;
  const placeEvidence=new Map();
  for(const place of route.places){const evidence=await reader.enrich(structuredClone(place));if(evidence?.guideFacts)placeEvidence.set(place.id,evidence.guideFacts);}
  const coverage=computeWishCoverage({request,selectedPlaces:route.places,path:route.path.points.coordinates,places:route.places,statistics:route.statistics});
  return buildGuideFacts({request,coverage,path:route.path,statistics:route.statistics,selectedPlaces:route.places,places:route.places,localConditions:route.localConditions,placeEvidence});
}
function yosemite() {
  const {request,route}=fixture.yosemite;
  // Bound to the recorded entity by the same coordinate check as the photo evidence.
  const placeEvidence=new Map(route.places.map(p=>{const e=linkedWikidataEvidence(wikidata(p.wikidataId),{...p,source:{provider:'test'}});
    return [p.id,{...(e.descriptions?{descriptions:e.descriptions}:{}),...(e.elevationMeters!==undefined?{elevationMeters:e.elevationMeters}:{}),sourceURL:e.sourceURL}];}));
  const coverage=computeWishCoverage({request,selectedPlaces:route.places,path:route.path.points.coordinates,places:route.places,statistics:route.statistics});
  return buildGuideFacts({request,coverage,path:route.path,statistics:route.statistics,selectedPlaces:route.places,places:route.places,localConditions:route.localConditions,placeEvidence});
}
const text=sections=>sections.map(s=>s.text).join(' ');

test('Ilsenburg → Brocken: every stop in order with measured km, climbs, way names and a sourced sentence',async()=>{
  const facts=await brocken();
  const sections=deterministicGuideSections(facts);
  assert.deepEqual(sections.map(s=>s.kind),['start','stop','stop','finish','open','hints']);
  assert.deepEqual(sections.filter(s=>s.kind==='stop').map(s=>s.placeId),['osm:node:911019100','osm:node:1250209992']);
  const [start,view,fall,finish,open,hints]=sections.map(s=>s.text);
  assert.equal(start,'Du startest in Ilsenburg auf 242 m. Bis zum ersten Stopp sind es 4,4 km mit 285 m bergauf, vor allem über Mühlenstraße und Hochofenstraße.');
  // Same km as the wish check (4418 m along the measured path).
  assert.equal(fall.includes('Bei km 8,4 erreichst du den Wasserfall Ilsefälle auf 501 m.'),true);
  assert.match(view,/^Bei km 4,4 erreichst du den Aussichtspunkt Paternosterklippe auf 519 m\. Von dort gehst du ein Stück auf demselben Weg zurück\.$/);
  // The Wikidata description is quoted with its source; Paternosterklippe has no Wikidata link and gets none.
  assert.match(fall,/Wikidata beschreibt den Ort als „Wasserfall in Deutschland“\./);
  assert.equal(facts.stops[1].description.url,'https://www.wikidata.org/wiki/Q33155101');
  assert.match(finish,/Nach 15,3 km und insgesamt 1\.064 m bergauf und 165 m bergab erreichst du dein Ziel Brocken auf 1\.141 m\./);
  assert.match(finish,/GraphHopper rechnet mit etwa 5 Std\. 5 Min\. reiner Gehzeit, ohne Pausen\./);
  assert.equal(open,'Mit Kartendaten nicht prüfbar: viele Highlights.');
  assert.match(hints,/zu etwa 90 % auf Wegen und Pfaden und zu 10 % auf Straßen/);
  assert.match(hints,/Kartierte Orte sind keine Garantie für Aussicht, Zugang oder Sicherheit/);
  // Leg climbs come from the 3D path and add up to GraphHopper's measured ascent.
  const legs=[...facts.stops.map(s=>s.legBefore),facts.finish.legBefore];
  const up=legs.reduce((n,l)=>n+Number((l.ascent??'0').replace('.','')),0);
  assert.ok(Math.abs(up-1064)<=10,String(up));
  // No assurance outside the fixed caveat: views, safety, water, access, opening hours.
  assert.doesNotMatch(text(sections.filter(s=>s.kind!=='hints')),/Aussicht(?!spunkt)|sicher|Trinkwasser|geöffnet|Zugang/);
  assert.equal(guideSummary(sections).length<=600,true);
  assert.match(guideSummary(sections),/prüfe vor dem Start Wetter und Wegzustand\.$/);
});

test('Yosemite (synthetic path): English story, Wikidata descriptions and an elevation converted from feet',()=>{
  const facts=yosemite();
  assert.equal(facts.language,'en');
  const sections=deterministicGuideSections(facts);
  assert.deepEqual(sections.map(s=>s.kind),['start','stop','stop','stop','finish','hints']);
  const all=text(sections);
  assert.match(all,/^You start in Curry Village, Yosemite at 1,215 m\./);
  assert.match(all,/you reach Vernal Fall \(waterfall\) at 1,520 m\. Wikidata describes it as “waterfall in Yosemite National Park, California”\./);
  // Emerald Pool: P2044 is 5062 ft in Wikidata → 1,543 m, labelled with its source.
  assert.match(all,/you reach Emerald Pool \(lake\) at 1,543 m \(elevation from Wikidata\)\. Wikidata describes it as “lake in the United States of America”\./);
  assert.match(all,/mostly along Mist Trail/);
  assert.match(all,/you are back at the start in Curry Village, Yosemite\./);
  // "waterfalls" is answered by the two waterfalls on the route, so it is not listed as open.
  assert.doesNotMatch(all,/waterfalls/);
  assert.equal(sections.some(s=>s.kind==='open'),false);
  assert.match(all,/Some sections are rated up to SAC T2 in OpenStreetMap\./);
});

const goodNarration=facts=>({sections:[
  `Los geht es in Ilsenburg auf 242 m. Die ersten 4,4 km führen dich mit 285 m bergauf über Mühlenstraße und Hochofenstraße.`,
  `Bei km 4,4 stehst du am Aussichtspunkt Paternosterklippe auf 519 m. Danach gehst du ein Stück denselben Weg zurück.`,
  `Weiter geht es 4,0 km über Ilsetal und Loddenke, 137 m bergauf und 155 m bergab. Bei km 8,4 erreichst du die Ilsefälle auf 501 m – Wikidata nennt sie „Wasserfall in Deutschland“.`,
  `Zum Schluss 6,8 km mit 641 m bergauf über Hirtenstieg. Nach 15,3 km stehst du am Ziel Brocken auf 1.141 m; GraphHopper rechnet mit etwa 5 Std. 5 Min. Gehzeit.`]});

test('a narration passes only with pack numbers, pack names and no assurances',async()=>{
  const facts=await brocken();
  const told=verifyGuideNarration(goodNarration(facts),facts);
  assert.equal(told.length,4);
  const {guide}=routeGuide(facts,goodNarration(facts));
  assert.equal(guide.narratedBy,'model');
  // Open wishes and hints stay application text even when the model narrates.
  assert.deepEqual(guide.sections.slice(4),deterministicGuideSections(facts).slice(4));
  const variant=(index,replacement)=>{const n=goodNarration(facts);n.sections[index]=replacement(n.sections[index]);return n;};
  for(const [narration,reason] of [
    [variant(3,t=>t.replace('15,3 km','16 km')),'unknown_number'],                    // invented distance
    [variant(1,t=>t+' Nach zwei Minuten bist du weiter.'),'unknown_number'],           // number word
    [variant(0,t=>t+' Du folgst dem Heinrich-Heine-Weg.'),'unknown_name'],            // name not in the pack
    [variant(1,t=>t+' Die Aussicht ist toll.'),'unknown_name'],
    [variant(1,t=>t+' hier hast du einen weiten blick.'),'unsupported_claim'],         // view claim
    [variant(2,t=>t+' dort gibt es trinkwasser.'),'unsupported_claim'],               // water
    [variant(3,t=>t+' der weg ist sicher.'),'unsupported_claim'],                      // safety
    [variant(3,t=>t+' die hütte ist geöffnet.'),'unsupported_claim'],                  // opening hours
    [variant(0,t=>t+' ein steiler anstieg.'),'unsupported_claim'],                     // difficulty
    [variant(2,t=>t.replace('Bei km 8,4 ','')),'missing_anchor'],
    [{sections:goodNarration(facts).sections.slice(0,3)},'shape'],
    [{...goodNarration(facts),note:'x'},'shape'],
    [variant(0,t=>t+' <b>Hi</b>'),'section_shape']]) {
    assert.throws(()=>verifyGuideNarration(narration,facts),e=>e.code==='invalid_guide_narration'&&e.privateGuideNarrationReason===reason,reason);
    const fallback=routeGuide(facts,narration);
    assert.equal(fallback.guide.narratedBy,'application');assert.equal(fallback.narrationFallback,reason);
    assert.deepEqual(fallback.guide.sections,deterministicGuideSections(facts));
  }
  for(const raw of [null,undefined,'text',{sections:'x'}])assert.equal(routeGuide(facts,raw??null).guide.narratedBy,'application');
});

test('the narrator sees only the closed pack and the draft it may reword',async()=>{
  const facts=await brocken();
  const input=narrationInput(facts);
  assert.equal(input.draft.length,4);
  assert.deepEqual(Object.keys(input).sort(),['allowedCapitalisedWords','draft','facts','language']);
  for(const key of ['open','unchecked','notices','food','ways'])assert.equal(Object.hasOwn(input.facts,key),false);
  assert.ok(JSON.stringify(input).length<8000);
});

test('mapped place to eat on the path, weather notices and a path without elevation',async()=>{
  const facts=await brocken();
  const {request,route}=fixture.brocken;
  const cafe={id:'osm:node:77',name:'Waldgaststätte Plessenburg',category:'food',coordinate:{latitude:route.path.points.coordinates[300][1],longitude:route.path.points.coordinates[300][0]}};
  const coverage=computeWishCoverage({request,selectedPlaces:route.places,path:route.path.points.coordinates,places:route.places,statistics:route.statistics});
  const notices=[{kind:'weather',status:'active',title:'Amtliche WARNUNG vor FROST'},{kind:'closure',status:'active',title:'Sperrung'}];
  const withFood=buildGuideFacts({request,coverage,path:route.path,statistics:route.statistics,selectedPlaces:route.places,places:[...route.places,cafe],localConditions:{visitTime:null,notices}});
  const sections=deterministicGuideSections(withFood);
  const food=sections.find(s=>s.kind==='food').text;
  assert.match(food,/^Einkehr laut Karte: Waldgaststätte Plessenburg bei km \d+,\d\. Öffnungszeiten sind nicht geprüft\.$/);
  assert.match(sections.at(-1).text,/Aktuelle Meldung: Amtliche WARNUNG vor FROST\./);
  assert.doesNotMatch(sections.at(-1).text,/Sperrung/);
  // A 2D path still yields a story, just without elevations.
  const flat={...route.path,points:{...route.path.points,coordinates:route.path.points.coordinates.map(([x,y])=>[x,y])}};
  const plain=deterministicGuideSections(buildGuideFacts({request,coverage,path:flat,statistics:{distanceMeters:route.statistics.distanceMeters},selectedPlaces:route.places}));
  assert.match(plain[0].text,/^Du startest in Ilsenburg\. Bis zum ersten Stopp sind es 4,4 km, vor allem über/);
  assert.equal(buildGuideFacts({request,coverage,path:{points:{coordinates:[]}},statistics:route.statistics}),null);
  assert.equal(facts.dated,false);
  // Without the app's destination name, a named mapped place at the path end names it; none means no name.
  const {endLocationName,...older}=request;
  const end=route.path.points.coordinates.at(-1);
  const summit={id:'osm:node:5',name:'Brocken',category:'peak',coordinate:{latitude:end[1]+0.0005,longitude:end[0]}};
  assert.equal(buildGuideFacts({request:older,coverage,path:route.path,statistics:route.statistics,selectedPlaces:route.places,places:[summit]}).finish.name,'Brocken');
  assert.equal(buildGuideFacts({request:older,coverage,path:route.path,statistics:route.statistics,selectedPlaces:route.places,places:[{...summit,coordinate:{latitude:end[1]+0.01,longitude:end[0]}}]}).finish.name,null);
});

test('OSM ele and Wikidata elevation become mapped facts only when they are plain metres or feet',()=>{
  assert.deepEqual(mappedElevationFact({ele:'1141'}),[{code:'mapped_elevation',value:1141}]);
  assert.deepEqual(mappedElevationFact({ele:'1141.2 m'}),[{code:'mapped_elevation',value:1141.2}]);
  assert.deepEqual(mappedElevationFact({ele:2042.4}),[{code:'mapped_elevation',value:2042.4}]);
  for(const ele of ['ca. 1100','1141;1142','3700 ft','99999',undefined])assert.deepEqual(mappedElevationFact({ele}),[]);
  const entity=structuredClone(fixture.wikidata.Q2200914);
  const place={id:'osm:node:1',coordinate:{latitude:37.7273,longitude:-119.542},wikidataId:'Q2200914'};
  assert.equal(linkedWikidataEvidence({entities:{Q2200914:entity}},place).elevationMeters,1543);
  entity.claims.P2044[0].mainsnak.datavalue.value.unit='http://www.wikidata.org/entity/Q828224'; // kilometre: not accepted
  assert.equal(linkedWikidataEvidence({entities:{Q2200914:entity}},place).elevationMeters,undefined);
});

test('the request may name the destination for the story',()=>{
  const body={...fixture.brocken.request,schemaVersion:3,parserSource:'remoteAI',
    preferences:{desiredFeatures:['waterfall'],avoidFeatures:[],targetDurationMinutes:null,distanceOrigin:'prompt',preferenceOrigin:'prompt'},constraints:{maximumDistanceKm:null,maximumDurationMinutes:null,maximumElevationGainMeters:null,hardAvoidances:[]}};
  assert.equal(validateDynamicRequest(body).endLocationName,'Brocken');
  const {endLocationName,...older}=body;
  assert.doesNotThrow(()=>validateDynamicRequest(older));
  for(const value of ['',' ','x'.repeat(201),'<b>',42])assert.throws(()=>validateDynamicRequest({...body,endLocationName:value}));
});

test('a sampled woodland share is published as text and number, an unknown one not at all',async()=>{
  const facts=await brocken();
  assert.equal(Object.hasOwn(routeGuide(facts).guide,'forestPercent'),false);
  applySurroundings(facts,{forest:14/24});
  const {guide}=routeGuide(facts);
  assert.equal(guide.forestPercent,58);
  assert.match(guide.sections.find(s=>s.kind==='finish').text,/58/);
  // Water beside the way is told the same way. A wish that finds hardly any stays open.
  applySurroundings(facts,{water:0.31,waterWished:true});
  const wet=routeGuide(facts).guide;
  assert.deepEqual([wet.forestPercent,wet.waterPercent],[58,31]);
  assert.match(wet.sections.find(s=>s.kind==='finish').text,/58.*31 %.*60 m/);
  assert.equal(facts.open.some(o=>/Wasser/.test(o)),false);
  // A long ending loses a whole sentence, never half of one.
  const long=structuredClone(facts);long.finish.name='Ort '+'x'.repeat(220);
  const ending=routeGuide(long).guide.sections.find(s=>s.kind==='finish').text;
  assert.ok(ending.length<=480&&ending.endsWith('.')&&!/…|DIN 33466/.test(ending),ending);
  const dry={...facts,open:[],stops:[]};
  applySurroundings(dry,{water:0.01,waterWished:true});
  assert.match(dry.open[0],/Wasser/);
});
