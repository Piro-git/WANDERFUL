// Private-lane diagnostics: closed enums/numbers only, no arbitrary error/message/body.
const CODES=new Set(['configuration_missing','cancelled','timed_out','rate_limited','provider_rejected','provider_unavailable','redirect_rejected','invalid_content_type','response_too_large','invalid_response','web_research_unverified','web_research_unavailable','research_budget_exhausted','research_timed_out','invalid_route_evidence','quality_review_unavailable','invalid_quality_review','research_no_acceptable_route','invalid_request','route_session_invalid','route_session_expired','route_session_exhausted','app_attest_rate_limited']);
const STAGES=new Set(['web_generate_http','web_generate_validation','web_generate_read_http','web_generate_read_validation','web_action_http','web_action_validation','web_search_http','web_search_validation','web_page_validation','web_followup_http','web_followup_validation']);
const VALIDATION_REASONS=new Set(['research_action_invalid','provider_not_completed','model_output_failed','provider_steps_invalid', 'search_call_invalid', 'search_queries_missing', 'search_result_invalid', 'search_suggestions_missing', 'search_suggestions_invalid', 'page_call_invalid', 'page_result_invalid', 'model_content_invalid', 'answer_text_invalid', 'annotation_list_invalid', 'citation_url_invalid', 'citation_title_invalid', 'citation_range_missing', 'citation_range_invalid', 'grounded_text_missing', 'search_evidence_missing', 'source_page_evidence_missing', 'web_limits_exceeded', 'unicode_invalid', 'web_envelope_invalid']);
const PROVIDER_STATUSES=new Set(['in_progress','requires_action','failed','cancelled','incomplete','budget_exceeded','queued','unrecognized']);
const FINISH_REASONS=new Set(['STOP','MAX_TOKENS','SAFETY','RECITATION','LANGUAGE','OTHER','BLOCKLIST','PROHIBITED_CONTENT','SPII','MALFORMED_FUNCTION_CALL','UNEXPECTED_TOOL_CALL','TOO_MANY_TOOL_CALLS','MISSING_THOUGHT_SIGNATURE','MALFORMED_RESPONSE','ESCALATION','MISSING','UNRECOGNIZED']);
const QUERY_STATES=new Set(['unavailable','absent','invalid_type','over_limit','empty','invalid_entries','present']);
const ATTRIBUTION_STATES=new Set(['absent','invalid_type','over_limit','empty','present']);
const RESEARCH_LIMITS=new Set(['cited_blocks','text_characters','citation_count','readback_sources']);
const PROVIDERS=new Set(['google','graphhopper']);
const PHASES=new Set(['intent','web_grounding','page_read','place_routing','graphhopper']);
export function safePrivateFailure(error){
 const out={diagnosticCode:CODES.has(error?.code)?error.code:'unclassified',diagnosticStage:STAGES.has(error?.privateResearchStage)?error.privateResearchStage:'unclassified'};
 if(VALIDATION_REASONS.has(error?.privateResearchValidationReason))out.diagnosticValidationReason=error.privateResearchValidationReason;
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
  if(['dynamic_research_admitted','llm_first_planning_completed','owner_provider_attempt_completed','owner_provider_attempt_failed'].includes(value.event))out.event=value.event;else return;
  if(PROVIDERS.has(value.provider))out.provider=value.provider;
  if(PHASES.has(value.phase))out.phase=value.phase;
  if(Number.isInteger(value.httpStatus)&&value.httpStatus>=100&&value.httpStatus<=599)out.httpStatus=value.httpStatus;
  for(const k of ['requestCostUnits','dailyRequestLimit','acceptedCount','rejectedCount','fallbackAttemptCount'])if(Number.isSafeInteger(value[k])&&value[k]>=0&&value[k]<=100)out[k]=value[k];
  if(['routed','checked','failed'].includes(value.resultState))out.resultState=value.resultState;
  if(['under_250ms','250ms_to_1s','1s_to_5s','5s_to_15s','15s_to_30s','30s_or_more','unknown'].includes(value.durationBucket))out.durationBucket=value.durationBucket;
  if(CODES.has(value.errorCode)||['research_unavailable','internal_failure','authorization_failed','authorization_unavailable','feature_unavailable','unsupported'].includes(value.errorCode))out.errorCode=value.errorCode;
  if(CODES.has(value.diagnosticCode)||value.diagnosticCode==='unclassified')out.diagnosticCode=value.diagnosticCode;
  if(STAGES.has(value.diagnosticStage)||value.diagnosticStage==='unclassified')out.diagnosticStage=value.diagnosticStage;
  if(VALIDATION_REASONS.has(value.diagnosticValidationReason))out.diagnosticValidationReason=value.diagnosticValidationReason;
  if(RESEARCH_LIMITS.has(value.diagnosticLimit))out.diagnosticLimit=value.diagnosticLimit;
  if(QUERY_STATES.has(value.diagnosticQueryMetadataState))out.diagnosticQueryMetadataState=value.diagnosticQueryMetadataState;
  if(ATTRIBUTION_STATES.has(value.diagnosticAttributionState))out.diagnosticAttributionState=value.diagnosticAttributionState;
  if(FINISH_REASONS.has(value.diagnosticFinishReason))out.diagnosticFinishReason=value.diagnosticFinishReason;
  if(PROVIDER_STATUSES.has(value.diagnosticProviderStatus))out.diagnosticProviderStatus=value.diagnosticProviderStatus;
  if(value.diagnosticProviderStatus==='requires_action')for(const key of ['diagnosticPendingBuiltinCalls','diagnosticPendingPlanningCalls','diagnosticPendingOtherCalls'])if(Number.isSafeInteger(value[key])&&value[key]>=0&&value[key]<=60)out[key]=value[key];
  try{sink.info(out);}catch{}
 }};
}
