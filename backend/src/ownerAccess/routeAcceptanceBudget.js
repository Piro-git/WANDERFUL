import {createHash,randomUUID} from 'node:crypto';
import {generateVerificationSecurity} from './generateContentVerificationBudget.js';
import {chargeOriginalProvider} from './planningFollowupEntitlement.js';
import {appAttestError} from '../appAttest/appAttestErrors.js';
const deny=()=>{throw appAttestError('route_session_exhausted');};
const HEX40=/^[a-f0-9]{40}$/,HEX64=/^[a-f0-9]{64}$/;
export const ROUTE_ACCEPTANCE_CAPS=Object.freeze({operatorGoogle:12,stageBudgetGoogle:11,stageBudgetGraphHopper:3,selectionGoogle:11,selectionGraphHopper:3,geometryGoogle:12,geometryGraphHopper:3,revisionGoogle:12,revisionGraphHopper:3,sourceReadGoogle:10,sourceReadGraphHopper:2,completionGoogle:10,completionGraphHopper:2,continuationGoogle:10,continuationGraphHopper:3,phoneGoogle:12,operatorGraphHopper:4,phoneGraphHopper:3,additiveGoogle:57,additiveGraphHopper:9});
export function routeAcceptanceConfiguration(env,{keyId,origin,expiresAt}){
 if(env.OWNER_ACCESS_ACCEPTANCE_ENABLED!=='true')return undefined;
 if(['OWNER_ACCESS_SUPPLEMENT_ENABLED','OWNER_ACCESS_FOLLOWUP_ENABLED'].some(k=>env[k]==='true')||!HEX64.test(env.OWNER_ACCESS_ACCEPTANCE_APPROVAL_SHA256??'')||!HEX40.test(env.OWNER_ACCESS_ACCEPTANCE_BACKEND_TREE??'')||!HEX64.test(env.OWNER_ACCESS_ACCEPTANCE_PHONE_APPROVAL_SHA256??''))deny();
 return Object.freeze({approvalSHA256:env.OWNER_ACCESS_ACCEPTANCE_APPROVAL_SHA256,backendTree:env.OWNER_ACCESS_ACCEPTANCE_BACKEND_TREE,phoneApprovalSHA256:env.OWNER_ACCESS_ACCEPTANCE_PHONE_APPROVAL_SHA256,keyId,origin,expiresAt});
}
export async function routeAcceptanceSecurity(c){
 await generateVerificationSecurity(c);
 const t=(await c.query("SELECT c.relrowsecurity,pg_get_userbyid(c.relowner)='postgres' AS operator_owned,has_table_privilege('wanderful_owner_runtime',c.oid,'SELECT') AS sel,has_table_privilege('wanderful_owner_runtime',c.oid,'INSERT,DELETE,TRUNCATE,TRIGGER,REFERENCES') AS unsafe FROM pg_class c WHERE c.oid=to_regclass('wanderful_owner_budget_v1.route_acceptance')")).rows[0];
 if(!t?.relrowsecurity||!t.operator_owned||!t.sel||t.unsafe)deny();
 const immutable=['phase','approval_sha256','backend_tree','input_sha256','key_id','origin','created_at','grant_expires_at','activated_at','expires_at','phone_approval_sha256','revoked_at'];
 const bad=await c.query("SELECT 1 FROM pg_attribute WHERE attrelid='wanderful_owner_budget_v1.route_acceptance'::regclass AND attname=ANY($1::text[]) AND has_column_privilege('wanderful_owner_runtime',attrelid,attnum,'UPDATE')",[immutable]);if(bad.rowCount)deny();
 const pub=await c.query("SELECT 1 FROM pg_roles WHERE rolname IN ('anon','authenticated','service_role') AND has_table_privilege(oid,'wanderful_owner_budget_v1.route_acceptance','SELECT,INSERT,UPDATE,DELETE,TRUNCATE,TRIGGER,REFERENCES')");if(pub.rowCount)deny();
 const guards=await c.query("SELECT t.tgname,t.tgtype,t.tgdeferrable,t.tginitdeferred FROM pg_trigger t JOIN pg_proc p ON p.oid=t.tgfoid WHERE t.tgrelid='wanderful_owner_budget_v1.route_acceptance'::regclass AND NOT t.tgisinternal AND t.tgenabled='O' AND NOT p.prosecdef AND pg_get_userbyid(p.proowner)='postgres' AND p.proconfig @> ARRAY['search_path=pg_catalog']");const expected={route_acceptance_write:31,route_acceptance_no_truncate:34,route_acceptance_totals:21};
 if(guards.rows.length!==3||guards.rows.some(g=>expected[g.tgname]!==g.tgtype||g.tgname==='route_acceptance_totals'&&(!g.tgdeferrable||!g.tginitdeferred)))deny();
}
export async function routeAcceptanceRow(c,p,phase,{finish=false}={}){
 if(!['operator','phone','continuation','completion','source_read','revision','geometry','selection','stage_budget'].includes(phase)||!HEX64.test(p?.approvalSHA256??'')||!HEX40.test(p?.backendTree??'')||!Number.isSafeInteger(p?.expiresAt))deny();
 // All reservations read cumulative counters under the same lock as the SQL guards.
 await c.query("SELECT pg_advisory_xact_lock(78261642489301)");
 await routeAcceptanceSecurity(c);
 const {rows}=await c.query(`SELECT a.*,extract(epoch FROM a.expires_at)*1000 AS expiry_ms FROM wanderful_owner_budget_v1.route_acceptance a JOIN wanderful_owner_v1.keys k USING(key_id) JOIN wanderful_owner_v1.owners o USING(installation_id) WHERE a.phase=$1 AND (CASE WHEN a.phase='phone' THEN coalesce((SELECT approval_sha256 FROM wanderful_owner_budget_v1.route_acceptance WHERE phase='stage_budget'),(SELECT approval_sha256 FROM wanderful_owner_budget_v1.route_acceptance WHERE phase='selection'),(SELECT approval_sha256 FROM wanderful_owner_budget_v1.route_acceptance WHERE phase='geometry'),(SELECT approval_sha256 FROM wanderful_owner_budget_v1.route_acceptance WHERE phase='revision'),(SELECT approval_sha256 FROM wanderful_owner_budget_v1.route_acceptance WHERE phase='source_read'),(SELECT approval_sha256 FROM wanderful_owner_budget_v1.route_acceptance WHERE phase='completion'),(SELECT approval_sha256 FROM wanderful_owner_budget_v1.route_acceptance WHERE phase='continuation'),a.approval_sha256) ELSE a.approval_sha256 END)=$2 AND (CASE WHEN a.phase='phone' THEN coalesce((SELECT backend_tree FROM wanderful_owner_budget_v1.route_acceptance WHERE phase='stage_budget'),(SELECT backend_tree FROM wanderful_owner_budget_v1.route_acceptance WHERE phase='selection'),(SELECT backend_tree FROM wanderful_owner_budget_v1.route_acceptance WHERE phase='geometry'),(SELECT backend_tree FROM wanderful_owner_budget_v1.route_acceptance WHERE phase='revision'),(SELECT backend_tree FROM wanderful_owner_budget_v1.route_acceptance WHERE phase='source_read'),(SELECT backend_tree FROM wanderful_owner_budget_v1.route_acceptance WHERE phase='completion'),(SELECT backend_tree FROM wanderful_owner_budget_v1.route_acceptance WHERE phase='continuation'),a.backend_tree) ELSE a.backend_tree END)=$3 AND a.key_id=$4 AND a.origin=$5 AND a.activated_at<=clock_timestamp() AND a.revoked_at IS NULL AND a.result_finished_at IS NULL AND NOT EXISTS(SELECT 1 FROM wanderful_owner_budget_v1.route_acceptance parent WHERE parent.phase='operator' AND parent.revoked_at IS NOT NULL) AND NOT EXISTS(SELECT 1 FROM wanderful_owner_budget_v1.route_acceptance continuation WHERE continuation.phase IN ('continuation','completion','source_read','revision','geometry','selection','stage_budget') AND continuation.revoked_at IS NOT NULL) AND k.revoked_at IS NULL AND o.revoked_at IS NULL AND clock_timestamp()<a.expires_at+($6*interval '1 second') FOR UPDATE OF a`,[phase,p.approvalSHA256,p.backendTree,p.keyId,p.origin,finish?120:0]);
 const a=rows[0];if(!a||Number(a.expiry_ms)!==p.expiresAt||phase==='phone'&&a.phone_approval_sha256!==p.phoneApprovalSHA256||phase!=='phone'&&a.input_sha256!==p.inputSHA256)deny();return a;
}
export async function claimRouteAcceptance(c,p,jobId,{phase='operator'}={}){
 if(!['operator','continuation','completion','source_read','revision','geometry','selection','stage_budget'].includes(phase))deny();
 const a=await routeAcceptanceRow(c,p,phase);if(a.job_id||a.google_used||a.graphhopper_used)deny();
 if(['geometry','selection','stage_budget'].includes(phase)&&(await c.query("SELECT expires_at>=clock_timestamp()+interval '270 seconds' AS ready FROM wanderful_owner_budget_v1.route_acceptance WHERE phase=$1",[phase])).rows[0]?.ready!==true)deny();
 if((await c.query('SELECT 1 FROM wanderful_owner_v1.leases WHERE released_at IS NULL AND expires_at>clock_timestamp() LIMIT 1')).rowCount)deny();
 const previous=(await c.query("SELECT 1 FROM wanderful_owner_budget_v1.generate_content_verification WHERE singleton AND google_used=1 AND result_finished_at IS NOT NULL AND full_research_valid=false AND readback_authorized=false")).rowCount;if(previous!==1)deny();
 const usage=(await c.query("SELECT coalesce(max(cost) FILTER(WHERE scope='wanderful-live-wave-20261003:google'),0) AS g,coalesce(max(cost) FILTER(WHERE scope='wanderful-live-wave-20261003:graphhopper'),0) AS h FROM wanderful_owner_v1.windows WHERE identity_hash='global'")).rows[0];if(usage.g!==(['completion','source_read','revision','geometry','selection','stage_budget'].includes(phase)?16:phase==='continuation'?14:12)||usage.h!==(['selection','stage_budget'].includes(phase)?10:phase==='geometry'?8:phase==='revision'?5:phase==='source_read'?3:phase==='completion'?2:phase==='continuation'?1:0))deny();
 if(phase==='continuation'&&(await c.query("SELECT 1 FROM wanderful_owner_budget_v1.route_acceptance WHERE phase='operator' AND acceptance_pass=false AND result_finished_at IS NOT NULL AND google_used=2 AND graphhopper_used=1 AND key_id=$1 AND origin=$2 AND input_sha256=$3 AND revoked_at IS NULL",[p.keyId,p.origin,p.inputSHA256])).rowCount!==1)deny();
 if(phase==='completion'&&(await c.query("SELECT 1 FROM wanderful_owner_budget_v1.route_acceptance WHERE phase='continuation' AND acceptance_pass=false AND result_finished_at IS NOT NULL AND google_used=7 AND graphhopper_used=1 AND key_id=$1 AND origin=$2 AND input_sha256=$3 AND revoked_at IS NULL",[p.keyId,p.origin,p.inputSHA256])).rowCount!==1)deny();
 if(phase==='source_read'&&(await c.query("SELECT 1 FROM wanderful_owner_budget_v1.route_acceptance WHERE phase='completion' AND acceptance_pass=false AND result_finished_at IS NOT NULL AND google_used=3 AND graphhopper_used=1 AND key_id=$1 AND origin=$2 AND input_sha256=$3 AND revoked_at IS NULL",[p.keyId,p.origin,p.inputSHA256])).rowCount!==1)deny();
 if(phase==='revision'&&(await c.query("SELECT 1 FROM wanderful_owner_budget_v1.route_acceptance WHERE phase='source_read' AND acceptance_pass=false AND result_finished_at IS NOT NULL AND google_used=6 AND graphhopper_used=2 AND key_id=$1 AND origin=$2 AND input_sha256=$3 AND revoked_at IS NULL",[p.keyId,p.origin,p.inputSHA256])).rowCount!==1)deny();
 if(phase==='geometry'&&(await c.query("SELECT 1 FROM wanderful_owner_budget_v1.route_acceptance WHERE phase='revision' AND acceptance_pass=false AND result_finished_at IS NOT NULL AND google_used=7 AND graphhopper_used=3 AND key_id=$1 AND origin=$2 AND input_sha256=$3 AND revoked_at IS NULL",[p.keyId,p.origin,p.inputSHA256])).rowCount!==1)deny();
 if(phase==='selection'&&(await c.query("SELECT 1 FROM wanderful_owner_budget_v1.route_acceptance WHERE phase='geometry' AND acceptance_pass=false AND result_finished_at IS NOT NULL AND google_used=7 AND graphhopper_used=3 AND key_id=$1 AND origin=$2 AND input_sha256=$3 AND revoked_at IS NULL",[p.keyId,p.origin,p.inputSHA256])).rowCount!==1)deny();
 if(phase==='stage_budget'&&(await c.query("SELECT 1 FROM wanderful_owner_budget_v1.route_acceptance WHERE phase='selection' AND acceptance_pass=false AND result_finished_at IS NOT NULL AND google_used=6 AND graphhopper_used=2 AND key_id=$1 AND origin=$2 AND input_sha256=$3 AND revoked_at IS NULL",[p.keyId,p.origin,p.inputSHA256])).rowCount!==1)deny();
 await c.query("UPDATE wanderful_owner_budget_v1.route_acceptance SET job_id=$1,claimed_at=clock_timestamp() WHERE phase=$2",[jobId,phase]);
}
export async function reserveRouteAcceptanceProvider(c,p,phase,provider,{jobId,leaseId}={}){
 if(!['google','graphhopper'].includes(provider))deny();const a=await routeAcceptanceRow(c,p,phase);
 if(['geometry','selection','stage_budget'].includes(phase)&&a.google_used+a.graphhopper_used===0&&(await c.query("SELECT expires_at>=clock_timestamp()+interval '270 seconds' AS ready FROM wanderful_owner_budget_v1.route_acceptance WHERE phase=$1",[phase])).rows[0]?.ready!==true)deny();
 if(!a.job_id||phase!=='phone'&&a.job_id!==jobId||phase==='phone'&&leaseId!==(a.requests_used?a.plan_lease_id:a.intent_lease_id))deny();
 const cap=provider==='google'?(['selection','stage_budget'].includes(phase)?11:['continuation','completion','source_read'].includes(phase)?10:12):['completion','source_read'].includes(phase)?2:phase==='operator'?4:3;if(a[provider+'_used']>=cap)deny();
 const before=(await c.query('SELECT coalesce(sum(google_used),0)::int AS g,coalesce(sum(graphhopper_used),0)::int AS h FROM wanderful_owner_budget_v1.route_acceptance')).rows[0];
 await c.query(`UPDATE wanderful_owner_budget_v1.route_acceptance SET ${provider}_used=${provider}_used+1,last_provider_lease_id=$1 WHERE phase=$2`,[phase==='phone'?leaseId:null,phase]);
 // Preserve original16 exactly; only attempts beyond its remaining4 occupy the
 // explicit additive portion of this finite acceptance allowance.
 // Original GH10 stays intact. The reviewed stage_budget SQL separately permits
 // at most nine additive GH after the first10 acceptance GH (prior non-acceptance GH is exactly0).
 if(provider==='graphhopper'?before.h<10:before.g<4)await chargeOriginalProvider(c,provider);
 return true;
}
export async function reserveRouteAcceptanceAdmission(c,{cost,planning},leaseId){
 const a=await routeAcceptanceRow(c,planning.acceptance,'phone');
 if(cost===3){if(a.intent_used||a.requests_used||a.job_id)deny();await c.query("UPDATE wanderful_owner_budget_v1.route_acceptance SET intent_used=1,intent_lease_id=$1,job_id=$2,claimed_at=clock_timestamp() WHERE phase='phone'",[leaseId,randomUUID()]);}
 else if(cost===12){if(!a.intent_used||a.requests_used)deny();await c.query("UPDATE wanderful_owner_budget_v1.route_acceptance SET requests_used=1,plan_lease_id=$1 WHERE phase='phone'",[leaseId]);}
 else deny();
}
export async function finishRouteAcceptance(c,p,phase,jobId,result,pass){
 const a=await routeAcceptanceRow(c,p,phase,{finish:true});if(jobId!==undefined&&a.job_id!==jobId||!a.job_id)deny();
 const text=JSON.stringify(result);if(Buffer.byteLength(text)>2097152)deny();const sha=createHash('sha256').update(text).digest('hex');
 await c.query('UPDATE wanderful_owner_budget_v1.route_acceptance SET result_payload=$1,result_sha256=$2,acceptance_pass=$3,result_finished_at=clock_timestamp() WHERE phase=$4',[text,sha,pass===true,phase]);return sha;
}
