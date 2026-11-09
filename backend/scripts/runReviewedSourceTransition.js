// Opt-in only. A diagnostic success is NEVER a route/phone acceptance PASS.
import pg from 'pg';import {randomUUID} from 'node:crypto';
import {diagnoseSourceReadTransition,SOURCE_READ_DIAGNOSTIC_INPUT_SHA256} from './sourceReadTransitionDiagnostic.js';
import {ownerVercelDatabaseConfiguration} from '../src/ownerAccess/vercelOwnerRuntime.js';
import {PostgresOwnerRepository} from '../src/ownerAccess/postgresOwnerRepository.js';
import {claimSourceTransition,reserveSourceTransition,finishSourceTransition} from '../src/ownerAccess/sourceTransitionBudget.js';
const blocked=()=>{throw Error('source_transition_unavailable');};
export async function runReviewedSourceTransition({env=process.env,Pool=pg.Pool,fetchImpl=globalThis.fetch,now=Date.now}={}){
 if(env.WANDERFUL_SOURCE_TRANSITION!=='approved_source_transition_once')return {ran:false};
 if(env.VERCEL_ENV!=='production'||['OWNER_ACCESS_ENABLED','OWNER_ACCESS_SUPPLEMENT_ENABLED','OWNER_ACCESS_FOLLOWUP_ENABLED'].some(k=>env[k]!=='false')||env.OWNER_ACCESS_ACCEPTANCE_ENABLED==='true'||env.GOOGLE_MODEL!=='gemini-3.8-flash'||!env.GOOGLE_API_KEY?.trim())blocked();
 const expiry=Date.parse(env.WANDERFUL_ACCEPTANCE_EXPIRES_AT);if(!Number.isSafeInteger(expiry)||new Date(expiry).toISOString()!==env.WANDERFUL_ACCEPTANCE_EXPIRES_AT||expiry-now()<150000||expiry-now()>540000||expiry>Date.parse('2026-10-14T14:07:20.536Z')||env.WANDERFUL_ACCEPTANCE_INPUT_SHA256!==SOURCE_READ_DIAGNOSTIC_INPUT_SHA256)blocked();
 const p={approvalSHA256:env.WANDERFUL_ACCEPTANCE_APPROVAL_SHA256,backendTree:env.WANDERFUL_ACCEPTANCE_BACKEND_TREE,inputSHA256:SOURCE_READ_DIAGNOSTIC_INPUT_SHA256,keyId:env.OWNER_ACCESS_KEY_ID,origin:env.OWNER_ACCESS_ORIGIN,expiresAt:expiry};
 const pool=new Pool(ownerVercelDatabaseConfiguration(env));pool.on('error',()=>{});const repo=new PostgresOwnerRepository({pool}),jobId=randomUUID();
 const controller=new AbortController(),timer=setTimeout(()=>controller.abort(),Math.min(120000,expiry-now()));
 try{
  await repo.readiness();await repo.planningWaveReadiness();await repo.transaction(c=>claimSourceTransition(c,p,jobId));
  const diagnostic=await diagnoseSourceReadTransition({apiKey:env.GOOGLE_API_KEY,signal:controller.signal,fetchImpl,reserveAttempt:request=>repo.transaction(c=>reserveSourceTransition(c,p,jobId,request))});
  // Includes read-only reconciliation after any unknown reservation. No retry.
  const saved=await repo.transaction(c=>finishSourceTransition(c,p,jobId,diagnostic));
  return {ran:true,diagnosticVerified:diagnostic.state==='verified',routeAcceptance:false,google:saved.usage.google,graphhopper:0,resultSHA256:saved.resultSHA256};
 }finally{clearTimeout(timer);controller.abort();await pool.end();}
}
if(process.argv[1]?.endsWith('/runReviewedSourceTransition.js'))runReviewedSourceTransition().then(r=>{if(r.ran){console.info({event:'source_transition_finished',...r});if(!r.diagnosticVerified)process.exitCode=1;}}).catch(()=>{console.error('source_transition_blocked');process.exitCode=1;});
