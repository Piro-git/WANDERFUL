import assert from 'node:assert/strict';
import {readFile} from 'node:fs/promises';
import {createHash,randomUUID} from 'node:crypto';
import {prepareWaypointAuditCase} from './waypointAuditCases.js';
import {modelContextActivationSQL} from '../../src/ownerAccess/modelContextActivation.js';
import {claimRouteAcceptance,reserveRouteAcceptanceProvider,finishRouteAcceptance} from '../../src/ownerAccess/routeAcceptanceBudget.js';
const table='wanderful_owner_budget_v1.route_acceptance',phase='model_context';
const md5=s=>createHash('md5').update(s).digest('hex');
const rows=async c=>(await c.query(`SELECT to_jsonb(a) AS a FROM ${table} a WHERE phase<>'model_context' ORDER BY phase`)).rows;
export async function prepareModelContextCase(f,grant){
 const previous=await prepareWaypointAuditCase(f,grant);await previous.insert();const priorJob=await previous.claim();
 for(let i=0;i<7;i++)await previous.reserve(priorJob);for(let i=0;i<3;i++)await previous.reserve(priorJob,'graphhopper');
 const priorSHA=await previous.finish(priorJob,{state:'failed',diagnostics:[{diagnosticRouteReason:'excessive_backtracking',diagnosticRevisionBlockedBy:'routes_exhausted'}]},false);
 const {admin,repository}=f,oldRows=await rows(admin),fixed=new Date(grant+18000000).toISOString(),previousFixed=new Date(grant+12600000).toISOString(),olderFixed=new Date(grant+3600000).toISOString();
 const digests=(await admin.query(`SELECT (SELECT md5(jsonb_agg(to_jsonb(a) ORDER BY phase)::text) FROM ${table} a WHERE phase<>'waypoint_audit') AS sixteen,(SELECT md5(to_jsonb(a)::text) FROM ${table} a WHERE phase='waypoint_audit') AS last`)).rows[0];
 const src=(await admin.query("SELECT prosrc FROM pg_proc WHERE oid='wanderful_owner_budget_v1.guard_route_acceptance_write()'::regprocedure")).rows[0].prosrc;
 const sql=await readFile(new URL('../../../docs/operations/model-context-20261014/modelContextSetup.sql',import.meta.url),'utf8');
 await assert.rejects(()=>admin.query(sql));await admin.query('ROLLBACK');
 const branch=sql.split('$branch$')[1].replaceAll('9f2a56cdfee0fa6d4cb3c1e9631b3167726da3bdda3c5b1abe6efaa9f21bf70f',priorSHA).replaceAll('2026-10-14T20:00:00.000Z',fixed);
 const changed=src.replace(" IF TG_OP='INSERT' THEN\n"," IF TG_OP='INSERT' THEN\n"+branch).replace("'full_route','loop_feedback','waypoint_audit') AND OLD.job_id IS NULL","'full_route','loop_feedback','waypoint_audit','model_context') AND OLD.job_id IS NULL");
 const setup=sql.replaceAll('6299fbf37858b878d6527fcbe9f54cfa',md5(src)).replaceAll('ed9dffaad11aebaf5cc5b7a895ad4c1f',digests.sixteen).replaceAll('aea5760d539b85be0c4a81c083510e03',digests.last).replaceAll('9f2a56cdfee0fa6d4cb3c1e9631b3167726da3bdda3c5b1abe6efaa9f21bf70f',priorSHA).replaceAll('2026-10-14T14:07:20.536Z',new Date(grant).toISOString()).replaceAll('2026-10-14T16:00:00.000Z',olderFixed).replaceAll('2026-10-14T18:30:00.000Z',previousFixed).replaceAll('2026-10-14T20:00:00.000Z',fixed).replaceAll('d1ab62e6c56c400d9d07603363c15a31',md5(changed));
 for(const hash of [digests.sixteen,digests.last]){await assert.rejects(()=>admin.query(setup.replace(hash,'0'.repeat(32))));await admin.query('ROLLBACK');}
 await admin.query(setup);assert.deepEqual(await rows(admin),oldRows);
 const p={...f.p,approvalSHA256:'f3'.repeat(32),backendTree:'f3'.repeat(20)};
 const activation=pp=>modelContextActivationSQL(pp).replaceAll('2026-10-14T20:00:00.000Z',fixed);
 const insert=async()=>{await admin.query(activation(p));p.expiresAt=Number((await admin.query(`SELECT extract(epoch FROM expires_at)*1000 AS ms FROM ${table} WHERE phase='model_context'`)).rows[0].ms);};
 const claim=async()=>{const j=randomUUID();await repository.transaction(c=>claimRouteAcceptance(c,p,j,{phase}));return j;};
 const reserve=(job,provider='google')=>repository.transaction(c=>reserveRouteAcceptanceProvider(c,p,phase,provider,{jobId:job}));
 const finish=(job,result,pass)=>repository.transaction(c=>finishRouteAcceptance(c,p,phase,job,result,pass));
 return {...f,p,insert,claim,reserve,finish,activation,setup,checkOldRows:async()=>assert.deepEqual(await rows(admin),oldRows)};
}

export async function runModelContextCases(t,withCase,grant){
 const one=(name,fn)=>t.test('model context: '+name,()=>withCase(async f=>{const a=await prepareModelContextCase(f,grant);await fn(a);await a.checkOldRows();}));
 await one('separate replacement grant, no source/approval reuse or inherited-grant renewal',async({admin,p,activation,insert,setup})=>{
  for(const patch of [{backendTree:'f2'.repeat(20)},{approvalSHA256:'f2'.repeat(32)},{backendTree:'ef'.repeat(20)},{approvalSHA256:'ef'.repeat(32)},{backendTree:'c'.repeat(40)},{backendTree:'cd'.repeat(20)},{approvalSHA256:'ab'.repeat(32)},{keyId:'X'.repeat(43)}]){await assert.rejects(()=>admin.query(activation({...p,...patch})));await admin.query('ROLLBACK');}
  for(const sql of [activation(p).replaceAll(new Date(grant+18000000).toISOString(),new Date(grant+3600000).toISOString()),activation(p).replaceAll(new Date(grant+18000000).toISOString(),new Date(grant+18000001).toISOString()),activation(p).replace("interval '9 minutes'","interval '269 seconds'"),activation(p).replace("interval '9 minutes'","interval '10 minutes'")]){await assert.rejects(()=>admin.query(sql));await admin.query('ROLLBACK');}
  await insert();await assert.rejects(insert);await admin.query('ROLLBACK');await assert.rejects(()=>admin.query(setup));await admin.query('ROLLBACK');
  assert.equal((await admin.query(`SELECT grant_expires_at=(SELECT grant_expires_at+interval '90 minutes' FROM ${table} WHERE phase='waypoint_audit') AS fresh FROM ${table} WHERE phase='model_context'`)).rows[0].fresh,true);
 });
 await one('exact source, input, expiry, key and concurrent one-shot claim',async({p,repository,insert,claim})=>{
  await insert();for(const patch of [{backendTree:'0'.repeat(40)},{approvalSHA256:'0'.repeat(64)},{keyId:'X'.repeat(43)},{inputSHA256:'0'.repeat(64)},{expiresAt:p.expiresAt+1}])await assert.rejects(()=>repository.transaction(c=>claimRouteAcceptance(c,{...p,...patch},randomUUID(),{phase})));
  assert.equal((await Promise.allSettled(Array.from({length:4},claim))).filter(x=>x.status==='fulfilled').length,1);
 });
 await one('12/3 caps, rollback, races and cumulative88/31 preserve phone slots',async({admin,p,repository,insert,claim,reserve,global})=>{
  await insert();const job=await claim();await assert.rejects(()=>repository.transaction(async c=>{await reserveRouteAcceptanceProvider(c,p,phase,'google',{jobId:job});throw Error('rollback');}));
  for(let n=0;n<11;n++)await reserve(job);for(let n=0;n<2;n++)await reserve(job,'graphhopper');
  const v=await Promise.allSettled([...Array.from({length:3},()=>reserve(job)),...Array.from({length:3},()=>reserve(job,'graphhopper'))]);assert.equal(v.filter(x=>x.status==='fulfilled').length,2);
  assert.deepEqual((await admin.query(`SELECT sum(google_used)::int AS g,sum(graphhopper_used)::int AS h FROM ${table}`)).rows[0],{g:88,h:31});assert.equal(await global(),16);
 });
 await one('fake PASS fails; complete evidence persists once but phone remains blocked',async({admin,insert,claim,reserve,finish,proof,phone})=>{
  await insert();const job=await claim();for(let n=0;n<6;n++)await reserve(job);await reserve(job,'graphhopper');
  await assert.rejects(()=>finish(job,{state:'verified'},true));await assert.rejects(()=>finish(job,{state:'routed',acceptance:{sourceAndGeometryValidated:true}},true));
  await finish(job,proof,true);await assert.rejects(()=>finish(job,proof,true));await assert.rejects(()=>reserve(job));await assert.rejects(phone);await admin.query('ROLLBACK');
 });
 await one('insufficient start reserve and expiry stop without calls or renewal',async({admin,p,insert,claim,reserve})=>{
  await insert();const original=p.expiresAt;
  const time=async ms=>{await admin.query(`ALTER TABLE ${table} DISABLE TRIGGER route_acceptance_write`);await admin.query(`UPDATE ${table} SET expires_at=to_timestamp($1/1000.0) WHERE phase='model_context'`,[ms]);await admin.query(`ALTER TABLE ${table} ENABLE TRIGGER route_acceptance_write`);p.expiresAt=ms;};
  await time(Date.now()+269000);await assert.rejects(claim);await time(original);const job=await claim();await time(Date.now()+269000);await assert.rejects(()=>reserve(job));await time(Date.now()-1);await assert.rejects(()=>reserve(job));
  await assert.rejects(()=>admin.query(`UPDATE ${table} SET expires_at=clock_timestamp()+interval '9 minutes' WHERE phase='model_context'`));
 });
 await one('revoked predecessor stops reservations without modifying history',async({admin,insert,claim,reserve})=>{
  await insert();const job=await claim();await admin.query(`UPDATE ${table} SET revoked_at=clock_timestamp() WHERE phase='waypoint_audit'`);await assert.rejects(()=>reserve(job));
  await admin.query(`ALTER TABLE ${table} DISABLE TRIGGER route_acceptance_write`);await admin.query(`UPDATE ${table} SET revoked_at=NULL WHERE phase='waypoint_audit'`);await admin.query(`ALTER TABLE ${table} ENABLE TRIGGER route_acceptance_write`);
 });
 await one('revoked new phase cannot dispatch or finish',async({admin,insert,claim,reserve,finish})=>{
  await insert();const job=await claim();await admin.query(`UPDATE ${table} SET revoked_at=clock_timestamp() WHERE phase='model_context'`);await assert.rejects(()=>reserve(job));await assert.rejects(()=>finish(job,{state:'failed'},false));
 });
}
