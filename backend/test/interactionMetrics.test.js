import test from 'node:test';
import assert from 'node:assert/strict';
import {createGeminiResearchInteraction} from '../src/dynamicResearch/gemini.js';
import {planDynamicResearch,DYNAMIC_LIMITS} from '../src/dynamicResearch/planner.js';
import {createPlanningCallBudget} from '../src/dynamicResearch/callBudget.js';
import {safeInteractionMetrics,interactionUsageMetrics} from '../src/llmPlanning/adapters/interactionMetrics.js';
import {safePrivateProgress,safePrivateFailure,createPrivatePlanningLogger} from '../src/ownerAccess/privatePlanningDiagnostics.js';
const tick=()=>new Promise(resolve=>setImmediate(resolve));
const SECRET='PRIVATE_Ü_LOCATION_🧭_SIGNATURE';
const place={id:'osm:node:123456789',name:'Fixture hill',category:'viewpoint',coordinate:{latitude:57.21,longitude:-4.69},source:{provider:'openstreetmap',url:'https://www.openstreetmap.org/node/123456789',license:'ODbL-1.0'},facts:[{code:'mapped_category',value:'viewpoint'}],limitations:['Access is not verified.']};
const request={prompt:'Visit the hill and return',anchor:{latitude:57.2,longitude:-4.7},intent:{routeType:'loop',activityType:'hiking',targetDistanceKm:12},preferences:{desiredFeatures:['viewpoint']}};
const answer={status:'requires_action',steps:[{type:'function_call',id:'r',name:'route_itinerary',arguments:{placeIds:[place.id]}}]};
const usage={total_input_tokens:321,total_output_tokens:42,total_thought_tokens:0,provider_text:SECRET};
const route=async()=>({accepted:true,statistics:{distanceMeters:12000},limitations:[]});

test('exact UTF-8 transport bytes and actual thinking policy are private; usage is projected from documented fields only',async()=>{
 for(const model of ['gemini-3.8-flash','gemini-2.5-flash']){
  let body,calls=0;const reports=[];
  const interact=createGeminiResearchInteraction({apiKey:'offline',model,fetchImpl:async(_,init)=>{body=init.body;calls++;return Response.json({...answer,usage});}});
  await interact([{type:'user_input',content:[{type:'text',text:SECRET}]}],{onPrivateMetrics:x=>reports.push(x)});
  assert.equal(calls,1);assert.ok(Buffer.byteLength(body,'utf8')>body.length);
  assert.deepEqual(reports,[{requestBytes:Buffer.byteLength(body,'utf8'),callDeadlineMs:30000,thinkingMode:model==='gemini-3.8-flash'?'low':'provider_default'},{inputTokens:321,outputTokens:42,thoughtTokens:0}]);
  assert.ok(!JSON.stringify(reports).includes(SECRET));
 }
});

test('missing or malformed usage stays absent, valid zero is retained, no aliases or token estimates',()=>{
 for(const value of [undefined,null,[],SECRET,{}, {input_tokens:1,output_tokens:2,thought_tokens:3}])assert.deepEqual(interactionUsageMetrics(value),{});
 for(const n of [-1,0.5,NaN,Infinity,'123',null,1048577])assert.deepEqual(interactionUsageMetrics({total_input_tokens:n,total_output_tokens:n,total_thought_tokens:n}),{});
 assert.deepEqual(interactionUsageMetrics({total_input_tokens:1048576,total_output_tokens:65536,total_thought_tokens:65536}),{inputTokens:1048576,outputTokens:65536,thoughtTokens:65536});
 assert.deepEqual(interactionUsageMetrics({total_input_tokens:65537,total_output_tokens:65537,total_thought_tokens:65537}),{inputTokens:65537});
});

test('numeric bounds, closed modes and unknown fields are filtered again at both logging boundaries',()=>{
 const metrics={requestBytes:2097152,callDeadlineMs:30000,remainingPlannerMs:150000,effectiveDeadlineMs:30000,inputTokens:1048576,outputTokens:65536,thoughtTokens:65536,thinkingMode:'low'};
 const turn={turn:1,durationMs:20,...metrics,prompt:SECRET,coordinates:[57,-4],url:SECRET,signature:SECRET,usage:{message:SECRET}};
 const projected=safePrivateFailure({privatePlannerTurns:[turn],message:SECRET});
 assert.deepEqual(projected.diagnosticModelTurns,[{turn:1,durationMs:20,...metrics}]);
 const rows=[],logger=createPrivatePlanningLogger({info:x=>rows.push(x)});
 logger.info({event:'llm_first_planning_completed',diagnosticModelTurns:[turn],prompt:SECRET});
 assert.deepEqual(rows[0].diagnosticModelTurns,projected.diagnosticModelTurns);assert.ok(!JSON.stringify(rows).includes(SECRET));
 assert.deepEqual(safeInteractionMetrics({requestBytes:2097153,callDeadlineMs:30001,remainingPlannerMs:150001,effectiveDeadlineMs:30001,inputTokens:1048577,outputTokens:65537,thoughtTokens:65537,thinkingMode:SECRET}),{});
 assert.deepEqual(safeInteractionMetrics({requestBytes:0,callDeadlineMs:49,remainingPlannerMs:-1,effectiveDeadlineMs:-1}),{});
 for(const key of Object.keys(metrics).filter(k=>k!=='thinkingMode'))for(const value of [NaN,Infinity,1.5,'1',null])assert.deepEqual(safeInteractionMetrics({[key]:value}),{});
 for(const mode of ['provider_default','minimal','low','medium','high'])assert.equal(safeInteractionMetrics({thinkingMode:mode}).thinkingMode,mode);
 for(const n of [16,17])assert.equal(safePrivateProgress({privatePlannerTurns:Array.from({length:n},(_,i)=>({...turn,turn:i+1}))}).diagnosticModelTurns?.length,n===16?16:undefined);
});

test('successful planner keeps metrics private and snapshots remaining time before the response',async t=>{
 t.mock.timers.enable({apis:['setTimeout','Date']});let body,diagnostic;
 const interact=createGeminiResearchInteraction({apiKey:'offline',model:'gemini-3.8-flash',fetchImpl:async(_,init)=>{body=init.body;return new Promise(resolve=>setTimeout(()=>resolve(Response.json({...answer,usage})),1000));}});
 const p=planDynamicResearch(request,{search:async()=>[place],interact,route},{onPrivateDiagnostic:x=>{diagnostic=safePrivateProgress(x);}});
 await tick();t.mock.timers.tick(1000);const result=await p;
 assert.deepEqual(diagnostic.diagnosticModelTurns,[{turn:1,durationMs:1000,requestBytes:Buffer.byteLength(body),callDeadlineMs:30000,remainingPlannerMs:DYNAMIC_LIMITS.deadlineMs,effectiveDeadlineMs:30000,inputTokens:321,outputTokens:42,thoughtTokens:0,thinkingMode:'low'}]);
 for(const field of ['requestBytes','thinkingMode','inputTokens','diagnosticModelTurns','privatePlannerTurns'])assert.ok(!JSON.stringify(result).includes(field));
});

for(const deadlineMs of [DYNAMIC_LIMITS.deadlineMs,20000])test(`timeout preserves exact pre-request metrics, no usage, once charged; parent bound ${deadlineMs}`,async t=>{
 t.mock.timers.enable({apis:['setTimeout','Date']});let body,calls=0,routed=0,diagnostic;
 const budget=createPlanningCallBudget({google:11,graphhopper:3,selection:4});
 const interact=createGeminiResearchInteraction({apiKey:'offline',model:'gemini-3.8-flash',fetchImpl:async(_,init)=>{body=init.body;calls++;budget.reserveAttempt('google','itinerary');return new Promise(resolve=>setTimeout(()=>resolve(Response.json({...answer,usage})),31000));}});
 const p=planDynamicResearch(request,{callBudget:budget,search:async()=>[place],interact,route:async()=>{routed++;return route();}},{limits:{...DYNAMIC_LIMITS,deadlineMs},onPrivateDiagnostic:x=>{diagnostic=safePrivateProgress(x);}});
 let failure;const checked=assert.rejects(p,error=>{failure=safePrivateFailure(error);return error.code===(deadlineMs===20000?'research_timed_out':'timed_out');});
 await tick();t.mock.timers.tick(Math.min(deadlineMs,30000));await checked;
 const expected={turn:1,durationMs:Math.min(deadlineMs,30000),requestBytes:Buffer.byteLength(body),callDeadlineMs:30000,remainingPlannerMs:deadlineMs,effectiveDeadlineMs:Math.min(deadlineMs,30000),thinkingMode:'low'};
 assert.deepEqual(failure.diagnosticModelTurns,[expected]);assert.deepEqual(diagnostic.diagnosticModelTurns,[expected]);
 const rows=[];createPrivatePlanningLogger({info:x=>rows.push(x)}).info({event:'llm_first_planning_completed',...failure});assert.deepEqual(rows[0].diagnosticModelTurns,[expected]);
 t.mock.timers.tick(31000);await tick();assert.deepEqual(diagnostic.diagnosticModelTurns,[expected]);assert.equal(calls,1);assert.equal(routed,0);assert.equal(budget.snapshot().used.google,1);assert.equal(budget.snapshot().used.selection,1);
});

test('late metrics callbacks cannot mutate a finalized turn',async t=>{
 t.mock.timers.enable({apis:['setTimeout','Date']});let report,diagnostic;
 const p=planDynamicResearch(request,{search:async()=>[place],interact:async(_,options)=>{report=options.onPrivateMetrics;report({requestBytes:123,callDeadlineMs:30000,thinkingMode:'low'});return new Promise(()=>{});},route},{limits:{...DYNAMIC_LIMITS,deadlineMs:20000},onPrivateDiagnostic:x=>{diagnostic=x;}});
 const checked=assert.rejects(p,{code:'research_timed_out'});await tick();t.mock.timers.tick(20000);await checked;
 const before=structuredClone(diagnostic);report({requestBytes:999,inputTokens:42});assert.deepEqual(diagnostic,before);
});

test('throwing diagnostic consumer does not change transport success or missing usage',async()=>{
 let calls=0;const interact=createGeminiResearchInteraction({apiKey:'offline',model:'gemini-3.8-flash',fetchImpl:async()=>{calls++;return Response.json(answer);}});
 assert.deepEqual(await interact([],{onPrivateMetrics(){throw Error(SECRET);}}),answer);assert.equal(calls,1);
 const reports=[];await interact([],{onPrivateMetrics:x=>reports.push(x)});assert.deepEqual(reports[1],{});
});

test('closed usage events for Interactions grounding distinguish missing queries from zero', async () => {
 const {createGeminiWebResearch} = await import('../src/dynamicResearch/webResearch.js');
 const {operationalEvent} = await import('../src/operations/operationalEvents.js');
 const url = 'https://official.example.org/place';
 for (const queries of [undefined, [], [SECRET, SECRET]]) {
  const events = [];
  const logger = {info:event => events.push(operationalEvent({...event, prompt:SECRET, coordinates:[57,-4]}))};
  const payload = {status:'completed', usage, steps:[
   {type:'google_search_call', id:'search', arguments:{queries}},
   {type:'google_search_result', call_id:'search', result:[]},
   {type:'url_context_call', id:'url', arguments:{urls:[url]}},
   {type:'url_context_result', call_id:'url', result:[{url,status:'success'}]},
   {type:'model_output', content:[{type:'text',text:SECRET,annotations:[{type:'url_citation',url}]}]}
  ]};
  const research = createGeminiWebResearch({apiKey:'offline',model:'gemini-3.8-flash',logger,fetchImpl:async()=>Response.json(payload)});
  await research({...request,locationName:'Fixture village'});
  assert.equal(events.length,1);
  const {schemaVersion,eventName,level,timestamp,...record} = events[0];
  assert.equal(eventName,'provider_call_usage');
  assert.deepEqual(record,{provider:'google',phase:'web',call:'search',outcome:'response',
   inputTokens:321,outputTokens:42,thoughtTokens:0,searchQueries:queries?.length??null,searchCalls:1});
  assert.doesNotMatch(JSON.stringify(events), /PRIVATE|official.example.org/);
 }
 assert.equal(operationalEvent({event:'provider_call_usage',provider:SECRET,phase:'web',call:'search',outcome:'response'}), undefined);
});
