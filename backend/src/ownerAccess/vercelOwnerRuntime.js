import {createPrivatePlanningLogger} from './privatePlanningDiagnostics.js';
import pg from 'pg';
import {readFileSync} from 'node:fs';
import {fileURLToPath} from 'node:url';
import {verifyCampaignSourceProof} from './campaignSourceProof.js';
import {createPlaceSources} from '../dynamicResearch/placeSources.js';
import {WIKIDATA_USER_AGENT} from '../dynamicResearch/wikidataPlaces.js';
import {prepareVercelDatabaseCA,VERCEL_DATABASE_CA_PATH} from '../operations/vercelDatabaseCA.js';
import {ownerServiceConfiguration,createOwnerRequestHandler} from './ownerService.js';
import {PostgresOwnerRepository} from './postgresOwnerRepository.js';

export const OWNER_PROJECT_REF='mbvzwsrtqcrwhvykugcd';
export const OWNER_POOLER_HOST='aws-0-eu-central-1.pooler.supabase.com';
export const OWNER_CA_FINGERPRINT='807025ad50d4ed219d2c9c7d299c004f824eb00cf7f65afef607d07b72e6cafa';
export function ownerVercelDatabaseConfiguration(env){
  const url=new URL(env.OWNER_ACCESS_DATABASE_URL);
  const direct=url.hostname===`db.${OWNER_PROJECT_REF}.supabase.co`&&decodeURIComponent(url.username)==='wanderful_owner_runtime';
  const session=url.hostname===OWNER_POOLER_HOST&&decodeURIComponent(url.username)===`wanderful_owner_runtime.${OWNER_PROJECT_REF}`;
  if(env.NODE_TLS_REJECT_UNAUTHORIZED==='0'||!['postgres:','postgresql:'].includes(url.protocol)||!(direct||session)||
    !url.password||url.port!=='5432'||url.pathname!=='/postgres'||url.hash||
    url.searchParams.getAll('sslmode').length!==1||url.searchParams.get('sslmode')!=='verify-full'||
    url.searchParams.getAll('sslrootcert').length!==1||url.searchParams.get('sslrootcert')!==VERCEL_DATABASE_CA_PATH||
    [...url.searchParams.keys()].some(k=>!['sslmode','sslrootcert'].includes(k))||
    env.APP_ATTEST_DATABASE_CA_SHA256!==OWNER_CA_FINGERPRINT)throw Error('owner_database_configuration_unavailable');
  prepareVercelDatabaseCA({...env,APP_ATTEST_DATABASE_URL:url.href});
  // Remove libpq URL TLS switches before pg parses the URL, so the explicit
  // Node TLS CA/hostname validation cannot be replaced by connection options.
  url.search='';
  return {connectionString:url.href,ssl:{rejectUnauthorized:true,ca:env.APP_ATTEST_DATABASE_CA_PEM},max:2,
    connectionTimeoutMillis:5000,idleTimeoutMillis:30000,statement_timeout:5000,query_timeout:6000,idle_in_transaction_session_timeout:10000};
}

// Independent owner admission; public App-Attest configuration stays separate.
// This adds only reserved owner paths to the existing project, never a fallback
// from public authentication. Request headers cannot select a different role.
export function createVercelPrivateOwnerHandler({env=process.env,PoolClass=pg.Pool,fetchImpl=globalThis.fetch,publicFetchImpl,sourceProofReader}={}){
  let runtime,inFlight;
  async function admit(){
    if(inFlight)return inFlight;
    inFlight=(async()=>{
      if(env.OWNER_ACCESS_DYNAMIC_RESEARCH_ENABLED!=='true'||env.OWNER_ACCESS_ENABLED!=='true')return false;
      try{
        if(!runtime){
          const campaign=env.OWNER_ACCESS_CAMPAIGN_ENABLED==='true';
          const legacyConfiguration=campaign?undefined:ownerServiceConfiguration(env);
          const pool=new PoolClass(ownerVercelDatabaseConfiguration(env));
          pool.on('error',()=>{});
          try{
            const repository=new PostgresOwnerRepository({pool});
            await repository.readiness();
            const activationExpiresAt=campaign?await repository.campaignActivationExpiry({campaignId:env.OWNER_ACCESS_CAMPAIGN_ID,keyId:env.OWNER_ACCESS_KEY_ID}):undefined;
            const configuration=legacyConfiguration??ownerServiceConfiguration(env,{activationExpiresAt});
            const handler=createOwnerRequestHandler({repository,configuration,fetchImpl,publicFetchImpl,privatePrefix:true,logger:createPrivatePlanningLogger(console)});
            runtime={pool,repository,handler,configuration};
          }catch{await pool.end();return false;}
        }
        if(Date.now()>=runtime.configuration.dynamic.expiresAt)return false;
        await runtime.repository.readiness();
        await runtime.repository.planningWaveReadiness();
        if(runtime.configuration.dynamic.campaign)await runtime.repository.campaignReadiness(runtime.configuration.dynamic.campaign);
        if(runtime.configuration.dynamic.supplement)await runtime.repository.planningSupplementReadiness(runtime.configuration.dynamic.supplement);
        if(runtime.configuration.dynamic.acceptance)await runtime.repository.planningAcceptanceReadiness(runtime.configuration.dynamic.acceptance);
        if(runtime.configuration.dynamic.followup)await runtime.repository.planningFollowupReadiness(runtime.configuration.dynamic.followup);
        if(!await runtime.repository.findActiveOwnerKey({keyId:runtime.configuration.dynamic.keyId}))return false;
        return true;
      }catch{return false;}
    })();
    try{return await inFlight;}finally{inFlight=undefined;}
  }
  return async(request,response)=>{
    if(request.url==='/api/private-owner/source-readyz'){
      const controller=new AbortController(),abort=()=>controller.abort();
      request.once('aborted',abort);response.once('close',()=>{if(!response.writableEnded)abort();});
      const timer=setTimeout(abort,20000);
      try{
        if(request.method!=='GET'||env.NODE_ENV!=='production'||env.VERCEL_ENV!=='preview'||env.OWNER_ACCESS_ENABLED!=='true'||env.OWNER_ACCESS_DYNAMIC_RESEARCH_ENABLED!=='true'||env.OWNER_ACCESS_CAMPAIGN_ENABLED!=='true'||env.VERCEL_PROJECT_ID!=='prj_s58Xlu24J4AkuvUIjDaX5Uc454R7'||!/^dpl_[A-Za-z0-9]+$/.test(env.VERCEL_DEPLOYMENT_ID??'')||!/^backend-[a-z0-9-]+\.vercel\.app$/.test(env.VERCEL_URL??'')||request.headers.host!==env.VERCEL_URL)throw Error('source_preflight_unavailable');
        const root=fileURLToPath(new URL('../../',import.meta.url));
        const source=sourceProofReader?sourceProofReader():verifyCampaignSourceProof(root,JSON.parse(readFileSync(new URL('../../.campaign-source-proof.json',import.meta.url),'utf8')));
        const ready=await createPlaceSources({fetchImpl,userAgent:WIKIDATA_USER_AGENT}).readiness({signal:controller.signal});
        response.writeHead(200,{'Content-Type':'application/json','Cache-Control':'no-store','X-Wanderful-Source-Commit':source.commit,'X-Wanderful-Backend-Tree':source.backendTree,'X-Wanderful-Source-Proof':source.proofSHA256,'X-Wanderful-Place-Source':ready.source});
        response.end(JSON.stringify({status:'ready'}));
      }catch{response.writeHead(503,{'Content-Type':'application/json','Cache-Control':'no-store'});response.end(JSON.stringify({error:{code:'source_preflight_unavailable',message:'Private source readiness is unavailable.'}}));}
      finally{clearTimeout(timer);request.removeListener('aborted',abort);controller.abort();}
      return;
    }
    if(!await admit()){
      response.writeHead(503,{'Content-Type':'application/json','Cache-Control':'no-store'});
      response.end(JSON.stringify({error:{code:'owner_access_unavailable',message:'Private owner access is unavailable.'}}));return;
    }
    return runtime.handler(request,response);
  };
}

export function isPrivateOwnerPath(path){
  return typeof path==='string'&&(path.startsWith('/api/private-owner/')||path.startsWith('/api/owner-access/'));
}
