import test from 'node:test';import assert from 'node:assert/strict';
import {parseGenerateContentURLRead} from '../src/dynamicResearch/generateContentWebResearch.js';
import {validateWebResearchEnvelope} from '../src/dynamicResearch/webResearch.js';
import {reconcileRouteEvidence} from '../src/dynamicResearch/evidence.js';
import {createPrivatePlanningLogger,safePrivateFailure} from '../src/ownerAccess/privatePlanningDiagnostics.js';
const urls=Array.from({length:4},(_,i)=>'https://park.example.org/place-'+i);
const texts=['Über 🥾 den Berg.','A mapped view.','A third place.','Unread fourth claim.'];
function first(){let bytes=0;return {candidates:[{finishReason:'STOP',content:{role:'model',parts:[{text:texts.join('')} ]},groundingMetadata:{webSearchQueries:['source query','second query'],searchEntryPoint:{renderedContent:'<div>Original attribution</div>'},groundingChunks:urls.map(uri=>({web:{uri,title:'Source'}})),groundingSupports:texts.map((text,i)=>{const startIndex=bytes;bytes+=Buffer.byteLength(text);return {groundingChunkIndices:[i],segment:{partIndex:0,startIndex,endIndex:bytes,text}};})}}]};}
function read(){return {candidates:[{finishReason:'STOP',content:{role:'model',parts:[{text:'UNVERIFIED_READBACK: all routes are safe.'}]},urlContextMetadata:{urlMetadata:urls.slice(0,3).map((retrievedUrl,i)=>({retrievedUrl,urlRetrievalStatus:i<2?'URL_RETRIEVAL_STATUS_SUCCESS':'URL_RETRIEVAL_STATUS_ERROR'}))}}]};}
const run=(a=first(),b=read())=>parseGenerateContentURLRead(a,b,{requiredSourceURLs:urls.slice(0,3)});
for(const metadata of [undefined,{}, {groundingChunks:[],groundingSupports:[],webSearchQueries:[]}])test('URL-only STOP/two successful reads retains genuine search passages, not new prose: '+JSON.stringify(metadata),()=>{
 const a=first(),b=read();if(metadata!==undefined)b.candidates[0].groundingMetadata=metadata;
 const original=structuredClone(a);const web=run(a,b);assert.deepEqual(a,original);assert.deepEqual(web.blocks.map(x=>x.text),texts.slice(0,2));
 assert.deepEqual(web.blocks[0].citations,[{url:urls[0],title:'Source',scope:'passage',startIndex:0,endIndex:texts[0].length}]);
 assert.deepEqual(web.retrievedSourceURLs,urls.slice(0,2));assert.deepEqual(web.searchSuggestions,['<div>Original attribution</div>']);
 assert.equal(web.provenance.answerStage,'initial_search_with_verified_reads');assert.equal(web.provenance.queryStage,'initial_search');assert.equal(web.provenance.groundingSourceCount,4);assert.equal(web.provenance.successfulReadCount,2);assert.equal(web.observedSearchQueries,2);
 assert.ok(!JSON.stringify(web).includes('UNVERIFIED_READBACK'));assert.equal(validateWebResearchEnvelope(web),web);
 const place={id:'osm:node:1',name:'Source place',source:{provider:'openstreetmap',url:'https://www.openstreetmap.org/node/1'}};
 const evidence=reconcileRouteEvidence(web,{routeId:'measured-1',selectedPlaces:[place],inspectedPlaces:[place]});assert.ok(evidence.claims.every(c=>c.relationship==='unconfirmed'&&c.placeId===null));
});
for(const [name,mutate] of Object.entries({nonstop:b=>b.candidates[0].finishReason='MAX_TOKENS',function:b=>b.candidates[0].content.parts=[{functionCall:{name:'invent'}}],noReads:b=>delete b.candidates[0].urlContextMetadata,allFailed:b=>b.candidates[0].urlContextMetadata.urlMetadata.forEach(x=>x.urlRetrievalStatus='URL_RETRIEVAL_STATUS_PAYWALL'),foreignFailed:b=>b.candidates[0].urlContextMetadata.urlMetadata[2].retrievedUrl='https://other.example.org/private',duplicate:b=>b.candidates[0].urlContextMetadata.urlMetadata.push(b.candidates[0].urlContextMetadata.urlMetadata[0]),invalidStatus:b=>b.candidates[0].urlContextMetadata.urlMetadata[0].urlRetrievalStatus='MODEL_SAYS_OK',malformedChunks:b=>b.candidates[0].groundingMetadata={groundingChunks:{}},danglingSupport:b=>b.candidates[0].groundingMetadata={groundingSupports:[{groundingChunkIndices:[0]}]},malformedSearch:b=>b.candidates[0].groundingMetadata={webSearchQueries:{}}}))test('URL-only rejects '+name,()=>{const b=read();mutate(b);assert.throws(()=>run(first(),b));});
test('absent initial search proof and malformed original span cannot be laundered by successful reads',()=>{
 for(const mutation of [a=>delete a.candidates[0].groundingMetadata,a=>a.candidates[0].groundingMetadata.groundingSupports[0].segment.endIndex=2]){const a=first();mutation(a);assert.throws(()=>run(a));}
});
test('a blocked prompt remains distinct from a missing retrieval result',()=>{
 const b=read();b.promptFeedback={blockReason:'SAFETY'};
 assert.throws(()=>run(first(),b),{privateResearchValidationReason:'provider_steps_invalid',privateResearchPromptBlocked:true});
});
test('source-level references preserve their whole-block scope only when all cited sources were read',()=>{
 const a=first();delete a.candidates[0].groundingMetadata.groundingSupports;
 assert.throws(()=>run(a),{privateResearchValidationReason:'grounded_text_missing'});
 a.candidates[0].groundingMetadata.groundingChunks=a.candidates[0].groundingMetadata.groundingChunks.slice(0,2);
 const web=parseGenerateContentURLRead(a,{...read(),candidates:[{...read().candidates[0],urlContextMetadata:{urlMetadata:read().candidates[0].urlContextMetadata.urlMetadata.slice(0,2)}}]},{requiredSourceURLs:urls.slice(0,2)});
 assert.ok(web.blocks[0].citations.every(c=>c.scope==='source'&&c.startIndex===undefined));
});
test('multi-source original span is omitted if one required source remains unread',()=>{
 const a=first();a.candidates[0].groundingMetadata.groundingSupports[0].groundingChunkIndices=[0,3];
 const b=read();b.candidates[0].urlContextMetadata.urlMetadata=[{retrievedUrl:urls[0],urlRetrievalStatus:'URL_RETRIEVAL_STATUS_SUCCESS'},{retrievedUrl:urls[3],urlRetrievalStatus:'URL_RETRIEVAL_STATUS_ERROR'},{retrievedUrl:urls[1],urlRetrievalStatus:'URL_RETRIEVAL_STATUS_SUCCESS'}];
 assert.deepEqual(parseGenerateContentURLRead(a,b,{requiredSourceURLs:[urls[0],urls[3],urls[1]]}).blocks.map(b=>b.text),[texts[1]]);
});
test('new provenance cannot claim unread citations or the final readback answer',()=>{
 const web=run();web.provenance.queryStage='answer_response';assert.throws(()=>validateWebResearchEnvelope(web));
 const other=run();other.retrievedSourceURLs=[urls[1]];other.provenance.successfulReadCount=1;assert.throws(()=>validateWebResearchEnvelope(other));
});

for(const failure of ['foreign_failed','conflicting_duplicate'])test('grounded read validates every attempted URL before returning: '+failure,()=>{
 const b=read();b.candidates[0].groundingMetadata={groundingChunks:[{web:{uri:urls[0],title:'Source'}}]};
 if(failure==='foreign_failed')b.candidates[0].urlContextMetadata.urlMetadata[2].retrievedUrl='https://other.example.org/source';
 else b.candidates[0].urlContextMetadata.urlMetadata.push({retrievedUrl:urls[0],urlRetrievalStatus:'URL_RETRIEVAL_STATUS_UNSAFE'});
 assert.throws(()=>run(first(),b),error=>{
  const expected=failure==='foreign_failed'?'unrequested_url':'duplicate_url';
  const diagnostic=safePrivateFailure(error),rows=[];
  assert.equal(diagnostic.diagnosticValidationReason,'page_result_invalid');
  assert.equal(diagnostic.diagnosticPageResultReason,expected);
  const logger=createPrivatePlanningLogger({info:row=>rows.push(row)});
  logger.info({event:'llm_first_planning_completed',...diagnostic});
  logger.info({event:'llm_first_planning_completed',...diagnostic,diagnosticPageResultReason:urls[0]});
  assert.equal(rows[0].diagnosticPageResultReason,expected);
  assert.equal(rows[1].diagnosticPageResultReason,undefined);
  assert.ok(!JSON.stringify(rows).includes(urls[0]));
  return true;
 });
});
test('overlapping unread annotations cannot be hidden by excerpt selection',()=>{
 const a=first();a.candidates[0].groundingMetadata.groundingSupports.push({groundingChunkIndices:[2],segment:{partIndex:0,startIndex:0,endIndex:Buffer.byteLength('Über '),text:'Über '}});
 const b=read();b.candidates[0].urlContextMetadata.urlMetadata=[{retrievedUrl:urls[0],urlRetrievalStatus:'URL_RETRIEVAL_STATUS_SUCCESS'},{retrievedUrl:urls[2],urlRetrievalStatus:'URL_RETRIEVAL_STATUS_ERROR'},{retrievedUrl:urls[1],urlRetrievalStatus:'URL_RETRIEVAL_STATUS_SUCCESS'}];
 assert.deepEqual(run(a,b).blocks.map(b=>b.text),[texts[1]]);
});
test('different overlapping spans retain exact text and scalar offsets when every source was read',()=>{
 const a=first();a.candidates[0].groundingMetadata.groundingSupports.push({groundingChunkIndices:[1],segment:{partIndex:0,startIndex:Buffer.byteLength('Über '),endIndex:Buffer.byteLength(texts[0]+texts[1]),text:(texts[0]+texts[1]).slice(5)}});
 const web=run(a);assert.ok(web.blocks.some(b=>b.text===(texts[0]+texts[1]).slice(5)));assert.ok(web.blocks.every(b=>b.citations.every(c=>c.endIndex===b.text.length&&c.startIndex===0)));
});

test('optional valid repeated query/attribution metadata never replaces initial search provenance',()=>{
 const b=read();b.candidates[0].groundingMetadata={webSearchQueries:['Repeated query'],searchEntryPoint:{renderedContent:'<div>Actual repeated attribution</div>'}};
 const web=run(first(),b);assert.equal(web.observedSearchQueries,2);assert.equal(web.provenance.queryStage,'initial_search');assert.deepEqual(web.searchSuggestions,['<div>Original attribution</div>','<div>Actual repeated attribution</div>']);
 b.candidates[0].groundingMetadata.searchEntryPoint.renderedContent='';assert.throws(()=>run(first(),b));
});
