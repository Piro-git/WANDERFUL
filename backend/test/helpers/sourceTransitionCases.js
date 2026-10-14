// Reuses the existing disposable historical ledger fixture. All network IO is synthetic.
import assert from 'node:assert/strict';
import {readFile} from 'node:fs/promises';
import {createHash,randomUUID} from 'node:crypto';
import {claimSourceTransition,reserveSourceTransition,finishSourceTransition,reconcileSourceTransition,sourceTransitionActivationSQL} from '../../src/ownerAccess/sourceTransitionBudget.js';
import {finishRouteAcceptance,reserveRouteAcceptanceProvider} from '../../src/ownerAccess/routeAcceptanceBudget.js';
import {diagnoseSourceReadTransition,SOURCE_READ_DIAGNOSTIC_INPUT_SHA256 as inputSHA256} from '../../scripts/sourceReadTransitionDiagnostic.js';
const table='wanderful_owner_budget_v1.route_acceptance';
const rows=async c=>(await c.query(`SELECT to_jsonb(a) AS a FROM ${table} a WHERE phase<>'source_transition' ORDER BY phase`)).rows;
const md5=s=>createHash('md5').update(s).digest('hex');
const request=attempt=>({provider:'google',stage:attempt===1?'search':'read',attempt,inputSHA256});
const verified={state:'verified',dispatchedGoogle:2,dispatchedGraphHopper:0,reservationCalls:2,verification:{searchAndReadEnvelope:true}};
export async function prepareSourceTransitionCase(f,grant){
  const {admin,insert,claim,reserve,finish,repository}=f;
  await insert();const oldJob=await claim();for(let n=0;n<3;n++)await reserve(oldJob);await reserve(oldJob,'graphhopper');
  const parentSHA=await finish(oldJob,{state:'failed',diagnostic:'synthetic_source_rejection'},false);
  const oldRows=await rows(admin),digest=(await admin.query(`SELECT md5(jsonb_agg(to_jsonb(a) ORDER BY phase)::text) AS hash FROM ${table} a`)).rows[0].hash;
  const src=(await admin.query("SELECT prosrc FROM pg_proc WHERE oid='wanderful_owner_budget_v1.guard_route_acceptance_write()'::regprocedure")).rows[0].prosrc;
  const sql=await readFile(new URL('../../../docs/operations/source-transition-20261014/sourceTransitionSetup.sql',import.meta.url),'utf8');
  await assert.rejects(()=>admin.query(sql));await admin.query('ROLLBACK');
  const branch=sql.split('$branch$')[1].replaceAll('1b38caa4b258edc088a9fc7e31d749bb2fe74badb699c930dbd7759ad91ff09f',parentSHA);
  const changed=src.replace(" IF TG_OP='INSERT' THEN\n"," IF TG_OP='INSERT' THEN\n"+branch).replace("'intent_contract','route_correction') AND OLD.job_id IS NULL","'intent_contract','route_correction','source_transition') AND OLD.job_id IS NULL");
  assert.notEqual(changed,src);
  // Only fixture hashes/time differ. The production SQL must first reject this fixture.
  const setup=sql.replaceAll('e95d3615f6fb339bff8e5ca99507e21e',md5(src)).replaceAll('6243e07164100a708a3594b46fc771a0',digest).replaceAll('1b38caa4b258edc088a9fc7e31d749bb2fe74badb699c930dbd7759ad91ff09f',parentSHA).replaceAll('ccb263b21cd87cd1ee8fba915a72377c',md5(changed)).replaceAll('2026-10-14T14:07:20.536Z',new Date(grant).toISOString());
  await assert.rejects(()=>admin.query(setup.replace(digest,'0'.repeat(32))));await admin.query('ROLLBACK');
  await admin.query(setup);assert.deepEqual(await rows(admin),oldRows);
  assert.equal((await admin.query("SELECT md5(prosrc) AS hash FROM pg_proc WHERE oid='wanderful_owner_budget_v1.guard_totals()'::regprocedure")).rows[0].hash,'a333b477c4ae61a1ddd26667f6878e39');
  const p={...f.p,approvalSHA256:'ab'.repeat(32),backendTree:'cd'.repeat(20),inputSHA256};
  const activate=async()=>{await admin.query(sourceTransitionActivationSQL(p));p.expiresAt=Number((await admin.query(`SELECT extract(epoch FROM expires_at)*1000 AS ms FROM ${table} WHERE phase='source_transition'`)).rows[0].ms);};
  const claimNew=async()=>{const job=randomUUID();await repository.transaction(c=>claimSourceTransition(c,p,job));return job;};
  const reserveNew=(job,n)=>repository.transaction(c=>reserveSourceTransition(c,p,job,request(n)));
  const finishNew=(job,d)=>repository.transaction(c=>finishSourceTransition(c,p,job,d));
  return {...f,p,oldRows,setup,activate,claimNew,reserveNew,finishNew};
 }
export async function runSourceTransitionCases(t,withCase,grant){
 const one=(name,fn)=>t.test('source transition: '+name,()=>withCase(async f=>{const a=await prepareSourceTransitionCase(f,grant);await fn(a);assert.deepEqual(await rows(a.admin),a.oldRows);}));
 await one('one activation, exact identity, no migration replay or renewed grant',async({admin,p,activate,setup})=>{
  for(const patch of [{inputSHA256:'0'.repeat(64)},{backendTree:'c'.repeat(40)},{approvalSHA256:'a'.repeat(64)},{keyId:'X'.repeat(43)}]){await assert.rejects(async()=>admin.query(sourceTransitionActivationSQL({...p,...patch})));await admin.query('ROLLBACK');}
  for(const sql of [sourceTransitionActivationSQL(p).replace('grant_expires_at,clock_timestamp()',"grant_expires_at+interval '1 hour',clock_timestamp()"),sourceTransitionActivationSQL(p).replace("interval '9 minutes'","interval '10 minutes'"),sourceTransitionActivationSQL(p).replace("interval '9 minutes'","interval '149 seconds'")]){await assert.rejects(()=>admin.query(sql));await admin.query('ROLLBACK');}
  await activate();await assert.rejects(activate);await admin.query('ROLLBACK');await assert.rejects(()=>admin.query(setup));await admin.query('ROLLBACK');
 });
 await one('one concurrent claim; source, input, expiry and approval bound',async({repository,p,activate,claimNew})=>{
  await activate();for(const patch of [{inputSHA256:'0'.repeat(64)},{backendTree:'0'.repeat(40)},{approvalSHA256:'0'.repeat(64)},{expiresAt:p.expiresAt+1}])await assert.rejects(()=>repository.transaction(c=>claimSourceTransition(c,{...p,...patch},randomUUID())));
  assert.equal((await Promise.allSettled(Array.from({length:4},claimNew))).filter(x=>x.status==='fulfilled').length,1);
 });
 await one('two Google only; order, rollback and final-slot races',async({admin,repository,p,activate,claimNew,reserveNew})=>{
  await activate();const job=await claimNew();await assert.rejects(()=>reserveNew(job,2));
  await assert.rejects(()=>repository.transaction(async c=>{await reserveSourceTransition(c,p,job,request(1));throw Error('rollback');}));
  assert.deepEqual(await repository.transaction(c=>reconcileSourceTransition(c,p,job)),{google:0,graphhopper:0});
  await reserveNew(job,1);assert.equal((await Promise.allSettled(Array.from({length:4},()=>reserveNew(job,2)))).filter(x=>x.status==='fulfilled').length,1);
  await assert.rejects(()=>reserveNew(job,3));await assert.rejects(()=>repository.transaction(c=>reserveRouteAcceptanceProvider(c,p,'source_transition','google',{jobId:job})));
  await assert.rejects(()=>repository.transaction(c=>reserveRouteAcceptanceProvider(c,p,'source_transition','graphhopper',{jobId:job})));
  assert.deepEqual((await admin.query(`SELECT sum(google_used)::int AS g,sum(graphhopper_used)::int AS h FROM ${table}`)).rows[0],{g:57,h:19});
 });
 await one('verified diagnostic persists FAIL for routes and cannot open phone',async({admin,pool,repository,p,activate,claimNew,reserveNew,finishNew,phone})=>{
  await activate();const job=await claimNew();await reserveNew(job,1);await reserveNew(job,2);
  await assert.rejects(()=>repository.transaction(c=>finishRouteAcceptance(c,p,'source_transition',job,{state:'routed'},true)));
  await assert.rejects(()=>pool.query(`UPDATE ${table} SET acceptance_pass=true WHERE phase='source_transition'`));
  const saved=await finishNew(job,verified);assert.deepEqual(saved.usage,{google:2,graphhopper:0});
  const row=(await admin.query(`SELECT * FROM ${table} WHERE phase='source_transition'`)).rows[0];assert.equal(row.acceptance_pass,false);assert.equal(JSON.parse(row.result_payload).routeAcceptance,false);assert.equal(row.result_sha256,saved.resultSHA256);
  await assert.rejects(()=>finishNew(job,verified));await assert.rejects(()=>reserveNew(job,2));await assert.rejects(phone);await admin.query('ROLLBACK');
 });
 await one('claim and first call require 150 seconds; expiry and revocation stop dispatch',async({admin,repository,p,activate,claimNew,reserveNew})=>{
  await activate();const expiry=p.expiresAt;
  async function time(ms){await admin.query(`ALTER TABLE ${table} DISABLE TRIGGER route_acceptance_write`);await admin.query(`UPDATE ${table} SET expires_at=to_timestamp($1/1000.0) WHERE phase='source_transition'`,[ms]);await admin.query(`ALTER TABLE ${table} ENABLE TRIGGER route_acceptance_write`);p.expiresAt=ms;}
  await time(Date.now()+149000);await assert.rejects(claimNew);await time(expiry);const job=await claimNew();await time(Date.now()+149000);await assert.rejects(()=>reserveNew(job,1));
  await time(Date.now()-10);await assert.rejects(()=>reserveNew(job,1));await time(expiry);
  await admin.query(`UPDATE ${table} SET revoked_at=clock_timestamp() WHERE phase='source_transition'`);await assert.rejects(()=>reserveNew(job,1));await assert.rejects(()=>repository.transaction(c=>reconcileSourceTransition(c,p,job)));
 });
 for(const scenario of ['verified','read400','search400','unknown_commit','unknown_rollback','cancel_after_reserve'])await one('composed production harness '+scenario,async({admin,repository,p,activate,claimNew,finishNew})=>{
  await activate();const job=await claimNew(),controller=new AbortController();let calls=0;
  const uri='https://vertexaisearch.cloud.google.com/grounding-api-redirect/SYNTHETIC_PRIVATE';
  const payload=read=>({candidates:[{finishReason:'STOP',content:{role:'model',parts:[{text:'SYNTHETIC_PRIVATE'}]},groundingMetadata:{...(!read?{webSearchQueries:['SYNTHETIC_PRIVATE']}:{}),groundingChunks:[{web:{uri,title:'SYNTHETIC_PRIVATE'}}],groundingSupports:[{groundingChunkIndices:[0]}]},...(read?{urlContextMetadata:{urlMetadata:[{retrievedUrl:uri,urlRetrievalStatus:'URL_RETRIEVAL_STATUS_SUCCESS'}]}}:{})}]});
  const diagnostic=await diagnoseSourceReadTransition({apiKey:'SYNTHETIC_KEY',signal:controller.signal,reserveAttempt:async r=>{
   if(scenario==='unknown_rollback'){await repository.transaction(async c=>{await reserveSourceTransition(c,p,job,r);throw Error('synthetic rollback');});}
   await repository.transaction(c=>reserveSourceTransition(c,p,job,r));
   if(scenario==='unknown_commit')throw Error('synthetic lost commit response');if(scenario==='cancel_after_reserve')controller.abort();return true;
  },fetchImpl:async()=>{calls++;if(scenario==='search400'||scenario==='read400'&&calls===2)return Response.json({error:{status:'INVALID_ARGUMENT',message:'Request contains an invalid argument.'}},{status:400});return Response.json(payload(calls===2));}});
  const unknown=scenario.startsWith('unknown')||scenario==='cancel_after_reserve';assert.equal(calls,unknown?0:scenario==='search400'?1:2);assert.equal(diagnostic.state,scenario==='verified'?'verified':'failed');
  const before=(await admin.query(`SELECT to_jsonb(a) AS a FROM ${table} a WHERE phase='source_transition'`)).rows;
  const usage=await repository.transaction(c=>reconcileSourceTransition(c,p,job));assert.deepEqual((await admin.query(`SELECT to_jsonb(a) AS a FROM ${table} a WHERE phase='source_transition'`)).rows,before);
  assert.equal(usage.google,scenario==='unknown_rollback'?0:unknown||scenario==='search400'?1:2);assert.equal(usage.graphhopper,0);
  const saved=await finishNew(job,diagnostic);assert.deepEqual(saved.usage,usage);
  const row=(await admin.query(`SELECT result_payload,acceptance_pass FROM ${table} WHERE phase='source_transition'`)).rows[0];assert.equal(row.acceptance_pass,false);assert.ok(!row.result_payload.includes('SYNTHETIC'));assert.ok(!row.result_payload.includes('https://'));
  await assert.rejects(claimNew);
 });
}
