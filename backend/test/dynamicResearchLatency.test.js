import test from 'node:test';
import assert from 'node:assert/strict';
import {createGeminiResearchInteraction,RESEARCH_TOOLS} from '../src/dynamicResearch/gemini.js';
import {planDynamicResearch,DYNAMIC_LIMITS} from '../src/dynamicResearch/planner.js';
import {createPlanningCallBudget} from '../src/dynamicResearch/callBudget.js';
import {spatialSelectionHints} from '../src/dynamicResearch/selectionHints.js';
import {distanceMeters} from '../src/dynamicResearch/places.js';
import {createDynamicDependencies, createCurrentInformationDependency} from '../src/dynamicResearch/composition.js';
import {recheckConditions} from '../src/dynamicResearch/recheck.js';
import {safePrivateFailure} from '../src/ownerAccess/privatePlanningDiagnostics.js';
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

// Synthetic bodies follow the recorded GenerateContent search and URL-only response shapes.
const sourceURL = 'https://official.example.org/fixture';
const sourceText = 'Sourced hill with a viewpoint.';
const searchPayload = {
 candidates:[{
  finishReason:'STOP', content:{role:'model', parts:[{text:sourceText}]},
  groundingMetadata:{webSearchQueries:['fixture hill', 'fixture park'],
   groundingChunks:[{web:{uri:sourceURL,title:'Fixture park'}}],
   groundingSupports:[{groundingChunkIndices:[0],segment:{partIndex:0,startIndex:0,endIndex:Buffer.byteLength(sourceText),text:sourceText}}],
   searchEntryPoint:{renderedContent:'<div>Fixture suggestions</div>'}}
 }], usageMetadata:{promptTokenCount:700,candidatesTokenCount:40,thoughtsTokenCount:90}
};
const readPayload = {
 candidates:[{finishReason:'STOP',content:{role:'model',parts:[{text:'Source read completed.'}]},
  urlContextMetadata:{urlMetadata:[{retrievedUrl:sourceURL,urlRetrievalStatus:'URL_RETRIEVAL_STATUS_SUCCESS'}]}}],
 usageMetadata:{promptTokenCount:750,candidatesTokenCount:12,thoughtsTokenCount:30}
};

test('public plans and rechecks use mapped places and direct report sources without Search link extraction', async () => {
 const fetches = [];
 const fetchImpl = async url => { fetches.push(String(url)); throw Error('unexpected network request'); };
 for (const protocol of ['interactions', 'generate_content']) {
  // An old configuration must not bypass the public restriction.
  const env = {TRAILMIND_RELEASE_STAGE:'public', AI_PROVIDER:'google', GOOGLE_API_KEY:'offline',
   DYNAMIC_RESEARCH_USER_AGENT:'Offline fixture', DYNAMIC_WEB_RESEARCH_ENABLED:'true',
   DYNAMIC_WEB_RESEARCH_PROTOCOL:protocol, DYNAMIC_INTERACTIVE_WEB_RESEARCH_ENABLED:'true'};
  const deps = createDynamicDependencies({env, webResearchEnabled:true, fetchImpl, publicFetchImpl:fetchImpl});
  assert.equal(deps.skipInitialWebResearch, true);
  for (const name of ['researchWeb','currentInformation','sourceDocuments']) assert.equal(deps[name], undefined);
  for (const name of ['conditions','search','resolve','interact','reviewPlan','route']) assert.equal(typeof deps[name], 'function');
  const route = await planDynamicResearch({...request,researchMode:'web_and_map',locationName:'Fixture village'}, {
   skipInitialWebResearch:deps.skipInitialWebResearch, search:async()=>places, interact:async()=>answer,
   route:async()=>({accepted:true,statistics:{distanceMeters:12000},limitations:[]}),
   reviewPlan:async()=>({decision:'complete', summary:'Measured route to a selected stop.',remainingWishes:[],evidenceIds:[places[21].id]})
  });
  assert.equal(route.webResearchStatus, 'unavailable');
  assert.ok(route.limitations.some(text=>text.startsWith('Web sources were not checked')));
  assert.equal(route.counts.qualityReviews, 1);
  assert.equal(route.statistics.distanceMeters, 12000);
  const currentInformation = createCurrentInformationDependency({env, fetchImpl, publicFetchImpl:fetchImpl});
  assert.equal(currentInformation, undefined);
  const checked = await recheckConditions({path:[[165.01,-35.01],[165.02,-35.02]], plannedStartAt:null},
   deps.conditions, {currentInformation});
  assert.ok(checked.localConditions.sources.some(s=>s.state==='not_checked'));
  assert.equal(checked.localConditions.sources.some(s=>s.state==='checked'), false);
  assert.deepEqual(checked.localConditions.notices, []);
 }
 assert.deepEqual(fetches, []);
});

for (const [label, enabled, readDelay] of [
 ['skips grounding by default', false, 9_000],
 ['delivers verified web when both stages fit', true, 7_000],
 ['aborts URL readback past the shared phase cap', true, 9_000]
]) test(`interactive web research ${label}`, async t => {
 t.mock.timers.enable({apis:['Date','setTimeout']});
 const env = {AI_PROVIDER:'google',GOOGLE_API_KEY:'offline',DYNAMIC_RESEARCH_USER_AGENT:'Offline fixture',
  DYNAMIC_WEB_RESEARCH_PROTOCOL:'generate_content',...(enabled?{DYNAMIC_INTERACTIVE_WEB_RESEARCH_ENABLED:'true'}:{})};
 const webCalls = [], usage = [];
 const deps = createDynamicDependencies({env,webResearchEnabled:true,logger:{info:event=>usage.push(event)},
  fetchImpl:async(_url,init)=>{
   const {tools} = JSON.parse(init.body);
   const read = 'urlContext' in tools[0];
   assert.deepEqual(tools, read ? [{urlContext:{}}] : [{googleSearch:{}}]);
   webCalls.push(init.signal);
   return new Promise(resolve=>setTimeout(()=>resolve(Response.json(read?readPayload:searchPayload)),read?readDelay:12_000));
  }});
 const diagnostic = [];
 const {skipInitialWebResearch,researchWeb,currentInformation,phaseMaximumMs} = deps;
 assert.equal(typeof currentInformation, 'function');
 const planning = planDynamicResearch({...request,researchMode:'web_and_map',locationName:'Fixture village'}, {
  skipInitialWebResearch,researchWeb,phaseMaximumMs,search:async()=>places,interact:async()=>answer,
  route:async()=>({accepted:true,statistics:{distanceMeters:12000},limitations:[]}),
  reviewPlan:async()=>({decision:'complete', summary:'Measured route to a selected stop.',remainingWishes:[],evidenceIds:[places[21].id]})
 }, {now:Date.now,onPrivateDiagnostic:value=>diagnostic.push(value)});
 await tick();
 assert.equal(webCalls.length, enabled ? 1 : 0);
 if(enabled){
  t.mock.timers.tick(12_000);
  await tick();
  assert.equal(webCalls.length, 2);
  t.mock.timers.tick(Math.min(readDelay,8_000));
 }
 const route = await planning;
 assert.equal(route.statistics.distanceMeters,12000);
 assert.equal(route.counts.qualityReviews,1);
 if(!enabled){
  assert.deepEqual(usage,[]);
  assert.equal(route.counts.generations,2);
  assert.equal(route.webResearchStatus,'unavailable');
  assert.equal(safePrivateFailure(diagnostic[0].initialWebFailure).diagnosticReason,'interactive_web_research_disabled');
  assert.ok(route.limitations.some(text=>/^Web sources were not checked for this route\./.test(text)));
  assert.ok(!route.limitations.some(text=>/could not be verified/.test(text)));
 } else {
  assert.deepEqual(usage[0],{event:'provider_call_usage',provider:'google',phase:'web',call:'search',outcome:'response',
   inputTokens:700,outputTokens:40,thoughtTokens:90,searchQueries:2,searchCalls:null});
  assert.equal(usage[1].call,'url_read');
  assert.equal(usage[1].searchQueries,0);
  if(readDelay>8_000){
   assert.equal(webCalls[1].aborted,true);
   assert.equal(usage[1].outcome,'aborted');
   assert.equal(usage[1].inputTokens,null);
   assert.equal(route.webResearchStatus,'unavailable');
   assert.deepEqual(safePrivateFailure(diagnostic[0].initialWebFailure),{
    diagnosticCode:'research_timed_out',diagnosticStage:'planner_web',diagnosticReason:'web_phase_cap'
   });
   t.mock.timers.tick(1_000);
   await tick();
   assert.equal(usage.length,2);
  } else {
   assert.equal(usage[1].outcome,'response');
   assert.equal(route.webResearch.blocks[0].text,sourceText);
   assert.equal(route.webResearchStatus,undefined);
  }
 }
});
