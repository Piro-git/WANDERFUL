// Closed private projection; never copy messages, causes, bodies or provider text.
export const INTENT_DIAGNOSTIC_CODES=Object.freeze(['invalid_provider_response','intent_unavailable','configuration_unavailable','intent_timed_out']);
export const INTENT_DIAGNOSTIC_STAGES=Object.freeze(['intent_request','intent_configuration','intent_http','intent_body','intent_provider_json','intent_response','intent_json','intent_schema']);
const stages=new Set(INTENT_DIAGNOSTIC_STAGES);
const reasons=new Set(['request_invalid','configuration_invalid','transport_error','http_status','response_shape','body_size','body_unreadable','body_chunk','body_read','body_encoding','provider_json','provider_status_missing','provider_status_unknown','provider_not_completed','provider_errors','step_shape','unexpected_step','model_output_missing','model_output_error','content_shape','content_type','text_missing','intent_json','intent_schema','timeout','caller_cancelled','unexpected_error']);
const statuses=new Set(['in_progress','requires_action','completed','failed','cancelled','incomplete','budget_exceeded','queued','missing','unrecognized']);
const numbers={httpStatus:[100,599],responseBytes:[0,262144],responseLimitBytes:[1024,262144],deadlineMs:[1000,30000]};
export function safeIntentDiagnostic(value){
 const out={};if(!value||typeof value!=='object'||Array.isArray(value))return out;
 if(stages.has(value.stage))out.stage=value.stage;
 if(reasons.has(value.reason))out.reason=value.reason;
 if(statuses.has(value.providerStatus))out.providerStatus=value.providerStatus;
 for(const[key,[min,max]]of Object.entries(numbers)){const n=value[key];if(Number.isSafeInteger(n)&&n>=min&&n<=max)out[key]=n;}
 return out;
}
export function privateIntentLogFields(value){
 const safe=safeIntentDiagnostic({reason:value?.diagnosticIntentReason,providerStatus:value?.diagnosticIntentProviderStatus,httpStatus:value?.diagnosticIntentHTTPStatus,responseBytes:value?.diagnosticIntentResponseBytes,responseLimitBytes:value?.diagnosticIntentResponseLimitBytes,deadlineMs:value?.diagnosticIntentDeadlineMs});
 const names={reason:'diagnosticIntentReason',providerStatus:'diagnosticIntentProviderStatus',httpStatus:'diagnosticIntentHTTPStatus',responseBytes:'diagnosticIntentResponseBytes',responseLimitBytes:'diagnosticIntentResponseLimitBytes',deadlineMs:'diagnosticIntentDeadlineMs'};
 return Object.fromEntries(Object.entries(safe).map(([k,v])=>[names[k],v]));
}
export function intentFailureFields(error){
 const d=safeIntentDiagnostic(error?.privateIntentDiagnostic);
 return {...(d.stage?{diagnosticStage:d.stage}:{}),...privateIntentLogFields({diagnosticIntentReason:d.reason,diagnosticIntentProviderStatus:d.providerStatus,diagnosticIntentHTTPStatus:d.httpStatus,diagnosticIntentResponseBytes:d.responseBytes,diagnosticIntentResponseLimitBytes:d.responseLimitBytes,diagnosticIntentDeadlineMs:d.deadlineMs})};
}

// Only the owner's personal test lane opts in: attaches the closed projection above
// (stage, reason, statuses, sizes) to an intent error payload; never provider text.
export function withIntentDiagnostic(result,error,expose){
 if(expose!==true||!result?.payload?.error||typeof result.payload.error!=='object')return result;
 const diagnostic=safeIntentDiagnostic(error?.privateIntentDiagnostic);
 if(Object.keys(diagnostic).length)result.payload.error.diagnostic=diagnostic;
 return result;
}
