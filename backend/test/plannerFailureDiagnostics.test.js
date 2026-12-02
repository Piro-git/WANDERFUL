import test from 'node:test';import assert from 'node:assert/strict';
import {planDynamicResearch,DYNAMIC_LIMITS} from '../src/dynamicResearch/planner.js';
import {createGeminiResearchInteraction} from '../src/dynamicResearch/gemini.js';
import {createDynamicPlaceSearch,createNamedPlaceResolver} from '../src/dynamicResearch/places.js';
import {safePrivateFailure,createPrivatePlanningLogger} from '../src/ownerAccess/privatePlanningDiagnostics.js';
const secret='DO_NOT_LOG_PROMPT_ARGUMENT_SIGNATURE_ERROR';
const request={prompt:secret,anchor:{latitude:57.2,longitude:-4.7},intent:{routeType:'loop',activityType:'hiking',targetDistanceKm:15}};
const place={id:'osm:node:1',name:secret,coordinate:{latitude:57.21,longitude:-4.69},source:{provider:'openstreetmap',url:'https://www.openstreetmap.org/node/1'}};
const call=(id='s',name='search_places',args={radiusMeters:1000,kinds:['viewpoint']})=>({type:'function_call',id,name,arguments:args});
const route=()=>call('r','route_itinerary',{placeIds:[place.id]});
const resolve=(required=true)=>call('n','resolve_named_place',{name:'Source place',radiusMeters:1000,required});
async function failure(turns,{deps={},limits=DYNAMIC_LIMITS}={}){
 let index=0,searches=0,routes=0;
 const dependencies={interact:async()=>turns[index++]??{steps:[]},search:async()=>{searches++;return [place];},route:async()=>{routes++;throw Error('Unexpected route');},...deps};
 let error;try{await planDynamicResearch(request,dependencies,{limits});assert.fail('expected failure');}catch(e){error=e;}
 const projected=safePrivateFailure(error),rows=[];createPrivatePlanningLogger({info:x=>rows.push(x)}).info({event:'llm_first_planning_completed',...projected,message:secret,arguments:secret});
 assert.ok(!JSON.stringify(rows).includes(secret));assert.equal(rows[0].diagnosticStage,projected.diagnosticStage);assert.notEqual(projected.diagnosticStage,'unclassified');assert.equal(routes,0);
 return {d:rows[0],searches,error};
}
const response=steps=>({steps});
for(const [name,turns,code,stage,reason] of [
 ['null step',[response([null])],'invalid_model_response','planner_interaction_response','step_shape'],
 ['wrong steps',[{steps:{}}],'invalid_model_response','planner_interaction_response','step_shape'],
 ['oversized steps',[response(Array(41).fill({type:'thought'}))],'invalid_model_response','planner_interaction_response','step_shape'],
 ['text only',[response([{type:'model_output',content:[{type:'text',text:secret}]}])],'model_did_not_finish_route','planner_interaction_response','no_function_call'],
 ['missing ID',[response([call(undefined)])].map(x=>({steps:x.steps.map(c=>({...c,id:null}))})),'invalid_tool_call','planner_tool_validation','missing_or_invalid_id'],
 ['duplicate siblings',[response([call(),call()])],'invalid_tool_call','planner_tool_validation','duplicate_id'],
 ['prior ID replay',[response([call()]),response([call()])],'invalid_tool_call','planner_tool_validation','duplicate_id'],
 ['terminal sibling',[response([call(),route()])],'invalid_tool_call','planner_tool_validation','terminal_siblings'],
 ['unknown tool',[response([call('s',secret,{secret})])],'unknown_research_tool','planner_tool_validation','unknown_tool'],
 ['string JSON arguments',[response([call('s','search_places',JSON.stringify({radiusMeters:1000,kinds:['viewpoint']}))])],'invalid_tool_arguments','planner_tool_arguments','search_schema'],
 ['foreign coordinate',[response([call('s','search_places',{radiusMeters:1000,kinds:['viewpoint'],anchor:secret})])],'invalid_tool_arguments','planner_tool_arguments','search_schema'],
 ['bad kind',[response([call('s','search_places',{radiusMeters:1000,kinds:[secret]})])],'invalid_tool_arguments','planner_tool_arguments','search_schema'],
 ['bad radius',[response([call('s','search_places',{radiusMeters:1,kinds:['viewpoint']})])],'invalid_tool_arguments','planner_tool_arguments','search_schema'],
 ['bad resolve',[response([call('s','resolve_named_place',{radiusMeters:1000,name:'  '+secret})])],'invalid_tool_arguments','planner_tool_arguments','resolve_schema'],
 ['bad required resolve',[response([call('s','resolve_named_place',{radiusMeters:20001,name:'Source place',required:true})])],'invalid_tool_arguments','planner_tool_arguments','resolve_schema'],
 ['bad optional resolve',[response([call('s','resolve_named_place',{radiusMeters:20001,name:'Source place',required:false})])],'invalid_tool_arguments','planner_tool_arguments','resolve_schema'],
 ['undisclosed ID',[response([route()])],'unread_or_unknown_place_id','planner_tool_arguments','route_ids'],
 ['duplicate route IDs',[response([call()]),response([call('r','route_itinerary',{placeIds:[place.id,place.id]})])],'unread_or_unknown_place_id','planner_tool_arguments','route_ids']
])test('pre-route closed diagnosis: '+name,async()=>{
 // A required lookup (required true or omitted) gets no repair turn: it fails at once.
 const repairable=code==='invalid_tool_arguments'&&!['bad resolve','bad required resolve'].includes(name);
 const attempts=repairable?[...turns,response([{...turns[0].steps[0],id:'repair'}])]:turns;
 const {d,searches}=await failure(attempts);
 assert.equal(d.diagnosticCode,code);assert.equal(d.diagnosticStage,stage);assert.equal(d.diagnosticReason,reason);
 if(code==='invalid_tool_arguments'){
  assert.equal(d.diagnosticCount_generations,repairable?2:1);
  assert.equal(d.diagnosticCount_toolCalls,repairable?2:1);
 }
 if(code==='invalid_tool_arguments'||name==='duplicate siblings'||name==='terminal sibling')assert.equal(searches,0);
});
for(const [name,deps,turns,code,stage,reason] of [
 ['search malformed',{search:async()=>({})},[response([call()])],'invalid_place_evidence','planner_search_result','search_result_shape'],
 ['search record',{search:async()=>[{...place,coordinate:{latitude:91,longitude:0}}]},[response([call()])],'invalid_place_evidence','planner_search_result','place_record'],
 ['resolve state',{resolve:async()=>({state:'invented'})},[response([resolve()])],'invalid_place_evidence','planner_resolve_result','resolution_state'],
 ['resolve record',{resolve:async()=>({state:'resolved',place:null})},[response([resolve()])],'invalid_place_evidence','planner_resolve_result','place_record'],
 ['unexpected interaction',{interact:async()=>{throw new TypeError(secret);}},[],'planner_unexpected_failure','planner_interaction_http',undefined],
 ['unexpected lookup',{search:async()=>{throw new Error(secret);}},[response([call()])],'planner_unexpected_failure','planner_search',undefined],
 ['lookup unavailable',{search:async()=>{throw Object.assign(Error(secret),{code:'provider_unavailable'});}},[response([call()])],'provider_unavailable','planner_search',undefined]
])test('pre-route dependency diagnosis: '+name,async()=>{const {d}=await failure(turns,{deps});assert.equal(d.diagnosticCode,code);assert.equal(d.diagnosticStage,stage);assert.equal(d.diagnosticReason,reason);});
test('exact held/used budget and history cap are distinguished before further model IO',async()=>{
 const {d}=await failure([response([call()])],{limits:{...DYNAMIC_LIMITS,generations:1}});assert.equal(d.diagnosticCode,'research_budget_exhausted');assert.equal(d.diagnosticBudget,'generations');assert.equal(d.diagnosticBudget_used,1);assert.equal(d.diagnosticBudget_limit,1);assert.equal(d.diagnosticCount_routes,0);
 const h=await failure([],{limits:{...DYNAMIC_LIMITS,historyBytes:1}});assert.equal(h.d.diagnosticCode,'research_history_limit');assert.equal(h.d.diagnosticStage,'planner_history');
 const t=await failure([response([call()]),response([resolve()])],{limits:{...DYNAMIC_LIMITS,toolCalls:1}});assert.equal(t.d.diagnosticStage,'planner_tool_budget');assert.equal(t.d.diagnosticBudget,'toolCalls');
});
test('review reservation cannot be stolen by extra planning turns',async()=>{
 const {d}=await failure([response([call()]),response([route()])],{deps:{currentInformation:async()=>{},reviewPlan:async()=>{}},limits:{...DYNAMIC_LIMITS,generations:5}});
 assert.equal(d.diagnosticCode,'research_no_acceptable_route');assert.equal(d.diagnosticStage,'planner_turn_budget');assert.equal(d.diagnosticReason,'selection_route_reserve');assert.equal(d.diagnosticBudget_used,1);assert.equal(d.diagnosticBudget_held,4);assert.equal(d.diagnosticBudget_limit,5);assert.equal(d.diagnosticCount_routes,0);assert.equal(d.diagnosticCount_generations,1);
});
test('places adapters label malformed source responses without arbitrary error text',async()=>{
 for(const [name,make,args] of [['search',createDynamicPlaceSearch,{radiusMeters:1000,kinds:['viewpoint']}],['resolve',createNamedPlaceResolver,{radiusMeters:1000,name:'Source place'}]]){
 const adapter=make({userAgent:'Offline fixture',fetchImpl:async()=>Response.json({remark:secret})});
 await assert.rejects(adapter({anchor:request.anchor,...args}),e=>{const d=safePrivateFailure(e);assert.equal(d.diagnosticCode,'invalid_place_evidence');assert.equal(d.diagnosticStage,'planner_'+name+'_response');assert.ok(!JSON.stringify(d).includes(secret));return true;});
 }
});
test('documented requires_action preserves raw steps; invalid lifecycle makes no tool call',async()=>{
 const steps=[{type:'thought',signature:secret},call()];
 for(const status of ['requires_action','completed','failed','in_progress','cancelled','incomplete','queued',null,secret]){
 const interact=createGeminiResearchInteraction({apiKey:'synthetic',model:'gemini-3.8-flash',fetchImpl:async()=>Response.json({status,steps})});
 if(status==='requires_action')assert.deepEqual((await interact([])).steps,steps);
 else await assert.rejects(interact([]),e=>{const d=safePrivateFailure(e);assert.equal(d.diagnosticReason,'interaction_status');assert.ok(!JSON.stringify(d).includes(secret));return true;});
 }
});
test('diagnostic projection closes every new field and counters',()=>{
 const rows=[],log=createPrivatePlanningLogger({info:v=>rows.push(v)});
 const d=safePrivateFailure({code:secret,privatePlannerStage:'planner_search',privatePlannerTool:secret,privatePlannerReason:secret,privatePlannerCounts:{generations:999,places:secret},privatePlannerBudget:{name:secret,used:1},message:secret,stack:secret});
 assert.equal(d.diagnosticCode,'planner_unexpected_failure');log.info({event:'llm_first_planning_completed',...d,diagnosticTool:secret,diagnosticReason:secret,diagnosticBudget:secret,diagnosticCount_generations:999,diagnosticCount_places:secret});
 assert.deepEqual(rows,[{event:'llm_first_planning_completed',diagnosticCode:'planner_unexpected_failure',diagnosticStage:'planner_search'}]);
});

test('a search past its budget is model feedback and stays visible in the failure diagnosis',async()=>{
 const turns=[response([call()]),response([call('s2','search_places',{radiusMeters:2000,kinds:['peak']})]),response([call('s3','search_places',{radiusMeters:3000,kinds:['lake']})])];
 const {d,searches}=await failure(turns);assert.equal(searches,2);assert.equal(d.diagnosticCode,'model_did_not_finish_route');assert.equal(d.diagnosticBudget,'searches');assert.equal(d.diagnosticBudget_used,2);assert.equal(d.diagnosticBudget_limit,2);
});
test('ambiguous and absent named identities remain unavailable, never routing invented IDs',async()=>{
 for(const state of ['ambiguous','no_match_in_region']){
 const {d}=await failure([response([resolve(false)]),response([route()])],{deps:{resolve:async()=>({state})}});
 assert.equal(d.diagnosticCode,'unread_or_unknown_place_id');assert.equal(d.diagnosticCount_places,0);
 }
});
test('after a source outage existing inspected identities survive and lookup circuit stays closed',async()=>{
 let lookups=0,turn=0,routes=0;
 const deps={search:async()=>[place],resolve:async()=>{lookups++;throw Object.assign(new Error(secret),{code:'provider_unavailable'});},
 interact:async history=>{turn++;if(turn===1)return response([call()]);if(turn===2)return response([resolve(false)]);if(turn===3)return response([call('n2','resolve_named_place',{name:'Another source name',radiusMeters:1000,required:false})]);assert.ok(JSON.stringify(history).includes('source_temporarily_unavailable'));return response([route()]);},
 route:async()=>{routes++;return {accepted:true,statistics:{distanceMeters:15000},limitations:[]};}};
 const result=await planDynamicResearch(request,deps);assert.equal(lookups,1);assert.equal(routes,1);assert.equal(result.places[0].id,place.id);
});
