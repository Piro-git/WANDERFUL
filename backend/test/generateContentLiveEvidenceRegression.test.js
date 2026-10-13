import test from 'node:test';
import assert from 'node:assert/strict';
import {createGenerateContentWebResearch,generateContentResponseSummary} from '../src/dynamicResearch/generateContentWebResearch.js';

// Synthetic counterexample family, NOT a reconstruction of the discarded real
// response. The live closed summary cannot distinguish these query shapes.
function fixture(queryShape){
 const urls=['https://official.example.org/one','https://official.example.org/two'];
 const groundingMetadata={groundingChunks:urls.map(uri=>({web:{uri}})),groundingSupports:Array.from({length:6},(_,i)=>({groundingChunkIndices:[i%2]}))};
 if(queryShape!=='absent')groundingMetadata.webSearchQueries=queryShape;
 return {candidates:[{finishReason:'STOP',content:{role:'model',parts:[{text:'SYNTHETIC source-backed answer.'}]},groundingMetadata,urlContextMetadata:{urlMetadata:urls.map(retrievedUrl=>({retrievedUrl,urlRetrievalStatus:'URL_RETRIEVAL_STATUS_SUCCESS'}))}}],usageMetadata:{totalTokenCount:30961}};
}
for(const [name,shape] of [['absent','absent'],['wrong type',{private:'SYNTHETIC_PRIVATE_QUERY'}],['above supported cap',Array(21).fill('SYNTHETIC_QUERY')]]){
 test(`live null query summary is ambiguous: ${name}; reads/sources/supports never rescue search`,async()=>{
  const payload=fixture(shape),summary=generateContentResponseSummary(payload);
  assert.equal(summary.finishReason,'STOP');assert.equal(summary.queryCount,null);assert.equal(summary.readCount,2);assert.equal(summary.sourceCount,2);assert.equal(summary.supportCount,6);assert.equal(summary.functionCalls,0);
  assert.ok(!JSON.stringify(summary).includes('SYNTHETIC'));
  let network=0,reservations=0;const run=createGenerateContentWebResearch({apiKey:'offline-fixture-only',model:'gemini-3.8-flash',fetchImpl:async()=>{network++;return Response.json(payload);}});
  await assert.rejects(()=>run({prompt:'Synthetic public request',locationName:'Fixture place'},{reserveGeneration:async()=>{reservations++;return true;}}),{code:'web_research_unverified',privateResearchStage:'web_generate_validation',privateResearchValidationReason:'search_evidence_missing'});
  assert.equal(network,1);assert.equal(reservations,0);
 });
}
test('explicit empty queries are reported as zero and still fail initial search evidence',async()=>{
 const payload=fixture([]);assert.equal(generateContentResponseSummary(payload).queryCount,0);
 const run=createGenerateContentWebResearch({apiKey:'offline-fixture-only',model:'gemini-3.8-flash',fetchImpl:async()=>Response.json(payload)});
 await assert.rejects(()=>run({prompt:'Public fixture',locationName:'Fixture'}),{privateResearchValidationReason:'search_evidence_missing'});
});
test('positive disclosed queries are distinct from unknown search-call count',async()=>{
 const payload=fixture(['SYNTHETIC_QUERY']);
 const run=createGenerateContentWebResearch({apiKey:'offline-fixture-only',model:'gemini-3.8-flash',fetchImpl:async()=>Response.json(payload)});
 const result=await run({prompt:'Public fixture',locationName:'Fixture'});
 assert.equal(result.observedSearchQueries,1);assert.equal(result.observedSearchCalls,null);assert.equal(result.retrievedSourceURLs.length,2);assert.equal(result.blocks[0].citations.length,6);
});
