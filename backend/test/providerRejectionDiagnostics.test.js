import test from 'node:test';
import assert from 'node:assert/strict';
import {fetchBoundedJson} from '../src/llmPlanning/adapters/providerHttp.js';
import {classifyProviderRejection,safeProviderRejection} from '../src/llmPlanning/adapters/providerRejectionDiagnostics.js';
import {safePrivateFailure,createPrivatePlanningLogger} from '../src/ownerAccess/privatePlanningDiagnostics.js';
const secret='PRIVATE_API_KEY_PROMPT_COORDS_SIGNATURE_https://secret.example/?key=PRIVATE';
const options=fetchImpl=>({url:new URL('https://generativelanguage.googleapis.com/v1beta/models/gemini-3.8-flash:generateContent'),fetchImpl,init:{method:'POST',headers:{'x-goog-api-key':secret},body:secret},deadlineMs:1000,maximumAttempts:1,maximumResponseBytes:16384,maximumErrorResponseBytes:8192,errorDiagnostics:'google_rpc',setTimeoutImpl:setTimeout,clearTimeoutImpl:clearTimeout});
async function rejected(response,patch={}){let calls=0;let error;try{await fetchBoundedJson({...options(async()=>{calls++;return response;}),...patch});assert.fail('must reject');}catch(e){error=e;}assert.equal(calls,1);return error;}
test('HTTP400 has closed Google status, field categories and hints through both private log boundaries',async()=>{
 const e=await rejected(Response.json({error:{code:400,status:'INVALID_ARGUMENT',message:'Invalid JSON payload received. '+secret,details:[{'@type':'type.googleapis.com/google.rpc.BadRequest',fieldViolations:[{field:'contents[1].parts[0].unknown',description:secret},{field:'tools[0].'+secret,description:secret}]},{'@type':'type.googleapis.com/google.rpc.ErrorInfo',reason:'API_KEY_INVALID',metadata:{private:secret}}]}},{status:400}));
 assert.equal(e.code,'provider_rejected');e.privateResearchStage='web_generate_read_http';const d=safePrivateFailure(e),events=[];createPrivatePlanningLogger({info:v=>events.push(v)}).info({event:'llm_first_planning_completed',...d,message:secret,body:secret});
 assert.equal(d.diagnosticProviderHTTPStatus,400);assert.equal(d.diagnosticProviderRPCStatus,'INVALID_ARGUMENT');assert.equal(d.diagnosticProviderMessageCategory,'invalid_payload');assert.equal(d.diagnosticProviderFieldMask,3);assert.equal(d.diagnosticProviderDetailMask,3);assert.equal(d.diagnosticProviderReason,'API_KEY_INVALID');assert.equal(events[0].diagnosticProviderRPCStatus,'INVALID_ARGUMENT');
 for(const serialized of [JSON.stringify(e),JSON.stringify(d),JSON.stringify(events),String(e)])assert.ok(!serialized.includes('PRIVATE'));
 assert.equal(e.cause,undefined);
});
for(const [status,code,rpc] of [[400,'provider_rejected','FAILED_PRECONDITION'],[401,'configuration_missing','UNAUTHENTICATED'],[403,'configuration_missing','PERMISSION_DENIED'],[429,'rate_limited','RESOURCE_EXHAUSTED'],[503,'provider_unavailable','UNAVAILABLE']])test(`HTTP${status} retains normalization and makes one attempt`,async()=>{
 const e=await rejected(Response.json({error:{status:rpc,message:secret}},{status}));assert.equal(e.code,code);assert.equal(e.privateProviderRejection.diagnosticProviderRPCStatus,rpc);assert.equal(e.privateProviderRejection.diagnosticProviderMessageCategory,'unclassified');
});
for(const [message,expected] of [['Function call X in1 is missing a thought_signature.','missing_thought_signature'],['Invalid thought signature.','invalid_thought_signature'],['URL Context is not supported with this tool.','unsupported_tool'],['Invalid URL:','invalid_url'],['Unrecognized model/input failure','unclassified']])test(`message classification exposes ${expected} only`,()=>{
 const d=classifyProviderRejection({error:{status:'INVALID_ARGUMENT',message:message+' '+secret}},{httpStatus:400});assert.equal(d.diagnosticProviderMessageCategory,expected);assert.ok(!JSON.stringify(d).includes('PRIVATE'));
});
for(const [body,contentType,state] of [['<html>'+secret+'</html>','text/html','non_json'],['{"error":'+secret,'application/json','invalid_json'],['null','application/json','invalid_shape'],['[]','application/json','invalid_shape'],['{}','application/json','invalid_shape']])test(`malformed body yields ${state} without retry or reflection`,async()=>{
 const e=await rejected(new Response(body,{status:400,headers:{'content-type':contentType}}));assert.equal(e.code,'provider_rejected');assert.equal(e.privateProviderRejection.diagnosticProviderErrorBody,state);assert.ok(!JSON.stringify(e).includes('PRIVATE'));
});
test('unknown enums, description, details and hostile field paths do not become telemetry strings',()=>{
 const d=classifyProviderRejection({error:{status:secret,message:secret,details:[{'@type':secret},{'@type':'type.googleapis.com/google.rpc.ErrorInfo',reason:secret,metadata:{secret}},{'@type':'type.googleapis.com/google.rpc.BadRequest',fieldViolations:[{field:secret,description:secret}]}]}},{httpStatus:400});
 assert.equal(d.diagnosticProviderRPCStatus,'UNRECOGNIZED');assert.equal(d.diagnosticProviderReason,'UNRECOGNIZED');assert.equal(d.diagnosticProviderFieldMask,16);assert.equal(d.diagnosticProviderDetailMask,7);assert.ok(!JSON.stringify(d).includes('PRIVATE'));
 const forged={diagnosticProviderHTTPStatus:Infinity,diagnosticProviderRPCStatus:secret,diagnosticProviderErrorBody:secret,diagnosticProviderMessageCategory:secret,diagnosticProviderReason:secret,diagnosticProviderFieldMask:32,diagnosticProviderDetailMask:8,raw:secret};assert.deepEqual(safeProviderRejection(forged),{});
 const events=[];createPrivatePlanningLogger({info:v=>events.push(v)}).info({event:'llm_first_planning_completed',...forged});assert.deepEqual(events,[{event:'llm_first_planning_completed'}]);
});
test('oversized and invalid UTF8 errors are bounded and do not become success or retries',async()=>{
 let cancelled=false;const huge=new Response(new ReadableStream({start(c){c.enqueue(new Uint8Array(8193));},cancel(){cancelled=true;}}),{status:400,headers:{'content-type':'application/json'}});
 const e=await rejected(huge);assert.equal(e.privateProviderRejection.diagnosticProviderErrorBody,'too_large');assert.equal(cancelled,true);
 const invalid=await rejected(new Response(new Uint8Array([255]),{status:400,headers:{'content-type':'application/json'}}));assert.equal(invalid.privateProviderRejection.diagnosticProviderErrorBody,'invalid_json');
});
test('oversized declared error length is cancelled before reading',async()=>{
 let cancelled=false;const r={status:400,ok:false,headers:new Headers({'content-type':'application/json','content-length':'8193'}),body:{cancel:async()=>{cancelled=true;},getReader:()=>assert.fail('must not read')}};
 const e=await rejected(r);assert.equal(e.privateProviderRejection.diagnosticProviderErrorBody,'too_large');assert.equal(cancelled,true);
});
test('existing opt-out does not parse diagnostics; success behavior and attempt validation stay unchanged',async()=>{
 const e=await rejected(Response.json({error:{status:'INVALID_ARGUMENT',message:secret}},{status:400}),{errorDiagnostics:undefined});assert.equal(e.privateProviderRejection,undefined);
 let calls=0;const o=options(async()=>{calls++;return Response.json({ok:true});});assert.deepEqual(await fetchBoundedJson(o),{ok:true});assert.equal(calls,1);
 await assert.rejects(()=>fetchBoundedJson({...o,maximumAttempts:2}),{code:'configuration_missing'});await assert.rejects(()=>fetchBoundedJson({...o,errorDiagnostics:'raw'}),{code:'configuration_missing'});assert.equal(calls,1);
});
test('deadline and cancellation win over diagnostic parsing with no retry',async()=>{
 let calls=0;const controller=new AbortController();controller.abort();await assert.rejects(()=>fetchBoundedJson({...options(async()=>{calls++;}),signal:controller.signal}),{code:'cancelled'});assert.equal(calls,0);
 const e=await rejected(new Response(new ReadableStream({start(){}}),{status:400,headers:{'content-type':'application/json'}}),{deadlineMs:50});assert.equal(e.code,'timed_out');assert.equal(e.privateProviderRejection,undefined);
});
