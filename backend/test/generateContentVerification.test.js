import test from 'node:test';import assert from 'node:assert/strict';import {readFileSync} from 'node:fs';
import {runReviewedGenerateContentVerification} from '../scripts/runReviewedGenerateContentVerification.js';
import {generateContentResponseSummary,createGenerateContentWebResearch} from '../src/dynamicResearch/generateContentWebResearch.js';
import {GENERATE_INPUT_SHA256} from '../src/ownerAccess/generateContentVerificationRequest.js';
import {prepareGenerateContentVerification} from '../../docs/operations/research-generate-content-20261013/prepareGenerateContentVerification.mjs';
test('inactive import/ordinary build and wrong active context cannot read secrets, connect or fetch',async()=>{
 let touched=false;class Pool{constructor(){touched=true;throw Error('must not connect');}}
 assert.deepEqual(await runReviewedGenerateContentVerification({env:{},Pool,fetchImpl:()=>{touched=true;}}),{ran:false});
 for(const env of [{WANDERFUL_GENERATE_VERIFICATION:'approved_research_once',VERCEL_ENV:'preview'},{WANDERFUL_GENERATE_VERIFICATION:'approved_research_once',VERCEL_ENV:'production',OWNER_ACCESS_ENABLED:'true'}])await assert.rejects(runReviewedGenerateContentVerification({env,Pool,fetchImpl:()=>{touched=true;}}));assert.equal(touched,false);
});
test('GenerateContent observer exposes only frozen enums/counts, never opaque provider data',async()=>{
 const marker='SYNTHETIC_PRIVATE_URL_ARGS_KEY_TEXT_SIGNATURE';
 const f={candidates:[{finishReason:'STOP',content:{role:'model',parts:[{functionCall:{name:marker,args:{private:marker}},thoughtSignature:marker}]},groundingMetadata:{webSearchQueries:[marker],groundingChunks:[{web:{uri:marker}}],searchEntryPoint:{renderedContent:marker}}}],usageMetadata:{totalTokenCount:120,private:marker}};
 const summary=generateContentResponseSummary(f);assert.ok(Object.isFrozen(summary));assert.equal(summary.finishReason,'STOP');assert.equal(summary.functionCalls,1);assert.equal(summary.queryCount,1);assert.equal(summary.totalTokens,120);assert.ok(!JSON.stringify(summary).includes(marker));
 for(const n of [Infinity,-1,1.5,1000001,marker])assert.equal(generateContentResponseSummary({usageMetadata:{totalTokenCount:n}}).totalTokens,null);
 assert.equal(generateContentResponseSummary({candidates:[{finishReason:marker}]}).finishReason,'UNRECOGNIZED');
 let calls=0,observed=0;const fn=createGenerateContentWebResearch({apiKey:'offline',model:'gemini-3.8-flash',fetchImpl:async()=>{calls++;return Response.json(f);},observeResponse:s=>{observed++;assert.equal(s.functionCalls,1);throw Error(marker);}});
 await assert.rejects(()=>fn({prompt:'Public test',locationName:'Public location'}),{code:'web_research_unverified',privateResearchValidationReason:'research_action_invalid'});assert.equal(calls,1);assert.equal(observed,1);
});
test('proposal generator fixes exact body/source/key/expiry and never renews spent native admission',()=>{
 const now=Date.parse('2026-10-13T00:00:00Z'),p={approvalSHA256:'a'.repeat(64),backendTree:'b'.repeat(40),inputSHA256:GENERATE_INPUT_SHA256,keyId:'A'.repeat(43),origin:'https://backend-zeta-amber-69.vercel.app',expiresAtUTC:'2026-10-13T00:05:00.000Z'};const v=prepareGenerateContentVerification(p,{now});assert.equal(v.executed,false);assert.equal(v.maximumGoogle,2);assert.equal(v.nativeCalls,0);assert.ok(v.sql.includes('g<>11'));assert.ok(v.sql.includes('intent_used=1 AND requests_used=1 AND google_used=3'));assert.equal(v.buildOverrides.WANDERFUL_GENERATE_INPUT_SHA256,GENERATE_INPUT_SHA256);
 for(const patch of [{expiresAtUTC:'2026-10-12T23:59:59.000Z'},{expiresAtUTC:'2026-10-13T00:11:00.000Z'},{inputSHA256:'c'.repeat(64)},{keyId:"'invalid"},{backendTree:'wrong'}])assert.throws(()=>prepareGenerateContentVerification({...p,...patch},{now}));
});
test('only an explicitly selected one-off config has provider execution; normal package/config stay unchanged',()=>{
 const pkg=JSON.parse(readFileSync(new URL('../package.json',import.meta.url))),normal=JSON.parse(readFileSync(new URL('../vercel.json',import.meta.url))),one=JSON.parse(readFileSync(new URL('../../docs/operations/research-generate-content-20261013/vercel.generate-content-verification.proposal.json',import.meta.url)));assert.equal(pkg.scripts.build,'node scripts/check-javascript.js');assert.equal(normal.buildCommand,undefined);assert.ok(one.buildCommand.startsWith('node scripts/runReviewedGenerateContentVerification.js && npm run build'));assert.equal(normal.functions['api/index.js'].maxDuration,one.functions['api/index.js'].maxDuration);
});
