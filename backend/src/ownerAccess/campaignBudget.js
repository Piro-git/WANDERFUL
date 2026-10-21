import {randomUUID} from 'node:crypto';
import {assertCampaignBinding,digest} from './campaignManifest.js';
import {appAttestError} from '../appAttest/appAttestErrors.js';
import {assertCampaignPlanRequest,campaignIntentProjection} from './campaignRequestBinding.js';
const deny=()=>{throw appAttestError('route_session_exhausted');};
export async function campaignSecurity(c){
  const r=await c.query(`SELECT relrowsecurity,pg_get_userbyid(relowner)<>current_user AS operator_owned,
    has_table_privilege(oid,'SELECT') AS sel,has_table_privilege(oid,'INSERT,DELETE,TRUNCATE,TRIGGER,REFERENCES') AS unsafe
    FROM pg_class WHERE oid=to_regclass('wanderful_owner_campaign_v1.runs')`);
  if(!r.rows[0]?.relrowsecurity||!r.rows[0].operator_owned||!r.rows[0].sel||r.rows[0].unsafe)deny();
  const immutable=await c.query(`SELECT 1 FROM pg_attribute WHERE attrelid='wanderful_owner_campaign_v1.runs'::regclass AND attname=ANY($1::text[])
    AND has_column_privilege(current_user,attrelid,attnum,'UPDATE')`,[['campaign_id','stage','manifest','manifest_sha256','key_id','expires_at','approval_sha256','armed_at']]);
  const publicAccess=await c.query(`SELECT 1 FROM pg_roles WHERE rolname IN ('anon','authenticated','service_role') AND
    (has_schema_privilege(oid,'wanderful_owner_campaign_v1','USAGE,CREATE') OR has_table_privilege(oid,'wanderful_owner_campaign_v1.runs','SELECT,INSERT,UPDATE,DELETE,TRUNCATE'))`);
  const guards=await c.query(`SELECT tgname,tgtype FROM pg_trigger t JOIN pg_proc p ON p.oid=t.tgfoid WHERE tgrelid='wanderful_owner_campaign_v1.runs'::regclass
    AND NOT tgisinternal AND tgenabled='O' AND NOT p.prosecdef AND p.proconfig @> ARRAY['search_path=pg_catalog'] AND p.proowner=(SELECT relowner FROM pg_class WHERE oid=tgrelid)`);
  if(immutable.rowCount||publicAccess.rowCount||guards.rows.length!==2||guards.rows.some(g=>({campaign_write:31,campaign_no_truncate:34})[g.tgname]!==g.tgtype))deny();
}
async function rows(c,identity){
  await campaignSecurity(c);
  const r=await c.query(`SELECT *,extract(epoch FROM expires_at)*1000 AS expires_ms,
    extract(epoch FROM deadline_at)*1000 AS deadline_ms FROM wanderful_owner_campaign_v1.runs WHERE campaign_id=$1 ORDER BY stage FOR UPDATE`,[identity.campaignId]);
  if(r.rows.length!==2)deny();
  for(const row of r.rows){assertCampaignBinding(row.manifest,identity);if(row.manifest_sha256!==digest(row.manifest)||row.key_id!==identity.keyId||Number(row.expires_ms)!==identity.expiresAt)deny();}
  const baseline=(await c.query('SELECT count(*)::int AS rows,coalesce(sum(google_used),0)::int AS google,coalesce(sum(graphhopper_used),0)::int AS graphhopper FROM wanderful_owner_budget_v1.route_acceptance')).rows[0];
  if(baseline.rows!==r.rows[0].manifest.baseline.rows||baseline.google!==r.rows[0].manifest.baseline.google||baseline.graphhopper!==r.rows[0].manifest.baseline.graphhopper)deny();
  return r.rows;
}
const dbNow=async c=>Number((await c.query('SELECT extract(epoch FROM clock_timestamp())*1000 AS now_ms')).rows[0].now_ms);
function available(row,now){return row&&row.armed_at&&row.approval_sha256&&now<Number(row.expires_ms)&&(!row.deadline_ms||now<Number(row.deadline_ms))&&['pending','running'].includes(row.state);}
export async function campaignReady(c,identity){
  const all=await rows(c,identity),now=await dbNow(c),http=all.find(r=>r.stage==='http'),phone=all.find(r=>r.stage==='phone');
  const row=available(http,now)?http:http.state==='passed'&&available(phone,now)?phone:null;
  if(!row)deny();return {stage:row.stage,manifestSHA256:row.manifest_sha256,manifest:row.manifest};
}
export async function campaignActivationExpiry(c,{campaignId,keyId}){
  // This loader supplies only an epoch, never origin/key/source/auth settings.
  // Full immutable deployment/source binding is checked by campaignReady before
  // any request reaches the handler. Ambiguity, preparation or expiry is closed.
  await campaignSecurity(c);
  const r=await c.query('SELECT * FROM wanderful_owner_campaign_v1.runs WHERE campaign_id=$1 ORDER BY stage FOR UPDATE',[campaignId]);
  if(r.rows.length!==2||new Set(r.rows.map(x=>x.stage)).size!==2)deny();
  const now=await dbNow(c),http=r.rows.find(x=>x.stage==='http'),phone=r.rows.find(x=>x.stage==='phone');
  const active=x=>x?.armed_at&&x.approval_sha256&&['pending','running'].includes(x.state)&&now<new Date(x.expires_at).getTime();
  const selected=active(http)?http:http.state==='passed'&&active(phone)?phone:null;
  if(!selected)deny();
  for(const row of r.rows){
    if(row.key_id!==keyId||row.manifest_sha256!==digest(row.manifest)||row.manifest.campaignId!==campaignId||row.manifest.keyId!==keyId||
      row.manifest.expiresAt!==new Date(row.expires_at).toISOString()||row.manifest_sha256!==selected.manifest_sha256)deny();
  }
  const expiry=new Date(selected.expires_at).getTime(),armed=new Date(http.armed_at).getTime();
  if(!Number.isFinite(armed)||expiry<=now||expiry-armed>1_800_000||expiry<=armed||expiry-now>1_800_000)deny();
  return new Date(expiry).toISOString();
}
export async function admitCampaign(c,input,leaseId){
  const identity=input.planning.campaign,{stage}=await campaignReady(c,identity);
  const all=await rows(c,identity),row=all.find(r=>r.stage===stage),now=await dbNow(c);
  if(input.cost===3){
    if(row.manifest.input.intentSHA256!==input.planning.inputSHA256||row.intent_request_id||row.state!=='pending')deny();
    const claimed=await c.query(`UPDATE wanderful_owner_campaign_v1.runs SET state='running',intent_request_id=$3,intent_lease_id=$4,installation_id=$5,
      claimed_at=clock_timestamp(),deadline_at=LEAST(expires_at,clock_timestamp()+interval '180 seconds') WHERE campaign_id=$1 AND stage=$2 AND state='pending' AND intent_request_id IS NULL RETURNING campaign_id`,[identity.campaignId,stage,input.requestId,leaseId,input.installationId]);
    if(claimed.rowCount!==1)deny();
  }else{
    if(input.cost!==12||!row.intent_verified||row.plan_request_id||row.plan_sha256||row.installation_id!==input.installationId||row.state!=='running'||row.attempts.some(a=>a.outcome==='pending'))deny();
    let planSHA256;try{planSHA256=assertCampaignPlanRequest(input.planning.requestBody,row.manifest.input,row.intent_projection);}catch{deny();}
    if(planSHA256!==input.planning.inputSHA256)deny();
    const prior=all.filter(r=>r.stage!==stage&&r.finished_at).reduce((s,r)=>s+(new Date(r.finished_at)-new Date(r.claimed_at)),0);
    if(prior+now-new Date(row.claimed_at)>=row.manifest.limits.totalMs)deny();
    const bound=await c.query(`UPDATE wanderful_owner_campaign_v1.runs SET plan_request_id=$3,plan_lease_id=$4,plan_sha256=$5 WHERE campaign_id=$1 AND stage=$2 AND state='running' AND plan_request_id IS NULL AND plan_sha256 IS NULL RETURNING campaign_id`,[identity.campaignId,stage,input.requestId,leaseId,planSHA256]);
    if(bound.rowCount!==1)deny();
  }
  return stage;
}
async function activeRun(c,identity,stage,leaseId){
  const all=await rows(c,identity),row=all.find(r=>r.stage===stage),now=await dbNow(c);
  if(!available(row,now)||row.state!=='running'||(leaseId&&leaseId!==(row.plan_request_id?row.plan_lease_id:row.intent_lease_id)))deny();
  const prior=all.filter(r=>r.stage!==stage&&r.finished_at).reduce((s,r)=>s+(new Date(r.finished_at)-new Date(r.claimed_at)),0);
  if(prior+now-new Date(row.claimed_at)>=row.manifest.limits.totalMs)deny();
  return row;
}
export async function reserveCampaignProvider(c,{campaign,stage,leaseId,provider}){
  if(!['google','graphhopper'].includes(provider))deny();
  const row=await activeRun(c,campaign,stage,leaseId),field=provider==='google'?'google_used':'graphhopper_used';
  // Same transaction lock as repository writes and the immutable SQL guard.
  // Every campaign, including unknown/failed attempts, shares this one ceiling.
  await c.query('SELECT pg_advisory_xact_lock(78261642489301)');
  const total=(await c.query(`SELECT coalesce(sum(google_used),0)::int AS google,
    coalesce(sum(graphhopper_used),0)::int AS graphhopper FROM wanderful_owner_campaign_v1.runs`)).rows[0];
  if(!total||!Number.isSafeInteger(total.google)||!Number.isSafeInteger(total.graphhopper)||total.google<0||total.graphhopper<0||
    total.google+(provider==='google'?1:0)>20||total.graphhopper+(provider==='graphhopper'?1:0)>6)deny();
  if(row.attempts.some(a=>a.outcome==='pending')||row[field]>=row.manifest.limits[stage][provider])deny();
  const attemptId=randomUUID(),attempt={id:attemptId,provider,phase:row.plan_request_id?'plan':'intent',outcome:'pending'};
  await c.query(`UPDATE wanderful_owner_campaign_v1.runs SET ${field}=${field}+1,attempts=attempts || $3::jsonb WHERE campaign_id=$1 AND stage=$2`,[campaign.campaignId,stage,JSON.stringify([attempt])]);
  return attemptId;
}
export async function finishCampaignAttempt(c,{campaign,stage,attemptId,httpStatus,unknown=false}){
  // Outcome acknowledgement may arrive after a timeout; it never buys another
  // call. Unknown work closes the run permanently. No counter is refunded.
  const row=(await rows(c,campaign)).find(r=>r.stage===stage);
  if(row.state!=='running')deny();
  const attempts=structuredClone(row.attempts),a=attempts.find(a=>a.id===attemptId);
  if(!a||a.outcome!=='pending')deny();
  a.outcome=unknown?'unknown':'response';if(!unknown){if(!Number.isInteger(httpStatus)||httpStatus<100||httpStatus>599)deny();a.httpStatus=httpStatus;}
  await c.query(`UPDATE wanderful_owner_campaign_v1.runs SET attempts=$3::jsonb${unknown?",state='unknown',finished_at=clock_timestamp(),result='{\"pass\":false,\"reason\":\"provider_outcome_unknown\"}'::jsonb":''} WHERE campaign_id=$1 AND stage=$2`,[campaign.campaignId,stage,JSON.stringify(attempts)]);
}
export async function appendCampaignCapture(c,{campaign,stage,event}){
  const row=await activeRun(c,campaign,stage);
  if(Buffer.byteLength(JSON.stringify(row.capture))+Buffer.byteLength(JSON.stringify(event))>3_000_000)deny();
  await c.query('UPDATE wanderful_owner_campaign_v1.runs SET capture=capture || $3::jsonb WHERE campaign_id=$1 AND stage=$2',[campaign.campaignId,stage,JSON.stringify([event])]);
}
export async function finishCampaignRun(c,{campaign,stage,intentVerified=false,issuedIntent,result}){
  const row=(await rows(c,campaign)).find(r=>r.stage===stage);
  if(row.state!=='running')deny();
  if(intentVerified){
    if(row.plan_request_id||row.intent_verified||row.attempts.some(a=>a.outcome==='pending'))deny();
    const projection=campaignIntentProjection(issuedIntent),resultSHA256=digest(issuedIntent);
    await c.query('UPDATE wanderful_owner_campaign_v1.runs SET intent_verified=true,intent_projection=$3::jsonb,intent_result_sha256=$4 WHERE campaign_id=$1 AND stage=$2',[campaign.campaignId,stage,JSON.stringify(projection),resultSHA256]);return {intentResultSHA256:resultSHA256};
  }
  const pending=row.attempts.some(a=>a.outcome==='pending'),state=pending||result.unknown===true?'unknown':result.pass===true?'passed':'failed';
  await c.query('UPDATE wanderful_owner_campaign_v1.runs SET state=$3,finished_at=clock_timestamp(),result=$4::jsonb WHERE campaign_id=$1 AND stage=$2',[campaign.campaignId,stage,state,JSON.stringify(result)]);
}
