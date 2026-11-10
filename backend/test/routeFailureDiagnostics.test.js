import test from 'node:test';
import assert from 'node:assert/strict';
import {planDynamicResearch,DYNAMIC_LIMITS} from '../src/dynamicResearch/planner.js';
import {safePrivateFailure,safePrivateProgress,createPrivatePlanningLogger} from '../src/ownerAccess/privatePlanningDiagnostics.js';
const secret='PRIVATE_PROMPT_URL_COORDINATES_MODEL_PROSE';
const request={prompt:secret,anchor:{latitude:57.2,longitude:-4.7},intent:{routeType:'loop',activityType:'hiking',targetDistanceKm:15}};
const place={id:'osm:node:1',name:secret,coordinate:{latitude:57.21,longitude:-4.69},source:{provider:'openstreetmap',url:'https://www.openstreetmap.org/node/1'}};
const statistics={distanceMeters:21000,durationSeconds:14400,elevationGainMeters:450,arbitrary:secret};
async function run({reasonCode='soft_distance_deviation',stats=statistics,limits={},decision=null}={}){
 let turns=0,routes=0,reviews=0;
 const deps={search:async()=>[place],interact:async()=>({steps:[++turns===1?
  {type:'function_call',id:'s',name:'search_places',arguments:{radiusMeters:1000,kinds:['viewpoint']}}:
  {type:'function_call',id:'r',name:'route_itinerary',arguments:{placeIds:[place.id]}}]}),
  route:async()=>{routes++;return {accepted:decision!==null,reasonCode,statistics:stats,arbitrary:secret};},
  reviewPlan:async()=>{reviews++;return {decision,summary:secret,remainingWishes:[],evidenceIds:[]};}};
 let error;try{await planDynamicResearch(request,deps,{limits:{...DYNAMIC_LIMITS,routes:1,...limits}});}catch(e){error=e;}
 assert.ok(error);const projected=safePrivateFailure(error),rows=[];
 createPrivatePlanningLogger({info:value=>rows.push(value)}).info({event:'llm_first_planning_completed',...projected});
 assert.ok(!JSON.stringify(rows).includes(secret));assert.deepEqual(rows[0],{event:'llm_first_planning_completed',...projected});
 return {d:rows[0],routes,reviews};
}
const routerReasons=['too_many_places','hard_constraint_evidence_unavailable','access_excluded','route_connection_not_found','malformed_geometry','activity_profile_mismatch','route_type_mismatch','invalid_provider_provenance','routing_failure','invalid_statistics','waypoint_snap_unavailable','waypoint_snap_exceeded','waypoint_not_reached','waypoint_order_invalid','target_distance_deviation','excessive_detour','excessive_backtracking','implausible_coordinate','loop_shape_invalid','point_to_point_shape_invalid','difficulty_evidence_conflict','access_evidence_conflict','place_approach_too_far','hard_constraint_exceeded','road_evidence_unavailable','road_exclusion_unverified','road_evidence_incomplete','repeated_path_excluded','soft_distance_deviation'];
for(const reasonCode of routerReasons)test('terminal router reason survives both private boundaries: '+reasonCode,async()=>{
 const {d,routes,reviews}=await run({reasonCode,stats:null});
 assert.equal(d.diagnosticCode,'research_no_acceptable_route');assert.equal(d.diagnosticStage,'planner_route');
 assert.equal(d.diagnosticRouteSource,'router');assert.equal(d.diagnosticRouteReason,reasonCode);
 assert.equal(d.diagnosticRevisionBlockedBy,'routes_exhausted');assert.equal(d.diagnosticCount_routes,1);
 assert.equal(d.diagnosticRouteDistanceMeters,undefined);assert.equal(d.diagnosticRouteDistanceDeviationMeters,undefined);
 assert.equal(routes,1);assert.equal(reviews,0);
});
test('single route cap preserves validated measurements and signed target deviation without another call',async()=>{
 const {d,routes}=await run();assert.equal(routes,1);assert.equal(d.diagnosticRouteDistanceMeters,21000);
 assert.equal(d.diagnosticRouteDurationSeconds,14400);assert.equal(d.diagnosticRouteElevationGainMeters,450);
 assert.equal(d.diagnosticRouteTargetDistanceMeters,15000);assert.equal(d.diagnosticRouteDistanceDeviationMeters,6000);
});
for(const [limits,blockedBy] of [[{routes:2,generations:3},'generations_exhausted'],[{routes:2,toolCalls:2},'tool_calls_exhausted'],[{routes:2,deadlineMs:1000},'deadline_insufficient']])test('terminal revision blocker: '+blockedBy,async()=>{
 const {d,routes}=await run({limits});assert.equal(d.diagnosticRevisionBlockedBy,blockedBy);assert.equal(routes,1);
});
test('quality decision is separate from router rejection: reject',async()=>{
 const {d,routes,reviews}=await run({decision:'reject'});assert.equal(d.diagnosticStage,'planner_quality');assert.equal(d.diagnosticRouteSource,'quality_review');
 assert.equal(d.diagnosticRouteReason,'quality_rejected');assert.equal(d.diagnosticRevisionBlockedBy,'routes_exhausted');assert.equal(routes,1);assert.equal(reviews,1);
});
test('quality rejection can occur with revision available',async()=>{
 assert.equal((await run({decision:'reject',limits:{routes:2}})).d.diagnosticRevisionBlockedBy,'available');
});
// A revise request that can no longer be served is not a usable final answer: the
// measured route is delivered and only the closed fallback reason is logged.
for(const limits of [{},{routes:2,qualityReviews:1}])test('a final revise keeps the measured route: '+JSON.stringify(limits),async()=>{
 let progress,reviews=0,turns=0;
 const deps={search:async()=>[place],interact:async()=>({steps:[++turns===1?
  {type:'function_call',id:'s',name:'search_places',arguments:{radiusMeters:1000,kinds:['viewpoint']}}:
  {type:'function_call',id:'r',name:'route_itinerary',arguments:{placeIds:[place.id]}}]}),
  route:async()=>({accepted:true,statistics}),reviewPlan:async()=>{reviews++;return {decision:'revise',summary:secret,remainingWishes:[],evidenceIds:[]};}};
 const result=await planDynamicResearch(request,deps,{limits:{...DYNAMIC_LIMITS,routes:1,...limits},onPrivateDiagnostic:v=>{progress=safePrivateProgress(v);}});
 assert.equal(result.qualityReview.reviewedBy,'application');assert.equal(reviews,1);
 assert.equal(progress.diagnosticQualityFallback,'quality_revision_at_final_review');assert.ok(!JSON.stringify(result.qualityReview).includes(secret));
});
test('selection reservation fails before another model turn without fabricated route measurements',async()=>{
 const {d,routes}=await run({limits:{generations:2}});assert.equal(d.diagnosticStage,'planner_turn_budget');assert.equal(d.diagnosticReason,'selection_route_reserve');assert.equal(d.diagnosticBudget_used,1);assert.equal(d.diagnosticBudget_held,1);assert.equal(d.diagnosticBudget_limit,2);assert.equal(d.diagnosticCount_generations,1);assert.equal(d.diagnosticRouteSource,undefined);
 assert.equal(d.diagnosticRouteReason,undefined);assert.equal(d.diagnosticRouteDistanceMeters,undefined);assert.equal(d.diagnosticCount_routes,0);assert.equal(routes,0);
});
test('official restriction remains a separate closed source',async()=>{
 const {d}=await run({reasonCode:'active_official_restriction'});assert.equal(d.diagnosticRouteSource,'local_conditions');assert.equal(d.diagnosticRouteReason,'active_official_restriction');
});
test('unknown reason, arbitrary values and nonfinite measurements are redacted twice',async()=>{
 const {d}=await run({reasonCode:secret});assert.equal(d.diagnosticRouteReason,undefined);assert.equal(d.diagnosticRouteDistanceMeters,undefined);
 const invalid=await run({stats:{distanceMeters:Infinity,durationSeconds:'14400',elevationGainMeters:-1}});
 for(const field of ['DistanceMeters','DurationSeconds','ElevationGainMeters','DistanceDeviationMeters'])assert.equal(invalid.d['diagnosticRoute'+field],undefined);
 const rows=[],logger=createPrivatePlanningLogger({info:v=>rows.push(v)});
 logger.info({event:'llm_first_planning_completed',diagnosticRouteSource:'router',diagnosticRouteReason:secret,diagnosticRevisionBlockedBy:secret,diagnosticRouteDistanceMeters:21000,raw:secret});
 assert.deepEqual(rows,[{event:'llm_first_planning_completed',diagnosticRouteSource:'router'}]);
 logger.info({event:'llm_first_planning_completed',diagnosticRouteSource:'router',diagnosticRouteReason:'quality_rejected',diagnosticRouteDistanceMeters:21000});
 assert.equal(rows[1].diagnosticRouteReason,undefined);
 logger.info({event:'llm_first_planning_completed',diagnosticRouteSource:'router',diagnosticRouteReason:'soft_distance_deviation',diagnosticRouteDistanceMeters:NaN,diagnosticRouteDurationSeconds:3e8,diagnosticRouteElevationGainMeters:secret,diagnosticRouteTargetDistanceMeters:-1,diagnosticRouteDistanceDeviationMeters:Infinity});
 assert.deepEqual(rows[2],{event:'llm_first_planning_completed',diagnosticRouteSource:'router',diagnosticRouteReason:'soft_distance_deviation'});
});

test('early geometry failures never acquire provider measurements',async()=>{
 const {d}=await run({reasonCode:'invalid_statistics'});assert.equal(d.diagnosticRouteReason,'invalid_statistics');
 assert.equal(d.diagnosticRouteDistanceMeters,undefined);assert.equal(d.diagnosticRouteDistanceDeviationMeters,undefined);
});

test('the last review cannot request another route and exhaust the later review reservation guard',async()=>{
 let turns=0,routes=0,reviews=0,progress;
 const limits=Object.freeze({...DYNAMIC_LIMITS,qualityReviews:1,routes:2});
 const deps=Object.freeze({search:async()=>[place],interact:async()=>{
  turns++;assert.equal(turns,1,'initial source discovery permits an immediate routing turn');
  return {steps:[{type:'function_call',id:'route','name':'route_itinerary',arguments:{placeIds:[place.id]}}]};
 },route:async()=>{routes++;return {accepted:true,statistics:{distanceMeters:15000}};},
 reviewPlan:async context=>{
  reviews++;assert.equal(context.remainingQualityReviews,0);assert.equal(context.canRevise,false);assert.equal(context.finalReview,true);
  return {decision:'revise',summary:'Another route requested at the review ceiling.',remainingWishes:[],evidenceIds:[]};
 }});
 const result=await planDynamicResearch({...request,preferences:{desiredFeatures:['viewpoint']}},deps,{limits,onPrivateDiagnostic:v=>{progress=safePrivateProgress(v);}});
 assert.equal(result.accepted,true);assert.equal(result.qualityReview.reviewedBy,'application');
 assert.equal(result.counts.qualityReviews,1);assert.equal(result.counts.generations,2);
 assert.equal(turns,1);assert.equal(routes,1);assert.equal(reviews,1);
 assert.equal(progress.diagnosticQualityFallback,'quality_revision_at_final_review');
});
