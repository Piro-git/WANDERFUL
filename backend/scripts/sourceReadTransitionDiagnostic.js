// Inert diagnostic library. No CLI, credentials, DB, default fetch or activation.
// A future operator must inject separately authorized durable reservation + IO.
import {createHash} from 'node:crypto';
import {createStagedGenerateContentWebResearch,stagedGenerateContentBody,validateStagedGenerateContentRequest} from '../src/dynamicResearch/stagedGenerateContentWebResearch.js';
import {GENERATE_CONTENT_RESEARCH_URL} from '../src/dynamicResearch/generateContentWebResearch.js';
import {buildWebResearchInput} from '../src/dynamicResearch/webResearch.js';
import {PROTOCOL_PUBLIC_REQUEST} from '../src/ownerAccess/protocolVerificationRequest.js';
import {summarizeDiagnosticURLs} from '../src/llmPlanning/adapters/sourceReadDiagnostics.js';
import {safePrivateFailure} from '../src/ownerAccess/privatePlanningDiagnostics.js';
const input=buildWebResearchInput(PROTOCOL_PUBLIC_REQUEST);
const firstBody=JSON.stringify(stagedGenerateContentBody([{role:'user',parts:[{text:input}]}]));
export const SOURCE_READ_DIAGNOSTIC_INPUT_SHA256=createHash('sha256').update(firstBody).digest('hex');
const fail=()=>{throw Object.assign(Error('research_budget_exhausted'),{code:'research_budget_exhausted'});};
export async function diagnoseSourceReadTransition({apiKey,fetchImpl,reserveAttempt,signal}={}){
 if(typeof apiKey!=='string'||!apiKey.trim()||typeof fetchImpl!=='function'||typeof reserveAttempt!=='function')throw new TypeError('diagnostic_configuration_missing');
 const requests=[],responses=[];let reservations=0,dispatched=0,readAuthorized=false,verified=false,failure=null;
 const controller=new AbortController(),abort=()=>controller.abort();
 signal?.addEventListener('abort',abort,{once:true});if(signal?.aborted)abort();
 const timer=setTimeout(abort,120000);
 const active=()=>{if(controller.signal.aborted)throw Object.assign(Error('cancelled'),{code:'cancelled'});};
 try{
  const run=createStagedGenerateContentWebResearch({apiKey,model:'gemini-3.8-flash',observeResponse:s=>{responses.push(s);},fetchImpl:async(url,init)=>{
   active();if(String(url)!==GENERATE_CONTENT_RESEARCH_URL||init.method!=='POST'||dispatched>=2)fail();
   const body=JSON.parse(init.body);validateStagedGenerateContentRequest(body);
   const isRead=!!body.tools[0].urlContext;
   if(dispatched===0?(isRead||init.body!==firstBody):(!isRead||!readAuthorized||body.contents[0].parts[0].text!==input))fail();
   const urls=isRead?JSON.parse(body.contents[0].parts[1].text).urls:[];
   const record={stage:isRead?'read':'search',requestSchema:'validated',contentCount:body.contents.length,userTextPartCount:body.contents[0].parts.length,tool:isRead?'urlContext':'googleSearch',systemInstructionPresent:true,...(isRead?{urls:summarizeDiagnosticURLs(urls)}:{})};
   requests.push(record);
   // The injected function must atomically reserve a newly approved attempt.
   // A thrown/unknown reservation stops; it is never retried or treated as free.
   reservations++;record.reservation='pending';let accepted;
   try{accepted=await reserveAttempt(Object.freeze({provider:'google',stage:record.stage,attempt:reservations,inputSHA256:SOURCE_READ_DIAGNOSTIC_INPUT_SHA256}));}
   catch(error){record.reservation='unknown';throw error;}
   record.reservation=accepted===true?'accepted':'denied';if(accepted!==true)fail();
   active();dispatched++;
   const response=await fetchImpl(url,{...init,redirect:'error'});
   if(Number.isInteger(response?.status)&&response.status>=100&&response.status<=599)record.httpStatus=response.status;
   return response;
  }});
  const web=await run(PROTOCOL_PUBLIC_REQUEST,{signal:controller.signal,reserveGeneration:()=>{
   active();if(dispatched!==1||readAuthorized)fail();readAuthorized=true;return true;
  }});
  active();verified=true;
  // The production parser already checked citation/read identities and envelope.
  // Retain only counts; this library never returns the transient researched text.
  return {schemaVersion:1,state:'verified',inputSHA256:SOURCE_READ_DIAGNOSTIC_INPUT_SHA256,reservationCalls:reservations,dispatchedGoogle:dispatched,dispatchedGraphHopper:0,requests:structuredClone(requests),responses:structuredClone(responses),verification:{searchAndReadEnvelope:true,retrievedURLCount:web.retrievedSourceURLs.length,citationCount:web.blocks.reduce((n,b)=>n+b.citations.length,0)},failure:null,diagnosis:'no_rejection_observed'};
 }catch(error){
  failure=safePrivateFailure(error);
  const category=failure.diagnosticProviderMessageCategory;
  const diagnosis=(failure.diagnosticProviderFieldMask&15)>0?'provider_field_hint':category==='invalid_url'?'provider_url_wording_hint':category==='invalid_payload'?'provider_schema_wording_hint':category==='unsupported_tool'?'provider_tool_wording_hint':failure.diagnosticProviderHTTPStatus?'unknown_provider_rejection':failure.diagnosticValidationReason?'source_validation_failed':'not_completed';
  return {schemaVersion:1,state:'failed',inputSHA256:SOURCE_READ_DIAGNOSTIC_INPUT_SHA256,reservationCalls:reservations,dispatchedGoogle:dispatched,dispatchedGraphHopper:0,requests:structuredClone(requests),responses:structuredClone(responses),verification:{searchAndReadEnvelope:verified},failure,diagnosis};
 }finally{clearTimeout(timer);signal?.removeEventListener('abort',abort);controller.abort();}
}
