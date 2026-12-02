import {prepareModelContextCase,runModelContextCases} from './helpers/modelContextCases.js';
import {prepareWaypointAuditCase,runWaypointAuditCases} from './helpers/waypointAuditCases.js';
import {prepareLoopFeedbackCase,runLoopFeedbackCases} from './helpers/loopFeedbackCases.js';
import {prepareFullRouteCase,runFullRouteCases} from './helpers/fullRouteCases.js';
import {runSourceTransitionCases} from './helpers/sourceTransitionCases.js';
import {distanceMeters} from '../src/dynamicResearch/places.js';
import {runReviewedRouteAcceptance} from '../scripts/runReviewedRouteAcceptance.js';
import {claimRouteAcceptance,reserveRouteAcceptanceProvider,finishRouteAcceptance} from '../src/ownerAccess/routeAcceptanceBudget.js';
import {routeAcceptanceActivationSQL,routeAcceptancePhoneActivationSQL,routeAcceptanceContinuationSQL,routeAcceptanceCompletionSQL,routeAcceptanceSourceReadSQL,routeAcceptanceRevisionSQL,routeAcceptanceGeometrySQL,routeAcceptanceSelectionSQL,routeAcceptanceStageBudgetSQL,routeAcceptanceSourceContextSQL,routeAcceptanceItineraryMetricsSQL,routeAcceptanceIntentContractSQL,routeAcceptanceRouteCorrectionSQL} from '../src/ownerAccess/routeAcceptanceActivation.js';
import {ROUTE_ACCEPTANCE_INPUT_SHA256} from '../src/ownerAccess/routeAcceptanceRequest.js';
import test from 'node:test';
import assert from 'node:assert/strict';
import {readFile} from 'node:fs/promises';
import {randomBytes,randomUUID,generateKeyPairSync,createHash} from 'node:crypto';
import pg from 'pg';
import {PostgresOwnerRepository} from '../src/ownerAccess/postgresOwnerRepository.js';
import {ownerKeyId} from '../src/ownerAccess/ownerAccessEndpoint.js';
import {reserveFollowupDiagnostic} from '../src/ownerAccess/planningFollowupEntitlement.js';
import {claimGenerateVerification,reserveGenerateGoogle,authorizeGenerateReadback,finishGenerateVerification,FIRST_COLUMNS,summaryValues} from '../src/ownerAccess/generateContentVerificationBudget.js';
import {GENERATE_INPUT_SHA256} from '../src/ownerAccess/generateContentVerificationRequest.js';
import {PROTOCOL_INPUT_SHA256 as OLD_INPUT_SHA256} from '../src/ownerAccess/protocolVerificationRequest.js';
import {claimProtocolVerification as oldClaim,reserveProtocolGoogle as oldReserve,finishProtocolVerification as oldFinish} from '../src/ownerAccess/protocolVerificationBudget.js';
import {runReviewedGenerateContentVerification} from '../scripts/runReviewedGenerateContentVerification.js';
const url=process.env.ROUTE_CORRECTION_TEST_POSTGRES_URL;
const origin='https://backend-zeta-amber-69.vercel.app',inputSHA256=GENERATE_INPUT_SHA256;
const first={finishReason:'STOP',queryCount:1,readCount:0,sourceCount:1,supportCount:1,functionCalls:0,attributionBytes:0,totalTokens:null};
const failureResult=()=>Object.fromEntries([...FIRST_COLUMNS.map(x=>[x,null]),['last_finish_reason',null],['last_http_status',null],['last_query_count',null],['last_source_count',null],['last_read_count',null],['last_total_tokens',null],['full_research_valid',false],['result_failure','verification_unavailable'],['result_stage','unclassified'],['validation_reason',null],['validated_search_calls',null],['validated_query_count',null],['validated_read_count',null],['validated_citation_count',null]]);
test('route-correction acceptance preserves eleven consumed jobs and bounds new11/3 and cumulative63/21',{skip:!url},async t=>{
 const base=new URL(url);assert.equal(base.hostname,'127.0.0.1');assert.equal(base.pathname,'/route_correction_test');assert.equal(GENERATE_INPUT_SHA256,'f16d9a0588480c8392e2f565f3524e91cdaf91866efc50968ab4dc993fa261df');
 let op=new pg.Pool({connectionString:url,max:2}),runtime;
 const controlURL=new URL(url);controlURL.pathname='/postgres';const control=new pg.Pool({connectionString:controlURL.href,max:1});
 const der=generateKeyPairSync('ec',{namedCurve:'prime256v1'}).publicKey.export({format:'der',type:'spki'}),keyId=ownerKeyId(der),owner='owner:'+keyId;
 try{
  await op.query('CREATE ROLE anon;CREATE ROLE authenticated;CREATE ROLE service_role');
  await op.query(await readFile(new URL('../src/ownerAccess/003_private_owner_bootstrap_20261005.sql',import.meta.url),'utf8'));
  await op.query(await readFile(new URL('../../docs/operations/owner-supplement-20261012/planningSupplementSetup.sql',import.meta.url),'utf8'));
  const hash=(await op.query("SELECT md5(pg_get_functiondef('wanderful_owner_v1.guard_planning_wave()'::regprocedure)) AS hash")).rows[0].hash;assert.equal(hash,'d8b7ecca4776f5ae4346f9b16298da6d');
  await op.query('INSERT INTO wanderful_owner_v1.owners(installation_id) VALUES($1)',[owner]);await op.query('INSERT INTO wanderful_owner_v1.keys(key_id,installation_id,public_key_spki) VALUES($1,$2,$3)',[keyId,owner,der]);
  await op.query("INSERT INTO wanderful_owner_v1.windows(scope,identity_hash,cost,reset_at) VALUES('wanderful-live-wave-20261003:requests','global',2,'infinity'),('wanderful-live-wave-20261003:google','global',4,'infinity')");
  const runtimeURL=new URL(url);runtimeURL.username='wanderful_owner_runtime';runtime=new pg.Pool({connectionString:runtimeURL.href,max:3});const repo=new PostgresOwnerRepository({pool:runtime});
  const oldExpiry=Date.now()+25*60000,old={approvalSHA256:'a'.repeat(64),backendTree:'b'.repeat(40),keyId,origin,expiresAt:oldExpiry};
  await op.query("INSERT INTO wanderful_owner_budget_v1.supplement(parent_wave,approval_sha256,key_id,origin,backend_tree,expires_at) VALUES('wanderful-live-wave-20261003',$1,$2,$3,$4,to_timestamp($5/1000.0))",[old.approvalSHA256,keyId,origin,old.backendTree,oldExpiry]);
  async function auth(cost,field,p){const tokenHash=randomBytes(32).toString('hex');await op.query("INSERT INTO wanderful_owner_v1.sessions(token_hash,key_id,installation_id,expires_at,remaining_cost) VALUES($1,$2,$3,clock_timestamp()+interval '120 seconds',12)",[tokenHash,keyId,owner]);return {...await repo.authorizeSession({tokenHash,requestId:randomUUID(),cost,scope:'intent',maximumConcurrency:1,planning:{keyId,expiresAt:p.expiresAt,admitRequest:cost===12,[field]:p}}),tokenHash};}
  for(const cost of [3,12]){const a=await auth(cost,'supplement',old);assert.equal(await repo.consumePlanningProviderAttempt({...a,keyId,expiresAt:oldExpiry,supplement:old,provider:'google'}),true);await repo.releaseLease(a.leaseId);}
  await op.query(await readFile(new URL('../../docs/operations/research-followup-20261013/followupEntitlementSetup.sql',import.meta.url),'utf8'));
  const diag={approvalSHA256:'c'.repeat(64),backendTree:'d'.repeat(40),keyId,origin};await op.query("INSERT INTO wanderful_owner_budget_v1.entitlements(sequence,approval_sha256,key_id,origin,diagnostic_backend_tree,diagnostic_expires_at) VALUES(2,$1,$2,$3,$4,clock_timestamp()+interval '5 minutes')",[diag.approvalSHA256,keyId,origin,diag.backendTree]);
  await repo.transaction(c=>reserveFollowupDiagnostic(c,diag,randomUUID()));await runtime.query("UPDATE wanderful_owner_budget_v1.entitlements SET result_status='requires_action',result_failure='none',result_finished_at=clock_timestamp() WHERE sequence=2");
  const expiry=Date.now()+1800,follow={...diag,backendTree:'e'.repeat(40),phoneApprovalSHA256:'f'.repeat(64),expiresAt:expiry};await op.query('UPDATE wanderful_owner_budget_v1.entitlements SET phone_backend_tree=$1,phone_approval_sha256=$2,phone_activated_at=clock_timestamp(),phone_expires_at=to_timestamp($3/1000.0) WHERE sequence=2',[follow.backendTree,follow.phoneApprovalSHA256,expiry]);
  for(const cost of [3,12]){const a=await auth(cost,'followup',follow);for(let n=0;n<(cost===3?1:2);n++)assert.equal(await repo.consumePlanningProviderAttempt({...a,keyId,expiresAt:expiry,followup:follow,provider:'google'}),true);await repo.releaseLease(a.leaseId);}
  await new Promise(resolve=>setTimeout(resolve,Math.max(0,expiry-Date.now()+30)));
  await op.query(await readFile(new URL('../../docs/operations/research-protocol-verification-20261013/protocolVerificationSetup.sql',import.meta.url),'utf8'));
  const priorP={approvalSHA256:'8'.repeat(64),backendTree:'9'.repeat(40),inputSHA256:OLD_INPUT_SHA256,keyId,origin,expiresAt:Date.now()+5*60000};
  await op.query('INSERT INTO wanderful_owner_budget_v1.protocol_verification(approval_sha256,backend_tree,input_sha256,key_id,origin,expires_at) VALUES($1,$2,$3,$4,$5,to_timestamp($6/1000.0))',[priorP.approvalSHA256,priorP.backendTree,priorP.inputSHA256,keyId,origin,priorP.expiresAt]);
  const priorJob=randomUUID();await repo.transaction(c=>oldClaim(c,priorP,priorJob));await repo.transaction(c=>oldReserve(c,priorP,priorJob));await repo.transaction(c=>oldFinish(c,priorP,priorJob,{first_status:'requires_action',first_http_status:200,last_status:'requires_action',last_http_status:200,full_research_valid:false,result_failure:'web_research_unverified',result_stage:'web_search_validation',validation_reason:'provider_not_completed'}));
  await op.query(await readFile(new URL('../../docs/operations/research-generate-content-20261013/generateContentVerificationSetup.sql',import.meta.url),'utf8'));
  const consumed={approvalSHA256:'5'.repeat(64),backendTree:'6'.repeat(40),inputSHA256:GENERATE_INPUT_SHA256,keyId,origin,expiresAt:Date.now()+5*60000};
  await op.query('INSERT INTO wanderful_owner_budget_v1.generate_content_verification(approval_sha256,backend_tree,input_sha256,key_id,origin,expires_at) VALUES($1,$2,$3,$4,$5,to_timestamp($6/1000.0))',[consumed.approvalSHA256,consumed.backendTree,consumed.inputSHA256,keyId,origin,consumed.expiresAt]);
  const consumedJob=randomUUID();await repo.transaction(c=>claimGenerateVerification(c,consumed,consumedJob));await repo.transaction(c=>reserveGenerateGoogle(c,consumed,consumedJob));await repo.transaction(c=>finishGenerateVerification(c,consumed,consumedJob,failureResult()));
  const historic=['supplement','entitlements','protocol_verification','generate_content_verification'];
  const snapshot=await Promise.all(historic.map(async table=>(await op.query('SELECT row_to_json(s) AS s FROM wanderful_owner_budget_v1.'+table+' s')).rows));
  await op.query(await readFile(new URL('../../docs/operations/route-acceptance-20261013/routeAcceptanceSetup.sql',import.meta.url),'utf8'));
  const original={approvalSHA256:'1'.repeat(64),backendTree:'2'.repeat(40),inputSHA256:ROUTE_ACCEPTANCE_INPUT_SHA256,keyId,origin,expiresAt:Date.now()+5*60000,grantExpiresAt:Date.now()+3600000};
  await op.query(routeAcceptanceActivationSQL(original));const originalJob=randomUUID();await repo.transaction(c=>claimRouteAcceptance(c,original,originalJob));for(let i=0;i<2;i++)await repo.transaction(c=>reserveRouteAcceptanceProvider(c,original,'operator','google',{jobId:originalJob}));await repo.transaction(c=>reserveRouteAcceptanceProvider(c,original,'operator','graphhopper',{jobId:originalJob}));
  const originalSHA=await repo.transaction(c=>finishRouteAcceptance(c,original,'operator',originalJob,{state:'failed',diagnostics:[{diagnosticValidationReason:'web_limits_exceeded'}]},false));
  const beforeSchema=(await op.query('SELECT row_to_json(a) AS a FROM wanderful_owner_budget_v1.route_acceptance a ORDER BY phase')).rows;
  const sourceSQL=await readFile(new URL('../../docs/operations/route-continuation-20261013/routeContinuationSetup.sql',import.meta.url),'utf8');
  const liveSHA='b627ac2321403a3747b3f8222261890859acab7a7df3de37dce5ba7fa32532b4';assert.equal(sourceSQL.split(liveSHA).length-1,2);
  // Production migration rejects an unreviewed parent result. The disposable
  // fixture substitutes ONLY that public expected digest to its synthetic result.
  await assert.rejects(()=>op.query(sourceSQL));await op.query('ROLLBACK');
  const setup=sourceSQL.replaceAll(liveSHA,originalSHA);await op.query(setup);assert.deepEqual((await op.query('SELECT row_to_json(a) AS a FROM wanderful_owner_budget_v1.route_acceptance a ORDER BY phase')).rows,beforeSchema);
  const prior={...original,approvalSHA256:'8'.repeat(64),backendTree:'9'.repeat(40),expiresAt:Date.now()+5*60000};
  await op.query(routeAcceptanceContinuationSQL(prior));const priorJob2=randomUUID();await repo.transaction(c=>claimRouteAcceptance(c,prior,priorJob2,{phase:'continuation'}));
  for(let i=0;i<7;i++)await repo.transaction(c=>reserveRouteAcceptanceProvider(c,prior,'continuation','google',{jobId:priorJob2}));
  await repo.transaction(c=>reserveRouteAcceptanceProvider(c,prior,'continuation','graphhopper',{jobId:priorJob2}));
  const priorSHA=await repo.transaction(c=>finishRouteAcceptance(c,prior,'continuation',priorJob2,{state:'failed',planningResponse:{error:{code:'internal_failure'}}},false));
  const allBefore=(await op.query('SELECT row_to_json(a) AS a FROM wanderful_owner_budget_v1.route_acceptance a ORDER BY phase')).rows;
  const nextSQL=await readFile(new URL('../../docs/operations/route-completion-20261013/routeCompletionSetup.sql',import.meta.url),'utf8');
  await assert.rejects(()=>op.query(nextSQL));await op.query('ROLLBACK');
  const livePriorSHA='c40c9e82ce621cb0773e16cb7c4b25be68481edd7e03c8e013d52a3f86b52a7d';assert.equal(nextSQL.split(livePriorSHA).length-1,2);assert.equal(nextSQL.split(liveSHA).length-1,1);
  const writeMD5=(await op.query("SELECT md5(prosrc) AS hash FROM pg_proc WHERE oid='wanderful_owner_budget_v1.guard_route_acceptance_write()'::regprocedure")).rows[0].hash;
  // Fixture-only substitution: exact synthetic parent result digests and the
  // resulting first guard digest; no SQL behavior is otherwise changed.
  const completionSetup=nextSQL.replaceAll(liveSHA,originalSHA).replaceAll(livePriorSHA,priorSHA).replace('c01f8ddadeb9368decec5ff9f2e01e07',writeMD5);
  await op.query(completionSetup);assert.deepEqual((await op.query('SELECT row_to_json(a) AS a FROM wanderful_owner_budget_v1.route_acceptance a ORDER BY phase')).rows,allBefore);
  const spentCompletion={...original,approvalSHA256:'4'.repeat(64),backendTree:'5'.repeat(40),expiresAt:Date.now()+5*60000};
  await op.query(routeAcceptanceCompletionSQL(spentCompletion));const spentJob=randomUUID();await repo.transaction(c=>claimRouteAcceptance(c,spentCompletion,spentJob,{phase:'completion'}));
  for(let i=0;i<3;i++)await repo.transaction(c=>reserveRouteAcceptanceProvider(c,spentCompletion,'completion','google',{jobId:spentJob}));
  await repo.transaction(c=>reserveRouteAcceptanceProvider(c,spentCompletion,'completion','graphhopper',{jobId:spentJob}));
  const spentSHA=await repo.transaction(c=>finishRouteAcceptance(c,spentCompletion,'completion',spentJob,{state:'failed',diagnostics:[{diagnosticStage:'web_generate_read_validation',diagnosticValidationReason:'search_evidence_missing'}]},false));
  const fullBaseline=(await op.query('SELECT row_to_json(a) AS a FROM wanderful_owner_budget_v1.route_acceptance a ORDER BY phase')).rows;
  const readSQL=await readFile(new URL('../../docs/operations/route-source-read-20261013/routeSourceReadSetup.sql',import.meta.url),'utf8');
  await assert.rejects(()=>op.query(readSQL));await op.query('ROLLBACK');
  const liveSpentSHA='0a91594efdbd171c8a13140ceb6e5e4bf4ef7e3912ff0107b5e07f613e285906';assert.equal(readSQL.split(liveSpentSHA).length-1,2);
  const completionWriteMD5=(await op.query("SELECT md5(prosrc) AS hash FROM pg_proc WHERE oid='wanderful_owner_budget_v1.guard_route_acceptance_write()'::regprocedure")).rows[0].hash;
  // Only actual result hashes and the corresponding earlier fixture guard hash
  // differ in this disposable database; production SQL must reject it first.
  const sourceReadSetup=readSQL.replaceAll(liveSHA,originalSHA).replaceAll(livePriorSHA,priorSHA).replaceAll(liveSpentSHA,spentSHA).replace('1b0c26bdfe862e3afe4f3730b3d3b731',completionWriteMD5);
  await op.query(sourceReadSetup);assert.deepEqual((await op.query('SELECT row_to_json(a) AS a FROM wanderful_owner_budget_v1.route_acceptance a ORDER BY phase')).rows,fullBaseline);
  const spentRead={...original,approvalSHA256:'6'.repeat(64),backendTree:'7'.repeat(40),expiresAt:Date.now()+5*60000};
  await op.query(routeAcceptanceSourceReadSQL(spentRead));const readJob=randomUUID();await repo.transaction(c=>claimRouteAcceptance(c,spentRead,readJob,{phase:'source_read'}));
  for(let i=0;i<6;i++)await repo.transaction(c=>reserveRouteAcceptanceProvider(c,spentRead,'source_read','google',{jobId:readJob}));
  for(let i=0;i<2;i++)await repo.transaction(c=>reserveRouteAcceptanceProvider(c,spentRead,'source_read','graphhopper',{jobId:readJob}));
  const readSHA=await repo.transaction(c=>finishRouteAcceptance(c,spentRead,'source_read',readJob,{state:'failed',diagnostics:[{diagnosticStage:'planner_route',diagnosticCode:'research_no_acceptable_route'}]},false));
  const revisionBaseline=(await op.query('SELECT row_to_json(a) AS a FROM wanderful_owner_budget_v1.route_acceptance a ORDER BY phase')).rows;
  const revisionSQL=await readFile(new URL('../../docs/operations/route-revision-20261013/routeRevisionSetup.sql',import.meta.url),'utf8');
  await assert.rejects(()=>op.query(revisionSQL));await op.query('ROLLBACK');
  const readWriteMD5=(await op.query("SELECT md5(prosrc) AS hash FROM pg_proc WHERE oid='wanderful_owner_budget_v1.guard_route_acceptance_write()'::regprocedure")).rows[0].hash;
  const revisionSetup=revisionSQL.replaceAll(liveSHA,originalSHA).replaceAll(livePriorSHA,priorSHA).replaceAll(liveSpentSHA,spentSHA)
   .replaceAll('f5576dfe31e6c6636aea2a826c4352f97c7763daf445d0474485ce61f5d35f69',readSHA)
   .replace('3a782d560167881d39e39eb1b8550a74',readWriteMD5).replace('2026-10-14T14:07:20.536Z',new Date(original.grantExpiresAt).toISOString());
  // Preflight proves zero *non-acceptance* GH, not zero original-global GH (which is5).
  // Fixture-only corruption is rolled back; no altered history survives to the migration.
  await op.query('BEGIN');await op.query('ALTER TABLE wanderful_owner_budget_v1.supplement DISABLE TRIGGER supplement_write');
  await op.query('UPDATE wanderful_owner_budget_v1.supplement SET graphhopper_used=1 WHERE singleton');
  await assert.rejects(()=>op.query(revisionSetup.replace('BEGIN;','').replace('COMMIT;','')),/Exactly zero non-acceptance GraphHopper baseline required/);await op.query('ROLLBACK');
  await assert.rejects(()=>op.query(revisionSetup.replace(new Date(original.grantExpiresAt).toISOString(),new Date(original.grantExpiresAt+1).toISOString())),/Unchanged fixed grant/);await op.query('ROLLBACK');
  await op.query(revisionSetup);assert.deepEqual((await op.query('SELECT row_to_json(a) AS a FROM wanderful_owner_budget_v1.route_acceptance a ORDER BY phase')).rows,revisionBaseline);
  const spentRevision={...original,approvalSHA256:'d'.repeat(64),backendTree:'e'.repeat(40),expiresAt:Date.now()+5*60000};
  await op.query(routeAcceptanceRevisionSQL(spentRevision));const revisionJob=randomUUID();await repo.transaction(c=>claimRouteAcceptance(c,spentRevision,revisionJob,{phase:'revision'}));
  for(let i=0;i<7;i++)await repo.transaction(c=>reserveRouteAcceptanceProvider(c,spentRevision,'revision','google',{jobId:revisionJob}));
  for(let i=0;i<3;i++)await repo.transaction(c=>reserveRouteAcceptanceProvider(c,spentRevision,'revision','graphhopper',{jobId:revisionJob}));
  const revisionSHA=await repo.transaction(c=>finishRouteAcceptance(c,spentRevision,'revision',revisionJob,{state:'failed',diagnostics:[{diagnosticRouteReason:'excessive_backtracking',diagnosticRevisionBlockedBy:'routes_exhausted'}]},false));
  const geometryBaseline=(await op.query('SELECT row_to_json(a) AS a FROM wanderful_owner_budget_v1.route_acceptance a ORDER BY phase')).rows;
  const geometrySQL=await readFile(new URL('../../docs/operations/route-geometry-20261013/routeGeometrySetup.sql',import.meta.url),'utf8');
  await assert.rejects(()=>op.query(geometrySQL));await op.query('ROLLBACK');
  const revisionWriteMD5=(await op.query("SELECT md5(prosrc) AS hash FROM pg_proc WHERE oid='wanderful_owner_budget_v1.guard_route_acceptance_write()'::regprocedure")).rows[0].hash;
  const geometrySetup=geometrySQL.replaceAll(liveSHA,originalSHA).replaceAll(livePriorSHA,priorSHA).replaceAll(liveSpentSHA,spentSHA)
   .replaceAll('f5576dfe31e6c6636aea2a826c4352f97c7763daf445d0474485ce61f5d35f69',readSHA)
   .replaceAll('cefd52de281a1d99cb0d29dc8a1d1261f944d45ac04e9ed64047873044b4369c',revisionSHA)
   .replace('af53450edc214497b6dd0ac7015b7056',revisionWriteMD5).replace('2026-10-14T14:07:20.536Z',new Date(original.grantExpiresAt).toISOString());
  await assert.rejects(()=>op.query(geometrySetup.replace(new Date(original.grantExpiresAt).toISOString(),new Date(original.grantExpiresAt+1).toISOString())),/Unchanged fixed grant/);await op.query('ROLLBACK');
  await op.query(geometrySetup);assert.deepEqual((await op.query('SELECT row_to_json(a) AS a FROM wanderful_owner_budget_v1.route_acceptance a ORDER BY phase')).rows,geometryBaseline);
  const spentGeometry={...original,approvalSHA256:'b'.repeat(64),backendTree:'f'.repeat(40)};
  await op.query(routeAcceptanceGeometrySQL(spentGeometry));spentGeometry.expiresAt=Number((await op.query("SELECT extract(epoch FROM expires_at)*1000 AS ms FROM wanderful_owner_budget_v1.route_acceptance WHERE phase='geometry'")).rows[0].ms);
  const geometryJob=randomUUID();await repo.transaction(c=>claimRouteAcceptance(c,spentGeometry,geometryJob,{phase:'geometry'}));
  for(let i=0;i<7;i++)await repo.transaction(c=>reserveRouteAcceptanceProvider(c,spentGeometry,'geometry','google',{jobId:geometryJob}));
  for(let i=0;i<3;i++)await repo.transaction(c=>reserveRouteAcceptanceProvider(c,spentGeometry,'geometry','graphhopper',{jobId:geometryJob}));
  const geometrySHA=await repo.transaction(c=>finishRouteAcceptance(c,spentGeometry,'geometry',geometryJob,{state:'failed',diagnostics:[{diagnosticRouteReason:'excessive_backtracking',diagnosticRevisionBlockedBy:'routes_exhausted'}]},false));
  const selectionBaseline=(await op.query('SELECT row_to_json(a) AS a FROM wanderful_owner_budget_v1.route_acceptance a ORDER BY phase')).rows;
  const selectionSQL=await readFile(new URL('../../docs/operations/route-selection-20261013/routeSelectionSetup.sql',import.meta.url),'utf8');
  await assert.rejects(()=>op.query(selectionSQL));await op.query('ROLLBACK');
  const geometryWriteMD5=(await op.query("SELECT md5(prosrc) AS hash FROM pg_proc WHERE oid='wanderful_owner_budget_v1.guard_route_acceptance_write()'::regprocedure")).rows[0].hash;
  const selectionSetup=selectionSQL.replaceAll(liveSHA,originalSHA).replaceAll(livePriorSHA,priorSHA).replaceAll(liveSpentSHA,spentSHA)
   .replaceAll('f5576dfe31e6c6636aea2a826c4352f97c7763daf445d0474485ce61f5d35f69',readSHA)
   .replaceAll('cefd52de281a1d99cb0d29dc8a1d1261f944d45ac04e9ed64047873044b4369c',revisionSHA)
   .replaceAll('50c59769365844865e1c15867a1a39b8f2e5a9ee0eec307cb0b22c2b15c98d58',geometrySHA)
   .replace('5eb6aa6b72f33523378a3510a199bbe6',geometryWriteMD5).replace('2026-10-14T14:07:20.536Z',new Date(original.grantExpiresAt).toISOString());
  await assert.rejects(()=>op.query(selectionSetup.replace(new Date(original.grantExpiresAt).toISOString(),new Date(original.grantExpiresAt+1).toISOString())),/Unchanged fixed grant/);await op.query('ROLLBACK');
  await op.query(selectionSetup);assert.deepEqual((await op.query('SELECT row_to_json(a) AS a FROM wanderful_owner_budget_v1.route_acceptance a ORDER BY phase')).rows,selectionBaseline);
  const spentSelection={...original,approvalSHA256:'e'.repeat(64),backendTree:'a'.repeat(40)};
  await op.query(routeAcceptanceSelectionSQL(spentSelection));spentSelection.expiresAt=Number((await op.query("SELECT extract(epoch FROM expires_at)*1000 AS ms FROM wanderful_owner_budget_v1.route_acceptance WHERE phase='selection'")).rows[0].ms);
  const selectionJob=randomUUID();await repo.transaction(c=>claimRouteAcceptance(c,spentSelection,selectionJob,{phase:'selection'}));
  for(let i=0;i<6;i++)await repo.transaction(c=>reserveRouteAcceptanceProvider(c,spentSelection,'selection','google',{jobId:selectionJob}));
  for(let i=0;i<2;i++)await repo.transaction(c=>reserveRouteAcceptanceProvider(c,spentSelection,'selection','graphhopper',{jobId:selectionJob}));
  const selectionSHA=await repo.transaction(c=>finishRouteAcceptance(c,spentSelection,'selection',selectionJob,{state:'failed',diagnostics:[{diagnosticRouteReason:'waypoint_not_reached',diagnosticRevisionBlockedBy:'call_capacity_exhausted'}]},false));
  const stageBudgetBaseline=(await op.query('SELECT row_to_json(a) AS a FROM wanderful_owner_budget_v1.route_acceptance a ORDER BY phase')).rows;
  const stageBudgetSQL=await readFile(new URL('../../docs/operations/route-stage-budget-20261014/routeStageBudgetSetup.sql',import.meta.url),'utf8');
  await assert.rejects(()=>op.query(stageBudgetSQL));await op.query('ROLLBACK');
  const selectionWriteMD5=(await op.query("SELECT md5(prosrc) AS hash FROM pg_proc WHERE oid='wanderful_owner_budget_v1.guard_route_acceptance_write()'::regprocedure")).rows[0].hash;
  const stageBudgetSetup=stageBudgetSQL.replaceAll(liveSHA,originalSHA).replaceAll(livePriorSHA,priorSHA).replaceAll(liveSpentSHA,spentSHA)
   .replaceAll('f5576dfe31e6c6636aea2a826c4352f97c7763daf445d0474485ce61f5d35f69',readSHA)
   .replaceAll('cefd52de281a1d99cb0d29dc8a1d1261f944d45ac04e9ed64047873044b4369c',revisionSHA)
   .replaceAll('50c59769365844865e1c15867a1a39b8f2e5a9ee0eec307cb0b22c2b15c98d58',geometrySHA)
   .replaceAll('9387395023eab538730edaabf0585c1065c88f2ced047f9369fd3090dc225797',selectionSHA)
   .replace('d2c5380355e39470ec52fd7e8f3cfe6a',selectionWriteMD5).replace('2026-10-14T14:07:20.536Z',new Date(original.grantExpiresAt).toISOString());
  await assert.rejects(()=>op.query(stageBudgetSetup.replace(new Date(original.grantExpiresAt).toISOString(),new Date(original.grantExpiresAt+1).toISOString())),/Unchanged fixed grant/);await op.query('ROLLBACK');
  await op.query(stageBudgetSetup);assert.deepEqual((await op.query('SELECT row_to_json(a) AS a FROM wanderful_owner_budget_v1.route_acceptance a ORDER BY phase')).rows,stageBudgetBaseline);
  const spentStageBudget={...original,approvalSHA256:'f'.repeat(64),backendTree:'3'.repeat(40)};
  await op.query(routeAcceptanceStageBudgetSQL(spentStageBudget));spentStageBudget.expiresAt=Number((await op.query("SELECT extract(epoch FROM expires_at)*1000 AS ms FROM wanderful_owner_budget_v1.route_acceptance WHERE phase='stage_budget'")).rows[0].ms);
  const stageJob=randomUUID();await repo.transaction(c=>claimRouteAcceptance(c,spentStageBudget,stageJob,{phase:'stage_budget'}));
  for(let i=0;i<3;i++)await repo.transaction(c=>reserveRouteAcceptanceProvider(c,spentStageBudget,'stage_budget','google',{jobId:stageJob}));
  await repo.transaction(c=>reserveRouteAcceptanceProvider(c,spentStageBudget,'stage_budget','graphhopper',{jobId:stageJob}));
  const stageSHA=await repo.transaction(c=>finishRouteAcceptance(c,spentStageBudget,'stage_budget',stageJob,{state:'failed',diagnostics:[{diagnosticCode:'provider_rejected',diagnosticStage:'web_generate_read_http'}]},false));
  const contextBaseline=(await op.query('SELECT row_to_json(a) AS a FROM wanderful_owner_budget_v1.route_acceptance a ORDER BY phase')).rows;
  const nineDigest=(await op.query('SELECT md5(jsonb_agg(to_jsonb(a) ORDER BY phase)::text) AS hash FROM wanderful_owner_budget_v1.route_acceptance a')).rows[0].hash;
  const stageWriteMD5=(await op.query("SELECT md5(prosrc) AS hash FROM pg_proc WHERE oid='wanderful_owner_budget_v1.guard_route_acceptance_write()'::regprocedure")).rows[0].hash;
  const contextSQL=await readFile(new URL('../../docs/operations/route-source-context-20261014/routeSourceContextSetup.sql',import.meta.url),'utf8');
  await assert.rejects(()=>op.query(contextSQL));await op.query('ROLLBACK');
  const contextSetup=contextSQL.replaceAll(liveSHA,originalSHA).replaceAll(livePriorSHA,priorSHA).replaceAll(liveSpentSHA,spentSHA)
   .replaceAll('f5576dfe31e6c6636aea2a826c4352f97c7763daf445d0474485ce61f5d35f69',readSHA)
   .replaceAll('cefd52de281a1d99cb0d29dc8a1d1261f944d45ac04e9ed64047873044b4369c',revisionSHA)
   .replaceAll('50c59769365844865e1c15867a1a39b8f2e5a9ee0eec307cb0b22c2b15c98d58',geometrySHA)
   .replaceAll('9387395023eab538730edaabf0585c1065c88f2ced047f9369fd3090dc225797',selectionSHA)
   .replaceAll('caf839e584fd5201323e78b9f0f1e1aedc421318759c08fdb33ae2a5025ff96e',stageSHA)
   .replace('54369e00bb2b8dae3a38bc0d696c4b21',stageWriteMD5)
   .replace('1e964ffee0aba299cab7cbe4d11eae31',nineDigest)
   .replace('2026-10-14T14:07:20.536Z',new Date(original.grantExpiresAt).toISOString());
  await assert.rejects(()=>op.query(contextSetup.replace(new Date(original.grantExpiresAt).toISOString(),new Date(original.grantExpiresAt+1).toISOString())),/Unchanged fixed grant/);await op.query('ROLLBACK');
  await assert.rejects(()=>op.query(contextSetup.replace(nineDigest,'0'.repeat(32))),/Exact immutable nine-row/);await op.query('ROLLBACK');
  await op.query(contextSetup);assert.deepEqual((await op.query('SELECT row_to_json(a) AS a FROM wanderful_owner_budget_v1.route_acceptance a ORDER BY phase')).rows,contextBaseline);
  const spentSourceContext={...original,approvalSHA256:'2'.repeat(64),backendTree:'4'.repeat(40)};
  await op.query(routeAcceptanceSourceContextSQL(spentSourceContext));spentSourceContext.expiresAt=Number((await op.query("SELECT extract(epoch FROM expires_at)*1000 AS ms FROM wanderful_owner_budget_v1.route_acceptance WHERE phase='source_context'")).rows[0].ms);
  const contextJob=randomUUID();await repo.transaction(c=>claimRouteAcceptance(c,spentSourceContext,contextJob,{phase:'source_context'}));
  for(let i=0;i<4;i++)await repo.transaction(c=>reserveRouteAcceptanceProvider(c,spentSourceContext,'source_context','google',{jobId:contextJob}));
  await repo.transaction(c=>reserveRouteAcceptanceProvider(c,spentSourceContext,'source_context','graphhopper',{jobId:contextJob}));
  const contextSHA=await repo.transaction(c=>finishRouteAcceptance(c,spentSourceContext,'source_context',contextJob,{state:'failed',diagnostics:[{diagnosticCode:'timed_out',diagnosticStage:'planner_interaction_http'}]},false));
  const metricsBaseline=(await op.query('SELECT row_to_json(a) AS a FROM wanderful_owner_budget_v1.route_acceptance a ORDER BY phase')).rows;
  const tenDigest=(await op.query('SELECT md5(jsonb_agg(to_jsonb(a) ORDER BY phase)::text) AS hash FROM wanderful_owner_budget_v1.route_acceptance a')).rows[0].hash;
  const contextWriteMD5=(await op.query("SELECT md5(prosrc) AS hash FROM pg_proc WHERE oid='wanderful_owner_budget_v1.guard_route_acceptance_write()'::regprocedure")).rows[0].hash;
  const metricsSQL=await readFile(new URL('../../docs/operations/route-itinerary-metrics-20261014/routeItineraryMetricsSetup.sql',import.meta.url),'utf8');
  await assert.rejects(()=>op.query(metricsSQL));await op.query('ROLLBACK');
  const metricsSetup=metricsSQL.replaceAll(liveSHA,originalSHA).replaceAll(livePriorSHA,priorSHA).replaceAll(liveSpentSHA,spentSHA)
   .replaceAll('f5576dfe31e6c6636aea2a826c4352f97c7763daf445d0474485ce61f5d35f69',readSHA)
   .replaceAll('cefd52de281a1d99cb0d29dc8a1d1261f944d45ac04e9ed64047873044b4369c',revisionSHA)
   .replaceAll('50c59769365844865e1c15867a1a39b8f2e5a9ee0eec307cb0b22c2b15c98d58',geometrySHA)
   .replaceAll('9387395023eab538730edaabf0585c1065c88f2ced047f9369fd3090dc225797',selectionSHA)
   .replaceAll('caf839e584fd5201323e78b9f0f1e1aedc421318759c08fdb33ae2a5025ff96e',stageSHA)
   .replaceAll('cee00e0b4bcd42eb77da41adb4e0b78b092971e33e369cb05679fe03c21e5871',contextSHA)
   .replace('79800e5571cdbf06a416859109775631',contextWriteMD5)
   .replace('2e4d5cd3beac240601e160bd26ec8d1e',tenDigest)
   .replace('2026-10-14T14:07:20.536Z',new Date(original.grantExpiresAt).toISOString());
  await assert.rejects(()=>op.query(metricsSetup.replace(new Date(original.grantExpiresAt).toISOString(),new Date(original.grantExpiresAt+1).toISOString())),/Unchanged fixed grant/);await op.query('ROLLBACK');
  await assert.rejects(()=>op.query(metricsSetup.replace(tenDigest,'0'.repeat(32))),/Exact immutable ten-row/);await op.query('ROLLBACK');
  await op.query(metricsSetup);assert.deepEqual((await op.query('SELECT row_to_json(a) AS a FROM wanderful_owner_budget_v1.route_acceptance a ORDER BY phase')).rows,metricsBaseline);
  const spentItineraryMetrics={...original,approvalSHA256:'3'.repeat(64),backendTree:'0'.repeat(40)};
  await op.query(routeAcceptanceItineraryMetricsSQL(spentItineraryMetrics));spentItineraryMetrics.expiresAt=Number((await op.query("SELECT extract(epoch FROM expires_at)*1000 AS ms FROM wanderful_owner_budget_v1.route_acceptance WHERE phase='itinerary_metrics'")).rows[0].ms);
  const metricsJob=randomUUID();await repo.transaction(c=>claimRouteAcceptance(c,spentItineraryMetrics,metricsJob,{phase:'itinerary_metrics'}));
  await repo.transaction(c=>reserveRouteAcceptanceProvider(c,spentItineraryMetrics,'itinerary_metrics','google',{jobId:metricsJob}));
  const metricsSHA=await repo.transaction(c=>finishRouteAcceptance(c,spentItineraryMetrics,'itinerary_metrics',metricsJob,{state:'failed',diagnostics:{diagnosticCode:'unclassified',diagnosticStage:'unclassified'}},false));
  const intentBaseline=(await op.query('SELECT row_to_json(a) AS a FROM wanderful_owner_budget_v1.route_acceptance a ORDER BY phase')).rows;
  const elevenDigest=(await op.query('SELECT md5(jsonb_agg(to_jsonb(a) ORDER BY phase)::text) AS hash FROM wanderful_owner_budget_v1.route_acceptance a')).rows[0].hash;
  const metricsWriteMD5=(await op.query("SELECT md5(prosrc) AS hash FROM pg_proc WHERE oid='wanderful_owner_budget_v1.guard_route_acceptance_write()'::regprocedure")).rows[0].hash;
  const intentSQL=await readFile(new URL('../../docs/operations/route-intent-contract-20261014/routeIntentContractSetup.sql',import.meta.url),'utf8');
  await assert.rejects(()=>op.query(intentSQL));await op.query('ROLLBACK');
  const intentSetup=intentSQL.replaceAll(liveSHA,originalSHA).replaceAll(livePriorSHA,priorSHA).replaceAll(liveSpentSHA,spentSHA)
   .replaceAll('f5576dfe31e6c6636aea2a826c4352f97c7763daf445d0474485ce61f5d35f69',readSHA)
   .replaceAll('cefd52de281a1d99cb0d29dc8a1d1261f944d45ac04e9ed64047873044b4369c',revisionSHA)
   .replaceAll('50c59769365844865e1c15867a1a39b8f2e5a9ee0eec307cb0b22c2b15c98d58',geometrySHA)
   .replaceAll('9387395023eab538730edaabf0585c1065c88f2ced047f9369fd3090dc225797',selectionSHA)
   .replaceAll('caf839e584fd5201323e78b9f0f1e1aedc421318759c08fdb33ae2a5025ff96e',stageSHA)
   .replaceAll('cee00e0b4bcd42eb77da41adb4e0b78b092971e33e369cb05679fe03c21e5871',contextSHA)
   .replaceAll('f88bc5c0711351dc6a71c5029f27d3db4d8bec2f4b9bc0c41641e0a316178e6e',metricsSHA)
   .replace('98ad1e4b258f6f33eb8d54ddf87d5368',metricsWriteMD5)
   .replace('eb1acc00bb70d39c604e7b12def619ca',elevenDigest)
   .replace('2026-10-14T14:07:20.536Z',new Date(original.grantExpiresAt).toISOString());
  await assert.rejects(()=>op.query(intentSetup.replace(new Date(original.grantExpiresAt).toISOString(),new Date(original.grantExpiresAt+1).toISOString())),/Unchanged fixed grant/);await op.query('ROLLBACK');
  await assert.rejects(()=>op.query(intentSetup.replace(elevenDigest,'0'.repeat(32))),/Exact immutable eleven-row/);await op.query('ROLLBACK');
  await op.query(intentSetup);assert.deepEqual((await op.query('SELECT row_to_json(a) AS a FROM wanderful_owner_budget_v1.route_acceptance a ORDER BY phase')).rows,intentBaseline);
  const spentIntentContract={...original,approvalSHA256:'5'.repeat(64),backendTree:'6'.repeat(40)};
  await op.query(routeAcceptanceIntentContractSQL(spentIntentContract));spentIntentContract.expiresAt=Number((await op.query("SELECT extract(epoch FROM expires_at)*1000 AS ms FROM wanderful_owner_budget_v1.route_acceptance WHERE phase='intent_contract'")).rows[0].ms);
  const intentJob=randomUUID();await repo.transaction(c=>claimRouteAcceptance(c,spentIntentContract,intentJob,{phase:'intent_contract'}));
  for(let i=0;i<6;i++)await repo.transaction(c=>reserveRouteAcceptanceProvider(c,spentIntentContract,'intent_contract','google',{jobId:intentJob}));
  for(let i=0;i<3;i++)await repo.transaction(c=>reserveRouteAcceptanceProvider(c,spentIntentContract,'intent_contract','graphhopper',{jobId:intentJob}));
  const intentSHA=await repo.transaction(c=>finishRouteAcceptance(c,spentIntentContract,'intent_contract',intentJob,{state:'failed',diagnostics:{diagnosticCode:'research_no_acceptable_route',diagnosticStage:'planner_route'}},false));
  const correctionBaseline=(await op.query('SELECT row_to_json(a) AS a FROM wanderful_owner_budget_v1.route_acceptance a ORDER BY phase')).rows;
  const twelveDigest=(await op.query('SELECT md5(jsonb_agg(to_jsonb(a) ORDER BY phase)::text) AS hash FROM wanderful_owner_budget_v1.route_acceptance a')).rows[0].hash;
  const intentWriteMD5=(await op.query("SELECT md5(prosrc) AS hash FROM pg_proc WHERE oid='wanderful_owner_budget_v1.guard_route_acceptance_write()'::regprocedure")).rows[0].hash;
  const correctionSQL=await readFile(new URL('../../docs/operations/route-correction-20261014/routeCorrectionSetup.sql',import.meta.url),'utf8');
  await assert.rejects(()=>op.query(correctionSQL));await op.query('ROLLBACK');
  const correctionSetup=correctionSQL.replaceAll(liveSHA,originalSHA).replaceAll(livePriorSHA,priorSHA).replaceAll(liveSpentSHA,spentSHA)
   .replaceAll('f5576dfe31e6c6636aea2a826c4352f97c7763daf445d0474485ce61f5d35f69',readSHA)
   .replaceAll('cefd52de281a1d99cb0d29dc8a1d1261f944d45ac04e9ed64047873044b4369c',revisionSHA)
   .replaceAll('50c59769365844865e1c15867a1a39b8f2e5a9ee0eec307cb0b22c2b15c98d58',geometrySHA)
   .replaceAll('9387395023eab538730edaabf0585c1065c88f2ced047f9369fd3090dc225797',selectionSHA)
   .replaceAll('caf839e584fd5201323e78b9f0f1e1aedc421318759c08fdb33ae2a5025ff96e',stageSHA)
   .replaceAll('cee00e0b4bcd42eb77da41adb4e0b78b092971e33e369cb05679fe03c21e5871',contextSHA)
   .replaceAll('f88bc5c0711351dc6a71c5029f27d3db4d8bec2f4b9bc0c41641e0a316178e6e',metricsSHA)
   .replaceAll('9db6fb8a929434064a9c4a147bd20fda35a4e6a6fba86d97d13741ec94c21967',intentSHA)
   .replace('8bbecdce0bc2ec89a4eeccdc8ee9261f',intentWriteMD5)
   .replace('fe5282e748f2563cb123466d78eb1bad',twelveDigest)
   .replace('2026-10-14T14:07:20.536Z',new Date(original.grantExpiresAt).toISOString());
  await assert.rejects(()=>op.query(correctionSetup.replace(new Date(original.grantExpiresAt).toISOString(),new Date(original.grantExpiresAt+1).toISOString())),/Unchanged fixed grant/);await op.query('ROLLBACK');
  await assert.rejects(()=>op.query(correctionSetup.replace(twelveDigest,'0'.repeat(32))),/Exact immutable twelve-row/);await op.query('ROLLBACK');
  await op.query(correctionSetup);assert.deepEqual((await op.query('SELECT row_to_json(a) AS a FROM wanderful_owner_budget_v1.route_acceptance a ORDER BY phase')).rows,correctionBaseline);
  const preflight=(await op.query(await readFile(new URL('../../docs/operations/route-correction-20261014/preflight.sql',import.meta.url),'utf8'))).rows[0].proof;
  assert.equal(preflight.phases.length,12);assert.equal(preflight.nonAcceptanceGraphHopper,0);assert.equal(preflight.nonAcceptanceGoogle,12);assert.equal(preflight.global['wanderful-live-wave-20261003:graphhopper'],10);assert.equal(preflight.resultBytesValid,true);assert.equal(preflight.waveDefinitionMD5,hash);
  const parents=(await op.query("SELECT row_to_json(a) AS a FROM wanderful_owner_budget_v1.route_acceptance a WHERE phase IN ('operator','continuation','completion','source_read','revision','geometry','selection','stage_budget','source_context','itinerary_metrics','intent_contract') ORDER BY phase")).rows;
  const phoneSnapshot=(await op.query("SELECT row_to_json(a) AS a FROM wanderful_owner_budget_v1.route_acceptance a WHERE phase='phone'")).rows[0].a;
  await runtime.end();runtime=null;await op.end();op=null;
  let index=0;
  async function withCase(fn){
   const db='route_correction_case_'+(++index);await control.query('CREATE DATABASE '+db+' TEMPLATE route_correction_test');const u=new URL(url);u.pathname='/'+db;const admin=new pg.Pool({connectionString:u.href,max:2});u.username='wanderful_owner_runtime';const pool=new pg.Pool({connectionString:u.href,max:4}),repository=new PostgresOwnerRepository({pool});
   const p={...original,approvalSHA256:'a'.repeat(64),backendTree:'c'.repeat(40),expiresAt:Date.now()+5*60000};
   const insert=async()=>{await admin.query(routeAcceptanceRouteCorrectionSQL(p));p.expiresAt=Number((await admin.query("SELECT extract(epoch FROM expires_at)*1000 AS ms FROM wanderful_owner_budget_v1.route_acceptance WHERE phase='route_correction'")).rows[0].ms);};
   const claim=async()=>{const job=randomUUID();await repository.transaction(c=>claimRouteAcceptance(c,p,job,{phase:'route_correction'}));return job;};
   const reserve=(job,provider='google')=>repository.transaction(c=>reserveRouteAcceptanceProvider(c,p,'route_correction',provider,{jobId:job}));
   const finish=(job,result,pass)=>repository.transaction(c=>finishRouteAcceptance(c,p,'route_correction',job,result,pass));
   const proof={state:'routed',acceptance:{sourceAndGeometryValidated:true,hasLicensedPlacePhoto:true,remoteIntent:true,planWithinNativeDeadline:true,photoReachabilityVerified:true}};
   const phone=async()=>{const q={...p,phoneApprovalSHA256:'7'.repeat(64),expiresAt:Date.now()+15*60000};await admin.query(routeAcceptancePhoneActivationSQL(q));return q;};
   const admit=async(q,cost)=>{const tokenHash=randomBytes(32).toString('hex');await admin.query("INSERT INTO wanderful_owner_v1.sessions(token_hash,key_id,installation_id,expires_at,remaining_cost) VALUES($1,$2,$3,clock_timestamp()+interval '120 seconds',12)",[tokenHash,keyId,owner]);return {...await repository.authorizeSession({tokenHash,requestId:randomUUID(),cost,scope:'intent',maximumConcurrency:1,planning:{keyId,expiresAt:q.expiresAt,admitRequest:cost===12,acceptance:q}}),tokenHash};};
   const global=async()=>Number((await admin.query("SELECT cost FROM wanderful_owner_v1.windows WHERE scope='wanderful-live-wave-20261003:google' AND identity_hash='global'")).rows[0].cost);
   try{await fn({admin,pool,repository,p,insert,claim,reserve,finish,proof,phone,admit,global,runtimeURL:u.href});assert.deepEqual((await admin.query("SELECT row_to_json(a) AS a FROM wanderful_owner_budget_v1.route_acceptance a WHERE phase IN ('operator','continuation','completion','source_read','revision','geometry','selection','stage_budget','source_context','itinerary_metrics','intent_contract') ORDER BY phase")).rows,parents);assert.deepEqual(await Promise.all(historic.map(async table=>(await admin.query('SELECT row_to_json(s) AS s FROM wanderful_owner_budget_v1.'+table+' s')).rows)),snapshot);assert.equal((await admin.query("SELECT md5(pg_get_functiondef('wanderful_owner_v1.guard_planning_wave()'::regprocedure)) AS hash")).rows[0].hash,hash);}
   finally{await pool.end();await admin.end();await control.query('DROP DATABASE '+db);}
  }
  await t.test('one append preserves all rows and original deadline; migration and activation cannot replay',()=>withCase(async({admin,p,insert})=>{
   await assert.rejects(()=>admin.query(routeAcceptanceItineraryMetricsSQL(spentItineraryMetrics)));await admin.query('ROLLBACK');
   await assert.rejects(()=>claimRouteAcceptance(admin,spentItineraryMetrics,randomUUID(),{phase:'itinerary_metrics'}));
   await assert.rejects(()=>reserveRouteAcceptanceProvider(admin,spentItineraryMetrics,'itinerary_metrics','google',{jobId:metricsJob}));
   await assert.rejects(()=>admin.query(routeAcceptanceIntentContractSQL(spentIntentContract)));await admin.query('ROLLBACK');
   await assert.rejects(()=>claimRouteAcceptance(admin,spentIntentContract,randomUUID(),{phase:'intent_contract'}));
   await assert.rejects(()=>reserveRouteAcceptanceProvider(admin,spentIntentContract,'intent_contract','google',{jobId:intentJob}));
   await insert();assert.deepEqual((await admin.query("SELECT row_to_json(a) AS a FROM wanderful_owner_budget_v1.route_acceptance a WHERE phase='phone'")).rows[0].a,phoneSnapshot);
   assert.equal((await admin.query("SELECT grant_expires_at=(SELECT grant_expires_at FROM wanderful_owner_budget_v1.route_acceptance WHERE phase='operator') AS same FROM wanderful_owner_budget_v1.route_acceptance WHERE phase='route_correction'")).rows[0].same,true);
   await assert.rejects(insert);await admin.query('ROLLBACK');await assert.rejects(()=>admin.query(correctionSetup));await admin.query('ROLLBACK');
   await assert.rejects(()=>admin.query("UPDATE wanderful_owner_budget_v1.route_acceptance SET grant_expires_at=grant_expires_at+interval '1 hour' WHERE phase='route_correction'"));
  }));
  await t.test('activation rejects reused source or approval, unknown key and any renewed grant',()=>withCase(async({admin,p})=>{
   for(const patch of [{backendTree:spentIntentContract.backendTree},{approvalSHA256:spentIntentContract.approvalSHA256},{backendTree:spentItineraryMetrics.backendTree},{approvalSHA256:spentItineraryMetrics.approvalSHA256},{backendTree:spentSourceContext.backendTree},{approvalSHA256:spentSourceContext.approvalSHA256},{backendTree:spentStageBudget.backendTree},{approvalSHA256:spentStageBudget.approvalSHA256},{backendTree:spentSelection.backendTree},{approvalSHA256:spentSelection.approvalSHA256},{backendTree:spentGeometry.backendTree},{approvalSHA256:spentGeometry.approvalSHA256},{backendTree:spentRevision.backendTree},{approvalSHA256:spentRevision.approvalSHA256},{backendTree:spentRead.backendTree},{approvalSHA256:spentRead.approvalSHA256},{backendTree:spentCompletion.backendTree},{approvalSHA256:spentCompletion.approvalSHA256},{backendTree:prior.backendTree},{backendTree:original.backendTree},{approvalSHA256:prior.approvalSHA256},{keyId:'X'.repeat(43)}]){await assert.rejects(()=>admin.query(routeAcceptanceRouteCorrectionSQL({...p,...patch})));await admin.query('ROLLBACK');}
   const renewal=routeAcceptanceRouteCorrectionSQL(p).replace('grant_expires_at,clock_timestamp()',"grant_expires_at+interval '1 hour',clock_timestamp()");await assert.rejects(()=>admin.query(renewal));await admin.query('ROLLBACK');
   assert.equal((await admin.query("SELECT count(*)::int AS n FROM wanderful_owner_budget_v1.route_acceptance WHERE phase='route_correction'")).rows[0].n,0);
  }));
  await t.test('wrong identity/source and concurrent or historical replay cannot claim',()=>withCase(async({repository,p,insert,claim})=>{
   await insert();for(const patch of [{backendTree:spentIntentContract.backendTree},{approvalSHA256:spentIntentContract.approvalSHA256},{backendTree:spentItineraryMetrics.backendTree},{approvalSHA256:spentItineraryMetrics.approvalSHA256},{backendTree:spentSourceContext.backendTree},{approvalSHA256:spentSourceContext.approvalSHA256},{backendTree:spentStageBudget.backendTree},{approvalSHA256:spentStageBudget.approvalSHA256},{backendTree:spentSelection.backendTree},{approvalSHA256:spentSelection.approvalSHA256},{backendTree:spentGeometry.backendTree},{approvalSHA256:spentGeometry.approvalSHA256},{backendTree:spentRevision.backendTree},{approvalSHA256:spentRevision.approvalSHA256},{backendTree:spentRead.backendTree},{approvalSHA256:spentRead.approvalSHA256},{backendTree:spentCompletion.backendTree},{approvalSHA256:spentCompletion.approvalSHA256},{backendTree:prior.backendTree},{approvalSHA256:prior.approvalSHA256},{inputSHA256:'0'.repeat(64)},{expiresAt:p.expiresAt+1}])await assert.rejects(()=>repository.transaction(c=>claimRouteAcceptance(c,{...p,...patch},randomUUID(),{phase:'route_correction'})));
   await assert.rejects(()=>repository.transaction(c=>claimRouteAcceptance(c,prior,randomUUID(),{phase:'continuation'})));await assert.rejects(()=>repository.transaction(c=>claimRouteAcceptance(c,spentCompletion,randomUUID(),{phase:'completion'})));
   assert.equal((await Promise.allSettled(Array.from({length:4},claim))).filter(x=>x.status==='fulfilled').length,1);
  }));
  await t.test('new11/3 and whole63/21 caps preserve originalGoogle16 with no phone borrowing',()=>withCase(async({admin,pool,insert,claim,reserve,global})=>{
   await insert();const job=await claim();for(let i=0;i<11;i++){await reserve(job);assert.equal(await global(),16);}await assert.rejects(()=>reserve(job));for(let i=0;i<3;i++)await reserve(job,'graphhopper');await assert.rejects(()=>reserve(job,'graphhopper'));
   assert.deepEqual((await admin.query("SELECT sum(google_used)::int AS g,sum(graphhopper_used)::int AS h FROM wanderful_owner_budget_v1.route_acceptance WHERE phase<>'phone'")).rows[0],{g:63,h:21});
   for(const sql of ["UPDATE wanderful_owner_budget_v1.route_acceptance SET google_used=0 WHERE phase='route_correction'","UPDATE wanderful_owner_budget_v1.route_acceptance SET google_used=1 WHERE phase='phone'","UPDATE wanderful_owner_v1.windows SET cost=cost+1 WHERE scope='wanderful-live-wave-20261003:google'"])await assert.rejects(()=>pool.query(sql));
   assert.deepEqual((await admin.query("SELECT row_to_json(a) AS a FROM wanderful_owner_budget_v1.route_acceptance a WHERE phase='phone'")).rows[0].a,phoneSnapshot);
  }));
  await t.test('backend reservation rollback and last-slot races remain atomic with no phone borrowing',()=>withCase(async({admin,repository,p,insert,claim,reserve})=>{
   await insert();const job=await claim();const usage=async()=>(await admin.query("SELECT google_used,graphhopper_used FROM wanderful_owner_budget_v1.route_acceptance WHERE phase='route_correction'")).rows[0];
   await assert.rejects(()=>repository.transaction(async c=>{await reserveRouteAcceptanceProvider(c,p,'route_correction','graphhopper',{jobId:job});throw Error('rollback fixture');}));
   assert.deepEqual(await usage(),{google_used:0,graphhopper_used:0});
   assert.equal((await admin.query("SELECT cost FROM wanderful_owner_v1.windows WHERE scope='wanderful-live-wave-20261003:graphhopper' AND identity_hash='global'")).rows[0].cost,10);
   for(let i=0;i<2;i++)await reserve(job,'graphhopper');for(let i=0;i<10;i++)await reserve(job);
   const results=await Promise.allSettled([...Array.from({length:3},()=>reserve(job)),...Array.from({length:3},()=>reserve(job,'graphhopper'))]);
   assert.equal(results.filter(r=>r.status==='fulfilled').length,2);assert.deepEqual(await usage(),{google_used:11,graphhopper_used:3});
   assert.deepEqual((await admin.query("SELECT row_to_json(a) AS a FROM wanderful_owner_budget_v1.route_acceptance a WHERE phase='phone'")).rows[0].a,phoneSnapshot);
  }));
  await t.test('security checks reject disabled triggers, new privileges and multi-attempt GraphHopper/wrong-job charges',()=>withCase(async({admin,pool,insert,claim,reserve})=>{
   await insert();for(const name of ['route_acceptance_write','route_acceptance_totals','route_acceptance_no_truncate']){await admin.query('ALTER TABLE wanderful_owner_budget_v1.route_acceptance DISABLE TRIGGER '+name);await assert.rejects(claim);await admin.query('ALTER TABLE wanderful_owner_budget_v1.route_acceptance ENABLE TRIGGER '+name);}
   await admin.query('GRANT UPDATE(backend_tree) ON wanderful_owner_budget_v1.route_acceptance TO wanderful_owner_runtime');await assert.rejects(claim);await admin.query('REVOKE UPDATE(backend_tree) ON wanderful_owner_budget_v1.route_acceptance FROM wanderful_owner_runtime');await claim();await assert.rejects(()=>reserve(randomUUID()));await assert.rejects(()=>pool.query("UPDATE wanderful_owner_budget_v1.route_acceptance SET graphhopper_used=2 WHERE phase='route_correction'"));
  }));
  await t.test('completed FAIL cannot restart; fake success/hash rejected and phone stays dormant',()=>withCase(async({admin,pool,insert,claim,reserve,finish,phone})=>{
   await insert();const job=await claim();await reserve(job);await assert.rejects(()=>finish(job,{state:'routed'},true));await assert.rejects(()=>pool.query("UPDATE wanderful_owner_budget_v1.route_acceptance SET result_payload='{}',result_sha256='"+'0'.repeat(64)+"',acceptance_pass=false,result_finished_at=clock_timestamp() WHERE phase='route_correction'"));
   await finish(job,{state:'failed'},false);await assert.rejects(()=>reserve(job));await assert.rejects(()=>finish(job,{state:'routed'},true));await assert.rejects(phone);await admin.query('ROLLBACK');
  }));
  await t.test('PASS-only phone uses newest source, keeps grant columns and total75/24 ceilings',()=>withCase(async({admin,repository,p,insert,claim,reserve,finish,proof,phone,admit})=>{
   await insert();await assert.rejects(phone);await admin.query('ROLLBACK');const job=await claim();for(let i=0;i<11;i++)await reserve(job);for(let i=0;i<3;i++)await reserve(job,'graphhopper');await finish(job,proof,true);const q=await phone();
   for(const patch of [{backendTree:spentIntentContract.backendTree},{approvalSHA256:spentIntentContract.approvalSHA256},{backendTree:spentItineraryMetrics.backendTree},{approvalSHA256:spentItineraryMetrics.approvalSHA256},{backendTree:spentSourceContext.backendTree},{approvalSHA256:spentSourceContext.approvalSHA256},{backendTree:spentStageBudget.backendTree},{approvalSHA256:spentStageBudget.approvalSHA256},{backendTree:spentSelection.backendTree},{approvalSHA256:spentSelection.approvalSHA256},{backendTree:spentGeometry.backendTree},{approvalSHA256:spentGeometry.approvalSHA256},{backendTree:spentRevision.backendTree},{approvalSHA256:spentRevision.approvalSHA256},{backendTree:spentRead.backendTree},{approvalSHA256:spentRead.approvalSHA256},{backendTree:spentCompletion.backendTree},{approvalSHA256:spentCompletion.approvalSHA256},{backendTree:prior.backendTree},{approvalSHA256:prior.approvalSHA256},{backendTree:original.backendTree},{phoneApprovalSHA256:'0'.repeat(64)}])await assert.rejects(()=>repository.planningAcceptanceReadiness({...q,...patch}));await repository.planningAcceptanceReadiness(q);
   const charge=(a,provider='google')=>repository.consumePlanningProviderAttempt({...a,keyId,expiresAt:q.expiresAt,acceptance:q,provider});const a=await admit(q,3);await charge(a);await repository.releaseLease(a.leaseId);const b=await admit(q,12);for(let i=0;i<11;i++)await charge(b);await assert.rejects(()=>charge(b));for(let i=0;i<2;i++)await charge(b,'graphhopper');
   const globalGH=async()=>(await admin.query("SELECT cost FROM wanderful_owner_v1.windows WHERE scope='wanderful-live-wave-20261003:graphhopper' AND identity_hash='global'")).rows[0].cost;
   assert.equal(await globalGH(),10);
   // A rolled-back reservation produces no paid allowance or persistent counter increment.
   await assert.rejects(()=>repository.transaction(async c=>{await reserveRouteAcceptanceProvider(c,q,'phone','graphhopper',{leaseId:b.leaseId});throw Error('rollback fixture');}));
   assert.equal((await admin.query("SELECT graphhopper_used FROM wanderful_owner_budget_v1.route_acceptance WHERE phase='phone'")).rows[0].graphhopper_used,2);
   assert.equal(await globalGH(),10);
   // Three contenders for the one additive slot: exactly one commits, with no original charge.
   const raced=await Promise.allSettled(Array.from({length:3},()=>charge(b,'graphhopper')));assert.equal(raced.filter(r=>r.status==='fulfilled').length,1);
   assert.equal(await globalGH(),10);await assert.rejects(()=>charge(b,'graphhopper'));await repository.releaseLease(b.leaseId);
   assert.deepEqual((await admin.query('SELECT sum(google_used)::int AS g,sum(graphhopper_used)::int AS h FROM wanderful_owner_budget_v1.route_acceptance')).rows[0],{g:75,h:24});
   assert.equal((await admin.query("SELECT cost FROM wanderful_owner_v1.windows WHERE scope='wanderful-live-wave-20261003:graphhopper' AND identity_hash='global'")).rows[0].cost,10);
   assert.deepEqual((await admin.query("SELECT approval_sha256,backend_tree FROM wanderful_owner_budget_v1.route_acceptance WHERE phase='phone'")).rows[0],{approval_sha256:original.approvalSHA256,backend_tree:original.backendTree});
  }));
  await t.test('expired revision and revoked revision stop additional provider attempts',()=>withCase(async({admin,p,insert,claim,reserve,phone})=>{
   p.expiresAt=Date.now()+250;await admin.query("INSERT INTO wanderful_owner_budget_v1.route_acceptance(phase,approval_sha256,backend_tree,input_sha256,key_id,origin,grant_expires_at,activated_at,expires_at) SELECT 'route_correction',$1,$2,$3,$4,$5,grant_expires_at,clock_timestamp(),to_timestamp($6/1000.0) FROM wanderful_owner_budget_v1.route_acceptance WHERE phase='intent_contract'",[p.approvalSHA256,p.backendTree,p.inputSHA256,p.keyId,p.origin,p.expiresAt]);await assert.rejects(claim);await new Promise(r=>setTimeout(r,Math.max(0,p.expiresAt-Date.now()+30)));await assert.rejects(claim);await admin.query("UPDATE wanderful_owner_budget_v1.route_acceptance SET revoked_at=clock_timestamp() WHERE phase='route_correction'");await assert.rejects(claim);await assert.rejects(phone);await admin.query('ROLLBACK');
  }));
  await t.test('revoking the consumed source-read blocks both new work and native activation',()=>withCase(async({admin,p,insert})=>{
   await insert();await admin.query('BEGIN');await admin.query("UPDATE wanderful_owner_budget_v1.route_acceptance SET revoked_at=clock_timestamp() WHERE phase='source_read'");
   await assert.rejects(()=>claimRouteAcceptance(admin,p,randomUUID(),{phase:'route_correction'}));await assert.rejects(()=>admin.query(routeAcceptancePhoneActivationSQL({...p,phoneApprovalSHA256:'7'.repeat(64),expiresAt:Date.now()+15*60000})));await admin.query('ROLLBACK');
   // Restore is forbidden; exclude this deliberately revoked parent from the
   // common unchanged-parent assertion by rolling back the entire test action.
  }));
  await t.test('an insufficient deployment remainder blocks claim without counters or paid IO',()=>withCase(async({admin,p,repository})=>{
   p.expiresAt=Date.now()+260000;
   await admin.query("INSERT INTO wanderful_owner_budget_v1.route_acceptance(phase,approval_sha256,backend_tree,input_sha256,key_id,origin,grant_expires_at,activated_at,expires_at) SELECT 'route_correction',$1,$2,$3,$4,$5,grant_expires_at,clock_timestamp(),to_timestamp($6/1000.0) FROM wanderful_owner_budget_v1.route_acceptance WHERE phase='intent_contract'",[p.approvalSHA256,p.backendTree,p.inputSHA256,p.keyId,p.origin,p.expiresAt]);
   await assert.rejects(()=>repository.transaction(c=>claimRouteAcceptance(c,p,randomUUID(),{phase:'route_correction'})));
   assert.deepEqual((await admin.query("SELECT job_id,google_used,graphhopper_used FROM wanderful_owner_budget_v1.route_acceptance WHERE phase='route_correction'")).rows[0],{job_id:null,google_used:0,graphhopper_used:0});
  }));
  await t.test('lost start reserve after claim blocks the first paid reservation atomically',()=>withCase(async({admin,p,claim,reserve})=>{
   p.expiresAt=Date.now()+271500;
   await admin.query("INSERT INTO wanderful_owner_budget_v1.route_acceptance(phase,approval_sha256,backend_tree,input_sha256,key_id,origin,grant_expires_at,activated_at,expires_at) SELECT 'route_correction',$1,$2,$3,$4,$5,grant_expires_at,clock_timestamp(),to_timestamp($6/1000.0) FROM wanderful_owner_budget_v1.route_acceptance WHERE phase='intent_contract'",[p.approvalSHA256,p.backendTree,p.inputSHA256,p.keyId,p.origin,p.expiresAt]);
   const job=await claim();await new Promise(r=>setTimeout(r,Math.max(0,p.expiresAt-Date.now()-269500)));await assert.rejects(()=>reserve(job));
   assert.deepEqual((await admin.query("SELECT google_used,graphhopper_used FROM wanderful_owner_budget_v1.route_acceptance WHERE phase='route_correction'")).rows[0],{google_used:0,graphhopper_used:0});
  }));
  await t.test('complete worker and missing-evidence failures use real composition with synthetic HTTP',async()=>{  const failures={unexpected_exception:['planner_unexpected_failure','planner_search_result',undefined],null_step:['invalid_model_response','planner_interaction_response','step_shape'],missing_id:['invalid_tool_call','planner_tool_validation','missing_or_invalid_id'],duplicate_ids:['invalid_tool_call','planner_tool_validation','duplicate_id'],terminal_siblings:['invalid_tool_call','planner_tool_validation','terminal_siblings'],unknown_tool:['unknown_research_tool','planner_tool_validation','unknown_tool'],bad_arguments:['invalid_tool_arguments','planner_tool_arguments','search_schema'],bad_resolution:['invalid_tool_arguments','planner_tool_arguments','resolve_schema'],undisclosed_id:['unread_or_unknown_place_id','planner_tool_arguments','route_ids'],bad_lifecycle:['invalid_model_response','planner_interaction_response','interaction_status'],bad_source:['invalid_place_evidence','planner_search_response',undefined]};
  const oldScenarios=['intent_incomplete','intent_json','intent_null','read_provider_rejection','contract_batched','contract_sequential','contract_required','contract_quality_limit','contract_gh_provider','contract_provider','prefetched_complete','backtracking_complete','budget_complete','itinerary_cap','revision_complete','revision_rejected','complete','multistep_complete','partial_photo','url_only_complete','url_only_partial_photo','url_only_no_reads','url_only_dangling','missing_query','missing_photo','text_limit',...Object.keys(failures)];
  for(const {scenario,full,loop=false,audit=false,compact=false} of [...oldScenarios.map(scenario=>({scenario,full:false})),...['complete','read_provider_rejection','budget_complete','contract_quality_complete','revision_rejected','missing_photo','contract_gh_provider'].map(scenario=>({scenario,full:true})),...['complete','backtracking_complete','contract_sequential','contract_quality_complete','contract_required','revision_rejected','missing_photo','contract_gh_provider'].map(scenario=>({scenario,full:true,loop:true})),...['complete','backtracking_complete','contract_sequential','contract_quality_complete','contract_required','revision_rejected','missing_photo','contract_gh_provider'].map(scenario=>({scenario,full:true,loop:true,audit:true})),...['complete','backtracking_complete','contract_sequential','contract_quality_complete','contract_required','revision_rejected','missing_photo','contract_gh_provider'].map(scenario=>({scenario,full:true,loop:true,audit:true,compact:true}))])await withCase(async f=>{
   const activeCase=compact?await prepareModelContextCase(f,original.grantExpiresAt):audit?await prepareWaypointAuditCase(f,original.grantExpiresAt):loop?await prepareLoopFeedbackCase(f,original.grantExpiresAt):full?await prepareFullRouteCase(f,original.grantExpiresAt):f;const {admin,p,insert,runtimeURL}=activeCase;const phase=compact?'model_context':audit?'waypoint_audit':loop?'loop_feedback':full?'full_route':'route_correction';
   await insert();class LocalPool{constructor(){return new pg.Pool({connectionString:runtimeURL,max:2});}}
   const fixture=JSON.parse(await readFile(new URL('../../TrailMindTests/Fixtures/dynamic-research-offline.json',import.meta.url),'utf8'));
   const smallFixture=structuredClone(fixture);
   const contract=scenario.startsWith('contract_');
   const backtracking=scenario==='backtracking_complete',budgetComplete=scenario==='budget_complete';
   const revising=scenario.startsWith('revision_')||backtracking||budgetComplete;
   const scaleFactor=2.2;
   const scale=c=>[-4.7+(c[0]+4.7)*scaleFactor,57.2+(c[1]-57.2)*scaleFactor];
   fixture.route.path.points.coordinates=fixture.route.path.points.coordinates.map(scale);fixture.route.path.distance*=scaleFactor;fixture.route.path.time=Math.round(fixture.route.path.time*scaleFactor);fixture.route.path.instructions.forEach(i=>{i.distance*=scaleFactor;i.time=Math.round(i.time*scaleFactor);});
   fixture.route.places.forEach(p=>{const c=scale([p.coordinate.longitude,p.coordinate.latitude]);p.coordinate={longitude:c[0],latitude:c[1]};});
   if(revising)fixture.route.places.forEach((p,i)=>{p.id='osm:node:'+(i+4);});
   if(loop&&backtracking)smallFixture.route.places[0].coordinate.latitude+=106/6371000*180/Math.PI;
   let discoveries=revising?[...smallFixture.route.places,...fixture.route.places]:fixture.route.places;
   if(contract){
    const coordinates=[[-4.7,57.2],[-4.64,57.2],[-4.64,57.235],[-4.7,57.235],[-4.7,57.2]];
    const length=coordinates.slice(1).reduce((sum,c,i)=>sum+distanceMeters({longitude:coordinates[i][0],latitude:coordinates[i][1]},{longitude:c[0],latitude:c[1]}),0);
    fixture.route.path={distance:length,time:Math.round(length*1000),ascend:10,descend:10,points:{type:'LineString',coordinates},instructions:[{text:'Synthetic circuit',distance:length,time:Math.round(length*1000),interval:[0,4],sign:0}],details:{surface:[],road_class:[[0,4,'path']],hike_rating:[]}};
    fixture.route.places=fixture.route.places.map((p,i)=>({...p,id:'osm:node:'+(i+4),name:['Optional Stop','Required Ridge','Required Summit'][i],coordinate:{longitude:coordinates[i+1][0],latitude:coordinates[i+1][1]-(i===0&&!['contract_quality_limit','contract_quality_complete'].includes(scenario)?112.01430079048102/6371000*180/Math.PI:0)}}));
    discoveries=[...fixture.route.places,{...fixture.route.places[0],id:'osm:node:7',name:'Alternative Stop',coordinate:{longitude:coordinates[1][0],latitude:coordinates[1][1]}}];
   }
   let routeCalls=0,feedbackRead=false,namedResolutions=0;const sentPoints=[],itineraryRequestBytes=[];
   const env={WANDERFUL_ROUTE_ACCEPTANCE:compact?'approved_model_context_once':audit?'approved_waypoint_audit_once':loop?'approved_loop_feedback_once':full?'approved_full_route_once':'approved_route_correction_once',VERCEL_ENV:'production',OWNER_ACCESS_ENABLED:'false',OWNER_ACCESS_SUPPLEMENT_ENABLED:'false',OWNER_ACCESS_FOLLOWUP_ENABLED:'false',GOOGLE_MODEL:'gemini-3.8-flash',GOOGLE_API_KEY:'SYNTHETIC_PRIVATE_KEY',GRAPHHOPPER_API_KEY:'SYNTHETIC_GH_KEY',DYNAMIC_RESEARCH_USER_AGENT:'Wanderful offline acceptance test',WANDERFUL_ACCEPTANCE_APPROVAL_SHA256:p.approvalSHA256,WANDERFUL_ACCEPTANCE_BACKEND_TREE:p.backendTree,WANDERFUL_ACCEPTANCE_INPUT_SHA256:ROUTE_ACCEPTANCE_INPUT_SHA256,WANDERFUL_ACCEPTANCE_EXPIRES_AT:new Date(p.expiresAt).toISOString(),OWNER_ACCESS_KEY_ID:keyId,OWNER_ACCESS_ORIGIN:origin,OWNER_ACCESS_DATABASE_URL:'postgresql://wanderful_owner_runtime.mbvzwsrtqcrwhvykugcd:synthetic-password@aws-0-eu-central-1.pooler.supabase.com:5432/postgres?sslmode=verify-full&sslrootcert=/tmp/wanderful-app-attest-ca.pem',APP_ATTEST_DATABASE_CA_PEM:await readFile(new URL('./fixtures/supabase-public-ca-20261005.pem',import.meta.url),'utf8'),APP_ATTEST_DATABASE_CA_SHA256:'807025ad50d4ed219d2c9c7d299c004f824eb00cf7f65afef607d07b72e6cafa'};
   let turns=0,search=0,reads=0,quality=0,conditions=0,images=0,photoMetadata=0;const source='https://park.example.org/ridge',text=budgetComplete?'General source describes '+fixture.route.places[0].name+'.':'General source description.';
   const call=(name,args)=>({type:'function_call',id:randomUUID(),name,arguments:args});
   const photoURL='https://upload.wikimedia.org/wikipedia/commons/thumb/a/ab/Fixture.jpg/800px-Fixture.jpg';
   const fetchImpl=async(url,init)=>{const u=new URL(url);assert.equal(init.redirect,'error');
    if(u.hostname==='generativelanguage.googleapis.com'){
     const body=JSON.parse(init.body);
     if(u.pathname.endsWith(':generateContent')&&body.tools?.[0]?.urlContext){
      assert.equal(body.contents.length,1);assert.equal(body.contents[0].role,'user');assert.equal(body.contents[0].parts.length,2);assert.ok(!JSON.stringify(body).includes('SYNTHETIC_SIGNATURE'));
      if(scenario==='read_provider_rejection'){reads++;return Response.json({error:{status:'INVALID_ARGUMENT',message:'Invalid JSON payload received. PRIVATE_PROVIDER_BODY',details:[{'@type':'type.googleapis.com/google.rpc.BadRequest',fieldViolations:[{field:'contents[1].PRIVATE_FIELD',description:'PRIVATE_DESCRIPTION'}]}]}},{status:400});}
     }
     if(u.pathname.endsWith(':generateContent')&&scenario.startsWith('url_only')){
      const read=!!body.tools[0].urlContext;read?reads++:search++;
      const urls=[source,source+'-1',source+'-2',source+'-3'],parts=Array.from({length:7},(_,i)=>'Grounded source passage '+i+'.');let offset=0;
      const supports=parts.map((text,i)=>{const startIndex=offset;offset+=text.length;return {segment:{partIndex:0,startIndex,endIndex:offset,text},groundingChunkIndices:[i%4]};});
      return Response.json({usageMetadata:{totalTokenCount:read?13535:2977},candidates:[{finishReason:'STOP',content:{role:'model',parts:[{text:read?'UNVERIFIED_READBACK_CONTENT':parts.join(''),thoughtSignature:'SYNTHETIC_SIGNATURE'}]},...(read?{...(scenario==='url_only_dangling'?{groundingMetadata:{groundingSupports:[{groundingChunkIndices:[0]}]}}:{}),urlContextMetadata:{urlMetadata:urls.slice(0,3).map((retrievedUrl,i)=>({retrievedUrl,urlRetrievalStatus:scenario==='url_only_no_reads'||i===2?'URL_RETRIEVAL_STATUS_ERROR':'URL_RETRIEVAL_STATUS_SUCCESS'}))}}:{groundingMetadata:{webSearchQueries:['Synthetic query','Second query'],groundingChunks:urls.map(uri=>({web:{uri,title:'Public source'}})),groundingSupports:supports,searchEntryPoint:{renderedContent:'<div>'+'.'.repeat(4760)+'</div>'}}})}]});
     }
     if(u.pathname.endsWith(':generateContent')){const read=!!body.tools[0].urlContext;read?reads++:search++;return Response.json({usageMetadata:{totalTokenCount:read?11982:1990},candidates:[{finishReason:'STOP',content:{role:'model',parts:[{text:scenario==='text_limit'?'x'.repeat(12001):text,thoughtSignature:'SYNTHETIC_SIGNATURE'}]},groundingMetadata:{...(read?{}:{...(scenario==='missing_query'?{}:{webSearchQueries:['Synthetic public query','Second public query']})}),groundingChunks:read?[{web:{uri:source,title:'Public source'}},{web:{uri:source+'-1',title:'Public source'}}]:Array.from({length:7},(_,i)=>({web:{uri:i?source+'-'+i:source,title:'Public source'}})),groundingSupports:Array.from({length:7},(_,i)=>({segment:{partIndex:0,startIndex:0,endIndex:scenario==='text_limit'?12001:text.length,text:scenario==='text_limit'?'x'.repeat(12001):text},groundingChunkIndices:[read?i%2:i]})),...(read?{}:{searchEntryPoint:{renderedContent:'<div>'+'.'.repeat(4736)+'</div>'}})},...(read?{urlContextMetadata:{urlMetadata:[source,source+'-1',source+'-2'].map(retrievedUrl=>({retrievedUrl,urlRetrievalStatus:'URL_RETRIEVAL_STATUS_SUCCESS'}))}}:{})}]});}
     if(!body.tools?.length){
      const text=scenario==='intent_json'?'PRIVATE_MALFORMED_JSON':scenario==='intent_null'?'null':JSON.stringify({activityType:'hiking',routeType:'loop',startLocationQuery:'Ilsenburg',endLocationQuery:null,regionQuery:null,targetDistanceKm:15,targetDurationMinutes:null,difficulty:null,desiredFeatures:['viewpoint'],avoidFeatures:[],transportMode:'walking',confidence:0.9});
      return Response.json({status:scenario==='intent_incomplete'?'incomplete':'completed',steps:[{type:'model_output',content:[{type:'text',text}]}],privateText:'PRIVATE_PROVIDER_BODY'});
     }
     if(body.tools.some(t=>t.name==='review_route_quality')){quality++;return Response.json({steps:[call('review_route_quality',{decision:scenario==='contract_quality_limit'||(scenario==='contract_quality_complete'||budgetComplete)&&quality===1?'revise':'partial',summary:'Measured synthetic route.',remainingWishes:['Access remains unverified.'],evidenceIds:contract&&routeCalls>1?['osm:node:7','osm:node:5','osm:node:6']:fixture.route.places.map(p=>p.id)})]});}
     if(body.tools.some(t=>t.name==='extract_local_conditions')){conditions++;return Response.json({steps:[call('extract_local_conditions',{notices:[]})]});}
     itineraryRequestBytes.push(Buffer.byteLength(init.body,'utf8'));
     if(contract){
      turns++;
      if(scenario==='contract_provider')return new Response('{}',{status:503,headers:{'content-type':'application/json'}});
      const context=body.input.filter(v=>v.type==='user_input').flatMap(v=>v.content??[]).map(v=>{try{return JSON.parse(v.text);}catch{return {};}}).findLast(v=>v.callBudget)?.callBudget;
      assert.ok(context);assert.equal(context.limits.google,full?12:11);assert.equal(context.limits.selection,4);
      if(turns===1){assert.equal(context.allowLookups,true);const names=scenario==='contract_required'?fixture.route.places:fixture.route.places.slice(1,['contract_sequential','contract_quality_limit','contract_quality_complete'].includes(scenario)?2:3);
       return Response.json({status:'requires_action',usage:{total_input_tokens:1234,total_output_tokens:56,total_thought_tokens:78,privateText:'PRIVATE_USAGE_TEXT'},steps:names.map(p=>call('resolve_named_place',{name:p.name,radiusMeters:10000,required:true}))});}
      if(['contract_sequential','contract_quality_limit','contract_quality_complete'].includes(scenario))assert.equal(context.allowLookups,turns===2);if(!context.allowLookups)assert.deepEqual(body.tools.map(t=>t.name),['route_itinerary']);
      if(['contract_sequential','contract_quality_limit','contract_quality_complete'].includes(scenario)&&turns===2)return Response.json({status:'requires_action',usage:{total_input_tokens:1234,total_output_tokens:56,total_thought_tokens:78,privateText:'PRIVATE_USAGE_TEXT'},steps:[call('resolve_named_place',{name:fixture.route.places[2].name,radiusMeters:10000,required:true})]});
      if(routeCalls===1&&scenario==='contract_quality_complete'){const feedback=body.input.filter(v=>v.type==='function_result'&&v.name==='route_itinerary').map(v=>JSON.parse(v.result[0].text)).at(-1);assert.equal(feedback.reasonCode,'quality_revision_requested');assert.equal(feedback.remainingRouteAttempts,1);feedbackRead=true;}
      if(routeCalls===1&&scenario!=='contract_quality_complete'){const feedback=body.input.filter(v=>v.type==='function_result'&&v.name==='route_itinerary').map(v=>JSON.parse(v.result[0].text)).at(-1);assert.equal(feedback.reasonCode,'waypoint_not_reached');assert.equal(feedback.rejectedCandidateDistanceMeters,fixture.route.path.distance);assert.deepEqual(feedback.reachedPlaceIds,[]);assert.deepEqual(feedback.unverifiedPlaceIds,['osm:node:5','osm:node:6']);assert.deepEqual(feedback.previousPlaceIds,['osm:node:4','osm:node:5','osm:node:6']);assert.deepEqual(feedback.requiredPlaceIds,['osm:node:5','osm:node:6']);assert.equal(feedback.waypointEvidence.thresholdMeters,100);assert.equal(feedback.remainingRouteAttempts,1);assert.match(feedback.revisionInstruction,/omit an optional/);feedbackRead=true;}
      return Response.json({status:'requires_action',usage:{total_input_tokens:1234,total_output_tokens:56,total_thought_tokens:78,privateText:'PRIVATE_USAGE_TEXT'},steps:[call('route_itinerary',{placeIds:[routeCalls?'osm:node:7':'osm:node:4','osm:node:5','osm:node:6']})]});
     }
     const selected=budgetComplete?(routeCalls===0?fixture.route.places:[...fixture.route.places].reverse()):revising&&routeCalls===0?(backtracking?smallFixture.route.places.slice(0,1):smallFixture.route.places):fixture.route.places;
     const discovery=call('search_places',{radiusMeters:10000,kinds:['viewpoint']}),routing=call('route_itinerary',{placeIds:selected.map(p=>p.id)});
     const signature={type:'thought',signature:'SYNTHETIC_SIGNATURE'};
     if(turns>0)assert.ok(body.input.some(v=>v.type==='thought'&&v.signature===signature.signature));
     if(revising&&routeCalls===1){
      const feedback=body.input.filter(v=>v.type==='function_result'&&v.name==='route_itinerary').map(v=>JSON.parse(v.result[0].text)).at(-1);
      assert.equal(feedback.accepted,false);assert.equal(feedback.remainingRouteAttempts,1);
      if(backtracking){assert.equal(feedback.reasonCode,loop?'waypoint_not_reached':'excessive_backtracking');if(loop){assert.ok(feedback.waypointEvidence.distanceMeters>100);assert.match(feedback.revisionInstruction,/Repair both/);}assert.equal(feedback.statistics,null);assert.ok(feedback.backtrackingEvidence.ratio>0.99);assert.match(feedback.revisionInstruction,loop?/different sourced spatial circuit/:/different spatial circuit/);}
      else if(budgetComplete){assert.equal(feedback.reasonCode,'quality_revision_requested');assert.equal(feedback.qualityReview.decision,'revise');}
      else {assert.equal(feedback.reasonCode,'soft_distance_deviation');assert.equal(feedback.statistics.distanceMeters,smallFixture.route.path.distance);assert.ok(feedback.revisionInstruction.includes('requested distance'));}
      feedbackRead=true;
     }
     let steps=turns++===0?[signature,discovery]:[routing];
     if(scenario==='prefetched_complete'){assert.ok(JSON.stringify(body.input).includes('already performed the general category search'));steps=[signature,routing];}
     if(revising)steps=budgetComplete&&turns===1?[signature,call('resolve_named_place',{name:fixture.route.places[0].name,radiusMeters:10000})]:[signature,routing];
     if(scenario==='itinerary_cap'&&turns>1)steps=[call('resolve_named_place',{name:'Absent optional source '+turns,radiusMeters:1000,required:false})];
     if(scenario==='null_step')steps=[null];
     if(scenario==='missing_id')steps=[{...discovery,id:null}];
     if(scenario==='duplicate_ids')steps=[discovery,discovery];
     if(scenario==='terminal_siblings')steps=[discovery,routing];
     if(scenario==='unknown_tool')steps=[{...discovery,name:'PRIVATE_UNKNOWN_TOOL'}];
     if(scenario==='bad_arguments')steps=[signature,{...discovery,arguments:{radiusMeters:1,kinds:['viewpoint']}}];
     if(scenario==='bad_resolution')steps=[signature,call('resolve_named_place',{name:' Source place',radiusMeters:1000})];
     if(scenario==='undisclosed_id')steps=[call('route_itinerary',{placeIds:['osm:node:999999999']})];
     if(scenario==='multistep_complete'&&turns===2)steps=[call('resolve_named_place',{name:'Source absent from map',radiusMeters:1000,required:false})];
     return Response.json({status:scenario==='bad_lifecycle'?'incomplete':'requires_action',steps});
    }
    if(u.hostname==='graphhopper.com'){
     if(u.pathname.endsWith('geocode'))return Response.json({hits:[{name:'Ilsenburg',point:{lat:57.2,lng:-4.7},osm_value:'town'}]});
     if(contract){
      if(scenario==='contract_gh_provider')return new Response('{}',{status:503,headers:{'content-type':'application/json'}});
      routeCalls++;sentPoints.push(JSON.parse(init.body).points);
      const snaps=structuredClone(JSON.parse(init.body).points);
      if(routeCalls===1&&!['contract_quality_limit','contract_quality_complete'].includes(scenario))snaps[1][1]+=56.00715039524051/6371000*180/Math.PI;
      return Response.json({paths:[structuredClone(fixture.route.path)],snapped_waypoints:{type:'LineString',coordinates:snaps}});
     }
     sentPoints.push(JSON.parse(init.body).points);const first=revising&&routeCalls++===0;
     const path=structuredClone(first&&!budgetComplete?smallFixture.route.path:fixture.route.path);
     if(backtracking&&first){
      path.points.coordinates=[smallFixture.route.path.points.coordinates[0],smallFixture.route.path.points.coordinates[1],smallFixture.route.path.points.coordinates[0]];
      const [a,b]=path.points.coordinates,rad=Math.PI/180,h=Math.sin((b[1]-a[1])*rad/2)**2+Math.cos(a[1]*rad)*Math.cos(b[1]*rad)*Math.sin((b[0]-a[0])*rad/2)**2;
      path.distance=2*6371000*2*Math.atan2(Math.sqrt(h),Math.sqrt(1-h));path.time=Math.round(path.distance*1000);path.details.road_class=[[0,2,'path']];path.instructions=[{text:'Synthetic out and back',distance:path.distance,time:path.time,interval:[0,2],sign:0}];
     }
     if(budgetComplete&&!first)path.points.coordinates.reverse();
     if(revising&&!first){assert.ok(feedbackRead);assert.notDeepEqual(sentPoints[0],sentPoints[1]);}
     if(scenario==='revision_rejected'&&!first)path.distance*=2;
     return Response.json({paths:[path],snapped_waypoints:path.points});
    }
    if(u.hostname==='overpass-api.de'&&contract){
     const query=new URLSearchParams(init.body).get('data');const named=discoveries.find(p=>query.includes(JSON.stringify(p.name)));
     if(named)namedResolutions++;
     const found=named?[named]:query.includes('->.pois')?discoveries:discoveries.filter(p=>['osm:node:4','osm:node:7'].includes(p.id));
     return Response.json({osm3s:{timestamp_osm_base:new Date().toISOString()},elements:found.map(p=>({type:'node',id:Number(p.id.split(':').at(-1)),version:1,timestamp:'2020-01-01T00:00:00Z',lat:p.coordinate.latitude,lon:p.coordinate.longitude,tags:{name:p.name,tourism:'viewpoint',wikimedia_commons:'File:Fixture.jpg'}}))});
    }
    if(u.hostname==='overpass-api.de'&&scenario==='bad_source')return Response.json({remark:'PRIVATE_SOURCE_FAILURE'});
    if(u.hostname==='overpass-api.de'){const namedLookup=new URLSearchParams(init.body).get('data')?.includes(JSON.stringify(fixture.route.places[0].name));if(budgetComplete&&namedLookup)namedResolutions++;return Response.json({osm3s:{timestamp_osm_base:new Date().toISOString()},elements:discoveries.map((p,i)=>({type:'node',id:i+1,version:1,timestamp:'2020-01-01T00:00:00Z',lat:p.coordinate.latitude,lon:p.coordinate.longitude,tags:{name:p.name,tourism:'viewpoint',wikimedia_commons:'File:Fixture.jpg'}})).filter(p=>!budgetComplete||(namedLookup?p.id===4:p.id!==4))});}
    if(u.hostname==='commons.wikimedia.org'&&(scenario==='missing_photo'||['partial_photo','url_only_partial_photo'].includes(scenario)&&photoMetadata++>0))return Response.json({query:{pages:[]}});
    if(u.hostname==='commons.wikimedia.org')return Response.json({query:{pages:[{title:'File:Fixture.jpg',imageinfo:[{thumburl:photoURL,mime:'image/jpeg',extmetadata:{LicenseShortName:{value:'CC BY 4.0'},LicenseUrl:{value:'https://creativecommons.org/licenses/by/4.0/'},Artist:{value:'Synthetic photographer'}}}]}]}});
    if(u.hostname==='upload.wikimedia.org'){images++;assert.equal(init.method,'HEAD');return new Response(null,{status:200,headers:{'content-type':'image/jpeg'}});}
    assert.fail('Unexpected fixture upstream '+u.hostname);
   };
   const originalClone=globalThis.structuredClone;
   if(scenario==='unexpected_exception')globalThis.structuredClone=value=>{if(value?.id==='osm:node:1')throw new TypeError('PRIVATE_UNEXPECTED_EXCEPTION');return originalClone(value);};
   let result;try{result=await runReviewedRouteAcceptance({env,Pool:LocalPool,fetchImpl,publicFetchImpl:async()=>new Response('<html><head><title>Public source</title></head><body><p>Public source description with sufficient text for a factual document. This source contains no verified notice about current outdoor conditions, access or closures.</p></body></html>',{headers:{'content-type':'text/html'}})});}finally{globalThis.structuredClone=originalClone;}
   const stored=(await admin.query("SELECT result_payload FROM wanderful_owner_budget_v1.route_acceptance WHERE phase=$1",[phase])).rows[0].result_payload;
   if(loop)await activeCase.checkOldRows();
   const saved=JSON.parse(stored),pass=['contract_quality_complete','contract_sequential','contract_batched','prefetched_complete','backtracking_complete','budget_complete','revision_complete','complete','multistep_complete','partial_photo','url_only_complete','url_only_partial_photo'].includes(scenario);assert.equal(result.acceptancePass,pass,stored);
   assert.ok(!JSON.stringify(saved.diagnostics).includes('PRIVATE_'));assert.ok(!JSON.stringify(saved.diagnostics).includes('SYNTHETIC_SIGNATURE'));
   if(scenario.startsWith('intent_')){
    const expected={intent_incomplete:['intent_response','provider_not_completed'],intent_json:['intent_json','intent_json'],intent_null:['intent_schema','intent_schema']}[scenario];
    assert.equal(saved.diagnostics.diagnosticCode,'invalid_provider_response');
    assert.equal(saved.diagnostics.diagnosticStage,expected[0]);assert.equal(saved.diagnostics.diagnosticIntentReason,expected[1]);
    assert.equal(saved.diagnostics.diagnosticIntentHTTPStatus,200);assert.ok(saved.diagnostics.diagnosticIntentResponseBytes>0);
    assert.equal(result.google,1);assert.equal(result.graphhopper,0);assert.equal(routeCalls,0);assert.equal(images,0);assert.equal(search,0);assert.equal(turns,0);
    assert.equal(saved.intent,null);assert.equal(saved.planningResponse,null);assert.equal(saved.resolvedStart,null);
    assert.deepEqual(saved.providerTrace,[{provider:'google',phase:'intent',attempt:1,httpStatus:200}]);
    t.diagnostic(JSON.stringify({scenario,full,loop,audit,compact,diagnostics:saved.diagnostics}));return;
   }
   if(contract){
    const diagnostic=saved.diagnostics.find(d=>d.event==='llm_first_planning_completed');
    assert.deepEqual(diagnostic.diagnosticModelTurns.map(t=>t.requestBytes),itineraryRequestBytes);
    for(const turn of diagnostic.diagnosticModelTurns){
     assert.equal(turn.thinkingMode,'low');assert.equal(turn.callDeadlineMs,30000);
     assert.ok(Number.isSafeInteger(turn.remainingPlannerMs)&&turn.remainingPlannerMs>=0&&turn.remainingPlannerMs<=150000);
     assert.equal(turn.effectiveDeadlineMs,Math.min(30000,turn.remainingPlannerMs));
     if(scenario==='contract_provider'){assert.equal(turn.inputTokens,undefined);assert.equal(turn.outputTokens,undefined);assert.equal(turn.thoughtTokens,undefined);}
     else{assert.equal(turn.inputTokens,1234);assert.equal(turn.outputTokens,56);assert.equal(turn.thoughtTokens,78);}
    }
    for(const field of ['requestBytes','thinkingMode','inputTokens','diagnosticModelTurns'])assert.ok(!JSON.stringify(saved.planningResponse).includes(field));
    if(['contract_batched','contract_sequential'].includes(scenario)){
     assert.equal(result.google,scenario==='contract_sequential'?11:10);assert.equal(result.graphhopper,3);assert.equal(turns,scenario==='contract_sequential'?4:3);assert.equal(routeCalls,2);assert.equal(quality,1);assert.equal(images,3);assert.equal(namedResolutions,2);assert.equal(feedbackRead,true);
     assert.deepEqual(saved.planningResponse.route.places.map(p=>p.id),['osm:node:7','osm:node:5','osm:node:6']);assert.equal(saved.planningResponse.route.counts.currentInformationGenerations,3);
    }else if(scenario==='contract_quality_complete'){assert.equal(result.google,12);assert.equal(result.graphhopper,3);assert.equal(turns,4);assert.equal(routeCalls,2);assert.equal(quality,2);assert.equal(namedResolutions,2);assert.equal(images,3);assert.equal(saved.planningResponse.route.counts.currentInformationGenerations,3);assert.ok(saved.planElapsedMs<120000);
    }else if(scenario==='contract_required'){
     assert.equal(diagnostic.diagnosticReason,'required_place_unreachable');assert.equal(routeCalls,1);assert.equal(result.google,5);assert.equal(result.graphhopper,2);assert.equal(namedResolutions,3);
    }else if(scenario==='contract_quality_limit'){assert.equal(result.google,10);assert.equal(result.graphhopper,2);assert.equal(routeCalls,1);assert.equal(quality,1);assert.equal(saved.planningResponse.error.code,'research_budget_exhausted');assert.equal(diagnostic.diagnosticReason,'quality_revision_capacity');
    }else if(scenario==='contract_gh_provider'){assert.equal(saved.planningResponse.error.code,'routing_unavailable');assert.equal(diagnostic.diagnosticCode,'routing_unavailable');assert.equal(result.google,5);assert.equal(result.graphhopper,2);assert.equal(routeCalls,0);
    }else {assert.equal(diagnostic.diagnosticCode,'provider_unavailable');assert.equal(result.google,4);assert.equal(result.graphhopper,1);assert.equal(routeCalls,0);}
    if(routeCalls&&!['contract_quality_limit','contract_quality_complete'].includes(scenario)){const a=diagnostic.diagnosticRouteAttempts[0];assert.equal(a.reasonCode,'waypoint_not_reached');assert.equal(a.waypointEvidence.index,1);assert.equal(a.waypointEvidence.count,5);assert.equal(a.waypointEvidence.measurement,'source_to_path');assert.ok(Math.abs(a.waypointEvidence.distanceMeters-112.01430079048102)<0.001);assert.equal(a.targetEvidence.kind,'poi_node');}
    t.diagnostic(JSON.stringify({scenario,full,loop,audit,compact,google:result.google,graphhopper:result.graphhopper,acceptancePass:result.acceptancePass,namedResolutions,routeAttempts:routeCalls,itineraryTurns:turns,qualityReviews:quality,imageHEADs:images,diagnostics:diagnostic}));
   }else if(revising){
    if(budgetComplete)assert.equal(namedResolutions,1);
    assert.equal(routeCalls,2);assert.equal(feedbackRead,true);assert.equal(turns,budgetComplete?3:2);assert.equal(result.graphhopper,3);
    assert.equal(result.google,pass?(budgetComplete?11:9):5);assert.equal(quality,pass?(budgetComplete?2:1):0);assert.equal(images,pass?3:0);
    assert.ok(saved.planElapsedMs<120000);assert.ok(!JSON.stringify(saved.planningResponse).includes('diagnosticRoute'));
    t.diagnostic(JSON.stringify({scenario,full,loop,audit,compact,acceptancePass:result.acceptancePass,google:result.google,graphhopper:result.graphhopper,
     feedbackRead,namedResolutions,routeAttempts:routeCalls,itineraryTurns:turns,qualityReviews:quality,imageHEADs:images,diagnostics:loop?saved.diagnostics.find(d=>d.event==='llm_first_planning_completed'):undefined,currentInformationGenerations:saved.planningResponse?.route?.counts?.currentInformationGenerations??0,phaseDurations:saved.diagnostics.find(d=>d.event==='llm_first_planning_completed')?.diagnosticPhaseDurations,planElapsedMs:saved.planElapsedMs,
     firstMeasuredMeters:backtracking?saved.diagnostics.find(d=>d.event==='llm_first_planning_completed').diagnosticRouteAttempts[0].backtrackingEvidence.totalLengthMeters:budgetComplete?fixture.route.path.distance:smallFixture.route.path.distance,finalMeasuredMeters:pass?saved.planningResponse.route.statistics.distanceMeters:null,
     sentItinerarySHA256:sentPoints.map(p=>createHash('sha256').update(JSON.stringify(p)).digest('hex')),
     acceptance:saved.acceptance,resultSHA256:result.resultSHA256}));
    if(pass){
     assert.equal(saved.acceptance.sourceAndGeometryValidated,true);assert.equal(saved.acceptance.photoReachabilityVerified,true);
     assert.equal(saved.acceptance.licensedPlacePhotoCount,3);assert.equal(saved.planningResponse.route.statistics.distanceMeters,fixture.route.path.distance);
     assert.deepEqual(saved.planningResponse.route.path.points.coordinates,budgetComplete?[...fixture.route.path.points.coordinates].reverse():fixture.route.path.points.coordinates);
     assert.deepEqual(saved.planningResponse.route.places.map(p=>p.id),(budgetComplete?[...fixture.route.places].reverse():fixture.route.places).map(p=>p.id));
     const d=saved.diagnostics.find(d=>d.event==='llm_first_planning_completed');assert.equal(d.diagnosticRouteAttempts.length,2);
     if(loop){assert.deepEqual(d.diagnosticModelTurns.map(t=>t.requestBytes),itineraryRequestBytes);assert.ok(d.diagnosticModelTurns.every(t=>Number.isFinite(t.durationMs)));}
     if(backtracking){assert.equal(d.diagnosticRouteAttempts[0].reasonCode,loop?'waypoint_not_reached':'excessive_backtracking');assert.equal(d.diagnosticRouteAttempts[0].backtrackingEvidence.metricVersion,'reverse_corridor_length_v3');}
     assert.ok(Number.isFinite(d.diagnosticPhaseDurations.currentInformation));assert.ok(Number.isFinite(d.diagnosticPhaseDurations.quality));assert.ok(Number.isFinite(d.diagnosticPhaseDurations.media));
     assert.equal(saved.planningResponse.route.counts.currentInformationGenerations,3);assert.equal(saved.planningResponse.route.counts.qualityReviews,budgetComplete?2:1);assert.equal(conditions,1);assert.equal(search,2);assert.equal(reads,2);
     assert.equal(saved.planningResponse.route.counts.generations,result.google-1);
    }else{
     const d=saved.diagnostics.find(d=>d.event==='llm_first_planning_completed');
     assert.equal(saved.planningResponse.error.code,'research_no_acceptable_route');assert.equal(d.diagnosticRouteReason,'invalid_statistics');
     assert.equal(d.diagnosticCount_routes,2);assert.equal(d.diagnosticRevisionBlockedBy,'routes_exhausted');assert.equal(d.diagnosticRouteDistanceMeters,undefined);
    }
   }else if(scenario==='itinerary_cap'){assert.equal(result.google,6);assert.equal(result.graphhopper,1);assert.equal(turns,3);assert.equal(saved.planningResponse.error.code,'research_budget_exhausted');assert.equal(quality,0);assert.equal(images,0);t.diagnostic(JSON.stringify({scenario,full,loop,audit,compact,google:result.google,graphhopper:result.graphhopper,itineraryHTTPCalls:turns,fourthSelectionCallDispatched:false,acceptancePass:result.acceptancePass}));}
   else if(failures[scenario]){
    const [code,stage,reason]=failures[scenario],diagnostic=saved.diagnostics.find(d=>d.event==='llm_first_planning_completed');
    assert.equal(saved.planningResponse.error.code,scenario==='unexpected_exception'?'internal_failure':'research_unavailable');
    assert.equal(diagnostic.diagnosticCode,code,stored);assert.equal(diagnostic.diagnosticStage,stage,stored);assert.equal(diagnostic.diagnosticReason,reason,stored);
    const repairedArguments=['bad_arguments','bad_resolution'].includes(scenario);
    if(repairedArguments)assert.equal(turns,2);
    assert.equal(diagnostic.diagnosticCount_routes,0);assert.equal(result.graphhopper,1);assert.equal(result.google,repairedArguments?5:['unexpected_exception','bad_source'].includes(scenario)?3:4);assert.equal(quality,0);assert.equal(images,0);
    assert.equal(saved.researchMetadata[0].queryCount,2);assert.equal(saved.researchMetadata[0].sourceCount,7);assert.equal(saved.researchMetadata[0].supportCount,7);assert.equal(saved.researchMetadata[0].attributionBytes,4747);assert.equal(saved.researchMetadata[1].readCount,3);assert.equal(saved.researchMetadata[1].sourceCount,2);assert.equal(saved.researchMetadata[1].totalTokens,11982);
   }else if(['url_only_no_reads','url_only_dangling'].includes(scenario)){
    assert.equal(result.google,3);assert.equal(result.graphhopper,1);assert.equal(turns,0);assert.equal(quality,0);assert.equal(images,0);assert.ok(saved.diagnostics.some(d=>d.diagnosticStage==='web_generate_read_validation'));

   }else if(scenario==='read_provider_rejection'){
    assert.equal(result.google,3);assert.equal(result.graphhopper,1);assert.equal(turns,0);assert.equal(routeCalls,0);assert.equal(quality,0);assert.equal(images,0);assert.equal(reads,1);
    const d=saved.diagnostics.find(d=>d.event==='llm_first_planning_completed');assert.equal(d.diagnosticCode,'provider_rejected');assert.equal(d.diagnosticStage,'web_generate_read_http');assert.equal(d.diagnosticProviderHTTPStatus,400);assert.equal(d.diagnosticProviderRPCStatus,'INVALID_ARGUMENT');assert.equal(d.diagnosticProviderMessageCategory,'invalid_payload');assert.equal(d.diagnosticProviderFieldMask,1);assert.equal(saved.planningResponse.error.code,'research_unavailable');assert.ok(!JSON.stringify(saved).includes('PRIVATE_PROVIDER_BODY'));assert.ok(!JSON.stringify(saved).includes('PRIVATE_FIELD'));assert.ok(!JSON.stringify(saved.planningResponse).includes('diagnosticProvider'));
    t.diagnostic(JSON.stringify({scenario,full,loop,audit,compact,google:result.google,graphhopper:result.graphhopper,acceptancePass:result.acceptancePass,diagnostics:d}));
   }else if(['missing_query','text_limit'].includes(scenario)){
    assert.equal(result.google,2);assert.equal(result.graphhopper,1);assert.equal(reads,0);assert.equal(quality,0);
    if(scenario==='missing_query')assert.equal(saved.researchMetadata[0].queryMetadataState,'absent');else assert.ok(saved.diagnostics.some(d=>d.diagnosticLimit==='text_characters'));
   }else{
    assert.equal(result.google,scenario==='prefetched_complete'?8:scenario==='multistep_complete'?10:9);assert.equal(result.graphhopper,2);assert.equal(search,2);assert.equal(reads,2);assert.equal(quality,1);assert.equal(conditions,1);assert.equal(images,['partial_photo','url_only_partial_photo'].includes(scenario)?1:pass?3:0);if(['partial_photo','url_only_partial_photo'].includes(scenario)){assert.equal(saved.acceptance.licensedPlacePhotoCount,1);assert.equal(saved.acceptance.placesWithoutPhoto,2);}assert.equal(saved.researchMetadata.length,4);
   }
   if(scenario==='prefetched_complete'){assert.equal(turns,1);assert.equal(saved.planningResponse.route.counts.searches,1);assert.equal(saved.planningResponse.route.counts.generations,7);t.diagnostic(JSON.stringify({scenario,full,loop,audit,compact,google:result.google,graphhopper:result.graphhopper,itineraryTurns:turns,qualityReviews:quality,imageHEADs:images,phases:saved.diagnostics.find(d=>d.event==='llm_first_planning_completed').diagnosticPhaseDurations,acceptance:saved.acceptance}));}
   if(scenario.startsWith('url_only')&&pass){assert.equal(saved.researchMetadata[0].sourceCount,4);assert.equal(saved.researchMetadata[0].supportCount,7);assert.equal(saved.researchMetadata[1].sourceCount,null);assert.equal(saved.researchMetadata[1].readCount,2);assert.equal(saved.planningResponse.route.webResearch.provenance.answerStage,'initial_search_with_verified_reads');assert.ok(!JSON.stringify(saved.planningResponse).includes('UNVERIFIED_READBACK_CONTENT'));}
   if(audit&&['contract_sequential','contract_quality_complete','contract_required'].includes(scenario)){
    const d=saved.diagnostics.find(x=>x.event==='llm_first_planning_completed'),attempts=d.diagnosticRouteAttempts;
    assert.deepEqual(attempts[0].selectedStops,[{index:1,ref:1,required:scenario==='contract_required',introducedInAttempt:1},{index:2,ref:2,required:true,introducedInAttempt:1},{index:3,ref:3,required:true,introducedInAttempt:1}]);
    if(scenario!=='contract_quality_complete'){assert.equal(attempts[0].waypointFailures[0].index,1);assert.equal(attempts[0].waypointFailures[0].thresholdMeters,100);assert.ok(attempts[0].waypointFailures[0].distanceMeters>100);}
    if(scenario==='contract_sequential')assert.deepEqual(attempts[1].selectedStops,[{index:1,ref:4,required:false,introducedInAttempt:2},{index:2,ref:2,required:true,introducedInAttempt:1},{index:3,ref:3,required:true,introducedInAttempt:1}]);
    for(const field of ['selectedStops','waypointFailures'])assert.ok(!JSON.stringify(saved.planningResponse).includes(field));
    t.diagnostic(JSON.stringify({kind:'waypoint_audit_private_final_result',scenario,audit,compact,google:result.google,graphhopper:result.graphhopper,acceptancePass:result.acceptancePass,attempts,resultSHA256:result.resultSHA256}));
   }
   assert.deepEqual((await admin.query("SELECT row_to_json(a) AS a FROM wanderful_owner_budget_v1.route_acceptance a WHERE phase='phone'")).rows[0].a,phoneSnapshot);
   assert.ok(!JSON.stringify(result).includes('SYNTHETIC'));
   assert.equal(saved.providerTrace.filter(x=>x.provider==='google').length,result.google);assert.equal(saved.providerTrace.filter(x=>x.provider==='graphhopper').length,result.graphhopper);
   const used=(await admin.query("SELECT google_used,graphhopper_used FROM wanderful_owner_budget_v1.route_acceptance WHERE phase=$1",[phase])).rows[0];assert.deepEqual(used,{google_used:result.google,graphhopper_used:result.graphhopper});
   await assert.rejects(()=>runReviewedRouteAcceptance({env,Pool:LocalPool,fetchImpl:()=>assert.fail('replay paid IO')}));
   if(full)await activeCase.checkOldRows();
  });});
  await runSourceTransitionCases(t,withCase,original.grantExpiresAt);
  await runFullRouteCases(t,withCase,original.grantExpiresAt);
  await runLoopFeedbackCases(t,withCase,original.grantExpiresAt);
  await runWaypointAuditCases(t,withCase,original.grantExpiresAt);
  await runModelContextCases(t,withCase,original.grantExpiresAt);
 }finally{await runtime?.end();await op?.end();await control.end();}
});
