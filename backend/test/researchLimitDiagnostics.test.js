import test from 'node:test';import assert from 'node:assert/strict';
import {parseGenerateContentGrounding,createGenerateContentWebResearch} from '../src/dynamicResearch/generateContentWebResearch.js';
import {safePrivateFailure,createPrivatePlanningLogger} from '../src/ownerAccess/privatePlanningDiagnostics.js';
const payload=()=>({candidates:[{finishReason:'STOP',content:{role:'model',parts:[{text:'Synthetic source.'}]},groundingMetadata:{webSearchQueries:['Synthetic'],groundingChunks:[{web:{uri:'https://official.example.org/a'}}],groundingSupports:[{groundingChunkIndices:[0]}]}}]});
for(const limit of ['cited_blocks','text_characters','citation_count'])test(`closed parser limit diagnosis: ${limit}`,()=>{
 const f=payload(),c=f.candidates[0];if(limit==='text_characters')c.content.parts[0].text='X'.repeat(12001);
 if(limit==='cited_blocks'){c.content.parts=Array.from({length:9},()=>({text:'Synthetic'}));c.groundingMetadata.groundingSupports=Array.from({length:9},(_,partIndex)=>({segment:{partIndex},groundingChunkIndices:[0]}));}
 if(limit==='citation_count')c.groundingMetadata.groundingSupports=Array.from({length:21},()=>({groundingChunkIndices:[0,0]}));
 assert.throws(()=>parseGenerateContentGrounding(f,{requireRead:false}),e=>{assert.equal(e.privateResearchValidationReason,'web_limits_exceeded');assert.equal(e.privateResearchLimit,limit);const safe=safePrivateFailure(e);assert.equal(safe.diagnosticLimit,limit);assert.ok(!JSON.stringify(safe).includes('Synthetic'));return true;});
});
test('legacy URL-selection limit is separate from parser limits',async()=>{
 const f=payload(),c=f.candidates[0];c.groundingMetadata.groundingChunks=Array.from({length:4},(_,i)=>({web:{uri:'https://official.example.org/'+i}}));c.groundingMetadata.groundingSupports=[{groundingChunkIndices:[0,1,2,3]}];
 const research=createGenerateContentWebResearch({apiKey:'synthetic',model:'gemini-3.8-flash',fetchImpl:async()=>Response.json(f)});
 await assert.rejects(()=>research({prompt:'Synthetic request',locationName:'Synthetic',intent:{activityType:'hiking',routeType:'loop',targetDistanceKm:15}}),e=>e.privateResearchLimit==='readback_sources');
});
test('private limit logging accepts only closed enum and never untrusted content',()=>{
 const emitted=[],logger=createPrivatePlanningLogger({info:v=>emitted.push(v)});
 for(const diagnosticLimit of ['text_characters','PRIVATE_SOURCE_TEXT',{private:'PRIVATE_SOURCE_TEXT'}])logger.info({event:'llm_first_planning_completed',diagnosticLimit,prompt:'PRIVATE_PROMPT'});
 assert.equal(emitted[0].diagnosticLimit,'text_characters');assert.equal(emitted[1].diagnosticLimit,undefined);assert.equal(emitted[2].diagnosticLimit,undefined);assert.ok(!JSON.stringify(emitted).includes('PRIVATE'));
});
