import test from 'node:test';
import assert from 'node:assert/strict';
import {parseIntentEndpoint,intentError,intentErrorResult} from '../src/parseIntent.js';
import {safeIntentDiagnostic,INTENT_DIAGNOSTIC_CODES} from '../src/intentDiagnostics.js';
import {safePrivateFailure,createPrivatePlanningLogger} from '../src/ownerAccess/privatePlanningDiagnostics.js';
const SECRET='PRIVATE_PROMPT_URL_KEY_PROVIDER_BODY';
const env={AI_PROVIDER:'google',GOOGLE_MODEL:'gemini-3.8-flash',GOOGLE_API_KEY:SECRET,NODE_ENV:'test',INTENT_ALLOW_DETERMINISTIC_MOCK:'true'};
const request={prompt:'Plan a 12 km loop around Ilsenburg',locale:'en'};
const intent={activityType:'hiking',routeType:'loop',startLocationQuery:'Ilsenburg',endLocationQuery:null,regionQuery:null,targetDistanceKm:12,targetDurationMinutes:null,difficulty:null,desiredFeatures:[],avoidFeatures:[],transportMode:'walking',confidence:0.9};
const payload=(text=JSON.stringify(intent))=>({status:'completed',steps:[{type:'model_output',content:[{type:'text',text}]}]});
async function failure(response,stage,reason,extra={}){
 let calls=0;
 await assert.rejects(parseIntentEndpoint(request,{env,fetchImpl:async()=>{calls++;return response;},...extra}),error=>{
  const d=safePrivateFailure(error),rows=[];
  assert.equal(d.diagnosticStage,stage);assert.equal(d.diagnosticIntentReason,reason);
  createPrivatePlanningLogger({info:x=>rows.push(x)}).info({event:'llm_first_planning_completed',...d,message:SECRET,cause:{body:SECRET},url:SECRET});
  assert.equal(rows[0].diagnosticStage,stage);assert.equal(rows[0].diagnosticIntentReason,reason);
  assert.ok(!JSON.stringify(d).includes(SECRET));assert.ok(!JSON.stringify(rows).includes(SECRET));
  assert.ok(!JSON.stringify(intentErrorResult(error)).includes('diagnostic'));return true;
 });
 assert.equal(calls,1);
}
test('all known intent errors survive both private projections without raw error fields',()=>{
 for(const code of INTENT_DIAGNOSTIC_CODES){
  const error=intentError(code,{cause:new Error(SECRET),privateDiagnostic:{stage:'intent_json',reason:'intent_json',httpStatus:200,responseBytes:42,responseLimitBytes:65536,deadlineMs:15000,body:SECRET}});
  const d=safePrivateFailure(error),rows=[];assert.equal(d.diagnosticCode,code);
  createPrivatePlanningLogger({info:x=>rows.push(x)}).info({event:'llm_first_planning_completed',...d});
  assert.equal(rows[0].diagnosticCode,code);assert.equal(rows[0].diagnosticIntentHTTPStatus,200);assert.ok(!JSON.stringify(rows).includes(SECRET));
 }
});
test('unknown strings and out-of-range diagnostics are dropped, including at final logging boundary',()=>{
 assert.deepEqual(safeIntentDiagnostic({stage:SECRET,reason:SECRET,providerStatus:SECRET,httpStatus:600,responseBytes:262145,responseLimitBytes:1023,deadlineMs:30001,message:SECRET}),{});
 for(const n of [-1,0.5,NaN,Infinity,'200'])assert.deepEqual(safeIntentDiagnostic({httpStatus:n,responseBytes:n,deadlineMs:n}),{});
 const rows=[];createPrivatePlanningLogger({info:x=>rows.push(x)}).info({event:'llm_first_planning_completed',diagnosticIntentReason:SECRET,diagnosticIntentProviderStatus:SECRET,diagnosticIntentHTTPStatus:999,diagnosticIntentResponseBytes:262145,diagnosticIntentDeadlineMs:30001,diagnosticIntentResponseLimitBytes:1023});
 assert.deepEqual(rows,[{event:'llm_first_planning_completed'}]);
 assert.deepEqual(safeIntentDiagnostic({httpStatus:599,responseBytes:262144,responseLimitBytes:262144,deadlineMs:30000}),{httpStatus:599,responseBytes:262144,responseLimitBytes:262144,deadlineMs:30000});
});
test('documented completed response with thought and ordered text blocks produces validated intent with one body reader',async()=>{
 const text=JSON.stringify({...intent,startLocationQuery:'Ilsenburg'}),data=payload();data.steps.unshift({type:'thought',signature:SECRET});
 data.steps[1].content=[{type:'text',text:text.slice(0,17)},{type:'text',text:text.slice(17)}];
 const bytes=new TextEncoder().encode(JSON.stringify(data));let readers=0,reads=0,calls=0,clears=0;
 const response={ok:true,status:200,headers:new Headers(),body:{getReader(){readers++;return {async read(){return reads++===0?{done:false,value:bytes}:{done:true};},releaseLock(){}};}},json(){assert.fail('second parser');},text(){assert.fail('unbounded read');}};
 const result=await parseIntentEndpoint(request,{env,fetchImpl:async(url,init)=>{calls++;assert.equal(url,'https://generativelanguage.googleapis.com/v1beta/interactions');const body=JSON.parse(init.body);assert.equal(body.model,'gemini-3.8-flash');assert.deepEqual(body.generation_config,{thinking_level:'low'});assert.equal(body.max_output_tokens,undefined);assert.equal(body.response_format.type,'text');assert.equal(body.response_format.mime_type,'application/json');assert.ok(body.response_format.schema.properties);assert.equal(body.tools,undefined);return response;},setTimeoutImpl:()=>1,clearTimeoutImpl:()=>clears++});
 assert.equal(result.parserSource,'remoteAI');assert.equal(result.startLocationQuery,'Ilsenburg');assert.equal(calls,1);assert.equal(readers,1);assert.equal(reads,2);assert.equal(clears,2);
});
test('non-completed or missing statuses cannot be rescued by otherwise valid text or SDK convenience aliases',async()=>{
 for(const status of ['in_progress','requires_action','failed','cancelled','incomplete','budget_exceeded','queued',undefined,SECRET]){
  const data={...payload(),status,output_text:JSON.stringify(intent)};
  await failure(Response.json(data),'intent_response',status===undefined?'provider_status_missing':status===SECRET?'provider_status_unknown':'provider_not_completed');
 }
 for(const key of ['output_text','outputText','text','candidates'])await failure(Response.json({status:'completed',[key]:JSON.stringify(intent)}),'intent_response','step_shape');
});
test('malformed or ambiguous response structures fail closed before JSON or schema validation',async()=>{
 const cases=[
  [null,'response_shape'],[[],'response_shape'],[{...payload(),errors:[{message:SECRET}]},'provider_errors'],
  [{...payload(),steps:[null]},'step_shape'],[{...payload(),steps:[{type:'function_call',name:SECRET}]},'unexpected_step'],
  [{...payload(),steps:[]},'model_output_missing'],
  [{...payload(),steps:[{...payload().steps[0],error:{message:SECRET}}]},'model_output_error'],
  [{...payload(),steps:[{type:'model_output',content:null}]},'content_shape'],
  [{...payload(),steps:[{type:'model_output',content:[{text:JSON.stringify(intent)}]}]},'content_type'],
  [{...payload(),steps:[{type:'model_output',content:[{type:'image',text:JSON.stringify(intent)}]}]},'content_type'],
  [payload(' '),'text_missing']
 ];for(const [data,reason] of cases)await failure(Response.json(data),'intent_response',reason);
});
test('provider JSON, intent JSON, and invalid intent root/forbidden route facts have distinct safe stages',async()=>{
 await failure(new Response(SECRET),'intent_provider_json','provider_json');
 for(const text of [SECRET,'```json\n{}\n```',JSON.stringify(intent)+'{}'])await failure(Response.json(payload(text)),'intent_json','intent_json');
 for(const value of [null,[],42,true,'text',{...intent,geometry:SECRET}])await failure(Response.json(payload(JSON.stringify(value))),'intent_schema','intent_schema');
});
test('body limits and invalid UTF8 preserve one-read behavior and cancel oversized bodies',async()=>{
 let cancelled=0,readers=0;
 await failure({ok:true,status:200,headers:new Headers({'content-length':'65537'}),body:{cancel(){cancelled++;},getReader(){readers++;assert.fail();}}},'intent_body','body_size');
 assert.equal(cancelled,1);assert.equal(readers,0);
 await failure(new Response(new Uint8Array([255])),'intent_body','body_encoding');
 await failure(new Response('x'.repeat(65537)),'intent_body','body_size');
 await failure({ok:true,status:200,headers:new Headers()},'intent_body','body_unreadable');
 for(const [read,reason] of [[async()=>({done:false,value:SECRET}),'body_chunk'],[async()=>{throw Error(SECRET);},'body_read']]){
  await failure({ok:true,status:200,headers:new Headers(),body:{getReader(){return {read,cancel(){},releaseLock(){}};}}},'intent_body',reason);
 }
});
test('transport and HTTP errors remain distinct and sanitized in the single-attempt verification lane',async()=>{
 await assert.rejects(parseIntentEndpoint(request,{env,fetchImpl:async()=>{throw Error(SECRET);}}),error=>{const d=safePrivateFailure(error);assert.equal(d.diagnosticStage,'intent_http');assert.equal(d.diagnosticIntentReason,'transport_error');assert.ok(!JSON.stringify(d).includes(SECRET));return true;});
 for(const status of [400,401,429,503])await failure(new Response(SECRET,{status}),'intent_http','http_status',{retryIntentEarlyFailure:false});
});
test('timeout and caller abort record stage at interruption without reflecting abort reason',async()=>{
 for(const stage of ['intent_http','intent_body'])for(const abortType of ['timeout','caller_cancelled']){
  let fire,started,clears=0;const ready=new Promise(r=>started=r),caller=new AbortController();
  const pending=parseIntentEndpoint(request,{env,signal:caller.signal,setTimeoutImpl:(fn,delay)=>{if(delay===24_000)fire=fn;return delay;},clearTimeoutImpl:()=>clears++,fetchImpl:async(_url,{signal})=>{
   if(stage==='intent_http')return new Promise((resolve,reject)=>{signal.addEventListener('abort',()=>reject(Error(SECRET)),{once:true});started();});
   let finish;return {ok:true,status:200,headers:new Headers(),body:{getReader(){return {read(){started();return new Promise(r=>finish=r);},cancel(){finish({done:true});},releaseLock(){}};}}};
  }});
  await ready;abortType==='timeout'?fire():caller.abort(Error(SECRET));
  await assert.rejects(pending,error=>{const d=safePrivateFailure(error);assert.equal(d.diagnosticStage,stage);assert.equal(d.diagnosticIntentReason,abortType);assert.equal(d.diagnosticCode,abortType==='timeout'?'intent_timed_out':'request_cancelled');assert.ok(!JSON.stringify(d).includes(SECRET));return true;});assert.equal(clears,2);
 }
});

test('all documented model output text blocks remain ordered; no competing answer or prose is silently discarded',async()=>{
 const text=JSON.stringify(intent),data=payload(text.slice(0,31));
 data.steps.push({type:'thought',summary:[{type:'text',text:SECRET}]},...payload(text.slice(31)).steps);
 const result=await parseIntentEndpoint(request,{env,fetchImpl:async()=>Response.json(data)});assert.equal(result.parserSource,'remoteAI');assert.equal(result.targetDistanceKm,12);
 for(const extra of [JSON.stringify(intent),SECRET])await failure(Response.json({...payload(),steps:[...payload().steps,...payload(extra).steps]}),'intent_json','intent_json');
 const badLater={...data,steps:[...data.steps,{type:'model_output',error:{message:SECRET},content:[]}]};
 await failure(Response.json(badLater),'intent_response','model_output_error');
});
test('both providers reject every forbidden route-fact key before repair while OpenRouter keeps its valid path',async()=>{
 const forbidden=['geometry','routeGeometry','path','polyline','coordinates','distanceMeters','elevationGainMeters','elevationLossMeters','safetyVerified','verifiedPois','waterAvailable','trailStatus'];
 for(const provider of ['google','openrouter']){
  const providerEnv=provider==='google'?env:{AI_PROVIDER:'openrouter',OPENROUTER_API_KEY:SECRET};
  const envelope=value=>provider==='google'?payload(JSON.stringify(value)):{choices:[{message:{content:JSON.stringify(value)}}]};
  const valid=await parseIntentEndpoint(request,{env:providerEnv,fetchImpl:async()=>Response.json(envelope(intent))});assert.equal(valid.parserSource,'remoteAI');assert.equal(valid.routeType,'loop');
  for(const key of forbidden)await assert.rejects(parseIntentEndpoint(request,{env:providerEnv,fetchImpl:async()=>Response.json(envelope({...intent,[key]:SECRET}))}),error=>{
   const d=safePrivateFailure(error);assert.equal(d.diagnosticCode,'invalid_provider_response');assert.equal(d.diagnosticStage,'intent_schema');assert.equal(d.diagnosticIntentReason,'intent_schema');assert.ok(!JSON.stringify(d).includes(SECRET));
   assert.deepEqual(intentErrorResult(error),intentErrorResult(intentError('invalid_provider_response')));return true;
  });
 }
});

test('only the personal test lane returns the closed intent diagnostic with the error',async()=>{
  const {handleIntentHttpRequest}=await import('../src/server.js');
  const {IntentParseError}=await import('../src/parseIntent.js');
  const intentEndpoint=async()=>{throw new IntentParseError('invalid_provider_response',{privateDiagnostic:{stage:'intent_http',reason:'http_status',httpStatus:400,message:'provider text'}});};
  const request={method:'POST',url:'/api/parse-intent',body:{},headers:{}};
  const hidden=await handleIntentHttpRequest(request,{intentEndpoint});
  assert.equal(hidden.payload.error.diagnostic,undefined);
  const shown=await handleIntentHttpRequest(request,{intentEndpoint,exposeIntentDiagnostics:true});
  assert.deepEqual(shown.payload.error.diagnostic,{stage:'intent_http',reason:'http_status',httpStatus:400});
});

test('the session endpoint keeps the diagnostic only when the lane opts in',async()=>{
  const {createIntentSessionEndpoint}=await import('../src/appAttest/intentSessionEndpoint.js');
  const {IntentParseError}=await import('../src/parseIntent.js');
  const parseIntent=async()=>{throw new IntentParseError('invalid_provider_response',{privateDiagnostic:{stage:'intent_response',reason:'unexpected_step',providerStatus:'completed'}});};
  const env={INTENT_PROVIDER_ENABLED:'true'};
  const intentAuthorizer={authorize:async()=>({release(){}})};
  for(const expose of [undefined,true]){
    const endpoint=createIntentSessionEndpoint({env,parseIntent,intentAuthorizer,exposeIntentDiagnostics:expose});
    const result=await endpoint({prompt:'x'},{headers:{}});
    assert.equal(result.payload.error.code,'invalid_provider_response');
    assert.deepEqual(result.payload.error.diagnostic,expose?{stage:'intent_response',reason:'unexpected_step',providerStatus:'completed'}:undefined);
  }
});
