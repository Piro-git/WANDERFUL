import test from 'node:test';
import assert from 'node:assert/strict';
import {assessNearbyTargets,buildNearbyAccessQuery,NEARBY_ACCESS_LIMITS} from '../src/dynamicResearch/access.js';
import {circuitShapingPlaces} from '../src/dynamicResearch/circuitRouting.js';
import {DYNAMIC_LIMITS,planDynamicResearch} from '../src/dynamicResearch/planner.js';
import {distanceMeters} from '../src/dynamicResearch/places.js';

// Synthetic summit: a single OSM node that belongs to no path, with documented
// paths around it (fixture input, not a provider response).
const now=Date.parse('2026-11-18T08:00:00Z'),stamp='2026-11-18T07:00:00Z';
const summit={id:'osm:node:1',name:'Gipfel',category:'peak',coordinate:{latitude:51.8,longitude:10.6},
  source:{provider:'openstreetmap',url:'https://www.openstreetmap.org/node/1',version:1}};
const at=(north,east)=>({lat:51.8+north/111320,lon:10.6+east/(111320*Math.cos(51.8*Math.PI/180))});
const node=(id,[north,east],tags={})=>({type:'node',id,...at(north,east),tags,version:1,timestamp:stamp});
const way=(id,nodes,tags={highway:'path',foot:'yes'})=>({type:'way',id,nodes,tags,version:1,timestamp:stamp});
// A ring of documented paths ~300 m around the summit, with spokes leaving it.
const elements=[
  node(10,[300,0]),node(11,[0,300]),node(12,[-300,0]),node(13,[0,-300]),
  node(20,[700,0]),node(21,[0,700]),node(22,[-700,0]),node(23,[0,-700]),node(30,[50,0]),
  way(100,[10,11]),way(101,[11,12]),way(102,[12,13]),way(103,[13,10]),
  way(110,[10,20]),way(111,[11,21]),way(112,[12,22]),way(113,[13,23],{highway:'track'}),
  // Too close to count as a shaping point, and a junction on a path with no permission.
  way(120,[30,10]),way(121,[30,11]),way(122,[23,22],{highway:'path'})];
const payload={osm3s:{timestamp_osm_base:stamp},elements};

test('the nearby query reads paths around coordinates, so any mapped place works',()=>{
  const q=buildNearbyAccessQuery([summit,{id:'wikidata:Q1',coordinate:{latitude:47.5,longitude:11.1}}]);
  const permitted='\\[highway\\]\\[~"\\^\\(foot\\|access\\)\\$"~"\\^\\(yes\\|designated\\|permissive\\)\\$"\\];';
  const trails='\\[highway~"\\^\\(path\\|track\\|bridleway\\)\\$"\\];';
  assert.match(q,new RegExp(`way\\(around:300,51\\.8000000,10\\.6000000\\)${permitted}way\\(around:300,51\\.8000000,10\\.6000000\\)${trails}`+
    `way\\(around:300,47\\.5000000,11\\.1000000\\)${permitted}way\\(around:300,47\\.5000000,11\\.1000000\\)${trails}`));
  // Only nodes within the target radius are read.
  assert.match(q,/node\(w\.paths\)->\.all;\(node\.all\(around:800,51\.8000000,10\.6000000\);node\.all\(around:800,47\.5000000,11\.1000000\);\)->\.nodes;/);
  assert.match(q,/out meta 6000;$/);
  assert.throws(()=>buildNearbyAccessQuery([]));
  assert.throws(()=>buildNearbyAccessQuery([summit,summit,summit,summit]));
  assert.throws(()=>buildNearbyAccessQuery([{id:'x',coordinate:{latitude:99,longitude:0}}]));
});

test('documented junctions around an isolated place are spread over all directions and usable for shaping',()=>{
  const [result]=assessNearbyTargets([summit],payload,{now});
  assert.equal(result.placeId,summit.id);
  const ids=result.routingTargets.map(t=>t.osmId);
  // The four documented ring junctions, one per side, plus the two outer junctions where an
  // untagged path meets a trail; never the junction 50 m away.
  assert.deepEqual(new Set(ids),new Set(['osm:node:10','osm:node:11','osm:node:12','osm:node:13','osm:node:22','osm:node:23']));
  const byId=new Map(result.routingTargets.map(t=>[t.osmId,t]));
  for(const id of ['osm:node:10','osm:node:11','osm:node:12','osm:node:13'])assert.equal(byId.get(id).relationship,'shared_node_on_documented_paths');
  for(const id of ['osm:node:22','osm:node:23']) {
    assert.equal(byId.get(id).relationship,'shared_node_on_trail_paths');assert.equal(byId.get(id).trailJunction,true);
  }
  for(const t of result.routingTargets) {
    const meters=distanceMeters(summit.coordinate,t.coordinate);
    assert.ok(meters>=NEARBY_ACCESS_LIMITS.minimumTargetMeters&&meters<=NEARBY_ACCESS_LIMITS.maximumTargetMeters);
  }
  const shaping=circuitShapingPlaces([{...summit,access:{state:'unknown',routingTargets:result.routingTargets}}],'hiking');
  assert.equal(shaping.length,6);assert.ok(shaping.every(p=>p.routingRole==='shaping'));
  // An untagged trail is a routing hint only, never documented access.
  assert.deepEqual(shaping.filter(p=>p.access.state==='unknown').map(p=>p.id).sort(),['osm:node:22','osm:node:23']);
  // Biking keeps documented paths only.
  const [bike]=assessNearbyTargets([summit],payload,{now,activityType:'biking'});
  assert.ok(bike.routingTargets.every(t=>t.relationship==='shared_node_on_documented_paths'));
  // Malformed or stale answers are rejected, never partly used.
  assert.throws(()=>assessNearbyTargets([summit],{...payload,remark:'runtime error'},{now}));
  assert.throws(()=>assessNearbyTargets([summit],{osm3s:{timestamp_osm_base:'2026-10-01T00:00:00Z'},elements},{now}));
});

const anchor={latitude:51.77,longitude:10.6};
const request={prompt:'Rundtour auf den Gipfel',researchMode:'mapped_places',anchor,end:null,locale:'de',
  intent:{routeType:'loop',activityType:'hiking',targetDistanceKm:9,difficulty:null},
  constraints:{maximumDistanceKm:null,maximumDurationMinutes:null,maximumElevationGainMeters:null,hardAvoidances:[]},
  preferences:{desiredFeatures:[],avoidFeatures:[],targetDurationMinutes:null,distanceOrigin:'prompt',preferenceOrigin:'prompt'},
  understanding:{mustVisitPlaces:[],companions:[],wishes:[],wishKinds:['peak']}};
const call=(id,name,args)=>({type:'function_call',id,name,arguments:args});
function deps({nearby}) {
  const seen={nearby:0,routed:[]};
  const route=async({places})=>{seen.routed.push(places.map(p=>p.id));
    return {accepted:true,path:{points:{coordinates:[[anchor.longitude,anchor.latitude],...places.map(p=>[p.coordinate.longitude,p.coordinate.latitude]),[anchor.longitude,anchor.latitude]]},details:{road_class:[]}},
      statistics:{distanceMeters:9000,durationSeconds:10000,elevationGainMeters:300},stopVisits:places.map(p=>({placeId:p.id})),limitations:[]};};
  return {seen,deps:{search:async()=>[summit],
    // The planner's own access step: the summit is on no path.
    access:async({places})=>places.map(p=>({schemaVersion:1,placeId:p.id,state:'unknown',reason:'connection_not_documented',checkedAt:new Date(now).toISOString(),evidence:[],target:null,routingTargets:[]})),
    nearbyAccess:nearby?async input=>{seen.nearby++;return nearby(input);}:undefined,
    interact:async history=>history.some(h=>h.type==='function_result'||h.content?.[0]?.text?.includes('applicationRouteResult'))?{steps:[]}:{steps:[call('r','route_itinerary',{placeIds:[summit.id]})]},
    route,routeCandidates:undefined}};
}

test('a loop to an isolated summit is shaped through nearby junctions',async()=>{
  const {createDynamicCircuitRouter}=await import('../src/dynamicResearch/circuitRouting.js');
  const {seen,deps:d}=deps({nearby:({places})=>assessNearbyTargets(places,payload,{now})});
  d.routeCandidates=createDynamicCircuitRouter({route:d.route});
  const result=await planDynamicResearch(request,d);
  assert.equal(result.accepted,true);assert.equal(seen.nearby,1);
  // The first measured circuit passes shaping junctions as well as the summit.
  assert.ok(seen.routed[0].length>1,JSON.stringify(seen.routed));
  assert.ok(seen.routed[0].includes(summit.id));
  assert.ok(seen.routed[0].some(id=>/^osm:node:1[0-3]$/.test(id)));
  // Routing evidence stays inside the backend.
  assert.equal(result.places[0].access?.routingTargets,undefined);
});

test('a failing or empty nearby lookup routes the summit exactly as before',async()=>{
  const {createDynamicCircuitRouter}=await import('../src/dynamicResearch/circuitRouting.js');
  for(const nearby of [()=>{throw Object.assign(new Error('timed_out'),{code:'timed_out'});},()=>[{placeId:summit.id,routingTargets:[]}],()=>'nonsense']) {
    const {seen,deps:d}=deps({nearby});
    d.routeCandidates=createDynamicCircuitRouter({route:d.route});
    const result=await planDynamicResearch(request,d);
    assert.equal(result.accepted,true);assert.deepEqual(seen.routed,[[summit.id]]);
  }
});

test('nearby hints never use up the attempt for the original itinerary',async()=>{
  const {createDynamicCircuitRouter}=await import('../src/dynamicResearch/circuitRouting.js');
  // Every shaped circuit fails; only the summit alone can be routed.
  const {seen,deps:d}=deps({nearby:({places})=>assessNearbyTargets(places,payload,{now})});
  const plainRoute=d.route;
  d.route=async input=>input.places.length>1?(seen.routed.push(input.places.map(p=>p.id)),{accepted:false,reasonCode:'route_connection_not_found'}):plainRoute(input);
  d.routeCandidates=createDynamicCircuitRouter({route:d.route});
  const result=await planDynamicResearch(request,d);
  assert.equal(result.accepted,true);
  assert.deepEqual(seen.routed.at(-1),[summit.id]);
  assert.ok(seen.routed.length<=3);
});

test('after an access outage in the request the nearby source is not asked again',async()=>{
  const {seen,deps:d}=deps({nearby:({places})=>assessNearbyTargets(places,payload,{now})});
  d.accessSourceState=()=>'unavailable';
  const result=await planDynamicResearch(request,d);
  assert.equal(result.accepted,true);assert.equal(seen.nearby,0);
});

test('untagged trails become hints only where no tag restricts walking',()=>{
 const base=[node(40,[0,400]),node(41,[0,500]),node(42,[100,500]),node(43,[-100,500]),node(44,[0,600])];
 const variants=[
  [{highway:'track',access:'forestry'},false],[{highway:'path',foot:'no'},false],[{highway:'track',access:'private'},false],
  [{highway:'path','foot:conditional':'no @ (Nov-Mar)'},false],[{highway:'residential'},false],[{highway:'footway',footway:'sidewalk'},false],
  [{highway:'path'},true],[{highway:'track',foot:'permissive'},true]];
 for(const [tags,expected] of variants) {
  const els=[...base,way(200,[40,41],{highway:'path'}),way(201,[41,42],tags)];
  const [result]=assessNearbyTargets([summit],{osm3s:{timestamp_osm_base:stamp},elements:els},{now});
  assert.equal(result.routingTargets.some(t=>t.osmId==='osm:node:41'),expected,JSON.stringify(tags));
 }
 // A barrier on the junction keeps it out as well.
 const gated=[node(40,[0,400]),node(41,[0,500],{barrier:'gate'}),node(42,[100,500]),way(200,[40,41],{highway:'path'}),way(201,[41,42],{highway:'path'})];
 assert.equal(assessNearbyTargets([summit],{osm3s:{timestamp_osm_base:stamp},elements:gated},{now})[0].routingTargets.length,0);
 // Hikes and trail runs read untagged trails as well; bikes do not.
 assert.match(buildNearbyAccessQuery([summit],{activityType:'hiking'}),/\[highway~"\^\(path\|track\|bridleway\)\$"\]/);
 assert.doesNotMatch(buildNearbyAccessQuery([summit],{activityType:'biking'}),/path\|track/);
});

test('a trail hint whose cited ways are not trails, or are restricted, is never used for shaping',()=>{
 const [result]=assessNearbyTargets([summit],payload,{now});
 const implied=result.routingTargets.find(t=>t.osmId==='osm:node:22');
 const tamper=fn=>{const t=structuredClone(implied);fn(t);return circuitShapingPlaces([{...summit,access:{state:'unknown',routingTargets:[t]}}],'hiking').length;};
 assert.equal(tamper(()=>{}),1);
 assert.equal(tamper(t=>{for(const e of t.evidence)delete e.highway;}),0);
 assert.equal(tamper(t=>{t.evidence[1].highway='residential';}),0);
 assert.equal(tamper(t=>{for(const e of t.evidence.slice(1)){e.activityAccess=null;e.access='private';}}),0);
 assert.equal(tamper(t=>{t.evidence[2].activityAccess='no';}),0);
 assert.equal(tamper(t=>{delete t.trailJunction;}),0);
 assert.equal(circuitShapingPlaces([{...summit,access:{state:'unknown',routingTargets:[{...implied,activityType:'biking'}]}}],'biking').length,0);
});

test('bike rides ask Overpass for ways that permit bicycles', () => {
  const place={id:'osm:node:1',coordinate:{latitude:47.5,longitude:11.1}};
  assert.match(buildNearbyAccessQuery([place]),/\[~"\^\(foot\|access\)\$"/);
  const bike=buildNearbyAccessQuery([place],{activityType:'biking'});
  assert.match(bike,/\[~"\^\(bicycle\|access\)\$"/);
  assert.ok(!bike.includes('foot'));
});

test('only a weak one-way hike looks up nearby junctions, after the first measurement',async()=>{
  const {createDynamicCircuitRouter}=await import('../src/dynamicResearch/circuitRouting.js');
  const end={latitude:51.83,longitude:10.6};
  const hike={...request,end,intent:{...request.intent,routeType:'pointToPoint'}};
  for(const scenario of ['clean','repeat','lookup failure','no spare call']) {
    const {seen,deps:d}=deps({nearby:({places})=>{
      if(scenario==='lookup failure')throw new Error('unavailable');
      return assessNearbyTargets(places,payload,{now});
    }});
    d.routeCandidates=createDynamicCircuitRouter({route:async input=>{
      const measured=await d.route(input);
      measured.path.points.coordinates.splice(-1,1,[end.longitude,end.latitude]);
      measured.metrics={backtrackingRatio:seen.routed.length===1&&scenario!=='clean'?0.32:0.03};
      return measured;
    }});
    const result=await planDynamicResearch(hike,d,scenario==='no spare call'?{limits:{...DYNAMIC_LIMITS,routes:3}}:{});
    assert.equal(result.accepted,true,scenario);
    assert.deepEqual(seen.routed[0],[summit.id]);
    assert.equal(seen.nearby,['repeat','lookup failure'].includes(scenario)?1:0,scenario);
    assert.equal(seen.routed.length,scenario==='repeat'?2:1,scenario);
    assert.deepEqual(result.places.map(p=>p.id),[summit.id]);
  }
});
