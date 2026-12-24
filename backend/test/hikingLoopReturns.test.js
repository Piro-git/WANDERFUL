import test from 'node:test';
import assert from 'node:assert/strict';
import {betterReturn,createDynamicCircuitRouter} from '../src/dynamicResearch/circuitRouting.js';
import {createDynamicDependencies} from '../src/dynamicResearch/composition.js';
import {createReturnLookup,layOver,returnWay} from '../src/dynamicResearch/loopReturns.js';
import {distanceMeters} from '../src/dynamicResearch/places.js';
import {createDynamicItineraryRouter} from '../src/dynamicResearch/routing.js';
import {pathTo,reach,walkGraph} from '../src/dynamicResearch/walkingLoops.js';
import {circuitFixture} from './helpers/circuitFixture.js';
import {hikingProviderFor} from '../src/routing/hikingProviders.js';
import {routeError} from '../src/routing/routeErrors.js';

// A trail 1-2-3 leads to the highlight at 3. A second one, 1-4-5-3, comes back a
// little further north. 6 and 7 allow a longer way home.
const origin={latitude:50.02,longitude:10.02},E5=1e5,east=111195*Math.cos(origin.latitude*Math.PI/180);
const spots={1:[0,0],2:[1500,0],3:[3000,0],4:[500,900],5:[2500,900],6:[500,1900],7:[2500,1900],8:[500,2100],9:[2500,2100]};
const place=(x,y)=>({latitude:Math.round((origin.latitude+y/111195+90)*E5)/E5-90,longitude:Math.round((origin.longitude+x/east+180)*E5)/E5-180});
const at=id=>place(...spots[id]);
const ROAD=3,TRAIL=0;
const links=[[1,2],[2,3],[1,4],[4,5],[5,3],[4,6],[6,7],[7,5],[6,8],[7,9]];
const network=({kinds={},without=[]}={})=>({nodes:Object.keys(spots).map(id=>[Number(id),Math.round((at(id).longitude+180)*E5),Math.round((at(id).latitude+90)*E5)]),
  edges:links.filter(l=>!without.includes(l.join('-'))).map(([a,b])=>{
    const meters=Math.round(distanceMeters(at(a),at(b)));
    return [a-1,b-1,meters,kinds[a+'-'+b]??TRAIL,9,meters,meters];
  })});
const line=list=>list.map(p=>[p.longitude,p.latitude]);
const meters=list=>list.slice(1).reduce((sum,p,i)=>sum+distanceMeters(list[i],p),0);
const there=[1,2,3,2,1].map(at),out={coordinates:line(there),bounds:[0,2,4],points:[at(1),at(3),at(1)],distance:meters(there)};
const nodesOf=(graph,found,from=3)=>found.path.reduce((list,id)=>{
  const {a,b}=graph.edges[id];
  return [...list,a===list.at(-1)?b:a];
},[from-1]).map(i=>i+1);

test('the way home changes to another trail of similar length and leaves the way out alone',()=>{
  const graph=walkGraph([network()]),found=returnWay(graph,out);
  assert.equal(found.leg,1);
  assert.deepEqual(nodesOf(graph,found),[3,5,4,1]);
  assert.equal(found.again,0);
  assert.ok(found.meters<out.distance*1.2);
});
test('there is no proposal when nothing repeats, nothing else exists or the limit is lower',()=>{
  const round=[1,2,3,5,4,1].map(at);
  assert.equal(returnWay(walkGraph([network()]),{...out,coordinates:line(round),bounds:[0,2,5],distance:meters(round)}),null);
  // The only other way is far longer than a hike without a wish for length should grow.
  assert.equal(returnWay(walkGraph([network({without:['4-5','6-7']})]),out),null);
  assert.equal(returnWay(walkGraph([network({without:['4-5']})]),{...out,maximum:6500}),null);
  assert.equal(returnWay(walkGraph([network()]),{...out,maximum:out.distance-1000}),null);
});
test('an asked distance chooses the longer way home, a road or a hard path is avoided',()=>{
  const graph=()=>walkGraph([network()]),long=returnWay(graph(),{...out,target:9000});
  assert.deepEqual(nodesOf(graph(),long),[3,5,7,6,4,1]);
  assert.ok(Math.abs(long.meters-9000)<200);
  const busy=network({kinds:{'4-5':ROAD}}),hard=network({kinds:{'4-5':7}});
  assert.deepEqual(nodesOf(walkGraph([busy]),returnWay(walkGraph([busy]),{...out,target:8800})),[3,5,7,6,4,1]);
  assert.ok(!nodesOf(walkGraph([hard]),returnWay(walkGraph([hard]),{...out,target:8800})).join().includes('5,4'));
  assert.deepEqual(nodesOf(walkGraph([hard]),returnWay(walkGraph([hard]),{...out,maximumSac:4})),[3,5,4,1]);
});
test('a highlight between two junctions and a way missing on the map count as walked',()=>{
  // The highlight lies halfway between 2 and 3, so the way on to 3 is still new.
  const half=place(2250,0),line3=[at(1),at(2),half,at(2),at(1)],graph=walkGraph([network()]);
  const {stops,legs}=layOver(graph,line(line3),[0,2,4]);
  assert.equal(graph.nodes[stops[1]].id,'stop:2');
  assert.deepEqual([...legs[0]].sort(),[...legs[1]].sort());
  assert.ok(Math.abs([...legs[0]].reduce((sum,id)=>sum+graph.edges[id].meters,0)-2250)<3);
  const ends=graph.nodes[stops[1]].edges.map(id=>graph.edges[id]).flatMap(e=>[e.a,e.b]).filter(n=>n!==stops[1]);
  assert.deepEqual(ends.sort(),[1,2]);
  // Nothing leads through the cut connection 2-3 any more except over the highlight.
  assert.ok(!graph.nodes[1].edges.some(id=>[graph.edges[id].a,graph.edges[id].b].every(n=>[1,2].includes(n))));
  const own=walkGraph([network()]),found=returnWay(own,{coordinates:line(line3),bounds:[0,2,4],points:[at(1),half,at(1)],distance:meters(line3),target:7000});
  assert.equal(found.again,0);
  // The router knows a way 1-2 that the map tiles do not hold.
  const gap=walkGraph([network({without:['1-2']})]),laid=layOver(gap,out.coordinates,out.bounds);
  assert.equal(laid.legs[0].size,2);
  const tree=reach(gap,[[0,0]],1600,{left:1000},1);
  assert.equal(pathTo(gap,tree,1).length,1);
});

const instructions=(vias,last)=>[{sign:0,interval:[0,last]},...vias.map(v=>({sign:5,interval:[v,v]})),{sign:4,interval:[last,last]}];
const measuredPath={distance:out.distance,points:{coordinates:out.coordinates},instructions:instructions([2],4)};
test('the lookup asks for map areas only and returns points on the new way for that leg',async()=>{
  const read=[],walks=tile=>async input=>{read.push(input);return [tile];};
  const plan=await createReturnLookup({walks:walks(network())})({path:measuredPath,points:out.points,maximumSac:2});
  assert.deepEqual(plan.pins.map(p=>p.length>0),[false,true]);
  assert.ok(plan.pins[1].length<=21);
  for(const pin of plan.pins[1])assert.ok(pin.latitude>origin.latitude);
  assert.ok(read.every(r=>r.radius===4000));
  // With a distance, the ways around the start are enough and a longer loop fits.
  read.length=0;
  assert.ok(await createReturnLookup({walks:walks(network())})({path:measuredPath,points:out.points,target:9000}));
  assert.deepEqual(read.map(r=>[r.anchors.length,r.radius]),[[1,4050]]);
  read.length=0;
  assert.equal(await createReturnLookup({walks:walks(network())})({path:{...measuredPath,instructions:[]},points:out.points}),null);
  assert.equal(await createReturnLookup({walks:walks(network())})({path:measuredPath,points:[at(1),{latitude:51,longitude:10},at(1)]}),null);
  assert.equal(read.length,0);
  assert.equal(await createReturnLookup({walks:walks({nodes:[],edges:[]})})({path:measuredPath,points:out.points}),null);
  assert.equal(createReturnLookup({walks:undefined}),undefined);
});

const request=(intent={},constraints={})=>({anchor:at(1),end:null,locale:'de',prompt:'x',clientFeatures:['hiking_providers'],
  intent:{activityType:'hiking',routeType:'loop',targetDistanceKm:null,difficulty:null,...intent},
  understanding:{mustVisitPlaces:[],wishes:[],companions:[]},constraints:{hardAvoidances:[],...constraints}});
const highlight={id:'osm:node:3',name:'Synthetic summit',category:'viewpoint',coordinate:at(3),source:{provider:'openstreetmap'}};
// Walks out and back over 2 unless points in between say otherwise.
function service({fail,plain=there}={}) {
  const sent=[];
  return {sent,fetchImpl:async(url,init)=>{
    const {coordinates}=JSON.parse(init.body);
    sent.push(coordinates.length);
    if(coordinates.length>3&&fail)return fail();
    const asked=coordinates.map(([longitude,latitude])=>({longitude,latitude}));
    const way=coordinates.length>3?[asked[0],at(2),...asked.slice(1)]:plain;
    let from=0;
    const stops=asked.map(p=>{from=way.findIndex((q,i)=>i>=from&&distanceMeters(p,q)<2);return from++;});
    stops[stops.length-1]=way.length-1;
    const lengths=way.slice(1).map((p,i)=>distanceMeters(way[i],p));
    return Response.json({features:[{geometry:{type:'LineString',coordinates:way.map(p=>[p.longitude,p.latitude,50])},properties:{
      summary:{distance:lengths.reduce((a,b)=>a+b),duration:5000},way_points:stops,
      segments:stops.slice(1).map((to,i)=>({steps:[...Array.from({length:to-stops[i]},(_,k)=>({type:11,way_points:[stops[i]+k,stops[i]+k+1],
        instruction:'Weg',distance:lengths[stops[i]+k],duration:100})),{type:10,way_points:[to,to],instruction:'Ankunft',distance:0,duration:0}]})),
      extras:{surface:{values:[[0,way.length-1,10]]},waytype:{values:[[0,way.length-1,4]]},traildifficulty:{values:[[0,way.length-1,1]]}}}}]});
  }};
}
async function hike({map=network(),remaining=3,asked=request(),fake=service(),loopReturns=createReturnLookup({walks:async()=>[map]}),...options}={}) {
  const provider=hikingProviderFor({env:{DYNAMIC_HIKING_PROVIDER:'openrouteservice',OPENROUTESERVICE_API_KEY:'synthetic-ors'},request:asked,provider:{},fetchImpl:fake.fetchImpl});
  const result=await createDynamicCircuitRouter({route:createDynamicItineraryRouter({provider}),loopReturns})(
    {request:asked,places:[highlight],registeredPlaces:[highlight]},{remainingCandidates:remaining,reserveCandidate:()=>true,...options});
  return {result,sent:fake.sent};
}
test('a loop over one highlight becomes a real loop with one more request',async()=>{
  const {result,sent}=await hike();
  assert.equal(result.accepted,true,result.reasonCode);
  assert.equal(sent.length,2);
  assert.equal(sent[0],3);
  assert.ok(sent[1]>4);
  assert.equal(result.metrics.backtrackingRatio,0);
  assert.deepEqual(result.selectedPlaceIds,['osm:node:3']);
  assert.deepEqual(result.circuitEvidence.shapingTargets,[]);
  assert.equal(result.waypointChecks.length,3);
  // The highlight is announced as reached, the points of the plan are not.
  assert.equal(result.path.instructions.filter(i=>i.sign===5).length,1);
  assert.equal(JSON.stringify(result).includes('snapped_waypoints'),false);
});
test('without a plan, budget or answer the first measurement decides',async()=>{
  const none=await hike({loopReturns:null});
  assert.equal(none.result.reasonCode,'excessive_backtracking');
  assert.equal(none.sent.length,1);
  for(const loopReturns of [async()=>null,async()=>{throw Error('map unavailable');}])
    assert.deepEqual([(await hike({loopReturns})).result.reasonCode,(await hike({loopReturns})).sent.length],['excessive_backtracking',1]);
  assert.equal((await hike({remaining:1})).sent.length,1);
  for(const fail of [()=>new Response('{}',{status:503}),()=>{throw routeError('routing_unavailable');}]) {
    const {result,sent}=await hike({fake:service({fail})});
    assert.deepEqual([result.accepted,result.reasonCode,sent.length],[false,'excessive_backtracking',2]);
  }
  const controller=new AbortController();
  await assert.rejects(hike({signal:controller.signal,loopReturns:async()=>{controller.abort();return null;}}),{code:'request_cancelled'});
});
test('the stops alone go first and mapped junctions remain the fallback',async()=>{
  for(const planning of [true,false]) {
    const f=circuitFixture(),asked=[],plans=[];
    const loopReturns=planning?async input=>{plans.push(input);return null;}:null;
    const route=createDynamicItineraryRouter({provider:{route:async query=>{
      asked.push(query.points.length);
      const response=f.response(query.points),[path]=response.paths;
      path.instructions=instructions(path.points.coordinates.length===5?[2]:[],path.points.coordinates.length-1).map((i,k)=>({...path.instructions[0],...i,...(k?{distance:0,time:0}:{})}));
      return response;
    }}});
    const result=await createDynamicCircuitRouter({route,loopReturns})({request:f.request,places:f.places,registeredPlaces:f.places},
      {remainingCandidates:3,reserveCandidate:()=>true});
    assert.equal(result.accepted,true,result.reasonCode);
    assert.equal(result.circuitEvidence.shapingTargets.length,2);
    assert.deepEqual(asked,planning?[3,5]:[5]);
    assert.equal(plans.length,planning?1:0);
    if(planning)assert.deepEqual([plans[0].points.length,plans[0].maximum,plans[0].maximumSac,plans[0].gentle],[3,Infinity,2,false]);
  }
});
test('the reason for the first rejection survives a rejected second attempt',async()=>{
  const long=async()=>({pins:[[],[at(5),at(7),at(6),at(4)]]});
  const {result,sent}=await hike({asked:request({},{maximumDistanceKm:8}),loopReturns:long});
  assert.deepEqual([result.accepted,result.reasonCode,sent.length],[false,'excessive_backtracking',2]);
});
test('an accepted loop is kept unless the other way back is clearly better',async()=>{
  // Already a loop: 3 by the southern trail and home by the northern one.
  const round=[1,2,3,5,4,1].map(at),fake=service({plain:round});
  const kept=await hike({fake,remaining:5});
  assert.equal(kept.result.accepted,true);
  assert.equal(kept.sent.length,1);
  // Too short for the wish, so one more attempt is worth a request.
  const wish=request({targetDistanceKm:8.7}),longer=await hike({asked:wish,fake:service({plain:round}),remaining:5});
  assert.equal(longer.sent.length,2);
  assert.ok(Math.abs(longer.result.statistics.distanceMeters-8700)<Math.abs(meters(round)-8700));
  // Three calls left: two belong to later repairs.
  assert.equal((await hike({asked:wish,fake:service({plain:round}),remaining:2})).sent.length,1);
});
test('less repeated way wins, more streets, extra length or a climb do not',()=>{
  const c=(repeat,builtWays=0.1,rest={})=>({repeat,builtWays,street:0,gainPerKm:null,deviation:null,...rest});
  assert.equal(betterReturn(c(0.4),c(0.05)),true);
  assert.equal(betterReturn(c(0.2),c(0.15)),false);
  assert.equal(betterReturn(c(0.3),c(0.1,0.5)),false);
  assert.equal(betterReturn(c(0.3),c(0.1),1.5),false);
  assert.equal(betterReturn(c(0.4,0.1,{gainPerKm:30}),c(0,0.1,{gainPerKm:45})),false);
  assert.equal(betterReturn(c(0.4,0.1,{gainPerKm:30}),c(0,0.1,{gainPerKm:35})),true);
  assert.equal(betterReturn(c(0.1,0.1,{deviation:0.2}),c(0.1,0.1,{deviation:0})),true);
});
test('only hikes with openrouteservice and a map plan another way back',()=>{
  const env={AI_PROVIDER:'google',GOOGLE_MODEL:'gemini-3.8-flash',GOOGLE_API_KEY:'synthetic',DYNAMIC_RESEARCH_USER_AGENT:'Wanderful offline fixture',
    DYNAMIC_HIKING_PROVIDER:'openrouteservice',OPENROUTESERVICE_API_KEY:'synthetic-ors',GEOAPIFY_API_KEY:'synthetic-geo-fixture',DYNAMIC_HIKING_TERRAIN_ARCHIVE:'https://maps.example.invalid/terrain'};
  const plans=(more={},activityType='hiking')=>typeof createDynamicDependencies({env:{...env,...more},request:request({activityType}),
    provider:{route:async()=>assert.fail()},fetchImpl:async()=>assert.fail()}).loopReturns;
  assert.equal(plans(),'function');
  assert.equal(plans({DYNAMIC_HIKING_PROVIDER:'geoapify'}),'undefined');
  assert.equal(plans({DYNAMIC_HIKING_PROVIDER:''}),'undefined');
  assert.equal(plans({DYNAMIC_HIKING_TERRAIN_ARCHIVE:''}),'undefined');
  assert.equal(plans({},'biking'),'undefined');
});
