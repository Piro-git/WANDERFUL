import test from 'node:test';import assert from 'node:assert/strict';
import {createGenerateContentWebResearch,parseGenerateContentGrounding,generateContentCandidate,generateContentResearchBody,GENERATE_CONTENT_RESEARCH_URL} from '../src/dynamicResearch/generateContentWebResearch.js';
import {validateWebResearchEnvelope} from '../src/dynamicResearch/webResearch.js';
import {selectedWebResearchFactory,createDynamicDependencies} from '../src/dynamicResearch/composition.js';
import {createGeminiWebResearch} from '../src/dynamicResearch/webResearch.js';
import {safePrivateFailure,createPrivatePlanningLogger} from '../src/ownerAccess/privatePlanningDiagnostics.js';
const url='https://official.example.org/viewpoint',text='🥾 Schöne Aussicht 山頂.';
const fixture=()=>({candidates:[{finishReason:'STOP',content:{role:'model',parts:[{text}]},groundingMetadata:{webSearchQueries:['Reported source query'],searchEntryPoint:{renderedContent:'<div>Actual attribution</div>'},groundingChunks:[{web:{uri:url,title:'Official source'}}],groundingSupports:[{segment:{partIndex:0,startIndex:0,endIndex:Buffer.byteLength(text),text},groundingChunkIndices:[0]}]},urlContextMetadata:{urlMetadata:[{retrievedUrl:url,urlRetrievalStatus:'URL_RETRIEVAL_STATUS_SUCCESS'}]}}]});
const request={prompt:'A route with viewpoints and Wikimedia photos near a freely chosen place',locationName:'Resolved place',preferences:{interests:['viewpoint']},constraints:{maximumDistanceKm:15},plannedStartAt:'2026-11-01T08:00:00Z'};
test('native-compatible metadata envelope keeps real STOP/query/source/read provenance without synthetic calls/IDs/completed status',()=>{
 const f=fixture(),web=parseGenerateContentGrounding(f);validateWebResearchEnvelope(web);assert.equal(web.observedSearchCalls,null);assert.equal(web.observedSearchQueries,1);assert.equal(web.provenance.finishReason,'STOP');assert.equal(web.provenance.protocol,'gemini_generate_content');assert.equal(web.provenance.successfulReadCount,1);assert.equal(web.status,undefined);assert.equal(web.steps,undefined);assert.equal(web.blocks[0].citations[0].endIndex,text.length);assert.deepEqual(web.retrievedSourceURLs,[url]);
});
test('documented REST request is research-only, preserves full request and stays separate from intent/routing protocol',async()=>{
 let calls=0;const fn=createGenerateContentWebResearch({apiKey:'offline-only',model:'gemini-3.8-flash',fetchImpl:async(u,init)=>{calls++;assert.equal(u.href,GENERATE_CONTENT_RESEARCH_URL);const body=JSON.parse(init.body);assert.deepEqual(body.tools,[{googleSearch:{}},{urlContext:{}}]);assert.equal(body.model,undefined);assert.equal(body.store,undefined);assert.equal(body.stream,undefined);assert.equal(body.cachedContent,undefined);assert.equal(body.responseSchema,undefined);const input=JSON.parse(body.contents[0].parts[0].text);for(const [k,v]of Object.entries(request))assert.deepEqual(input[k],v);return Response.json(fixture());}});await fn(request);assert.equal(calls,1);
 assert.equal(selectedWebResearchFactory({}),createGeminiWebResearch);assert.equal(selectedWebResearchFactory({DYNAMIC_WEB_RESEARCH_PROTOCOL:'generate_content'}),createGenerateContentWebResearch);assert.throws(()=>selectedWebResearchFactory({DYNAMIC_WEB_RESEARCH_PROTOCOL:'unknown'}));
});
test('all non-STOP/missing/safety/function-call responses fail without recovery or extra requests',async()=>{
 for(const change of [f=>{delete f.candidates[0].finishReason;},f=>{f.candidates[0].finishReason='MAX_TOKENS';},f=>{f.candidates[0].finishReason='SAFETY';},f=>{f.candidates[0].content.parts.push({functionCall:{name:'never-execute',args:{}}});},f=>{f.candidates.push(structuredClone(f.candidates[0]));},f=>{f.promptFeedback={blockReason:'SAFETY'};}]){
  let calls=0;const f=fixture();change(f);const fn=createGenerateContentWebResearch({apiKey:'offline-only',model:'gemini-3.8-flash',fetchImpl:async()=>{calls++;return Response.json(f);}});await assert.rejects(fn(request));assert.equal(calls,1);
 }
});
test('query metadata, web-source references and successful same-URL read are mandatory; proxy/title guessing never correlates sources',()=>{
 for(const change of [f=>{delete f.candidates[0].groundingMetadata.webSearchQueries;},f=>{f.candidates[0].groundingMetadata.webSearchQueries=[];},f=>{f.candidates[0].groundingMetadata.groundingChunks=[];},f=>{f.candidates[0].urlContextMetadata.urlMetadata[0].urlRetrievalStatus='URL_RETRIEVAL_STATUS_PAYWALL';},f=>{f.candidates[0].urlContextMetadata.urlMetadata[0].retrievedUrl='https://different.example.org/viewpoint';},f=>{f.candidates[0].groundingMetadata.groundingChunks[0].web.uri='https://vertexaisearch.cloud.google.com/grounding-api-redirect/different';}]){const f=fixture();change(f);assert.throws(()=>parseGenerateContentGrounding(f));}
});
test('UTF8 parts, scalar boundaries, chunk indices and segment text are checked; missing span metadata stays truthful source-only',()=>{
 for(const change of [f=>{f.candidates[0].groundingMetadata.groundingSupports[0].segment.endIndex=3;},f=>{f.candidates[0].groundingMetadata.groundingSupports[0].segment.text='Not the exact segment';},f=>{f.candidates[0].groundingMetadata.groundingSupports[0].groundingChunkIndices=[99];},f=>{f.candidates[0].groundingMetadata.groundingSupports[0].segment.partIndex=1;}]){const f=fixture();change(f);assert.throws(()=>parseGenerateContentGrounding(f));}
 for(const field of ['startIndex','endIndex','partIndex']){const f=fixture();delete f.candidates[0].groundingMetadata.groundingSupports[0].segment[field];const web=parseGenerateContentGrounding(f);assert.equal(web.blocks[0].citations[0].scope,'source');assert.equal(web.blocks[0].citations[0].startIndex,undefined);assert.equal(web.blocks[0].citations[0].endIndex,undefined);}
 const f=fixture();delete f.candidates[0].groundingMetadata.groundingSupports;assert.equal(parseGenerateContentGrounding(f).blocks[0].citations[0].scope,'source');
});
test('URL-only followup reserves separately and carries actual content/thought signatures; final citations bind exact successful retrieval URLs',async()=>{
 let calls=0,reserves=0;const first=fixture();delete first.candidates[0].urlContextMetadata;first.candidates[0].content.parts.unshift({text:'Opaque thought',thought:true,thoughtSignature:'SYNTHETIC_SIGNATURE'});first.candidates[0].groundingMetadata.groundingSupports[0].segment.partIndex=1;
 const last=fixture();delete last.candidates[0].groundingMetadata.webSearchQueries;delete last.candidates[0].groundingMetadata.searchEntryPoint;
 const fn=createGenerateContentWebResearch({apiKey:'offline-only',model:'gemini-3.8-flash',fetchImpl:async(_,init)=>{calls++;const b=JSON.parse(init.body);if(calls===1)return Response.json(first);assert.equal(reserves,1);assert.deepEqual(b.tools,[{urlContext:{}}]);assert.deepEqual(b.contents[1],first.candidates[0].content);return Response.json(last);}});
 const web=await fn(request,{reserveGeneration(){reserves++;}});assert.equal(calls,2);assert.equal(web.provenance.answerStage,'final_readback');assert.equal(web.provenance.queryStage,'initial_search');assert.equal(web.observedSearchQueries,1);assert.equal(web.observedSearchCalls,null);assert.equal(web.blocks[0].text,text);
});
test('successful retrieval alone cannot replace missing final grounding/citation metadata or salvage failed final output',async()=>{
 for(const change of [f=>{delete f.candidates[0].groundingMetadata;},f=>{f.candidates[0].finishReason='MAX_TOKENS';},f=>{f.candidates[0].groundingMetadata.groundingChunks[0].web.uri='https://different.example.org/';},f=>{f.candidates[0].urlContextMetadata.urlMetadata[0].urlRetrievalStatus='URL_RETRIEVAL_STATUS_ERROR';}]){let calls=0;const first=fixture();delete first.candidates[0].urlContextMetadata;const last=fixture();change(last);const fn=createGenerateContentWebResearch({apiKey:'offline-only',model:'gemini-3.8-flash',fetchImpl:async()=>{calls++;return Response.json(calls===1?first:last);}});await assert.rejects(fn(request));assert.equal(calls,2);}
});
test('expired/exhausted/asynchronously refused/cancelled additional reservation prevents readback IO',async()=>{
 for(const reserve of [()=>false,async()=>{throw Object.assign(Error(),{code:'route_session_expired'});}]){let calls=0;const first=fixture();delete first.candidates[0].urlContextMetadata;const fn=createGenerateContentWebResearch({apiKey:'offline-only',model:'gemini-3.8-flash',fetchImpl:async()=>{calls++;return Response.json(first);}});await assert.rejects(fn(request,{reserveGeneration:reserve}));assert.equal(calls,1);}
 const controller=new AbortController();let calls=0;const f=fixture();delete f.candidates[0].urlContextMetadata;const fn=createGenerateContentWebResearch({apiKey:'offline-only',model:'gemini-3.8-flash',fetchImpl:async()=>{calls++;return Response.json(f);}});await assert.rejects(fn(request,{signal:controller.signal,reserveGeneration(){controller.abort();}}));assert.equal(calls,1);
});
test('GenerateContent finish diagnostics expose actual closed finish enum, never fabricated Interactions status or arbitrary provider strings',()=>{
 for(const finish of ['MAX_TOKENS','SAFETY','UNKNOWN_PRIVATE_FINISH']){const f=fixture();f.candidates[0].finishReason=finish;try{generateContentCandidate(f);assert.fail('should fail');}catch(e){const summary=safePrivateFailure(e);assert.equal(summary.diagnosticProviderStatus,undefined);assert.equal(summary.diagnosticFinishReason,finish==='UNKNOWN_PRIVATE_FINISH'?'UNRECOGNIZED':finish);assert.ok(!JSON.stringify(summary).includes('UNKNOWN_PRIVATE_FINISH'));}}
});

test('partial stage bounds malformed supports/text before any additional source-read reservation',async()=>{
 for(const change of [f=>{f.candidates[0].content.parts[0].text='x'.repeat(12001);delete f.candidates[0].groundingMetadata.groundingSupports;},f=>{f.candidates[0].groundingMetadata.groundingSupports[0].confidenceScores=[2];}]){
  let calls=0,reserves=0;const f=fixture();delete f.candidates[0].urlContextMetadata;change(f);const fn=createGenerateContentWebResearch({apiKey:'offline-only',model:'gemini-3.8-flash',fetchImpl:async()=>{calls++;return Response.json(f);}});await assert.rejects(fn(request,{reserveGeneration(){reserves++;}}));assert.equal(calls,1);assert.equal(reserves,0);
 }
});
test('metadata provenance cannot fabricate observed call count, query count, completion label or read totals',()=>{
 const web=parseGenerateContentGrounding(fixture());
 for(const change of [w=>{w.observedSearchCalls=1;},w=>{w.provenance.reportedQueryCount=2;},w=>{w.provenance.finishReason='completed';},w=>{w.provenance.successfulReadCount=2;}]){const copy=structuredClone(web);change(copy);assert.throws(()=>validateWebResearchEnvelope(copy));}
});
