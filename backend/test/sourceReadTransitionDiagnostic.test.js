import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {diagnoseSourceReadTransition,SOURCE_READ_DIAGNOSTIC_INPUT_SHA256} from '../scripts/sourceReadTransitionDiagnostic.js';
import {summarizeDiagnosticURLs,requestedURLLiteralEvidence} from '../src/llmPlanning/adapters/sourceReadDiagnostics.js';
import {classifyProviderRejection,safeProviderRejection} from '../src/llmPlanning/adapters/providerRejectionDiagnostics.js';
import {createPrivatePlanningLogger} from '../src/ownerAccess/privatePlanningDiagnostics.js';
import {validateStagedGenerateContentRequest} from '../src/dynamicResearch/stagedGenerateContentWebResearch.js';
const secret='PRIVATE_INPUT_SENTINEL';
const direct='https://private-source.example.org/place?signature='+secret;
const redirect='https://vertexaisearch.cloud.google.com/grounding-api-redirect/'+secret+'?opaque='+secret;
function payload(urls,{read=false,wrongIdentity=false}={}){
 return {candidates:[{finishReason:'STOP',content:{role:'model',parts:[{text:'Synthetic source text '+secret,thoughtSignature:secret}]},groundingMetadata:{...(read?{}:{webSearchQueries:['SYNTHETIC_QUERY_'+secret]}),groundingChunks:urls.map(uri=>({web:{uri,title:secret}})),groundingSupports:[{groundingChunkIndices:urls.map((_,i)=>i)}],...(read?{}:{searchEntryPoint:{renderedContent:'<div>'+secret+'</div>'}})},...(read?{urlContextMetadata:{urlMetadata:urls.map(retrievedUrl=>({retrievedUrl:wrongIdentity?'https://other-private.example.org/'+secret:retrievedUrl,urlRetrievalStatus:'URL_RETRIEVAL_STATUS_SUCCESS'}))}}:{})}]};
}
function privacy(report){
 const text=JSON.stringify(report);
 for(const forbidden of [secret,'private-source.example.org','other-private.example.org','vertexaisearch.cloud.google.com','Ilsenburg','Harz','SYNTHETIC_QUERY','x-goog-api-key','51.869'])assert.ok(!text.includes(forbidden),forbidden);
}
async function runFixture({urls=[direct],failure,wrongIdentity=false,searchFailure=false,reserve}={}){
 let calls=0;const admissions=[];
 const report=await diagnoseSourceReadTransition({apiKey:secret,reserveAttempt:async v=>{admissions.push(v);return reserve?reserve(v):true;},fetchImpl:async(url,init)=>{
  calls++;assert.equal(String(url),'https://generativelanguage.googleapis.com/v1beta/models/gemini-3.8-flash:generateContent');assert.equal(init.redirect,'error');assert.equal(init.method,'POST');
  const body=JSON.parse(init.body);validateStagedGenerateContentRequest(body);
  if(calls===1){assert.deepEqual(body.tools,[{googleSearch:{}}]);if(searchFailure)return Response.json({error:failure},{status:400});return Response.json(payload(urls));}
  assert.equal(calls,2);assert.deepEqual(body.tools,[{urlContext:{}}]);assert.deepEqual(JSON.parse(body.contents[0].parts[1].text).urls,urls);assert.ok(!JSON.stringify(body).includes('Synthetic source text'));
  return failure?Response.json({error:failure},{status:400}):Response.json(payload(urls,{read:true,wrongIdentity}));
 }});
 privacy(report);assert.equal(report.dispatchedGoogle,calls);assert.equal(report.dispatchedGraphHopper,0);return {report,calls,admissions};
}
for(const [name,urls,count] of [['other HTTPS',[direct],0],['Google grounding redirect',[redirect],1],['mixed',[direct,redirect],1]])test(`verified synthetic ${name} search/read records shapes without source text`,async()=>{
 const {report,calls,admissions}=await runFixture({urls});assert.equal(calls,2);assert.equal(admissions.length,2);assert.deepEqual(admissions.map(a=>a.stage),['search','read']);assert.ok(admissions.every(a=>a.inputSHA256===SOURCE_READ_DIAGNOSTIC_INPUT_SHA256));assert.equal(report.state,'verified');assert.equal(report.diagnosis,'no_rejection_observed');assert.equal(report.verification.retrievedURLCount,urls.length);assert.equal(report.requests[1].urls.groundingRedirectCount,count);assert.equal(report.requests[1].urls.otherHTTPSCount,urls.length-count);assert.equal(report.requests[1].urls.withQueryCount,urls.length);
});
test('generic RPC rejection remains unknown despite observed redirect inputs',async()=>{
 const {report,calls}=await runFixture({urls:[redirect],failure:{status:'INVALID_ARGUMENT',message:'Request contains an invalid argument.'}});assert.equal(calls,2);assert.equal(report.diagnosis,'unknown_provider_rejection');assert.equal(report.failure.diagnosticProviderMessageCategory,'generic_invalid_argument');assert.equal(report.failure.diagnosticProviderRequestURLLiteralMatchCount,0);assert.equal(report.failure.diagnosticProviderURLMatchState,'compared');assert.equal(report.requests[1].urls.groundingRedirectCount,1);assert.equal(report.failure.diagnosticStage,'web_generate_read_http');assert.equal(report.verification.searchAndReadEnvelope,false);
});
test('unclassified message with a literal redirect is a lexical observation, not a diagnosed URL cause',async()=>{
 const {report}=await runFixture({urls:[redirect,direct],failure:{status:'INVALID_ARGUMENT',message:'Undocumented failure '+redirect+' '+secret}});assert.equal(report.diagnosis,'unknown_provider_rejection');assert.equal(report.failure.diagnosticProviderMessageCategory,'unclassified');assert.equal(report.failure.diagnosticProviderRequestURLCount,2);assert.equal(report.failure.diagnosticProviderRequestURLLiteralMatchCount,1);assert.equal(report.failure.diagnosticProviderGroundingRedirectLiteralMatchCount,1);
});
test('provider URL wording and exact request URL match stay closed hints',async()=>{
 const {report}=await runFixture({failure:{status:'INVALID_ARGUMENT',message:'Invalid URL: '+direct}});assert.equal(report.diagnosis,'provider_url_wording_hint');assert.equal(report.failure.diagnosticProviderRequestURLLiteralMatchCount,1);assert.equal(report.failure.diagnosticProviderGroundingRedirectLiteralMatchCount,0);
});
test('provider field violation distinguishes tool contract hint without preserving path or description',async()=>{
 const {report}=await runFixture({failure:{status:'INVALID_ARGUMENT',message:secret,details:[{'@type':'type.googleapis.com/google.rpc.BadRequest',fieldViolations:[{field:'tools[0].'+secret,description:direct+' '+secret}]}]}});assert.equal(report.diagnosis,'provider_field_hint');assert.equal(report.failure.diagnosticProviderFieldMask,2);assert.equal(report.failure.diagnosticProviderDetailMask,1);assert.equal(report.failure.diagnosticProviderMessageCategory,'unclassified');
});
test('search rejection stops before read and has no fabricated URL context',async()=>{
 const {report,calls}=await runFixture({searchFailure:true,failure:{status:'INVALID_ARGUMENT',message:secret}});assert.equal(calls,1);assert.equal(report.requests.length,1);assert.equal(report.failure.diagnosticProviderRequestURLCount,undefined);assert.equal(report.failure.diagnosticStage,'web_generate_http');
});
test('HTTP200 with mismatched retrieval identity fails source verification',async()=>{
 const {report,calls}=await runFixture({wrongIdentity:true});assert.equal(calls,2);assert.equal(report.state,'failed');assert.equal(report.diagnosis,'source_validation_failed');assert.equal(report.verification.searchAndReadEnvelope,false);
});
test('invalid discovery URL stops before read reservation without any backend URL fetch',async()=>{
 const {report,calls,admissions}=await runFixture({urls:['http://127.0.0.1/'+secret]});assert.equal(calls,1);assert.equal(admissions.length,1);assert.equal(report.failure.diagnosticValidationReason,'citation_url_invalid');
});
test('denied second durable reservation cannot dispatch a paid read',async()=>{
 const {report,calls,admissions}=await runFixture({reserve:v=>v.attempt===1});assert.equal(calls,1);assert.equal(admissions.length,2);assert.equal(report.state,'failed');assert.equal(report.reservationCalls,2);assert.equal(report.requests[1].httpStatus,undefined);
});
test('unknown reservation error is not retried or reflected',async()=>{
 const {report,calls,admissions}=await runFixture({reserve:()=>{throw Error(secret);}});assert.equal(calls,0);assert.equal(admissions.length,1);assert.equal(report.state,'failed');
});
test('cancelled input and cancellation during reservation cannot dispatch',async()=>{
 for(const before of [true,false]){
  const controller=new AbortController();if(before)controller.abort();let reservations=0,calls=0;
  const report=await diagnoseSourceReadTransition({apiKey:secret,signal:controller.signal,reserveAttempt:async()=>{reservations++;controller.abort();return true;},fetchImpl:async()=>{calls++;assert.fail('no IO');}});
  assert.equal(calls,0);assert.equal(reservations,before?0:1);assert.equal(report.state,'failed');privacy(report);
 }
});
test('no default network, env credentials, DB or CLI execution path',async()=>{
 await assert.rejects(diagnoseSourceReadTransition(),/diagnostic_configuration_missing/);await assert.rejects(diagnoseSourceReadTransition({apiKey:secret,fetchImpl:()=>assert.fail('IO')}),/diagnostic_configuration_missing/);
 const source=readFileSync(new URL('../scripts/sourceReadTransitionDiagnostic.js',import.meta.url),'utf8');assert.ok(!source.includes('process.env'));assert.ok(!source.includes('globalThis.fetch'));assert.ok(!source.includes('process.argv'));assert.ok(!source.includes('pg.Pool'));
});
test('URL forms do not infer redirect destinations or accept hostname lookalikes as Google',()=>{
 for(const value of ['https://vertexaisearch.cloud.google.com.evil.example/grounding-api-redirect/'+secret,'https://vertexaisearch.cloud.google.com/other/'+secret])assert.equal(summarizeDiagnosticURLs([value]).groundingRedirectCount,0);
 assert.equal(summarizeDiagnosticURLs(['https://example.org/'+('x'.repeat(2050))+'#'+secret]).over2048CharactersCount,1);
 assert.equal(summarizeDiagnosticURLs(['https://example.org/a#'+secret]).withFragmentCount,1);
 for(const urls of [[],[direct,direct],Array(4).fill(direct),['https://user:pass@example.org/'],['https://127.0.0.1/'],['https://example.org:8443/'],['https://x.local/']])assert.deepEqual(summarizeDiagnosticURLs(urls),{state:'unknown'});
});
test('missing, empty and oversized messages retain unknown rather than implying no URL reference',()=>{
 for(const [message,state] of [[undefined,'missing'],[42,'non_string'],['','empty'],['x'.repeat(8193),'over_limit']]){
  const d=classifyProviderRejection({error:{status:'INVALID_ARGUMENT',message}},{httpStatus:400,requestURLs:[redirect]});assert.equal(d.diagnosticProviderMessageState,state);assert.equal(d.diagnosticProviderURLMatchState,typeof message==='string'&&message.length<=8192?'compared':'unknown');privacy(d);
 }
 assert.deepEqual(requestedURLLiteralEvidence(secret,['not a URL']),{});
});
test('private logger revalidates new enums and count relations, dropping hostile extra fields',()=>{
 const events=[],logger=createPrivatePlanningLogger({info:e=>events.push(e)});
 logger.info({event:'llm_first_planning_completed',...classifyProviderRejection({error:{status:'INVALID_ARGUMENT',message:'Invalid URL: '+redirect}},{httpStatus:400,requestURLs:[redirect]}),raw:secret});assert.equal(events[0].diagnosticProviderGroundingRedirectLiteralMatchCount,1);privacy(events);
 const forged={diagnosticProviderMessageState:secret,diagnosticProviderURLMatchState:secret,diagnosticProviderRequestURLCount:4,diagnosticProviderRequestURLLiteralMatchCount:4,diagnosticProviderGroundingRedirectLiteralMatchCount:4,raw:secret};assert.deepEqual(safeProviderRejection(forged),{});
 const impossible=safeProviderRejection({...forged,diagnosticProviderURLMatchState:'compared',diagnosticProviderRequestURLCount:1});assert.equal(impossible.diagnosticProviderRequestURLLiteralMatchCount,undefined);privacy(impossible);
});

test('unknown provider field name remains unknown rather than a field-contract diagnosis',async()=>{
 const {report}=await runFixture({failure:{status:'INVALID_ARGUMENT',message:secret,details:[{'@type':'type.googleapis.com/google.rpc.BadRequest',fieldViolations:[{field:secret,description:secret}]}]}});assert.equal(report.failure.diagnosticProviderFieldMask,16);assert.equal(report.diagnosis,'unknown_provider_rejection');
});
for(const [message,diagnosis] of [['Invalid JSON payload. '+secret,'provider_schema_wording_hint'],['URL Context is not supported. '+secret,'provider_tool_wording_hint']])test(`closed ${diagnosis} is only a provider wording hint`,async()=>{
 const {report}=await runFixture({failure:{status:'INVALID_ARGUMENT',message}});assert.equal(report.diagnosis,diagnosis);
});
test('reservation denied and unknown outcomes are distinguishable without claiming billing',async()=>{
 const denied=await runFixture({reserve:()=>false});assert.equal(denied.report.requests[0].reservation,'denied');assert.equal(denied.report.dispatchedGoogle,0);
 const unknown=await runFixture({reserve:()=>{throw Error(secret);}});assert.equal(unknown.report.requests[0].reservation,'unknown');assert.equal(unknown.report.dispatchedGoogle,0);
});
test('a delayed fetch after cancellation cannot mutate the returned evidence snapshot',async()=>{
 const controller=new AbortController();let finish,started;
 const observed=new Promise(resolve=>{started=resolve;});
 const pending=diagnoseSourceReadTransition({apiKey:secret,signal:controller.signal,reserveAttempt:async()=>true,fetchImpl:async()=>{started();return new Promise(resolve=>{finish=resolve;});}});
 await observed;controller.abort();const report=await pending;const before=JSON.stringify(report);finish(Response.json(payload([direct])));await new Promise(resolve=>setTimeout(resolve,10));assert.equal(JSON.stringify(report),before);assert.equal(report.dispatchedGoogle,1);assert.equal(report.requests[0].httpStatus,undefined);privacy(report);
});

test('invalid or unbound error URL context is rejected before transport',async()=>{
 const {fetchBoundedJson}=await import('../src/llmPlanning/adapters/providerHttp.js');let calls=0;
 const base={url:new URL('https://generativelanguage.googleapis.com/v1beta/models/gemini-3.8-flash:generateContent'),fetchImpl:async()=>{calls++;assert.fail('no transport');},init:{method:'POST'},deadlineMs:1000,maximumAttempts:1,maximumResponseBytes:16384,maximumErrorResponseBytes:8192,setTimeoutImpl:setTimeout,clearTimeoutImpl:clearTimeout};
 for(const extra of [{errorDiagnosticURLs:[direct]},{errorDiagnostics:'google_rpc',errorDiagnosticURLs:[direct,direct]},{errorDiagnostics:'google_rpc',errorDiagnosticURLs:['https://user:secret@example.org/']},{errorDiagnostics:'google_rpc',errorDiagnosticURLs:Array(4).fill(direct)}])await assert.rejects(fetchBoundedJson({...base,...extra}),{code:'configuration_missing'});
 assert.equal(calls,0);
});
test('non-JSON and oversized read errors remain bounded and never reflect source input',async()=>{
 for(const response of [new Response('<html>'+secret+direct+'</html>',{status:400,headers:{'content-type':'text/html'}}),new Response('x'.repeat(8193)+secret,{status:400,headers:{'content-type':'application/json'}})]){
  let calls=0;const report=await diagnoseSourceReadTransition({apiKey:secret,reserveAttempt:async()=>true,fetchImpl:async()=>++calls===1?Response.json(payload([redirect])):response});
  assert.equal(calls,2);assert.equal(report.state,'failed');assert.equal(report.diagnosis,'unknown_provider_rejection');assert.ok(['non_json','too_large'].includes(report.failure.diagnosticProviderErrorBody));privacy(report);
 }
});
