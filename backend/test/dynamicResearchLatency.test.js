import test from 'node:test';
import assert from 'node:assert/strict';
import {createGeminiResearchInteraction,RESEARCH_TOOLS} from '../src/dynamicResearch/gemini.js';
import {planDynamicResearch,DYNAMIC_LIMITS} from '../src/dynamicResearch/planner.js';
import {createPlanningCallBudget} from '../src/dynamicResearch/callBudget.js';
import {spatialSelectionHints} from '../src/dynamicResearch/selectionHints.js';
import {distanceMeters} from '../src/dynamicResearch/places.js';
const tick=()=>new Promise(resolve=>setImmediate(resolve));
const anchor={latitude:57.2,longitude:-4.7};
const request={prompt:'Visit the named source-backed hill and return; keep the real highlights.',anchor,intent:{routeType:'loop',activityType:'hiking',targetDistanceKm:12},preferences:{desiredFeatures:['viewpoint']}};
const places=Array.from({length:22},(_,i)=>({id:`osm:node:${100000000+i}`,name:`Sourced hill ${i}`,category:'viewpoint',coordinate:{latitude:57.21+i/1000,longitude:-4.69+i/2000},source:{provider:'openstreetmap',url:`https://www.openstreetmap.org/node/${100000000+i}`,license:'ODbL-1.0'},facts:[{code:'mapped_category',value:'viewpoint'}],limitations:['Access is not verified.']}));
const answer={status:'requires_action',steps:[{type:'function_call',id:'r',name:'route_itinerary',arguments:{placeIds:[places[21].id]}}]};
const response=()=>new Response(JSON.stringify(answer),{headers:{'Content-Type':'application/json'}});
function delayedFetch(ms,budget,seen){return async(_url,init)=>{budget?.reserveAttempt('google','itinerary');seen.push(init);return new Promise(resolve=>setTimeout(()=>resolve(response()),ms));};}

test('only target-model itinerary thinking changes; stateless signed history and tool contracts remain exact',async()=>{
 const input=[{type:'user_input',content:[{type:'text',text:request.prompt}]},{type:'thought',signature:'opaque-not-for-logs'},{type:'function_call',id:'s',name:'search_places',arguments:{radiusMeters:6000,kinds:['viewpoint']}},{type:'function_result',name:'search_places',call_id:'s',result:[{type:'text',text:JSON.stringify({places})}]}];
 for(const model of ['gemini-3.8-flash','gemini-2.5-flash'])for(const allowLookups of [true,false]){
  let body,calls=0;const interact=createGeminiResearchInteraction({apiKey:'offline',model,fetchImpl:async(_url,init)=>{calls++;body=JSON.parse(init.body);return response();}});
  await interact(input,{allowLookups});assert.equal(calls,1);assert.deepEqual(body.input,input);assert.equal(body.store,false);assert.equal(body.previous_interaction_id,undefined);
  assert.deepEqual(body.tools,allowLookups?RESEARCH_TOOLS:RESEARCH_TOOLS.filter(x=>x.name==='route_itinerary'));
  assert.deepEqual(body.generation_config,model==='gemini-3.8-flash'?{thinking_level:'low'}:undefined);assert.equal(body.max_output_tokens,undefined);
 }
});

test('compact pair table retains every exact source-ID relationship and value without ranking or exclusion',()=>{
 for(const routeType of ['loop','pointToPoint']){
  const req={...request,intent:{...request.intent,routeType},end:{latitude:57.4,longitude:-4.5}},end=routeType==='loop'?anchor:req.end,h=spatialSelectionHints(req,places);
  assert.equal(h.candidates.length,12);assert.equal(h.omittedFromTable,10);assert.equal(h.pairs.length,66);
  assert.deepEqual(h.pairColumns,['candidateIndexA','candidateIndexB','straightLineMeters','twoStopChordLowerBoundMeters']);
  const expanded=h.pairs.map(([i,j,d,b])=>{assert.ok(i<j);assert.equal(h.candidates[i].placeId,places[i].id);assert.equal(h.candidates[j].placeId,places[j].id);const a=places[i].coordinate,c=places[j].coordinate;assert.equal(d,Math.floor(distanceMeters(a,c)));assert.equal(b,Math.floor(distanceMeters(a,c)+Math.min(distanceMeters(anchor,a)+distanceMeters(c,end),distanceMeters(anchor,c)+distanceMeters(a,end))));return {placeIds:[places[i].id,places[j].id],straightLineMeters:d,twoStopChordLowerBoundMeters:b};});
  assert.ok(Buffer.byteLength(JSON.stringify({pairColumns:h.pairColumns,pairs:h.pairs}))<Buffer.byteLength(JSON.stringify({pairs:expanded}))*0.25);
  assert.match(h.instruction,/not a ranking or exclusion/);assert.match(h.instruction,/Preserve explicitly requested named highlights/);
 }
});

test('all22 complete places, original prompt and selected highlight outside the12-row hint table survive',async()=>{
 let input,selected;const deps={search:async()=>structuredClone(places),interact:async h=>{input=structuredClone(h);return answer;},route:async p=>{selected=p.places;return {accepted:true,statistics:{distanceMeters:12000},limitations:[]};}};
 const result=await planDynamicResearch(request,deps);const parts=input.filter(x=>x.type==='user_input').map(x=>JSON.parse(x.content[0].text));const disclosed=parts.find(x=>x.discovery).discovery.places;
 assert.equal(parts[0].prompt,request.prompt);assert.equal(disclosed.length,22);
 for(let i=0;i<22;i++){const {straightLineDistanceFromStartMeters,...record}=disclosed[i];assert.deepEqual(record,places[i]);}
 assert.equal(selected[0].id,places[21].id);assert.equal(result.places[0].id,places[21].id);assert.equal(result.counts.routes,1);
});

test('a response after30s is still cancelled, charged exactly once, and never retried or routed',async t=>{
 t.mock.timers.enable({apis:['setTimeout','Date']});const seen=[],budget=createPlanningCallBudget({google:11,graphhopper:3,selection:4});
 const interact=createGeminiResearchInteraction({apiKey:'offline',model:'gemini-3.8-flash',fetchImpl:delayedFetch(31000,budget,seen)});
 const promise=budget.run('selection',()=>interact([]));const rejected=assert.rejects(promise,{code:'timed_out'});await tick();t.mock.timers.tick(30000);await rejected;
 assert.equal(seen.length,1);assert.equal(seen[0].signal.aborted,true);assert.equal(budget.snapshot().used.google,1);assert.equal(budget.snapshot().used.selection,1);
 t.mock.timers.tick(1000);await tick();assert.equal(seen.length,1);assert.equal(budget.snapshot().used.google,1);
});

test('overall remaining deadline wins before routing even when the per-call30s has not elapsed',async t=>{
 t.mock.timers.enable({apis:['setTimeout','Date']});const seen=[],budget=createPlanningCallBudget({google:11,graphhopper:3,selection:4});let routed=0,quality=0;
 const deps={callBudget:budget,search:async()=>places,interact:createGeminiResearchInteraction({apiKey:'offline',model:'gemini-3.8-flash',fetchImpl:delayedFetch(25000,budget,seen)}),route:async()=>{routed++;},reviewPlan:async()=>{quality++;}};
 const p=planDynamicResearch(request,deps,{limits:{...DYNAMIC_LIMITS,deadlineMs:20000}}),rejected=assert.rejects(p,{code:'research_timed_out'});await tick();t.mock.timers.tick(20000);await rejected;
 assert.equal(seen[0].signal.aborted,true);assert.equal(routed,0);assert.equal(quality,0);assert.equal(budget.snapshot().used.google,1);t.mock.timers.tick(5000);await tick();assert.equal(routed,0);
});

test('routing phase preserves finalization time and stops before quality/media with no duplicate reservations',async t=>{
 t.mock.timers.enable({apis:['setTimeout','Date']});const seen=[],budget=createPlanningCallBudget({google:11,graphhopper:3,selection:4});let routeSignal,quality=0,media=0;
 const deps={callBudget:budget,search:async()=>places,interact:createGeminiResearchInteraction({apiKey:'offline',model:'gemini-3.8-flash',fetchImpl:delayedFetch(5000,budget,seen)}),route:async(_,{signal})=>{routeSignal=signal;budget.reserveAttempt('graphhopper','route');return new Promise(resolve=>setTimeout(()=>resolve({accepted:true,statistics:{distanceMeters:12000},limitations:[]}),10000));},reviewPlan:async()=>{quality++;},enrich:async()=>{media++;}};
 const p=planDynamicResearch(request,deps,{limits:{...DYNAMIC_LIMITS,deadlineMs:20000}}),rejected=assert.rejects(p,{code:'research_timed_out'});await tick();t.mock.timers.tick(5000);await tick();assert.equal(budget.snapshot().used.graphhopper,1);
 t.mock.timers.tick(9000);await rejected;assert.equal(routeSignal.aborted,true);t.mock.timers.tick(1000);await tick();assert.equal(quality,0);assert.equal(media,0);assert.equal(budget.snapshot().used.google,1);assert.equal(budget.snapshot().used.graphhopper,1);
});
