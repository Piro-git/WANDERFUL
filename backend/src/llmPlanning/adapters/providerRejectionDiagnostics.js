import {requestedURLLiteralEvidence} from './sourceReadDiagnostics.js';
// Bounded classifications only. Never retain a provider body, message, field
// path, metadata value, URL, signature or arbitrary ErrorInfo reason.
const RPC=new Set(['INVALID_ARGUMENT','FAILED_PRECONDITION','OUT_OF_RANGE','UNAUTHENTICATED','PERMISSION_DENIED','RESOURCE_EXHAUSTED','NOT_FOUND','ALREADY_EXISTS','ABORTED','CANCELLED','DEADLINE_EXCEEDED','INTERNAL','UNAVAILABLE','UNIMPLEMENTED','DATA_LOSS','UNKNOWN','UNRECOGNIZED']);
const BODY=new Set(['json','non_json','invalid_json','invalid_shape','too_large','unreadable']);
const CATEGORY=new Set(['missing_thought_signature','invalid_thought_signature','unsupported_tool','invalid_url','invalid_payload','generic_invalid_argument','unclassified']);
const REASONS=new Set(['API_KEY_INVALID','API_KEY_SERVICE_BLOCKED','API_KEY_HTTP_REFERRER_BLOCKED','API_KEY_IP_ADDRESS_BLOCKED','SERVICE_DISABLED','BILLING_DISABLED','ACCESS_TOKEN_SCOPE_INSUFFICIENT','RATE_LIMIT_EXCEEDED','QUOTA_EXCEEDED','UNRECOGNIZED']);
// Google names these reasons when a filter turned the message or the answer down.
export const REFUSAL_CODES=new Set(['safety','jailbreak','prohibited_content','blocklist']);
const object=v=>v!==null&&typeof v==='object'&&!Array.isArray(v);
function category(message){
 if(typeof message!=='string'||message.length>8192)return 'unclassified';
 // These are hints classified from wording, never a claim about root cause.
 if(message.trim()==='Request contains an invalid argument.')return 'generic_invalid_argument';
 if(/missing a `?thought_signature`?|thought signature is required/i.test(message))return 'missing_thought_signature';
 if(/invalid thought[_ ]signature|thought[_ ]signature[^\n]{0,80}(?:is invalid|validation failed)/i.test(message))return 'invalid_thought_signature';
 if(/(?:tool|url[_ ]?context)[^\n]{0,80}(?:not supported|unsupported)/i.test(message))return 'unsupported_tool';
 if(/invalid (?:url|uri)\b/i.test(message))return 'invalid_url';
 if(/invalid json payload|unknown name[^\n]{0,160}cannot find field|oneof[^\n]{0,80}(?:already set|multiple)/i.test(message))return 'invalid_payload';
 return 'unclassified';
}
const fieldBit=field=>typeof field!=='string'||field.length>512?16:/^(?:contents)(?:\[|\.|$)/.test(field)?1:/^tools(?:\[|\.|$)/.test(field)?2:/^(?:system_instruction|systemInstruction)(?:\[|\.|$)/.test(field)?4:/^(?:generation_config|generationConfig)(?:\[|\.|$)/.test(field)?8:16;
export function classifyProviderRejection(payload,{httpStatus,bodyState='json',requestURLs}={}){
 const out={diagnosticProviderHTTPStatus:httpStatus,diagnosticProviderErrorBody:bodyState};
 if(bodyState!=='json')return safeProviderRejection(out);
 if(!object(payload)||!object(payload.error))return safeProviderRejection({...out,diagnosticProviderErrorBody:'invalid_shape'});
 const e=payload.error;out.diagnosticProviderRPCStatus=RPC.has(e.status)?e.status:'UNRECOGNIZED';
 out.diagnosticProviderMessageCategory=category(e.message);
 out.diagnosticProviderMessageState=e.message===undefined?'missing':typeof e.message!=='string'?'non_string':e.message.length>8192?'over_limit':e.message.trim()?'present':'empty';
 Object.assign(out,requestedURLLiteralEvidence(e.message,requestURLs));
 if(REFUSAL_CODES.has(e.code))out.diagnosticProviderRefused=true;
 let fields=0,details=0;
 for(const d of Array.isArray(e.details)?e.details.slice(0,16):[]){
  if(d?.['@type']==='type.googleapis.com/google.rpc.BadRequest'){
   details|=1;for(const v of Array.isArray(d.fieldViolations)?d.fieldViolations.slice(0,16):[])fields|=fieldBit(v?.field);
  }else if(d?.['@type']==='type.googleapis.com/google.rpc.ErrorInfo'){
   details|=2;out.diagnosticProviderReason=REASONS.has(d.reason)?d.reason:'UNRECOGNIZED';
  }else details|=4;
 }
 out.diagnosticProviderFieldMask=fields;out.diagnosticProviderDetailMask=details;
 return safeProviderRejection(out);
}
export function safeProviderRejection(value){
 const out={};
 for(const [key,values] of [['diagnosticProviderRPCStatus',RPC],['diagnosticProviderErrorBody',BODY],['diagnosticProviderMessageCategory',CATEGORY],['diagnosticProviderReason',REASONS]])if(values.has(value?.[key]))out[key]=value[key];
 for(const [key,min,max] of [['diagnosticProviderHTTPStatus',400,599],['diagnosticProviderFieldMask',0,31],['diagnosticProviderDetailMask',0,7]]){const n=value?.[key];if(Number.isSafeInteger(n)&&n>=min&&n<=max)out[key]=n;}
 if(['missing','non_string','over_limit','present','empty'].includes(value?.diagnosticProviderMessageState))out.diagnosticProviderMessageState=value.diagnosticProviderMessageState;
 if(value?.diagnosticProviderRefused===true)out.diagnosticProviderRefused=true;
 const count=value?.diagnosticProviderRequestURLCount,state=value?.diagnosticProviderURLMatchState,matches=value?.diagnosticProviderRequestURLLiteralMatchCount,redirects=value?.diagnosticProviderGroundingRedirectLiteralMatchCount;
 if(Number.isSafeInteger(count)&&count>=1&&count<=3&&['compared','unknown'].includes(state)){
  out.diagnosticProviderRequestURLCount=count;out.diagnosticProviderURLMatchState=state;
  if(state==='compared'&&Number.isSafeInteger(matches)&&matches>=0&&matches<=count&&Number.isSafeInteger(redirects)&&redirects>=0&&redirects<=matches){out.diagnosticProviderRequestURLLiteralMatchCount=matches;out.diagnosticProviderGroundingRedirectLiteralMatchCount=redirects;}
 }
 return Object.freeze(out);
}
