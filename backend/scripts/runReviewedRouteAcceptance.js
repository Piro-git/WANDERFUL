import {createPlanningCallBudget} from '../src/dynamicResearch/callBudget.js';
// Opt-in operator execution only. Ordinary builds/imports never run this.
import pg from 'pg';import {randomUUID} from 'node:crypto';
import {ownerVercelDatabaseConfiguration} from '../src/ownerAccess/vercelOwnerRuntime.js';
import {PostgresOwnerRepository} from '../src/ownerAccess/postgresOwnerRepository.js';
import {claimRouteAcceptance,reserveRouteAcceptanceProvider,finishRouteAcceptance} from '../src/ownerAccess/routeAcceptanceBudget.js';
import {ROUTE_ACCEPTANCE_INPUT,ROUTE_ACCEPTANCE_INPUT_SHA256} from '../src/ownerAccess/routeAcceptanceRequest.js';
import {routeAcceptanceEvidence,checkAcceptancePhotos} from '../src/ownerAccess/routeAcceptanceEvidence.js';
import {parseIntentEndpoint} from '../src/parseIntent.js';
import {createProductionLLMPlanningAdapters} from '../src/llmPlanning/adapters/productionAdapterComposition.js';
import {createGraphHopperProvider} from '../src/routing/graphHopperProvider.js';
import {createDynamicDependencies} from '../src/dynamicResearch/composition.js';
import {createLLMFirstPlanningEndpoint} from '../src/llmPlanning/llmFirstPlanningEndpoint.js';
import {validateDynamicRequest} from '../src/dynamicResearch/contract.js';
import {GENERATE_CONTENT_RESEARCH_URL} from '../src/dynamicResearch/generateContentWebResearch.js';
import {validateStagedGenerateContentRequest} from '../src/dynamicResearch/stagedGenerateContentWebResearch.js';
import {publicFetch} from '../src/dynamicResearch/publicSources.js';
import {safePrivateFailure,createPrivatePlanningLogger} from '../src/ownerAccess/privatePlanningDiagnostics.js';
const blocked=()=>{throw Object.assign(Error('acceptance_unavailable'),{code:'acceptance_unavailable'});};
export function acceptanceRequestFromRemote(intent,start,input=ROUTE_ACCEPTANCE_INPUT){
 if(intent?.parserSource!=='remoteAI'||intent.rawPrompt!==input.prompt||intent.routeType!=='loop'||!intent.startLocationQuery||!start?.coordinate)blocked();
 return validateDynamicRequest({schemaVersion:3,parserSource:intent.parserSource,prompt:input.prompt,locale:input.locale,researchMode:'web_and_map',locationName:intent.startLocationQuery,anchor:start.coordinate,end:null,
  intent:{activityType:intent.activityType,routeType:intent.routeType,targetDistanceKm:intent.targetDistanceKm,difficulty:intent.difficulty},
  preferences:{desiredFeatures:intent.desiredFeatures,avoidFeatures:intent.avoidFeatures,targetDurationMinutes:intent.targetDurationMinutes,distanceOrigin:'prompt',preferenceOrigin:'prompt'},
  constraints:{maximumDistanceKm:null,maximumDurationMinutes:null,maximumElevationGainMeters:null,hardAvoidances:[]}});
}
export async function runReviewedRouteAcceptance({env=process.env,Pool=pg.Pool,fetchImpl=globalThis.fetch,publicFetchImpl=publicFetch}={}){
 const acceptancePhase=env.WANDERFUL_ROUTE_ACCEPTANCE==='approved_model_context_once'?'model_context':env.WANDERFUL_ROUTE_ACCEPTANCE==='approved_waypoint_audit_once'?'waypoint_audit':env.WANDERFUL_ROUTE_ACCEPTANCE==='approved_loop_feedback_once'?'loop_feedback':env.WANDERFUL_ROUTE_ACCEPTANCE==='approved_full_route_once'?'full_route':env.WANDERFUL_ROUTE_ACCEPTANCE==='approved_route_correction_once'?'route_correction':env.WANDERFUL_ROUTE_ACCEPTANCE==='approved_intent_contract_once'?'intent_contract':env.WANDERFUL_ROUTE_ACCEPTANCE==='approved_itinerary_metrics_once'?'itinerary_metrics':env.WANDERFUL_ROUTE_ACCEPTANCE==='approved_source_context_once'?'source_context':env.WANDERFUL_ROUTE_ACCEPTANCE==='approved_stage_budget_once'?'stage_budget':env.WANDERFUL_ROUTE_ACCEPTANCE==='approved_selection_once'?'selection':env.WANDERFUL_ROUTE_ACCEPTANCE==='approved_geometry_once'?'geometry':env.WANDERFUL_ROUTE_ACCEPTANCE==='approved_revision_once'?'revision':env.WANDERFUL_ROUTE_ACCEPTANCE==='approved_source_read_once'?'source_read':env.WANDERFUL_ROUTE_ACCEPTANCE==='approved_completion_once'?'completion':env.WANDERFUL_ROUTE_ACCEPTANCE==='approved_remaining_route_once'?'continuation':'operator';
 if(!['approved_complete_route_once','approved_remaining_route_once','approved_completion_once','approved_source_read_once','approved_revision_once','approved_geometry_once','approved_selection_once','approved_stage_budget_once','approved_source_context_once','approved_itinerary_metrics_once','approved_intent_contract_once','approved_route_correction_once','approved_full_route_once','approved_loop_feedback_once','approved_waypoint_audit_once','approved_model_context_once'].includes(env.WANDERFUL_ROUTE_ACCEPTANCE))return {ran:false};
 const googleCap=['selection','stage_budget','source_context','itinerary_metrics','intent_contract','route_correction'].includes(acceptancePhase)?11:['continuation','completion','source_read'].includes(acceptancePhase)?10:12,graphhopperCap=['completion','source_read'].includes(acceptancePhase)?2:['continuation','revision','geometry','selection','stage_budget','source_context','itinerary_metrics','intent_contract','route_correction','full_route','loop_feedback','waypoint_audit','model_context'].includes(acceptancePhase)?3:4;
 if(env.VERCEL_ENV!=='production'||['OWNER_ACCESS_ENABLED','OWNER_ACCESS_SUPPLEMENT_ENABLED','OWNER_ACCESS_FOLLOWUP_ENABLED'].some(k=>env[k]!=='false')||env.OWNER_ACCESS_ACCEPTANCE_ENABLED==='true'||env.GOOGLE_MODEL!=='gemini-3.8-flash'||!env.GOOGLE_API_KEY?.trim()||!env.GRAPHHOPPER_API_KEY?.trim())blocked();
 const expiry=Date.parse(env.WANDERFUL_ACCEPTANCE_EXPIRES_AT);if(!Number.isSafeInteger(expiry)||new Date(expiry).toISOString()!==env.WANDERFUL_ACCEPTANCE_EXPIRES_AT||expiry-Date.now()<(['geometry','selection','stage_budget','source_context','itinerary_metrics','intent_contract','route_correction','full_route','loop_feedback','waypoint_audit','model_context'].includes(acceptancePhase)?270000:120000)||expiry-Date.now()>600000||env.WANDERFUL_ACCEPTANCE_INPUT_SHA256!==ROUTE_ACCEPTANCE_INPUT_SHA256)blocked();
 const p={approvalSHA256:env.WANDERFUL_ACCEPTANCE_APPROVAL_SHA256,backendTree:env.WANDERFUL_ACCEPTANCE_BACKEND_TREE,inputSHA256:ROUTE_ACCEPTANCE_INPUT_SHA256,keyId:env.OWNER_ACCESS_KEY_ID,origin:env.OWNER_ACCESS_ORIGIN,expiresAt:expiry};
 const pool=new Pool(ownerVercelDatabaseConfiguration(env));pool.on('error',()=>{});const repo=new PostgresOwnerRepository({pool}),jobId=randomUUID();
 const controller=new AbortController(),timer=setTimeout(()=>controller.abort(),Math.min(240000,expiry-Date.now()));
 const callBudget=createPlanningCallBudget({google:googleCap,graphhopper:graphhopperCap,selection:['selection','geometry','stage_budget','source_context','itinerary_metrics','intent_contract','route_correction','full_route','loop_feedback','waypoint_audit','model_context'].includes(acceptancePhase)?4:googleCap});
 const paid={google:0,graphhopper:0},trace=[],research=[],privateEvents=[];let intent=null,geocoded=null,payload=null,planElapsedMs=null,photoChecks=[],error=null;
 const active=(beforeFirstPaid=paid.google+paid.graphhopper===0)=>{if(controller.signal.aborted||Date.now()>=expiry||['geometry','selection','stage_budget','source_context','itinerary_metrics','intent_contract','route_correction','full_route','loop_feedback','waypoint_audit','model_context'].includes(acceptancePhase)&&beforeFirstPaid&&expiry-Date.now()<270000)blocked();};
 const accountedFetch=async(url,init={})=>{
  active();const target=new URL(url);if(target.username||target.password||target.hash)blocked();
  const gc=target.href===GENERATE_CONTENT_RESEARCH_URL,interaction=target.href==='https://generativelanguage.googleapis.com/v1beta/interactions';
  const gh=target.origin==='https://graphhopper.com'&&['/api/1/route','/api/1/geocode'].includes(target.pathname);
  if(gc||interaction||gh){
   const provider=gh?'graphhopper':'google';let phase=gh?(target.pathname.endsWith('geocode')?'geocode':'route'):'intent';
   if(gc||interaction){if(init.method!=='POST')blocked();const body=JSON.parse(init.body);
    if(gc){validateStagedGenerateContentRequest(body);phase=body.tools[0].googleSearch?'search':'read';}
    else{if(body.model!=='gemini-3.8-flash'||body.store!==undefined&&body.store!==false||body.tools?.some(t=>t.type!=='function'||!['search_places','resolve_named_place','route_itinerary','review_route_quality','extract_local_conditions'].includes(t.name)))blocked();body.store=false;init={...init,body:JSON.stringify(body)};if(body.tools?.length)phase=body.tools.some(t=>t.name==='review_route_quality')?'quality':body.tools.some(t=>t.name==='extract_local_conditions')?'conditions':'itinerary';}
   }else if(target.pathname.endsWith('/route')?init.method!=='POST':[undefined,'GET'].includes(init.method)===false)blocked();
   callBudget.reserveAttempt(provider,phase);
   const firstPaid=paid.google+paid.graphhopper===0;
   await repo.transaction(c=>reserveRouteAcceptanceProvider(c,p,acceptancePhase,provider,{jobId}));paid[provider]++;
   const record={provider,phase,attempt:paid[provider],httpStatus:null};trace.push(record);active(firstPaid);
   const response=await fetchImpl(target,{...init,redirect:'error'});record.httpStatus=response.status;return response;
  }
  const mapped=target.origin==='https://overpass-api.de'&&target.pathname==='/api/interpreter'&&init.method==='POST'||target.origin==='https://www.wikidata.org'&&/^\/wiki\/Special:EntityData\/Q[1-9][0-9]*\.json$/.test(target.pathname)&&(init.method??'GET')==='GET'||target.origin==='https://commons.wikimedia.org'&&target.pathname==='/w/api.php'&&target.searchParams.get('action')==='query'&&target.searchParams.get('prop')==='imageinfo'&&(init.method??'GET')==='GET';
  if(mapped)return fetchImpl(target,{...init,redirect:'error'});
  if((init.method??'GET')==='GET'&&target.protocol==='https:'&&!target.port)return publicFetchImpl(target,{signal:init.signal,headers:{Accept:init.headers?.Accept??'application/json','User-Agent':env.DYNAMIC_RESEARCH_USER_AGENT}});
  blocked();
 };
 try{
  await repo.readiness();await repo.planningWaveReadiness();active();await repo.transaction(c=>claimRouteAcceptance(c,p,jobId,{phase:acceptancePhase}));
  try{
   const runEnv={...env,NODE_ENV:'production',AI_PROVIDER:'google',DYNAMIC_WEB_RESEARCH_PROTOCOL:'generate_content',LLM_FIRST_PLANNING_ENABLED:'true',ROUTE_PROVIDER_ENABLED:'true',INTENT_PROVIDER_ENABLED:'true',DYNAMIC_RESEARCH_ENABLED:'true',DYNAMIC_WEB_RESEARCH_ENABLED:'true',DYNAMIC_RESEARCH_BUDGET_APPROVAL_ID:'route-acceptance-20261013',DYNAMIC_RESEARCH_DAILY_REQUEST_LIMIT:'1',ROUTE_GLOBAL_MAX_COST:'12',APP_ATTEST_INSTALLATION_MAX_COST:'12',ROUTE_GLOBAL_WINDOW_SECONDS:'86400',APP_ATTEST_INSTALLATION_WINDOW_SECONDS:'86400',DYNAMIC_RESEARCH_MAX_GENERATIONS:String(googleCap-1),DYNAMIC_RESEARCH_MAX_ROUTES:String(graphhopperCap-1),DYNAMIC_RESEARCH_MAX_CURRENT_INFORMATION_GENERATIONS:'3',LLM_FIRST_PLANNING_GEOCODE_TIMEOUT_MS:'10000'};
   intent=await parseIntentEndpoint(ROUTE_ACCEPTANCE_INPUT,{env:runEnv,fetchImpl:accountedFetch,signal:controller.signal,retryIntentEarlyFailure:false});
   const adapters=createProductionLLMPlanningAdapters({env:runEnv,fetchImpl:accountedFetch});
   const candidates=await adapters.locationGeocoder(intent.startLocationQuery,{locale:ROUTE_ACCEPTANCE_INPUT.locale,signal:controller.signal});if(!candidates.length)blocked();geocoded=candidates[0];
   const request=acceptanceRequestFromRemote(intent,geocoded);
   const provider=createGraphHopperProvider({env:runEnv,fetchImpl:accountedFetch});
   const deps=createDynamicDependencies({callBudget,env:runEnv,fetchImpl:accountedFetch,provider,webResearchEnabled:true,publicFetchImpl,observeResearchResponse:s=>{if(research.length<6)research.push(s);}});
   // Same real composed dependencies and schema3 endpoint as native. The isolated
   // operator job is its authorizer; no native session/P256 signature is forged.
   const endpoint=createLLMFirstPlanningEndpoint({env:runEnv,fetchImpl:accountedFetch,provider,dynamicResearchDependencies:deps,authorizer:{authorize:async()=>({authorized:true,limitsConsumed:true,rateLimitKey:'reviewed-operator',release:async()=>{}})},logger:createPrivatePlanningLogger({info:v=>{if(privateEvents.length<8)privateEvents.push(v);}})});
   const start=Date.now();const response=await endpoint(request,{signal:controller.signal});planElapsedMs=Date.now()-start;payload=response.payload;
   if(response.statusCode===200)photoChecks=await checkAcceptancePhotos(payload,{fetchImpl,signal:controller.signal,userAgent:env.DYNAMIC_RESEARCH_USER_AGENT});
   planElapsedMs=Date.now()-start;
  }catch(e){error=e;}
  const check=routeAcceptanceEvidence(payload,{intent,planElapsedMs,photoChecks});
  const result={schemaVersion:1,state:payload?.state??'failed',acceptance:check.acceptance,intent,resolvedStart:geocoded,planElapsedMs,photoChecks,providerAttempts:paid,providerTrace:trace,researchMetadata:research,diagnostics:error?safePrivateFailure(error):privateEvents,planningResponse:payload};
  const resultSHA256=await repo.transaction(c=>finishRouteAcceptance(c,p,acceptancePhase,jobId,result,check.pass));
  return {ran:true,acceptancePass:check.pass,google:paid.google,graphhopper:paid.graphhopper,resultSHA256};
 }finally{clearTimeout(timer);controller.abort();await pool.end();}
}
if(process.argv[1]?.endsWith('/runReviewedRouteAcceptance.js'))runReviewedRouteAcceptance().then(r=>{if(r.ran){console.info({event:'reviewed_route_acceptance_finished',...r});if(!r.acceptancePass)process.exitCode=1;}}).catch(()=>{console.error('reviewed_route_acceptance_blocked');process.exitCode=1;});
