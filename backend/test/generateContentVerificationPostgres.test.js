import test from 'node:test';
import assert from 'node:assert/strict';
import {readFile} from 'node:fs/promises';
import {randomBytes,randomUUID,generateKeyPairSync} from 'node:crypto';
import pg from 'pg';
import {PostgresOwnerRepository} from '../src/ownerAccess/postgresOwnerRepository.js';
import {ownerKeyId} from '../src/ownerAccess/ownerAccessEndpoint.js';
import {reserveFollowupDiagnostic} from '../src/ownerAccess/planningFollowupEntitlement.js';
import {claimGenerateVerification,reserveGenerateGoogle,authorizeGenerateReadback,finishGenerateVerification,FIRST_COLUMNS,summaryValues} from '../src/ownerAccess/generateContentVerificationBudget.js';
import {GENERATE_INPUT_SHA256} from '../src/ownerAccess/generateContentVerificationRequest.js';
import {PROTOCOL_INPUT_SHA256 as OLD_INPUT_SHA256} from '../src/ownerAccess/protocolVerificationRequest.js';
import {claimProtocolVerification as oldClaim,reserveProtocolGoogle as oldReserve,finishProtocolVerification as oldFinish} from '../src/ownerAccess/protocolVerificationBudget.js';
import {runReviewedGenerateContentVerification} from '../scripts/runReviewedGenerateContentVerification.js';
const url=process.env.GENERATE_VERIFICATION_TEST_POSTGRES_URL;
const origin='https://backend-zeta-amber-69.vercel.app',inputSHA256=GENERATE_INPUT_SHA256;
const first={finishReason:'STOP',queryCount:1,readCount:0,sourceCount:1,supportCount:1,functionCalls:0,attributionBytes:0,totalTokens:null};
const failureResult=()=>Object.fromEntries([...FIRST_COLUMNS.map(x=>[x,null]),['last_finish_reason',null],['last_http_status',null],['last_query_count',null],['last_source_count',null],['last_read_count',null],['last_total_tokens',null],['full_research_valid',false],['result_failure','verification_unavailable'],['result_stage','unclassified'],['validation_reason',null],['validated_search_calls',null],['validated_query_count',null],['validated_read_count',null],['validated_citation_count',null]]);
test('fixed GenerateContent operator phase preserves spent native history and cumulative global limits',{skip:!url},async t=>{
 const base=new URL(url);assert.equal(base.hostname,'127.0.0.1');assert.equal(base.pathname,'/generate_verification_test');assert.equal(GENERATE_INPUT_SHA256,'f16d9a0588480c8392e2f565f3524e91cdaf91866efc50968ab4dc993fa261df');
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
  const protocolSnapshot=(await op.query('SELECT row_to_json(v) AS v FROM wanderful_owner_budget_v1.protocol_verification v')).rows[0].v;
  const oldSnapshot=(await op.query('SELECT row_to_json(s) AS s FROM wanderful_owner_budget_v1.supplement s')).rows[0].s,followSnapshot=(await op.query('SELECT row_to_json(f) AS f FROM wanderful_owner_budget_v1.entitlements f')).rows[0].f;
  await runtime.end();runtime=null;await op.end();op=null;
  let index=0;
  async function withCase(fn){
   const db='generate_case_'+(++index);await control.query('CREATE DATABASE '+db+' TEMPLATE generate_verification_test');const o=new URL(url);o.pathname='/'+db;const admin=new pg.Pool({connectionString:o.href,max:2});o.username='wanderful_owner_runtime';const pool=new pg.Pool({connectionString:o.href,max:4}),repository=new PostgresOwnerRepository({pool});
   const p={approvalSHA256:'1'.repeat(64),backendTree:'2'.repeat(40),inputSHA256,keyId,origin,expiresAt:Date.now()+5*60000};
   const insert=()=>admin.query('INSERT INTO wanderful_owner_budget_v1.generate_content_verification(approval_sha256,backend_tree,input_sha256,key_id,origin,expires_at) VALUES($1,$2,$3,$4,$5,to_timestamp($6/1000.0))',[p.approvalSHA256,p.backendTree,inputSHA256,keyId,origin,p.expiresAt]);
   const global=async()=>Number((await admin.query("SELECT cost FROM wanderful_owner_v1.windows WHERE scope='wanderful-live-wave-20261003:google'")).rows[0].cost);
   try{await fn({admin,pool,repository,p,insert,global,runtimeURL:o.href});assert.deepEqual((await admin.query('SELECT row_to_json(v) AS v FROM wanderful_owner_budget_v1.protocol_verification v')).rows[0].v,protocolSnapshot);assert.deepEqual((await admin.query('SELECT row_to_json(s) AS s FROM wanderful_owner_budget_v1.supplement s')).rows[0].s,oldSnapshot);assert.deepEqual((await admin.query('SELECT row_to_json(f) AS f FROM wanderful_owner_budget_v1.entitlements f')).rows[0].f,followSnapshot);assert.equal((await admin.query("SELECT md5(pg_get_functiondef('wanderful_owner_v1.guard_planning_wave()'::regprocedure)) AS hash")).rows[0].hash,hash);}
   finally{await pool.end();await admin.end();await control.query('DROP DATABASE '+db);}
  }
  await t.test('future/prefilled/replayed operator inserts and immutable/public writes are refused',()=>withCase(async({admin,pool,p,insert})=>{
   for(const [field,value] of [['activated_at',"clock_timestamp()+interval '1 minute'"],['result_stage',"'unclassified'"],['google_used','1'],['job_id',"'"+randomUUID()+"'"],['readback_authorized','true']])await assert.rejects(()=>admin.query(`INSERT INTO wanderful_owner_budget_v1.generate_content_verification(approval_sha256,backend_tree,input_sha256,key_id,origin,expires_at,${field}) VALUES($1,$2,$3,$4,$5,clock_timestamp()+interval '5 minutes',${value})`,[p.approvalSHA256,p.backendTree,inputSHA256,keyId,origin]));
   await insert();await assert.rejects(insert);
   for(const q of ["UPDATE wanderful_owner_budget_v1.generate_content_verification SET expires_at=expires_at+interval '1 minute'","DELETE FROM wanderful_owner_budget_v1.generate_content_verification","TRUNCATE wanderful_owner_budget_v1.generate_content_verification"])await assert.rejects(()=>admin.query(q));
   await assert.rejects(()=>pool.query("UPDATE wanderful_owner_budget_v1.generate_content_verification SET approval_sha256='"+'a'.repeat(64)+"'"));
  }));
  await t.test('disabled guards, unsafe grants, RLS/owner/key/source/expiry fail before claim',()=>withCase(async({admin,pool,repository,p,insert,global})=>{
   await insert();const attempt=()=>repository.transaction(c=>claimGenerateVerification(c,p,randomUUID()));
   for(const name of ['generate_content_verification_write','generate_content_verification_totals','generate_content_verification_no_truncate']){await admin.query('ALTER TABLE wanderful_owner_budget_v1.generate_content_verification DISABLE TRIGGER '+name);await assert.rejects(attempt);await admin.query('ALTER TABLE wanderful_owner_budget_v1.generate_content_verification ENABLE TRIGGER '+name);}
   for(const grant of ['INSERT','UPDATE(approval_sha256)']){await admin.query('GRANT '+grant+' ON wanderful_owner_budget_v1.generate_content_verification TO wanderful_owner_runtime');await assert.rejects(attempt);await admin.query('REVOKE '+grant+' ON wanderful_owner_budget_v1.generate_content_verification FROM wanderful_owner_runtime');}
   await admin.query('GRANT SELECT ON wanderful_owner_budget_v1.generate_content_verification TO anon');await assert.rejects(attempt);await admin.query('REVOKE SELECT ON wanderful_owner_budget_v1.generate_content_verification FROM anon');
   await admin.query('ALTER TABLE wanderful_owner_budget_v1.generate_content_verification DISABLE ROW LEVEL SECURITY');await assert.rejects(attempt);await admin.query('ALTER TABLE wanderful_owner_budget_v1.generate_content_verification ENABLE ROW LEVEL SECURITY');
   await admin.query('ALTER TABLE wanderful_owner_v1.windows DISABLE TRIGGER guard_planning_wave');await assert.rejects(attempt);await admin.query('ALTER TABLE wanderful_owner_v1.windows ENABLE TRIGGER guard_planning_wave');
   for(const table of ['keys','owners']){await admin.query('UPDATE wanderful_owner_v1.'+table+' SET revoked_at=clock_timestamp()');await assert.rejects(attempt);await admin.query('UPDATE wanderful_owner_v1.'+table+' SET revoked_at=NULL');}
   for(const patch of [{backendTree:'3'.repeat(40)},{inputSHA256:'4'.repeat(64)},{expiresAt:p.expiresAt+1}])await assert.rejects(()=>repository.transaction(c=>claimGenerateVerification(c,{...p,...patch},randomUUID())));
   assert.equal(await global(),11);assert.equal((await pool.query('SELECT job_id FROM wanderful_owner_budget_v1.generate_content_verification')).rows[0].job_id,null);
  }));
  await t.test('operator revocation after claim is irreversible and blocks further reservations',()=>withCase(async({admin,repository,p,insert,global})=>{await insert();const job=randomUUID();await repository.transaction(c=>claimGenerateVerification(c,p,job));await admin.query('UPDATE wanderful_owner_budget_v1.generate_content_verification SET revoked_at=clock_timestamp()');await assert.rejects(()=>repository.transaction(c=>reserveGenerateGoogle(c,p,job)));await assert.rejects(()=>admin.query('UPDATE wanderful_owner_budget_v1.generate_content_verification SET revoked_at=NULL'));assert.equal(await global(),11);}));
  await t.test('racing/replayed claims authorize exactly one job, without native session or spend',()=>withCase(async({repository,p,insert,global})=>{
   await insert();const rows=await Promise.allSettled(Array.from({length:5},()=>repository.transaction(c=>claimGenerateVerification(c,p,randomUUID()))));assert.equal(rows.filter(x=>x.status==='fulfilled').length,1);assert.equal(await global(),11);
  }));
  await t.test('second generation requires proven readback and all errors count monotonically <=13',()=>withCase(async({admin,pool,repository,p,insert,global})=>{
   await insert();const job=randomUUID();await repository.transaction(c=>claimGenerateVerification(c,p,job));assert.equal(await repository.transaction(c=>reserveGenerateGoogle(c,p,job)),1);assert.equal(await global(),12);
   await assert.rejects(()=>repository.transaction(c=>reserveGenerateGoogle(c,p,job)));
   await assert.rejects(()=>repository.transaction(c=>authorizeGenerateReadback(c,p,job,{...first,finishReason:'MAX_TOKENS'},200)));
   await assert.rejects(()=>pool.query("UPDATE wanderful_owner_budget_v1.generate_content_verification SET readback_authorized=true,first_finish_reason='STOP',first_query_count=1,first_read_count=0,first_source_count=1"));
   await repository.transaction(c=>authorizeGenerateReadback(c,p,job,first,200));const charges=await Promise.allSettled(Array.from({length:5},()=>repository.transaction(c=>reserveGenerateGoogle(c,p,job))));assert.equal(charges.filter(x=>x.status==='fulfilled').length,1);assert.equal(await global(),13);
   const result=failureResult();FIRST_COLUMNS.forEach((k,i)=>result[k]=summaryValues(first,200)[i]);await repository.transaction(c=>finishGenerateVerification(c,p,job,result));
   for(const q of ["UPDATE wanderful_owner_budget_v1.generate_content_verification SET google_used=0","UPDATE wanderful_owner_v1.windows SET cost=cost+1 WHERE scope='wanderful-live-wave-20261003:google'","UPDATE wanderful_owner_budget_v1.generate_content_verification SET result_failure='none'"])await assert.rejects(()=>pool.query(q));
   await assert.rejects(()=>repository.transaction(c=>claimGenerateVerification(c,p,job)));await assert.rejects(()=>repository.transaction(c=>reserveGenerateGoogle(c,p,job)));assert.equal(await global(),13);
  }));
  await t.test('uncharged increments and fake nullable success proofs cannot commit',()=>withCase(async({pool,repository,p,insert,global})=>{
   await insert();const job=randomUUID();await repository.transaction(c=>claimGenerateVerification(c,p,job));await assert.rejects(()=>pool.query('UPDATE wanderful_owner_budget_v1.generate_content_verification SET google_used=1'));await assert.rejects(()=>pool.query("UPDATE wanderful_owner_v1.windows SET cost=cost+1 WHERE scope='wanderful-live-wave-20261003:google'"));
   await repository.transaction(c=>reserveGenerateGoogle(c,p,job));const falseProof={...failureResult(),full_research_valid:true,result_failure:'none',validated_search_calls:null,validated_query_count:1,validated_read_count:1,validated_citation_count:1};await assert.rejects(()=>repository.transaction(c=>finishGenerateVerification(c,p,job,falseProof)));assert.equal(await global(),12);
  }));
  await t.test('expired/future windows and revoked operator record cannot make a paid reservation',()=>withCase(async({admin,repository,p,insert,global})=>{
   await assert.rejects(()=>admin.query("INSERT INTO wanderful_owner_budget_v1.generate_content_verification(approval_sha256,backend_tree,input_sha256,key_id,origin,expires_at) VALUES($1,$2,$3,$4,$5,clock_timestamp()-interval '1 second')",[p.approvalSHA256,p.backendTree,inputSHA256,keyId,origin]));
   p.expiresAt=Date.now()+100;await insert();await new Promise(r=>setTimeout(r,140));await assert.rejects(()=>repository.transaction(c=>claimGenerateVerification(c,p,randomUUID())));assert.equal(await global(),11);
  }));
  await t.test('claim cannot reuse the previous job and schema migration cannot be replayed',()=>withCase(async({admin,pool,repository,p,insert})=>{
   const setup=await readFile(new URL('../../docs/operations/research-generate-content-20261013/generateContentVerificationSetup.sql',import.meta.url),'utf8');const client=await admin.connect();try{await assert.rejects(()=>client.query(setup));await client.query('ROLLBACK');}finally{client.release();}
   await insert();await assert.rejects(()=>pool.query('UPDATE wanderful_owner_budget_v1.protocol_verification SET result_finished_at=NULL'));
   await assert.rejects(()=>repository.transaction(c=>claimGenerateVerification(c,{...p,keyId:'A'.repeat(43)},randomUUID())));
  }));
  function payload({read=true,queries=['Fixture query'],html='<div>Actual attribution</div>'}={}){
   const source='https://official.example.org/viewpoint';
   return {candidates:[{finishReason:'STOP',content:{role:'model',parts:[{text:'Documented fixture source.',thoughtSignature:'SYNTHETIC_OPAQUE_SIGNATURE'}]},groundingMetadata:{webSearchQueries:queries,groundingChunks:[{web:{uri:source,title:'Fixture'}}],groundingSupports:[{groundingChunkIndices:[0]}],...(html===undefined?{}:{searchEntryPoint:{renderedContent:html}})},...(read?{urlContextMetadata:{urlMetadata:[{retrievedUrl:source,urlRetrievalStatus:'URL_RETRIEVAL_STATUS_SUCCESS'}]}}:{})}],usageMetadata:{totalTokenCount:123}};
  }
  async function workerEnv(p){return {WANDERFUL_GENERATE_VERIFICATION:'approved_research_once',VERCEL_ENV:'production',OWNER_ACCESS_ENABLED:'false',OWNER_ACCESS_SUPPLEMENT_ENABLED:'false',OWNER_ACCESS_FOLLOWUP_ENABLED:'false',GOOGLE_MODEL:'gemini-3.8-flash',GOOGLE_API_KEY:'SYNTHETIC_PRIVATE_KEY',WANDERFUL_GENERATE_APPROVAL_SHA256:p.approvalSHA256,WANDERFUL_GENERATE_BACKEND_TREE:p.backendTree,WANDERFUL_GENERATE_INPUT_SHA256:inputSHA256,WANDERFUL_GENERATE_EXPIRES_AT:new Date(p.expiresAt).toISOString(),OWNER_ACCESS_KEY_ID:keyId,OWNER_ACCESS_ORIGIN:origin,OWNER_ACCESS_DATABASE_URL:'postgresql://wanderful_owner_runtime.mbvzwsrtqcrwhvykugcd:synthetic-password@aws-0-eu-central-1.pooler.supabase.com:5432/postgres?sslmode=verify-full&sslrootcert=/tmp/wanderful-app-attest-ca.pem',APP_ATTEST_DATABASE_CA_PEM:await readFile(new URL('./fixtures/supabase-public-ca-20261005.pem',import.meta.url),'utf8'),APP_ATTEST_DATABASE_CA_SHA256:'807025ad50d4ed219d2c9c7d299c004f824eb00cf7f65afef607d07b72e6cafa'};}
  await t.test('single direct verified response succeeds with null call count and private evidence hashes',()=>withCase(async({p,insert,global,runtimeURL})=>{
   await insert();class LocalPool{constructor(){return new pg.Pool({connectionString:runtimeURL,max:2});}}const env=await workerEnv(p);let calls=0;
   const result=await runReviewedGenerateContentVerification({env,Pool:LocalPool,fetchImpl:async(url,init)=>{calls++;assert.equal(url.href,'https://generativelanguage.googleapis.com/v1beta/models/gemini-3.8-flash:generateContent');assert.equal(init.redirect,'error');assert.equal(await global(),12);return Response.json(payload());}});
   assert.equal(calls,1);assert.equal(result.full_research_valid,true);assert.equal(result.validated_search_calls,null);assert.equal(result.validated_query_count,1);assert.equal(result.validated_read_count,1);assert.equal(result.attribution_count,1);assert.match(result.evidence_sha256,/^[a-f0-9]{64}$/);assert.match(result.attribution_sha256,/^[a-f0-9]{64}$/);assert.ok(!JSON.stringify(result).includes('official.example'));assert.ok(!JSON.stringify(result).includes('SYNTHETIC'));
   await assert.rejects(()=>runReviewedGenerateContentVerification({env,Pool:LocalPool,fetchImpl:()=>assert.fail('replay')}));assert.equal(await global(),12);
  }));
  await t.test('separately charged readback preserves opaque content and initial attribution with empty queries',()=>withCase(async({p,insert,global,runtimeURL})=>{
   await insert();class LocalPool{constructor(){return new pg.Pool({connectionString:runtimeURL,max:2});}}const firstPayload=payload({read:false});let calls=0;
   const result=await runReviewedGenerateContentVerification({env:await workerEnv(p),Pool:LocalPool,fetchImpl:async(_,init)=>{calls++;assert.equal(await global(),11+calls);if(calls===1)return Response.json(firstPayload);const body=JSON.parse(init.body);assert.deepEqual(body.contents[1],firstPayload.candidates[0].content);assert.deepEqual(body.tools,[{urlContext:{}}]);const last=payload({queries:[]});delete last.candidates[0].groundingMetadata.searchEntryPoint;return Response.json(last);}});
   assert.equal(calls,2);assert.equal(result.readbackAuthorized,true);assert.equal(result.full_research_valid,true);assert.equal(result.first_finish_reason,'STOP');assert.equal(result.last_finish_reason,'STOP');assert.equal(result.last_query_count,0);assert.equal(result.validated_query_count,1);assert.equal(result.attribution_count,1);assert.equal(result.validated_search_calls,null);assert.equal(await global(),13);
  }));
  await t.test('initial non-STOP, malformed metadata, HTTP, function calls and >3 sources consume one attempt only',async()=>{
   for(const scenario of ['nonstop','missing','function','queries','http','oversized','manySources'])await withCase(async({p,insert,global,runtimeURL})=>{
    await insert();class LocalPool{constructor(){return new pg.Pool({connectionString:runtimeURL,max:2});}}let calls=0;
    const result=await runReviewedGenerateContentVerification({env:await workerEnv(p),Pool:LocalPool,fetchImpl:async()=>{calls++;const f=payload({read:false}),c=f.candidates[0];if(scenario==='http')return new Response('SYNTHETIC_PRIVATE',{status:400});if(scenario==='oversized')return Response.json({private:'X'.repeat(262145)});if(scenario==='nonstop')c.finishReason='MAX_TOKENS';if(scenario==='missing')delete c.finishReason;if(scenario==='function')c.content.parts=[{functionCall:{name:'SYNTHETIC_PRIVATE',args:{private:'SYNTHETIC_PRIVATE'}}}];if(scenario==='queries')c.groundingMetadata.webSearchQueries=[];if(scenario==='manySources'){c.groundingMetadata.groundingChunks=Array.from({length:4},(_,i)=>({web:{uri:'https://example.org/'+i}}));delete c.groundingMetadata.groundingSupports;}return Response.json(f);}});
    assert.equal(calls,1);assert.equal(result.full_research_valid,false);assert.equal(result.readbackAuthorized,false);assert.equal(result.validated_search_calls,null);assert.equal(result.evidence_sha256,null);assert.ok(!JSON.stringify(result).includes('SYNTHETIC_PRIVATE'));assert.equal(await global(),12);
   });
  });
  await t.test('final missing citations, changed source and non-STOP fail after two charges without rescued evidence',async()=>{
   for(const scenario of ['citations','different','finish','http','network'])await withCase(async({p,insert,global,runtimeURL})=>{
    await insert();class LocalPool{constructor(){return new pg.Pool({connectionString:runtimeURL,max:2});}}let calls=0;
    const result=await runReviewedGenerateContentVerification({env:await workerEnv(p),Pool:LocalPool,fetchImpl:async()=>{calls++;if(calls===1)return Response.json(payload({read:false}));if(scenario==='http')return new Response('SYNTHETIC_PRIVATE',{status:400});if(scenario==='network')throw Error('SYNTHETIC_PRIVATE');const f=payload({queries:[]});if(scenario==='citations')delete f.candidates[0].groundingMetadata.groundingChunks;if(scenario==='different')f.candidates[0].urlContextMetadata.urlMetadata[0].retrievedUrl='https://example.org/other';if(scenario==='finish')f.candidates[0].finishReason='MAX_TOKENS';return Response.json(f);}});
    assert.equal(calls,2);assert.equal(result.full_research_valid,false);assert.equal(result.readbackAuthorized,true);assert.equal(result.evidence_sha256,null);if(['http','network'].includes(scenario)){assert.equal(result.last_finish_reason,null);assert.equal(result.last_http_status,scenario==='http'?400:null);}assert.equal(await global(),13);
   });
  });
 }finally{await runtime?.end();await op?.end();await control.end();}
});
