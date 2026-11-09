import assert from 'node:assert/strict';
import {readFile} from 'node:fs/promises';
import {createHash,randomUUID} from 'node:crypto';
import {prepareSourceTransitionCase} from './sourceTransitionCases.js';
import {fullRouteActivationSQL} from '../../src/ownerAccess/fullRouteActivation.js';
import {ROUTE_ACCEPTANCE_INPUT_SHA256} from '../../src/ownerAccess/routeAcceptanceRequest.js';
import {claimRouteAcceptance,reserveRouteAcceptanceProvider,finishRouteAcceptance} from '../../src/ownerAccess/routeAcceptanceBudget.js';
const table='wanderful_owner_budget_v1.route_acceptance',phase='full_route';
const rows=async c=>(await c.query(`SELECT to_jsonb(a) AS a FROM ${table} a WHERE phase<>'full_route' ORDER BY phase`)).rows;
const md5=s=>createHash('md5').update(s).digest('hex');
export async function prepareFullRouteCase(f,grant){
 const d=await prepareSourceTransitionCase(f,grant);await d.activate();const j=await d.claimNew();await d.reserveNew(j,1);await d.reserveNew(j,2);
 const prior=await d.finishNew(j,{state:'verified',dispatchedGoogle:2,dispatchedGraphHopper:0,reservationCalls:2,verification:{searchAndReadEnvelope:true}});
 const {admin,repository}=f;const oldRows=await rows(admin),digest=(await admin.query(`SELECT md5(jsonb_agg(to_jsonb(a) ORDER BY phase)::text) AS hash FROM ${table} a`)).rows[0].hash;
 const src=(await admin.query("SELECT prosrc FROM pg_proc WHERE oid='wanderful_owner_budget_v1.guard_route_acceptance_write()'::regprocedure")).rows[0].prosrc;
 const sql=await readFile(new URL('../../../docs/operations/full-route-20261014/fullRouteSetup.sql',import.meta.url),'utf8');
 await assert.rejects(()=>admin.query(sql));await admin.query('ROLLBACK');
 const newGrant=new Date(grant+3600000).toISOString();
 const branch=sql.split('$branch$')[1].replaceAll('21d0687b3dc4e701f2e06f6fdcb8b63b56fa2ac030a9acef8437820de8133fb3',prior.resultSHA256).replaceAll('2026-10-14T16:00:00.000Z',newGrant);
 const changed=src.replace(" IF TG_OP='INSERT' THEN\n"," IF TG_OP='INSERT' THEN\n"+branch).replace("'route_correction','source_transition') AND OLD.job_id IS NULL","'route_correction','source_transition','full_route') AND OLD.job_id IS NULL");
 const setup=sql.replaceAll('ccb263b21cd87cd1ee8fba915a72377c',md5(src)).replaceAll('bb258a74c1ec715c3b5c94bc1ef62aea',digest).replaceAll('21d0687b3dc4e701f2e06f6fdcb8b63b56fa2ac030a9acef8437820de8133fb3',prior.resultSHA256).replaceAll('2026-10-14T14:07:20.536Z',new Date(grant).toISOString()).replaceAll('2026-10-14T16:00:00.000Z',newGrant).replaceAll('9fc570e29d5b589feb94ae05157a914d',md5(changed));
 await assert.rejects(()=>admin.query(setup.replace(digest,'0'.repeat(32))));await admin.query('ROLLBACK');await admin.query(setup);assert.deepEqual(await rows(admin),oldRows);
 const p={...f.p,approvalSHA256:'ef'.repeat(32),backendTree:'ef'.repeat(20),inputSHA256:ROUTE_ACCEPTANCE_INPUT_SHA256};
 const activation=pp=>fullRouteActivationSQL(pp).replaceAll('2026-10-14T16:00:00.000Z',newGrant);
 const insert=async()=>{await admin.query(activation(p));p.expiresAt=Number((await admin.query(`SELECT extract(epoch FROM expires_at)*1000 AS ms FROM ${table} WHERE phase='full_route'`)).rows[0].ms);};
 const claim=async()=>{const job=randomUUID();await repository.transaction(c=>claimRouteAcceptance(c,p,job,{phase}));return job;};
 const reserve=(job,provider='google')=>repository.transaction(c=>reserveRouteAcceptanceProvider(c,p,phase,provider,{jobId:job}));
 const finish=(job,result,pass)=>repository.transaction(c=>finishRouteAcceptance(c,p,phase,job,result,pass));
 const checkOldRows=async()=>assert.deepEqual(await rows(admin),oldRows);
 return {...f,p,insert,claim,reserve,finish,activation,setup,checkOldRows};
}
export async function runFullRouteCases(t,withCase,grant){
 const one=(name,fn)=>t.test('full route: '+name,()=>withCase(async f=>{const a=await prepareFullRouteCase(f,grant);await fn(a);await a.checkOldRows();}));
 await one('separate fixed grant, no source/approval reuse or inherited-grant renewal',async({admin,p,activation,insert,setup})=>{
  for(const patch of [{backendTree:'c'.repeat(40)},{backendTree:'cd'.repeat(20)},{approvalSHA256:'ab'.repeat(32)},{keyId:'X'.repeat(43)}]){await assert.rejects(()=>admin.query(activation({...p,...patch})));await admin.query('ROLLBACK');}
  for(const sql of [activation(p).replaceAll(new Date(grant+3600000).toISOString(),new Date(grant+3600001).toISOString()),activation(p).replace("interval '9 minutes'","interval '269 seconds'"),activation(p).replace("interval '9 minutes'","interval '10 minutes'")]){await assert.rejects(()=>admin.query(sql));await admin.query('ROLLBACK');}
  await insert();await assert.rejects(insert);await admin.query('ROLLBACK');await assert.rejects(()=>admin.query(setup));await admin.query('ROLLBACK');
  assert.equal((await admin.query(`SELECT grant_expires_at>(SELECT grant_expires_at FROM ${table} WHERE phase='operator') AS fresh FROM ${table} WHERE phase='full_route'`)).rows[0].fresh,true);
 });
 await one('exact source, input, expiry, key and concurrent one-shot claim',async({p,repository,insert,claim})=>{
  await insert();for(const patch of [{backendTree:'0'.repeat(40)},{approvalSHA256:'0'.repeat(64)},{keyId:'X'.repeat(43)},{inputSHA256:'0'.repeat(64)},{expiresAt:p.expiresAt+1}])await assert.rejects(()=>repository.transaction(c=>claimRouteAcceptance(c,{...p,...patch},randomUUID(),{phase})));
  assert.equal((await Promise.allSettled(Array.from({length:4},claim))).filter(x=>x.status==='fulfilled').length,1);
 });
 await one('12/3 caps, rollback, races and cumulative69/22 preserve phone slots',async({admin,p,repository,insert,claim,reserve,global})=>{
  await insert();const job=await claim();await assert.rejects(()=>repository.transaction(async c=>{await reserveRouteAcceptanceProvider(c,p,phase,'google',{jobId:job});throw Error('rollback');}));
  for(let n=0;n<11;n++)await reserve(job);for(let n=0;n<2;n++)await reserve(job,'graphhopper');
  const v=await Promise.allSettled([...Array.from({length:3},()=>reserve(job)),...Array.from({length:3},()=>reserve(job,'graphhopper'))]);assert.equal(v.filter(x=>x.status==='fulfilled').length,2);
  assert.deepEqual((await admin.query(`SELECT sum(google_used)::int AS g,sum(graphhopper_used)::int AS h FROM ${table}`)).rows[0],{g:69,h:22});assert.equal(await global(),16);
 });
 await one('fake PASS fails; complete evidence persists once but phone remains blocked',async({admin,insert,claim,reserve,finish,proof,phone})=>{
  await insert();const job=await claim();for(let n=0;n<6;n++)await reserve(job);await reserve(job,'graphhopper');
  await assert.rejects(()=>finish(job,{state:'verified'},true));await assert.rejects(()=>finish(job,{state:'routed',acceptance:{sourceAndGeometryValidated:true}},true));
  await finish(job,proof,true);await assert.rejects(()=>finish(job,proof,true));await assert.rejects(()=>reserve(job));await assert.rejects(phone);await admin.query('ROLLBACK');
 });
 await one('insufficient start reserve and expiry stop without calls or renewal',async({admin,p,insert,claim,reserve})=>{
  await insert();const original=p.expiresAt;
  const time=async ms=>{await admin.query(`ALTER TABLE ${table} DISABLE TRIGGER route_acceptance_write`);await admin.query(`UPDATE ${table} SET expires_at=to_timestamp($1/1000.0) WHERE phase='full_route'`,[ms]);await admin.query(`ALTER TABLE ${table} ENABLE TRIGGER route_acceptance_write`);p.expiresAt=ms;};
  await time(Date.now()+269000);await assert.rejects(claim);await time(original);const job=await claim();await time(Date.now()+269000);await assert.rejects(()=>reserve(job));await time(Date.now()-1);await assert.rejects(()=>reserve(job));
  await assert.rejects(()=>admin.query(`UPDATE ${table} SET expires_at=clock_timestamp()+interval '9 minutes' WHERE phase='full_route'`));
 });
 await one('revoked new phase cannot dispatch or finish',async({admin,insert,claim,reserve,finish})=>{
  await insert();const job=await claim();await admin.query(`UPDATE ${table} SET revoked_at=clock_timestamp() WHERE phase='full_route'`);await assert.rejects(()=>reserve(job));await assert.rejects(()=>finish(job,{state:'failed'},false));
 });
}
