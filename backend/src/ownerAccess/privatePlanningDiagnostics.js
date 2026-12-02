import {INTENT_DIAGNOSTIC_CODES,INTENT_DIAGNOSTIC_STAGES,intentFailureFields,privateIntentLogFields} from '../intentDiagnostics.js';
import {safeInteractionMetrics,safeProviderUsageEvent} from '../llmPlanning/adapters/interactionMetrics.js';
import {safeProviderRejection} from '../llmPlanning/adapters/providerRejectionDiagnostics.js';
import {safeWaypointFailure,safeWaypointTarget,safeWaypointFailures,safeSelectedStops} from '../llmPlanning/waypointFailureEvidence.js';
import {safeBacktrackingEvidence} from '../llmPlanning/backtrackingGeometry.js';
import {GEOMETRY_FAILURE_CAUSES} from '../llmPlanning/llmFirstPlanningOrchestrator.js';
const GEOMETRY_CAUSES=new Set(GEOMETRY_FAILURE_CAUSES);
// Private-lane diagnostics: closed enums/numbers only, no arbitrary error/message/body.
const CODES=new Set([...INTENT_DIAGNOSTIC_CODES,'routing_unavailable','invalid_model_response','model_did_not_finish_route','invalid_tool_call','invalid_tool_arguments','invalid_place_evidence','unknown_research_tool','research_history_limit','unread_or_unknown_place_id','request_cancelled','invalid_research_request','invalid_research_limits','research_configuration_missing','invalid_access_evidence','invalid_route_evaluation','active_official_restriction','planner_unexpected_failure','configuration_missing','cancelled','timed_out','rate_limited','provider_rejected','provider_unavailable','redirect_rejected','invalid_content_type','response_too_large','invalid_response','web_research_unverified','web_research_unavailable','research_budget_exhausted','research_timed_out','invalid_route_evidence','quality_review_unavailable','invalid_quality_review','research_no_acceptable_route','invalid_request','route_session_invalid','route_session_expired','route_session_exhausted','app_attest_rate_limited']);
const PLANNER_STAGES=new Set(['planner_search_request','planner_search_http','planner_search_response','planner_resolve_request','planner_resolve_http','planner_resolve_response','planner_context','planner_web','planner_access','planner_turn_budget','planner_history','planner_interaction_http','planner_interaction_response','planner_tool_validation','planner_tool_budget','planner_tool_arguments','planner_lookup_budget','planner_search','planner_search_result','planner_resolve','planner_resolve_result','planner_route_budget','planner_route','planner_current_information','planner_route_evidence','planner_quality','planner_finalization','planner_tool_result']);
const TOOLS=new Set(['search_places','resolve_named_place','route_itinerary']);
const REASONS=new Set(['step_shape','no_function_call','terminal_siblings','missing_or_invalid_id','duplicate_id','unknown_tool','search_schema','resolve_schema','search_result_shape','place_record','resolution_state','route_ids','review_reservation','optional_route_retry_unavailable','interaction_status','required_place_unresolved','required_place_omitted','required_place_unreachable','selection_lookup_reserve','selection_route_reserve','finalization_reserve','web_phase_cap','interactive_web_research_disabled','call_limit_reached','quality_revision_capacity']);
const BUDGETS=new Set(['google','graphhopper','selection','initialResearch','currentInformation','quality','intent','geocode','route','generations','toolCalls','searches','resolutions','routes','qualityReviews','currentInformationGenerations','currentInformationSources','accessChecks','localSources','sourceDocuments','enrichments','photos']);
const COUNTERS={generations:16,toolCalls:20,searches:2,resolutions:3,routes:5,places:400};
const STAGES=new Set([...INTENT_DIAGNOSTIC_STAGES,...PLANNER_STAGES,'web_generate_http','web_generate_validation','web_generate_read_http','web_generate_read_validation','web_action_http','web_action_validation','web_search_http','web_search_validation','web_page_validation','web_followup_http','web_followup_validation']);
const VALIDATION_REASONS=new Set(['quality_shape','quality_partial_without_wishes','quality_unsupported_assurance','quality_unknown_evidence','quality_no_function_call','research_action_invalid','provider_not_completed','model_output_failed','provider_steps_invalid', 'search_call_invalid', 'search_queries_missing', 'search_result_invalid', 'search_suggestions_missing', 'search_suggestions_invalid', 'page_call_invalid', 'page_result_invalid', 'model_content_invalid', 'answer_text_invalid', 'annotation_list_invalid', 'citation_url_invalid', 'citation_title_invalid', 'citation_range_missing', 'citation_range_invalid', 'grounded_text_missing', 'search_evidence_missing', 'source_page_evidence_missing', 'web_limits_exceeded', 'unicode_invalid', 'web_envelope_invalid']);
const PROVIDER_STATUSES=new Set(['completed','in_progress','requires_action','failed','cancelled','incomplete','budget_exceeded','queued','unrecognized']);
const FINISH_REASONS=new Set(['STOP','MAX_TOKENS','SAFETY','RECITATION','LANGUAGE','OTHER','BLOCKLIST','PROHIBITED_CONTENT','SPII','MALFORMED_FUNCTION_CALL','UNEXPECTED_TOOL_CALL','TOO_MANY_TOOL_CALLS','MISSING_THOUGHT_SIGNATURE','MALFORMED_RESPONSE','ESCALATION','MISSING','UNRECOGNIZED']);
const QUERY_STATES=new Set(['unavailable','absent','invalid_type','over_limit','empty','invalid_entries','present']);
const ATTRIBUTION_STATES=new Set(['absent','invalid_type','over_limit','empty','present']);
const PAGE_RESULT_REASONS=new Set(['invalid_metadata','invalid_url','invalid_status','request_mismatch','unrequested_url','duplicate_url']);
const RESEARCH_LIMITS=new Set(['cited_blocks','text_characters','citation_count','readback_sources']);
const PROVIDERS=new Set(['google','graphhopper']);
const PHASES=new Set(['intent','web_grounding','page_read','place_routing','graphhopper']);
// These are validator enum values, never arbitrary provider/model explanations.
const ROUTE_REASONS=new Set(['too_many_places','hard_constraint_evidence_unavailable','access_excluded','route_connection_not_found','malformed_geometry','activity_profile_mismatch','route_type_mismatch','invalid_provider_provenance','routing_failure','invalid_statistics','waypoint_snap_unavailable','waypoint_snap_exceeded','waypoint_not_reached','waypoint_order_invalid','target_distance_deviation','excessive_detour','excessive_backtracking','backtracking_evidence_unavailable','implausible_coordinate','loop_shape_invalid','point_to_point_shape_invalid','difficulty_evidence_conflict','access_evidence_conflict','place_approach_too_far','hard_constraint_exceeded','road_evidence_unavailable','road_exclusion_unverified','road_evidence_incomplete','repeated_path_excluded','soft_distance_deviation']);
const ROUTE_PROVIDER_FAILURES=new Set(['routing_unavailable','route_timed_out','routing_rate_limited']);
const MEASURED_ROUTE_REASONS=new Set(['place_approach_too_far','hard_constraint_exceeded','road_evidence_unavailable','road_exclusion_unverified','road_evidence_incomplete','repeated_path_excluded','soft_distance_deviation']);
const REVISION_BLOCKERS=new Set(['call_capacity_exhausted','routes_exhausted','candidate_set_exhausted','quality_reviews_exhausted','generations_exhausted','tool_calls_exhausted','deadline_insufficient','available']);
const ROUTE_NUMBERS={diagnosticRouteDistanceMeters:[0,1e7],diagnosticRouteDurationSeconds:[0,3e7],diagnosticRouteElevationGainMeters:[0,1e6],diagnosticRouteTargetDistanceMeters:[1,1e7],diagnosticRouteDistanceDeviationMeters:[-1e7,1e7]};
function privateRouteFields(value){
 const out={},source=value?.diagnosticRouteSource,reason=value?.diagnosticRouteReason;
 if(!['router','local_conditions','quality_review','review_reservation'].includes(source))return out;
 out.diagnosticRouteSource=source;
 const validReason=source==='router'?ROUTE_REASONS.has(reason):source==='local_conditions'?reason==='active_official_restriction':source==='quality_review'?['quality_rejected','quality_revision_requested'].includes(reason):false;
 if(validReason)out.diagnosticRouteReason=reason;
 if(REVISION_BLOCKERS.has(value.diagnosticRevisionBlockedBy))out.diagnosticRevisionBlockedBy=value.diagnosticRevisionBlockedBy;
 // Early geometry failures have no validated statistics; never project a raw provider value.
 const measured=validReason&&(source!=='router'||MEASURED_ROUTE_REASONS.has(reason));
 if(measured)for(const [key,[min,max]] of Object.entries(ROUTE_NUMBERS)){
  const n=value[key];if(Number.isFinite(n)&&n>=min&&n<=max)out[key]=n;
 }
 return out;
}
const TIMED_PHASES=new Set(['web','model','search','resolve','route','conditions','currentInformation','quality','access','evidence','media']);
// Why a measured route was delivered with the application's own assessment.
const QUALITY_FALLBACKS=new Set([...VALIDATION_REASONS].filter(r=>r.startsWith('quality_')).concat(['quality_revision_at_final_review','revision_unfinished_previous_route','quality_review_failed','invalid_quality_review','research_timed_out','timed_out','rate_limited','provider_rejected','provider_unavailable','invalid_response','response_too_large','research_budget_exhausted']));
export function safePrivateProgress(value) {
 const out={},attempts=value?.privatePlannerAttempts??value?.diagnosticRouteAttempts,phases=value?.privatePlannerPhaseDurations??value?.diagnosticPhaseDurations;
 if(Array.isArray(attempts)&&attempts.length<=5) {
  const rows=[];
  for(const row of attempts) {
   if(!row||!Number.isInteger(row.attempt)||row.attempt<1||row.attempt>5||typeof row.accepted!=='boolean'||!Number.isFinite(row.durationMs)||row.durationMs<0||row.durationMs>150000)continue;
   const result={attempt:row.attempt,accepted:row.accepted,durationMs:Math.round(row.durationMs)};
   if(!row.accepted&&ROUTE_REASONS.has(row.reasonCode))result.reasonCode=row.reasonCode;
   if(!row.accepted&&ROUTE_PROVIDER_FAILURES.has(row.providerFailure))result.providerFailure=row.providerFailure;
   if(result.reasonCode==='malformed_geometry'&&GEOMETRY_CAUSES.has(row.geometryCause))result.geometryCause=row.geometryCause;
   const evidence=!row.accepted&&ROUTE_REASONS.has(row.reasonCode)?safeBacktrackingEvidence(row.backtrackingEvidence):null;
   if(evidence&&evidence.ratio>evidence.threshold)result.backtrackingEvidence=evidence;
   const waypoint=!row.accepted?safeWaypointFailure(row.waypointEvidence,row.reasonCode):null;
   if(waypoint){result.waypointEvidence=waypoint;const target=safeWaypointTarget(row.targetEvidence);if(target)result.targetEvidence=target;}
   const selectedStops=safeSelectedStops(row.selectedStops,row.attempt);
   if(selectedStops)result.selectedStops=selectedStops;
   const failures=!row.accepted&&ROUTE_REASONS.has(row.reasonCode)?safeWaypointFailures(row.waypointFailures):null;
   if(failures&&selectedStops&&failures.every(f=>f.count===selectedStops.length+2))result.waypointFailures=failures;
   rows.push(result);
  }
  if(rows.length)out.diagnosticRouteAttempts=rows;
 }
 const turns=value?.privatePlannerTurns??value?.diagnosticModelTurns;
 if(Array.isArray(turns)&&turns.length<=16) {
  const filtered=turns.filter(t=>Number.isInteger(t?.turn)&&t.turn>=1&&t.turn<=16&&Number.isFinite(t.durationMs)&&t.durationMs>=0&&t.durationMs<=150000).map(t=>({turn:t.turn,durationMs:Math.round(t.durationMs),...safeInteractionMetrics(t)}));
  if(filtered.length)out.diagnosticModelTurns=filtered;
 }
 if(phases&&typeof phases==='object'&&!Array.isArray(phases)) {
  const filtered={};for(const phase of TIMED_PHASES){const duration=phases[phase];if(Number.isFinite(duration)&&duration>=0&&duration<=150000)filtered[phase]=Math.round(duration);}
  if(Object.keys(filtered).length)out.diagnosticPhaseDurations=filtered;
 }
 const variants=value?.privateVariantSummary??(Object.hasOwn(value??{},'diagnosticVariantAttempts')?{attempted:value.diagnosticVariantAttempts,accepted:value.diagnosticVariantCount}:null);
 if(Number.isInteger(variants?.attempted)&&variants.attempted>=0&&variants.attempted<=5&&Number.isInteger(variants.accepted)&&variants.accepted>=0&&variants.accepted<=Math.min(2,variants.attempted)) {
  out.diagnosticVariantAttempts=variants.attempted;out.diagnosticVariantCount=variants.accepted;
 }
 if(value?.privateQualityFallback!==undefined)out.diagnosticQualityFallback=QUALITY_FALLBACKS.has(value.privateQualityFallback)?value.privateQualityFallback:'unclassified';
 return out;
}
export function safePrivateFailure(error){
 const out={diagnosticCode:CODES.has(error?.code)?error.code:(PLANNER_STAGES.has(error?.privatePlannerStage)?'planner_unexpected_failure':'unclassified'),diagnosticStage:STAGES.has(error?.privateResearchStage)?error.privateResearchStage:PLANNER_STAGES.has(error?.privatePlannerStage)?error.privatePlannerStage:'unclassified'};
 Object.assign(out,safePrivateProgress(error),safeProviderRejection(error?.privateProviderRejection),intentFailureFields(error));
 const route=error?.privatePlannerRoute;
 if(route){
  const distance=route.statistics?.distanceMeters,target=route.targetDistanceMeters;
  Object.assign(out,privateRouteFields({diagnosticRouteSource:route.source,diagnosticRouteReason:route.reasonCode,
   diagnosticRevisionBlockedBy:route.revisionBlockedBy,diagnosticRouteDistanceMeters:distance,
   diagnosticRouteDurationSeconds:route.statistics?.durationSeconds,diagnosticRouteElevationGainMeters:route.statistics?.elevationGainMeters,
   diagnosticRouteTargetDistanceMeters:target,
   diagnosticRouteDistanceDeviationMeters:Number.isFinite(distance)&&distance>=0&&distance<=1e7&&Number.isFinite(target)&&target>0&&target<=1e7?distance-target:undefined}));
 }
 if(TOOLS.has(error?.privatePlannerTool))out.diagnosticTool=error.privatePlannerTool;
 if(REASONS.has(error?.privatePlannerReason))out.diagnosticReason=error.privatePlannerReason;
 for(const [key,max] of Object.entries(COUNTERS)){const n=error?.privatePlannerCounts?.[key];if(Number.isSafeInteger(n)&&n>=0&&n<=max)out['diagnosticCount_'+key]=n;}
 const budget=error?.privatePlannerBudget;
 if(BUDGETS.has(budget?.name)){out.diagnosticBudget=budget.name;for(const key of ['used','held','limit'])if(Number.isSafeInteger(budget[key])&&budget[key]>=0&&budget[key]<=40)out['diagnosticBudget_'+key]=budget[key];}
 if(VALIDATION_REASONS.has(error?.privateResearchValidationReason))out.diagnosticValidationReason=error.privateResearchValidationReason;
 if(out.diagnosticValidationReason==='page_result_invalid'&&PAGE_RESULT_REASONS.has(error.privateResearchPageResultReason))out.diagnosticPageResultReason=error.privateResearchPageResultReason;
 if(RESEARCH_LIMITS.has(error?.privateResearchLimit))out.diagnosticLimit=error.privateResearchLimit;
 if(QUERY_STATES.has(error?.privateResearchQueryMetadataState))out.diagnosticQueryMetadataState=error.privateResearchQueryMetadataState;
 if(ATTRIBUTION_STATES.has(error?.privateResearchAttributionState))out.diagnosticAttributionState=error.privateResearchAttributionState;
 if(FINISH_REASONS.has(error?.privateResearchFinishReason))out.diagnosticFinishReason=error.privateResearchFinishReason;
 if(PROVIDER_STATUSES.has(error?.privateResearchProviderStatus))out.diagnosticProviderStatus=error.privateResearchProviderStatus;
 if(error?.privateResearchProviderStatus==='requires_action')for(const [key,field] of [['builtin','diagnosticPendingBuiltinCalls'],['planning','diagnosticPendingPlanningCalls'],['other','diagnosticPendingOtherCalls']]){
  const count=error?.privateResearchPendingCounts?.[key];if(Number.isSafeInteger(count)&&count>=0&&count<=60)out[field]=count;
 }
 return out;
}
export function createPrivatePlanningLogger(sink){
 return {info(value){
  if(!value||typeof value!=='object')return;
  const out={};
  if(value.event==='provider_call_usage'){
    const usage=safeProviderUsageEvent(value);
    if(usage)try{sink.info({event:value.event,...usage});}catch{}
    return;
  }
  if(value.event==='owner_source_health'){
    if(!['primary','replica'].includes(value.endpoint)||!Number.isSafeInteger(value.durationMs)||value.durationMs<0||value.durationMs>120000)return;
    const health={event:'owner_source_health',endpoint:value.endpoint,durationMs:value.durationMs};
    if(Number.isInteger(value.httpStatus)&&value.httpStatus>=100&&value.httpStatus<=599)health.httpStatus=value.httpStatus;
    else if(['timeout','transport','aborted'].includes(value.outcome))health.outcome=value.outcome;
    else return;
    try{sink.info(health);}catch{}return;
  }
  if(['dynamic_research_admitted','llm_first_planning_completed','owner_provider_attempt_completed','owner_provider_attempt_failed'].includes(value.event))out.event=value.event;else return;
  if(PROVIDERS.has(value.provider))out.provider=value.provider;
  if(PHASES.has(value.phase))out.phase=value.phase;
  if(Number.isInteger(value.httpStatus)&&value.httpStatus>=100&&value.httpStatus<=599)out.httpStatus=value.httpStatus;
  for(const k of ['requestCostUnits','dailyRequestLimit','acceptedCount','rejectedCount','fallbackAttemptCount'])if(Number.isSafeInteger(value[k])&&value[k]>=0&&value[k]<=100)out[k]=value[k];
  if(['routed','checked','failed'].includes(value.resultState))out.resultState=value.resultState;
  if(['under_250ms','250ms_to_1s','1s_to_5s','5s_to_15s','15s_to_30s','30s_or_more','unknown'].includes(value.durationBucket))out.durationBucket=value.durationBucket;
  if(CODES.has(value.errorCode)||['research_unavailable','internal_failure','authorization_failed','authorization_unavailable','feature_unavailable','unsupported'].includes(value.errorCode))out.errorCode=value.errorCode;
  Object.assign(out,privateRouteFields(value),safePrivateProgress(value),safeProviderRejection(value),privateIntentLogFields(value));
  if(TOOLS.has(value.diagnosticTool))out.diagnosticTool=value.diagnosticTool;
  if(REASONS.has(value.diagnosticReason))out.diagnosticReason=value.diagnosticReason;
  for(const [key,max] of Object.entries(COUNTERS)){const field='diagnosticCount_'+key,n=value[field];if(Number.isSafeInteger(n)&&n>=0&&n<=max)out[field]=n;}
  if(BUDGETS.has(value.diagnosticBudget)){out.diagnosticBudget=value.diagnosticBudget;for(const key of ['used','held','limit']){const field='diagnosticBudget_'+key,n=value[field];if(Number.isSafeInteger(n)&&n>=0&&n<=40)out[field]=n;}}
  if(CODES.has(value.diagnosticCode)||value.diagnosticCode==='unclassified')out.diagnosticCode=value.diagnosticCode;
  if(STAGES.has(value.diagnosticStage)||value.diagnosticStage==='unclassified')out.diagnosticStage=value.diagnosticStage;
  if(VALIDATION_REASONS.has(value.diagnosticValidationReason))out.diagnosticValidationReason=value.diagnosticValidationReason;
  if(out.diagnosticValidationReason==='page_result_invalid'&&PAGE_RESULT_REASONS.has(value.diagnosticPageResultReason))out.diagnosticPageResultReason=value.diagnosticPageResultReason;
  if(RESEARCH_LIMITS.has(value.diagnosticLimit))out.diagnosticLimit=value.diagnosticLimit;
  if(QUERY_STATES.has(value.diagnosticQueryMetadataState))out.diagnosticQueryMetadataState=value.diagnosticQueryMetadataState;
  if(ATTRIBUTION_STATES.has(value.diagnosticAttributionState))out.diagnosticAttributionState=value.diagnosticAttributionState;
  if(FINISH_REASONS.has(value.diagnosticFinishReason))out.diagnosticFinishReason=value.diagnosticFinishReason;
  if(PROVIDER_STATUSES.has(value.diagnosticProviderStatus))out.diagnosticProviderStatus=value.diagnosticProviderStatus;
  if(value.diagnosticProviderStatus==='requires_action')for(const key of ['diagnosticPendingBuiltinCalls','diagnosticPendingPlanningCalls','diagnosticPendingOtherCalls'])if(Number.isSafeInteger(value[key])&&value[key]>=0&&value[key]<=60)out[key]=value[key];
  try{sink.info(out);}catch{}
 }};
}
