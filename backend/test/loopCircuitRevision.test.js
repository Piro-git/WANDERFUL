import test from 'node:test';
import assert from 'node:assert/strict';
import {planDynamicResearch,DYNAMIC_LIMITS} from '../src/dynamicResearch/planner.js';
const call=(id,name,arguments_)=>({type:'function_call',id,name,arguments:arguments_});
const text=h=>h.flatMap(v=>v.content??v.result??[]).filter(v=>v.type==='text').map(v=>{try{return JSON.parse(v.text);}catch{return {};}});
const start={latitude:40,longitude:-105};
const place=(id,latitude,longitude)=>({id:'osm:node:'+id,name:'Source '+id,category:'viewpoint',coordinate:{latitude,longitude},source:{provider:'openstreetmap',url:'https://www.openstreetmap.org/node/'+id},facts:[{code:'mapped_category',value:'viewpoint'}],limitations:['Mapped identity; no current access guarantee.']});
const found=[place(1,40.01,-104.99),place(2,40.02,-104.98),place(3,40.03,-104.97),place(4,40.02,-105.03),place(5,39.98,-105.01)];
const request={prompt:'A loop with one viewpoint and sourced route shaping points.',anchor:start,intent:{activityType:'hiking',routeType:'loop',targetDistanceKm:15},preferences:{desiredFeatures:['viewpoint']},constraints:{maximumDistanceKm:20,hardAvoidances:[]}};

test('three stops then two misses: singleton correction never spends the last route call',async()=>{
 let routes=0,turns=0;const seen=[];
 await assert.rejects(()=>planDynamicResearch(request,{search:async()=>found,route:async()=>{routes++;return {accepted:false,reasonCode:routes===1?'waypoint_not_reached':'excessive_backtracking',unreachedPlaceIds:routes===1?[found[0].id,found[2].id]:[]};},interact:async h=>{seen.push(structuredClone(h));turns++;return {steps:[call('r'+turns,'route_itinerary',{placeIds:turns===1?found.slice(0,3).map(p=>p.id):[found[1].id]})]};}},{limits:{...DYNAMIC_LIMITS,routes:2,generations:3}}));
 assert.equal(routes,1,'unshaped surviving singleton must be rejected before provider IO');
 const feedback=text(seen.at(-1)).find(v=>v.reasonCode==='loop_circuit_underspecified');assert.ok(feedback);assert.ok(feedback.circuitSelection.sourcedAlternatives.some(p=>p.placeId===found[3].id));
 assert.ok(feedback.circuitSelection.sourcedAlternatives.every(p=>![found[0].id,found[2].id].includes(p.placeId)));
});

test('failed geometry feedback immediately offers existing sourced circuit alternatives',async()=>{
 let routes=0,turns=0;
 const result=await planDynamicResearch(request,{search:async()=>found,route:async({places})=>{routes++;if(routes===1)return {accepted:false,reasonCode:'waypoint_not_reached',unreachedPlaceIds:[found[0].id,found[2].id]};assert.deepEqual(places.map(p=>p.id),[found[1].id,found[3].id]);return {accepted:true};},interact:async h=>{turns++;if(turns===2){const f=text(h).find(v=>v.reasonCode==='waypoint_not_reached');assert.ok(f.circuitSelection,'alternatives disclosed before correction turn');assert.match(f.circuitSelection.instruction,/not.*paths|not.*connections/i);assert.ok(f.circuitSelection.sourcedAlternatives.some(p=>p.placeId===found[3].id));}return {steps:[call('r'+turns,'route_itinerary',{placeIds:turns===1?found.slice(0,3).map(p=>p.id):[found[1].id,found[3].id]})]};}});
 assert.equal(result.accepted,true);assert.equal(routes,2);assert.equal(turns,2);
});

test('existing source records are disclosed once; repeated search and resolution use identity references',async t=>{
 const records=found.map(p=>({...p,facts:[{code:'untrusted',value:'source-data-'.repeat(150)}]}));let turns=0,resolutions=0;const steps=[],results=[],bytes=[];
 const out=await planDynamicResearch(request,{search:async()=>records,resolve:async()=>{resolutions++;return {state:'resolved',place:records[1]};},route:async()=>({accepted:true}),interact:async h=>{
  turns++;const values=text(h);assert.deepEqual(values.find(v=>v.discovery).discovery.places.map(({straightLineDistanceFromStartMeters,...p})=>p),records);
  assert.deepEqual(h.filter(v=>v.type==='thought'||v.type==='function_call').map(JSON.stringify),steps.map(JSON.stringify));
  const current=h.filter(v=>v.type==='function_result');for(let i=0;i<results.length;i++)assert.equal(JSON.stringify(current[i]),results[i]);results.splice(0,results.length,...current.map(JSON.stringify));
  if(turns===2){const reused=values.find(v=>v.reusedDiscovery);assert.ok(reused.recordsAlreadyDisclosed);assert.deepEqual(reused.places,records.map(p=>({id:p.id})));bytes.push({compact:Buffer.byteLength(JSON.stringify(reused)),duplicated:Buffer.byteLength(JSON.stringify({...reused,places:records}))});}
  if(turns===3){const resolved=values.find(v=>v.state==='resolved');assert.equal(resolved.place.id,records[1].id);assert.ok(resolved.recordsAlreadyDisclosed);assert.equal(resolved.reusedIdentity,true);assert.equal(resolved.place.source,undefined);}
  const next=[{type:'thought',signature:'opaque-'+turns,content:[{type:'text',text:'provider-state-preserved'}]},turns===1?call('s','search_places',{radiusMeters:7500,kinds:['viewpoint']}):turns===2?call('n','resolve_named_place',{name:records[1].name,radiusMeters:10000,required:true}):call('r','route_itinerary',{placeIds:[records[1].id,records[3].id]})];steps.push(...structuredClone(next));return {steps:next};
 }});
 assert.equal(out.accepted,true);assert.equal(resolutions,0,'an exact unique name reuses the inspected identity within this request');assert.ok(bytes[0].duplicated-bytes[0].compact>8000);t.diagnostic(JSON.stringify({kind:'offline_duplicate_payload_bytes_not_latency',bytes}));
});


test('no alternative circuit is an honest failure before a second provider call',async()=>{
 let turn=0,routes=0;
 await assert.rejects(()=>planDynamicResearch(request,{search:async()=>found.slice(0,3),route:async()=>{routes++;return {accepted:false,reasonCode:'waypoint_not_reached',unreachedPlaceIds:[found[0].id,found[2].id]};},interact:async()=>({steps:[call('r'+(++turn),'route_itinerary',{placeIds:turn===1?found.slice(0,3).map(p=>p.id):[found[1].id]})]})}),e=>e.code==='research_no_acceptable_route'&&e.privatePlannerReason==='loop_circuit_unavailable');
 assert.equal(routes,1);
});

test('initial one-highlight itinerary is not categorically excluded',async()=>{
 let routes=0;const result=await planDynamicResearch(request,{search:async()=>found,interact:async()=>({steps:[call('one','route_itinerary',{placeIds:[found[1].id]})]}),route:async()=>{routes++;return {accepted:true};}});
 assert.equal(result.accepted,true);assert.equal(routes,1);
});

test('one highlight plus a sourced shaping landmark preserves the circuit and required identity',async()=>{
 let turn=0,routes=0;const records=found.map(p=>({...p,category:p.id===found[3].id?'landmark':'viewpoint'}));
 const result=await planDynamicResearch(request,{search:async()=>records,resolve:async()=>({state:'resolved',place:records[1]}),route:async({places})=>{routes++;if(routes===1)return {accepted:false,reasonCode:'waypoint_not_reached',unreachedPlaceIds:[found[0].id,found[2].id]};assert.deepEqual(places.map(p=>p.coordinate),[records[1].coordinate,records[3].coordinate]);return {accepted:true};},interact:async h=>{turn++;if(turn===1)return {steps:[call('required','resolve_named_place',{name:records[1].name,radiusMeters:10000,required:true})]};if(turn===3)assert.deepEqual(text(h).find(v=>v.reasonCode==='waypoint_not_reached').requiredPlaceIds,[records[1].id]);return {steps:[call('r'+turn,'route_itinerary',{placeIds:turn===2?records.slice(0,3).map(p=>p.id):[records[1].id,records[3].id]})]};}});
 assert.equal(result.accepted,true);assert.equal(routes,2);
});
