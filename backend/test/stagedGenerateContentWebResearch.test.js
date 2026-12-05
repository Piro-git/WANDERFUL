import test from 'node:test';import assert from 'node:assert/strict';
import {createStagedGenerateContentWebResearch,stagedGenerateContentBody,validateStagedGenerateContentRequest,stagedResearchResponseSummary} from '../src/dynamicResearch/stagedGenerateContentWebResearch.js';
import {safePrivateFailure,createPrivatePlanningLogger} from '../src/ownerAccess/privatePlanningDiagnostics.js';
const url='https://official.example.org/place',html='<div>Actual search attribution</div>';
function payload({queries=['Relevant source query'],read=false}={}){
 return {candidates:[{finishReason:'STOP',content:{role:'model',parts:[{text:'Sourced view point.',thoughtSignature:'SYNTHETIC_OPAQUE_SIGNATURE'}]},groundingMetadata:{webSearchQueries:queries,groundingChunks:[{web:{uri:url,title:'Source'}}],groundingSupports:[{groundingChunkIndices:[0]}],searchEntryPoint:{renderedContent:html}},...(read?{urlContextMetadata:{urlMetadata:[{retrievedUrl:url,urlRetrievalStatus:'URL_RETRIEVAL_STATUS_SUCCESS'}]}}:{})}]};
}
const request={prompt:'Find a loop near a user-selected place with views and Wikimedia photos.',locationName:'User-selected place',intent:{activityType:'hiking',routeType:'loop',targetDistanceKm:15}};
const factory=(fetchImpl,observeResponse)=>createStagedGenerateContentWebResearch({apiKey:'offline',model:'gemini-3.8-flash',fetchImpl,observeResponse});
test('current-information discovery returns only validated source URLs without a URL Context call',async()=>{
 let calls=0;
 const discover=createStagedGenerateContentWebResearch({apiKey:'offline',model:'gemini-3.8-flash',discoveryOnly:true,
  fetchImpl:async (_url,init)=>{calls++;assert.deepEqual(JSON.parse(init.body).tools,[{googleSearch:{}}]);return Response.json(payload());}});
 assert.deepEqual(await discover({...request,purpose:'local_conditions'},
  {reserveGeneration:()=>assert.fail('Unexpected second generation')}),[url]);
 assert.equal(calls,1);
});
test('search-only then separately reserved URL-only; original prompt and attribution retained without replaying model state',async()=>{
 let calls=0,reserves=0;const first=payload();const observations=[];
 const web=await factory(async(_,init)=>{calls++;const body=JSON.parse(init.body);validateStagedGenerateContentRequest(body);assert.ok(body.contents[0].parts[0].text.includes(request.prompt));
  if(calls===1){assert.deepEqual(body.tools,[{googleSearch:{}}]);assert.equal(reserves,0);return Response.json(first);}
  assert.equal(reserves,1);assert.deepEqual(body.tools,[{urlContext:{}}]);assert.equal(body.contents.length,1);assert.ok(!JSON.stringify(body).includes('SYNTHETIC_OPAQUE_SIGNATURE'));assert.deepEqual(JSON.parse(body.contents[0].parts[1].text).urls,[url]);
  const final=payload({queries:[],read:true});delete final.candidates[0].groundingMetadata.searchEntryPoint;return Response.json(final);
 },s=>observations.push(s))(request,{reserveGeneration:async()=>{reserves++;return true;}});
 assert.equal(calls,2);assert.equal(web.observedSearchQueries,1);assert.equal(web.observedSearchCalls,null);assert.deepEqual(web.searchSuggestions,[html]);assert.equal(web.provenance.queryStage,'initial_search');assert.equal(observations[1].queryMetadataState,'empty');
});
for(const [state,q] of [['absent',undefined],['empty',[]],['invalid_type',{}],['invalid_entries',['']],['invalid_entries',[7]],['over_limit',Array(21).fill('query')],['over_limit',['x'.repeat(1001)]]])test(`initial ${state} query metadata stops before read and has closed diagnostics`,async()=>{
 let calls=0,reserves=0;const f=payload({read:true});if(q===undefined)delete f.candidates[0].groundingMetadata.webSearchQueries;else f.candidates[0].groundingMetadata.webSearchQueries=q;
 try{await factory(async()=>{calls++;return Response.json(f);})(request,{reserveGeneration:()=>{reserves++;return true;}});assert.fail('must reject');}catch(e){assert.equal(e.code,'web_research_unverified');assert.equal(safePrivateFailure(e).diagnosticQueryMetadataState,state);}
 assert.equal(calls,1);assert.equal(reserves,0);
});
for(const failure of ['nonstop','function','no_sources','bad_span','too_many_sources'])test(`search ${failure} cannot authorize reading`,async()=>{
 const f=payload(),c=f.candidates[0];if(failure==='nonstop')c.finishReason='MAX_TOKENS';if(failure==='function')c.content.parts=[{functionCall:{name:'private',args:{}}}];if(failure==='no_sources')delete c.groundingMetadata.groundingChunks;if(failure==='bad_span')c.groundingMetadata.groundingSupports[0].segment={partIndex:0,startIndex:100,endIndex:101};if(failure==='too_many_sources'){c.groundingMetadata.groundingChunks=Array.from({length:41},(_,i)=>({web:{uri:'https://example.org/'+i}}));delete c.groundingMetadata.groundingSupports;}
 let reads=0;await assert.rejects(()=>factory(async()=>Response.json(f))(request,{reserveGeneration:()=>{reads++;return true;}}));assert.equal(reads,0);
});
for(const bad of ['no_final_citations','wrong_read_identity','proxy_identity','invalid_queries','nonstop'])test(`final ${bad} cannot reuse earlier proof`,async()=>{
 let calls=0;await assert.rejects(()=>factory(async()=>{calls++;if(calls===1)return Response.json(payload());const f=payload({queries:[],read:true}),c=f.candidates[0];if(bad==='no_final_citations')delete c.groundingMetadata.groundingChunks;if(bad==='wrong_read_identity')c.urlContextMetadata.urlMetadata[0].retrievedUrl='https://official.example.org/other';if(bad==='proxy_identity')c.groundingMetadata.groundingChunks[0].web.uri='https://vertexaisearch.cloud.google.com/grounding-api-redirect/fixture';if(bad==='invalid_queries')c.groundingMetadata.webSearchQueries={};if(bad==='nonstop')c.finishReason='SAFETY';return Response.json(f);})(request));assert.equal(calls,2);
});
test('asynchronous denied reservation and cancellation perform no second request',async()=>{
 for(const cancelled of [false,true]){const c=new AbortController();let calls=0;await assert.rejects(()=>factory(async()=>{calls++;return Response.json(payload());})(request,{signal:c.signal,reserveGeneration:async()=>{await Promise.resolve();if(cancelled)c.abort();return cancelled;}}));assert.equal(calls,1);}
});
test('transport rejects combined tools, stage mismatch, extra keys and fabricated history shape',()=>{
 const first=stagedGenerateContentBody([{role:'user',parts:[{text:'public'}]}]);
 for(const f of [{...first,tools:[{googleSearch:{}},{urlContext:{}}]},{...first,tools:[{urlContext:{}}]},{...first,model:'other'},{...first,contents:[...first.contents,...first.contents]}])assert.throws(()=>validateStagedGenerateContentRequest(f));
});
test('summary and private logger expose only closed query/attribution states',()=>{
 const f=payload(),s=stagedResearchResponseSummary(f);assert.ok(Object.isFrozen(s));assert.equal(s.queryMetadataState,'present');assert.equal(s.attributionState,'present');assert.ok(!JSON.stringify(s).includes('SYNTHETIC'));
 const logged=[];const logger=createPrivatePlanningLogger({info:v=>logged.push(v)});logger.info({event:'llm_first_planning_completed',diagnosticQueryMetadataState:'invalid_entries',diagnosticAttributionState:'absent',secret:'SYNTHETIC'});assert.equal(logged[0].diagnosticQueryMetadataState,'invalid_entries');logger.info({event:'llm_first_planning_completed',diagnosticQueryMetadataState:'SYNTHETIC_PRIVATE',diagnosticAttributionState:'SYNTHETIC_PRIVATE'});assert.ok(!JSON.stringify(logged).includes('SYNTHETIC'));
});

for(const invalid of [false,true])test(`five valid discovery sources select three exact read URLs; unselected final citation rejected=${invalid}`,async()=>{
 const first=payload(),c=first.candidates[0],urls=Array.from({length:5},(_,i)=>'https://official.example.org/source-'+i);
 c.groundingMetadata.groundingChunks=urls.map(uri=>({web:{uri,title:'Source'}}));c.groundingMetadata.groundingSupports=[{groundingChunkIndices:[0,1,2,3,4]}];
 let calls=0,reservations=0;const run=factory(async(_url,init)=>{
  calls++;if(calls===1)return Response.json(first);
  const body=JSON.parse(init.body);assert.equal(body.contents.length,1);assert.deepEqual(JSON.parse(body.contents[0].parts[1].text).urls,urls.slice(0,3));
  const final=payload({queries:[],read:true});final.candidates[0].groundingMetadata.groundingChunks[0].web.uri=urls[invalid?4:0];final.candidates[0].urlContextMetadata.urlMetadata=urls.slice(0,3).map(retrievedUrl=>({retrievedUrl,urlRetrievalStatus:'URL_RETRIEVAL_STATUS_SUCCESS'}));return Response.json(final);
 });
 if(invalid)await assert.rejects(()=>run(request,{reserveGeneration:()=>{reservations++;return true;}}));else{const web=await run(request,{reserveGeneration:()=>{reservations++;return true;}});assert.equal(web.blocks[0].citations[0].url,urls[0]);assert.deepEqual(web.searchSuggestions,[c.groundingMetadata.searchEntryPoint.renderedContent]);}
 assert.equal(calls,2);assert.equal(reservations,1);
});
test('invalid fifth discovery URL still fails before bounded selection or paid read',async()=>{
 const f=payload(),c=f.candidates[0];c.groundingMetadata.groundingChunks=Array.from({length:5},(_,i)=>({web:{uri:i===4?'http://127.0.0.1/private':'https://official.example.org/'+i}}));c.groundingMetadata.groundingSupports=[{groundingChunkIndices:[0]}];let calls=0;
 await assert.rejects(()=>factory(async()=>{calls++;return Response.json(f);})(request,{reserveGeneration:()=>assert.fail('invalid discovery read')}));assert.equal(calls,1);
});


test('request schema refuses the previously accepted invalid Content and Part constructions',()=>{
 for(const contents of [[{role:'not_a_role',parts:[{text:'synthetic'}]}],[{role:'user',parts:[{text:'synthetic'}],notAContentField:true}],[{role:'user',parts:[{text:'synthetic',notAPartField:true}]}],[{role:'user',parts:[{functionCall:{name:'synthetic',args:{}}}]}]])assert.throws(()=>validateStagedGenerateContentRequest(stagedGenerateContentBody(contents)));
});
test('fresh read preserves original task and exact URL identity, excluding every search-model field',async()=>{
 const first=payload();first.candidates[0].content.parts[0].text='Search-only source prose https://unselected.example.org/PRIVATE?signature=PRIVATE';first.candidates[0].content.outputOnlyUnknown='PRIVATE_MODEL_STATE';first.candidates[0].content.parts[0].providerExtension='PRIVATE_PART_STATE';
 let calls=0,original;
 await factory(async(_,init)=>{calls++;const body=JSON.parse(init.body);if(calls===1){original=body.contents[0].parts[0].text;return Response.json(first);}
  assert.equal(body.contents.length,1);assert.equal(body.contents[0].parts[0].text,original);assert.ok(!JSON.stringify(body).includes('PRIVATE'));assert.ok(!JSON.stringify(body).includes('SYNTHETIC_OPAQUE_SIGNATURE'));
  assert.deepEqual(JSON.parse(body.contents[0].parts[1].text).urls,[url]);return Response.json(payload({queries:[],read:true}));
 })(request);assert.equal(calls,2);
});
test('grounding redirect stays an opaque exact citation; no guessed destination or extra HTTP',async()=>{
 const redirect='https://vertexaisearch.cloud.google.com/grounding-api-redirect/SYNTHETIC?token=opaque',first=payload();first.candidates[0].groundingMetadata.groundingChunks[0].web.uri=redirect;let calls=0;
 const web=await factory(async(_,init)=>{calls++;if(calls===1)return Response.json(first);const body=JSON.parse(init.body);assert.deepEqual(JSON.parse(body.contents[0].parts[1].text).urls,[redirect]);const final=payload({queries:[],read:true});final.candidates[0].groundingMetadata.groundingChunks[0].web.uri=redirect;final.candidates[0].urlContextMetadata.urlMetadata[0].retrievedUrl=redirect;return Response.json(final);})(request);
 assert.equal(calls,2);assert.deepEqual(web.retrievedSourceURLs,[redirect]);
});
test('HTTP400 exposes closed rejection diagnostics once and never retries or falls back',async()=>{
 let calls=0,reserves=0;await assert.rejects(()=>factory(async()=>{calls++;return calls===1?Response.json(payload()):Response.json({error:{status:'INVALID_ARGUMENT',message:'Invalid JSON payload. PRIVATE_SECRET',details:[{'@type':'type.googleapis.com/google.rpc.BadRequest',fieldViolations:[{field:'contents[1].PRIVATE',description:'PRIVATE'}]}]}},{status:400});})(request,{reserveGeneration:()=>{reserves++;return true;}}),e=>{
  const d=safePrivateFailure(e),logged=[];createPrivatePlanningLogger({info:v=>logged.push(v)}).info({event:'llm_first_planning_completed',...d});assert.equal(d.diagnosticStage,'web_generate_read_http');assert.equal(d.diagnosticProviderHTTPStatus,400);assert.equal(d.diagnosticProviderRPCStatus,'INVALID_ARGUMENT');assert.equal(d.diagnosticProviderFieldMask,1);assert.equal(logged[0].diagnosticProviderMessageCategory,'invalid_payload');assert.ok(!JSON.stringify([e,d,logged]).includes('PRIVATE'));return true;
 });assert.equal(calls,2);assert.equal(reserves,1);
});
test('fresh read transport refuses invalid URL lists and injected role/part/state fields',async()=>{
 let calls=0;await factory(async(_,init)=>{calls++;if(calls===1)return Response.json(payload());const good=JSON.parse(init.body),input=JSON.parse(good.contents[0].parts[1].text);
  for(const urls of [[],Array(4).fill(url),[url,url],['http://127.0.0.1/private'],['https://user:pass@example.org/']]){const bad=structuredClone(good);bad.contents[0].parts[1].text=JSON.stringify({...input,urls});assert.throws(()=>validateStagedGenerateContentRequest(bad));}
  for(const mutate of [b=>{b.contents[0].role='model';},b=>{b.contents[0].parts[0].thoughtSignature='PRIVATE';},b=>{b.contents.push({role:'model',parts:[{text:'PRIVATE'}]});}]){const bad=structuredClone(good);mutate(bad);assert.throws(()=>validateStagedGenerateContentRequest(bad));}
  return Response.json(payload({queries:[],read:true}));
 })(request);assert.equal(calls,2);
});
