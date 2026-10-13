// Inactive on import and normal builds. No public route or native impersonation.
import pg from 'pg';
import {randomUUID,createHash} from 'node:crypto';
import {ownerVercelDatabaseConfiguration} from '../src/ownerAccess/vercelOwnerRuntime.js';
import {PostgresOwnerRepository} from '../src/ownerAccess/postgresOwnerRepository.js';
import {validateWebResearchEnvelope} from '../src/dynamicResearch/webResearch.js';
import {createGenerateContentWebResearch,GENERATE_CONTENT_RESEARCH_URL,validateGenerateContentResearchRequest} from '../src/dynamicResearch/generateContentWebResearch.js';
import {safePrivateFailure} from '../src/ownerAccess/privatePlanningDiagnostics.js';
import {GENERATE_PUBLIC_REQUEST,GENERATE_INPUT_SHA256} from '../src/ownerAccess/generateContentVerificationRequest.js';
import {verificationConfiguration,claimGenerateVerification,reserveGenerateGoogle,authorizeGenerateReadback,finishGenerateVerification,FIRST_COLUMNS,summaryValues} from '../src/ownerAccess/generateContentVerificationBudget.js';
const blocked=()=>{throw Object.assign(new Error('verification_unavailable'),{code:'verification_unavailable'});};
export async function runReviewedGenerateContentVerification({env=process.env,Pool=pg.Pool,fetchImpl=globalThis.fetch}={}){
 if(env.WANDERFUL_GENERATE_VERIFICATION!=='approved_research_once')return {ran:false};
 if(env.VERCEL_ENV!=='production'||['OWNER_ACCESS_ENABLED','OWNER_ACCESS_SUPPLEMENT_ENABLED','OWNER_ACCESS_FOLLOWUP_ENABLED'].some(k=>env[k]!=='false')||env.GOOGLE_MODEL!=='gemini-3.8-flash'||!env.GOOGLE_API_KEY?.trim())blocked();
 const expiry=Date.parse(env.WANDERFUL_GENERATE_EXPIRES_AT);if(!Number.isFinite(expiry)||new Date(expiry).toISOString()!==env.WANDERFUL_GENERATE_EXPIRES_AT||expiry-Date.now()<120000||expiry-Date.now()>600000||env.WANDERFUL_GENERATE_INPUT_SHA256!==GENERATE_INPUT_SHA256)blocked();
 const p=verificationConfiguration({approvalSHA256:env.WANDERFUL_GENERATE_APPROVAL_SHA256,backendTree:env.WANDERFUL_GENERATE_BACKEND_TREE,inputSHA256:GENERATE_INPUT_SHA256,keyId:env.OWNER_ACCESS_KEY_ID,origin:env.OWNER_ACCESS_ORIGIN,expiresAt:expiry});
 const pool=new Pool(ownerVercelDatabaseConfiguration(env));pool.on('error',()=>{});const repo=new PostgresOwnerRepository({pool}),jobId=randomUUID();
 const controller=new AbortController();const timer=setTimeout(()=>controller.abort(),Math.min(120000,expiry-Date.now()));
 let attempts=0,readback=false,full=false,error=null,web=null;const statuses=[],shapes=[];
 try{
  await repo.readiness();await repo.planningWaveReadiness();await repo.transaction(c=>claimGenerateVerification(c,p,jobId));
  try{
   const accountedFetch=async(url,init)=>{
    const target=new URL(url),body=JSON.parse(init.body);
    if(controller.signal.aborted||Date.now()>=expiry||target.href!==GENERATE_CONTENT_RESEARCH_URL||init.method!=='POST'||attempts>=2)blocked();
    validateGenerateContentResearchRequest(body);
    if(attempts===0){if(createHash('sha256').update(init.body).digest('hex')!==GENERATE_INPUT_SHA256)blocked();}
    else if(!readback||JSON.stringify(body.tools)!==JSON.stringify([{urlContext:{}}]))blocked();
    await repo.transaction(c=>reserveGenerateGoogle(c,p,jobId));attempts++;
    if(controller.signal.aborted||Date.now()>=expiry)blocked();
    const response=await fetchImpl(url,{...init,redirect:'error'});statuses[attempts-1]=response.status;return response;
   };
   const research=createGenerateContentWebResearch({apiKey:env.GOOGLE_API_KEY,model:'gemini-3.8-flash',fetchImpl:accountedFetch,observeResponse:s=>{shapes[attempts-1]=s;}});
   web=await research(GENERATE_PUBLIC_REQUEST,{signal:controller.signal,reserveGeneration:async()=>{
    if(attempts!==1||readback||controller.signal.aborted)blocked();
    // Called by the exact adapter only after strict STOP + genuine query/source/
    // citation validation. No raw payload or arbitrary URL/name is dispatched.
    await repo.transaction(c=>authorizeGenerateReadback(c,p,jobId,shapes[0],statuses[0]));readback=true;return true;
   }});
   if(controller.signal.aborted||Date.now()>=expiry)blocked();
   validateWebResearchEnvelope(web);full=true;
  }catch(e){error=e;}
  const first=shapes[0],last=shapes[attempts-1],summary=error?safePrivateFailure(error):null;
  const result=Object.fromEntries(FIRST_COLUMNS.map((k,i)=>[k,summaryValues(first,statuses[0])[i]]));
  Object.assign(result,{last_finish_reason:last?.finishReason??null,last_http_status:statuses[attempts-1]??null,last_query_count:last?.queryCount??null,last_source_count:last?.sourceCount??null,last_read_count:last?.readCount??null,last_total_tokens:last?.totalTokens??null,full_research_valid:full,result_failure:full?'none':error?.code==='verification_unavailable'?'verification_unavailable':summary?.diagnosticCode??'unclassified',result_stage:summary?.diagnosticStage??'unclassified',validation_reason:summary?.diagnosticValidationReason??null,validated_search_calls:null,validated_query_count:full?web.observedSearchQueries:null,validated_read_count:full?web.retrievedSourceURLs.length:null,validated_citation_count:full?web.blocks.reduce((n,b)=>n+b.citations.length,0):null,evidence_sha256:full?createHash('sha256').update(JSON.stringify(web)).digest('hex'):null,attribution_sha256:full?createHash('sha256').update(JSON.stringify(web.searchSuggestions)).digest('hex'):null,attribution_count:full?web.searchSuggestions.length:null});
  await repo.transaction(c=>finishGenerateVerification(c,p,jobId,result));
  return {ran:true,attempts,readbackAuthorized:readback,...result};
 }finally{clearTimeout(timer);controller.abort();await pool.end();}
}
if(process.argv[1]?.endsWith('/runReviewedGenerateContentVerification.js'))runReviewedGenerateContentVerification().then(r=>{if(r.ran)console.info({event:'reviewed_generate_content_verification_finished',...r});}).catch(()=>{console.error('reviewed_generate_content_verification_blocked');process.exitCode=1;});
