import {routeAcceptanceRow,reserveRouteAcceptanceProvider,finishRouteAcceptance} from './routeAcceptanceBudget.js';
import {SOURCE_READ_DIAGNOSTIC_INPUT_SHA256} from '../../scripts/sourceReadTransitionDiagnostic.js';
const phase='source_transition',deny=()=>{throw Object.assign(Error('route_session_exhausted'),{code:'route_session_exhausted'});};
const ready=async(c)=>{if((await c.query("SELECT expires_at>=clock_timestamp()+interval '150 seconds' AS ready FROM wanderful_owner_budget_v1.route_acceptance WHERE phase='source_transition'")).rows[0]?.ready!==true)deny();};
export async function claimSourceTransition(c,p,jobId){
 if(p.inputSHA256!==SOURCE_READ_DIAGNOSTIC_INPUT_SHA256)deny();const a=await routeAcceptanceRow(c,p,phase);if(a.job_id||a.google_used||a.graphhopper_used)deny();await ready(c);
 if((await c.query("SELECT 1 FROM wanderful_owner_v1.leases WHERE released_at IS NULL AND expires_at>clock_timestamp() LIMIT 1")).rowCount)deny();
 const parent=(await c.query("SELECT 1 FROM wanderful_owner_budget_v1.route_acceptance WHERE phase='route_correction' AND result_finished_at IS NOT NULL AND acceptance_pass=false AND google_used=3 AND graphhopper_used=1 AND key_id=$1 AND origin=$2 AND grant_expires_at=(SELECT grant_expires_at FROM wanderful_owner_budget_v1.route_acceptance WHERE phase='source_transition') AND revoked_at IS NULL",[p.keyId,p.origin])).rowCount;if(parent!==1)deny();
 const g=(await c.query("SELECT coalesce(max(cost) FILTER(WHERE scope='wanderful-live-wave-20261003:google'),0)::int AS g,coalesce(max(cost) FILTER(WHERE scope='wanderful-live-wave-20261003:graphhopper'),0)::int AS h,coalesce(max(cost) FILTER(WHERE scope='wanderful-live-wave-20261003:requests'),0)::int AS r FROM wanderful_owner_v1.windows WHERE identity_hash='global'")).rows[0];if(g.g!==16||g.h!==10||g.r!==2)deny();
 await c.query("UPDATE wanderful_owner_budget_v1.route_acceptance SET job_id=$1,claimed_at=clock_timestamp() WHERE phase='source_transition'",[jobId]);
}
export async function reserveSourceTransition(c,p,jobId,request){
 if(request?.provider!=='google'||request.inputSHA256!==SOURCE_READ_DIAGNOSTIC_INPUT_SHA256||![1,2].includes(request.attempt)||request.stage!==(request.attempt===1?'search':'read'))deny();
 const a=await routeAcceptanceRow(c,p,phase);if(a.job_id!==jobId||a.google_used!==request.attempt-1||a.google_used>=2||a.graphhopper_used!==0)deny();if(a.google_used===0)await ready(c);
 return reserveRouteAcceptanceProvider(c,p,phase,'google',{jobId});
}
export async function reconcileSourceTransition(c,p,jobId){
 const a=await routeAcceptanceRow(c,p,phase,{finish:true});if(a.job_id!==jobId||a.google_used<0||a.google_used>2||a.graphhopper_used!==0)deny();
 return {google:a.google_used,graphhopper:a.graphhopper_used};
}
export async function finishSourceTransition(c,p,jobId,diagnostic){
 const usage=await reconcileSourceTransition(c,p,jobId);
 if(!['failed','verified'].includes(diagnostic?.state)||diagnostic.dispatchedGraphHopper!==0||!Number.isInteger(diagnostic.dispatchedGoogle)||diagnostic.dispatchedGoogle<0||diagnostic.dispatchedGoogle>usage.google||!Number.isInteger(diagnostic.reservationCalls)||diagnostic.reservationCalls<usage.google||diagnostic.reservationCalls>2||diagnostic.state==='verified'&&(usage.google!==2||diagnostic.dispatchedGoogle!==2||diagnostic.verification?.searchAndReadEnvelope!==true))deny();
 const result={schemaVersion:1,purpose:'source_read_diagnostic',routeAcceptance:false,ledgerUsage:usage,diagnostic};
 const resultSHA256=await finishRouteAcceptance(c,p,phase,jobId,result,false);return {usage,resultSHA256};
}
export function sourceTransitionActivationSQL(p){
 if(!/^[a-f0-9]{64}$/.test(p?.approvalSHA256??'')||!/^[a-f0-9]{40}$/.test(p?.backendTree??'')||!/^[A-Za-z0-9_-]{43}$/.test(p?.keyId??'')||p.origin!=='https://backend-zeta-amber-69.vercel.app'||p.inputSHA256!==SOURCE_READ_DIAGNOSTIC_INPUT_SHA256)throw new TypeError('diagnostic_activation_invalid');
 return `BEGIN;
SELECT pg_advisory_xact_lock(78261642489301);
DO $$ BEGIN
 IF current_user<>'postgres' OR EXISTS(SELECT 1 FROM wanderful_owner_v1.leases WHERE released_at IS NULL AND expires_at>clock_timestamp()) THEN RAISE EXCEPTION 'Inactive operator diagnostic only';END IF;
 INSERT INTO wanderful_owner_budget_v1.route_acceptance(phase,approval_sha256,backend_tree,input_sha256,key_id,origin,grant_expires_at,activated_at,expires_at)
 SELECT 'source_transition','${p.approvalSHA256}','${p.backendTree}','${p.inputSHA256}','${p.keyId}','${p.origin}',grant_expires_at,clock_timestamp(),LEAST(grant_expires_at,date_trunc('milliseconds',clock_timestamp())+interval '9 minutes') FROM wanderful_owner_budget_v1.route_acceptance WHERE phase='route_correction';
 IF NOT FOUND THEN RAISE EXCEPTION 'Exact parent required';END IF;
END $$;
COMMIT;
`;
}
