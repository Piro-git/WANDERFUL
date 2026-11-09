import test from 'node:test';
import assert from 'node:assert/strict';
import {runReviewedSourceTransition} from '../scripts/runReviewedSourceTransition.js';
import {sourceTransitionActivationSQL} from '../src/ownerAccess/sourceTransitionBudget.js';
import {SOURCE_READ_DIAGNOSTIC_INPUT_SHA256} from '../scripts/sourceReadTransitionDiagnostic.js';
const now=Date.parse('2026-10-14T13:00:00.000Z');
const env={WANDERFUL_SOURCE_TRANSITION:'approved_source_transition_once',VERCEL_ENV:'production',OWNER_ACCESS_ENABLED:'false',OWNER_ACCESS_SUPPLEMENT_ENABLED:'false',OWNER_ACCESS_FOLLOWUP_ENABLED:'false',GOOGLE_MODEL:'gemini-3.8-flash',GOOGLE_API_KEY:'SYNTHETIC',WANDERFUL_ACCEPTANCE_EXPIRES_AT:new Date(now+540000).toISOString(),WANDERFUL_ACCEPTANCE_INPUT_SHA256:SOURCE_READ_DIAGNOSTIC_INPUT_SHA256};
const failIO=()=>assert.fail('unexpected DB or network IO');
test('ordinary deployment remains inert before reading credentials or opening DB',async()=>{
 const closed=new Proxy({},{get(_,k){assert.equal(k,'WANDERFUL_SOURCE_TRANSITION');return undefined;}});
 assert.deepEqual(await runReviewedSourceTransition({env:closed,Pool:failIO,fetchImpl:failIO}),{ran:false});
});
for(const [name,patch] of Object.entries({preview:{VERCEL_ENV:'preview'},public:{OWNER_ACCESS_ENABLED:'true'},supplement:{OWNER_ACCESS_SUPPLEMENT_ENABLED:'true'},followup:{OWNER_ACCESS_FOLLOWUP_ENABLED:'true'},acceptance:{OWNER_ACCESS_ACCEPTANCE_ENABLED:'true'},model:{GOOGLE_MODEL:'other'},missingKey:{GOOGLE_API_KEY:''},wrongInput:{WANDERFUL_ACCEPTANCE_INPUT_SHA256:'0'.repeat(64)},shortWindow:{WANDERFUL_ACCEPTANCE_EXPIRES_AT:new Date(now+149999).toISOString()},longWindow:{WANDERFUL_ACCEPTANCE_EXPIRES_AT:new Date(now+540001).toISOString()},expired:{WANDERFUL_ACCEPTANCE_EXPIRES_AT:new Date(now-1).toISOString()},noncanonical:{WANDERFUL_ACCEPTANCE_EXPIRES_AT:'2026-10-14T13:09:00Z'}}))test('operator rejects '+name+' before all IO',async()=>{
 await assert.rejects(()=>runReviewedSourceTransition({env:{...env,...patch},now:()=>now,Pool:failIO,fetchImpl:failIO}),/source_transition_unavailable/);
});
test('absolute grant cannot be extended by a fresh nine-minute window',async()=>{
 const late=Date.parse('2026-10-14T14:06:00.000Z');await assert.rejects(()=>runReviewedSourceTransition({env:{...env,WANDERFUL_ACCEPTANCE_EXPIRES_AT:new Date(late+540000).toISOString()},now:()=>late,Pool:failIO,fetchImpl:failIO}),/source_transition_unavailable/);
});
test('activation rejects interpolated identity/source and wrong fixed input',()=>{
 const p={approvalSHA256:'a'.repeat(64),backendTree:'b'.repeat(40),keyId:'K'.repeat(43),origin:'https://backend-zeta-amber-69.vercel.app',inputSHA256:SOURCE_READ_DIAGNOSTIC_INPUT_SHA256};
 for(const name of Object.keys(p))assert.throws(()=>sourceTransitionActivationSQL({...p,[name]:"'; SELECT 1;--"}),/diagnostic_activation_invalid/);
 assert.match(sourceTransitionActivationSQL(p),/FROM wanderful_owner_budget_v1.route_acceptance WHERE phase='route_correction'/);
 assert.ok(!sourceTransitionActivationSQL(p).includes('UPDATE'));
});
