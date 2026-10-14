import {ROUTE_ACCEPTANCE_INPUT_SHA256} from './routeAcceptanceRequest.js';
export const WAYPOINT_AUDIT_GRANT_EXPIRES_AT='2026-10-14T18:30:00.000Z';
// OFFLINE proposal: replacement20:30Berlin proposal for the unused phase; never edit earlier grants.
export function waypointAuditActivationSQL(p){
 if(!/^[a-f0-9]{64}$/.test(p?.approvalSHA256??'')||!/^[a-f0-9]{40}$/.test(p?.backendTree??'')||!/^[A-Za-z0-9_-]{43}$/.test(p?.keyId??'')||p.origin!=='https://backend-zeta-amber-69.vercel.app'||p.inputSHA256!==ROUTE_ACCEPTANCE_INPUT_SHA256)throw new TypeError('waypoint_audit_activation_invalid');
 return `BEGIN;
SELECT pg_advisory_xact_lock(78261642489301);
DO $$ BEGIN
 IF current_user<>'postgres' OR EXISTS(SELECT 1 FROM wanderful_owner_v1.leases WHERE released_at IS NULL AND expires_at>clock_timestamp()) THEN RAISE EXCEPTION 'Inactive reviewed operator only';END IF;
 INSERT INTO wanderful_owner_budget_v1.route_acceptance(phase,approval_sha256,backend_tree,input_sha256,key_id,origin,grant_expires_at,activated_at,expires_at)
 VALUES('waypoint_audit','${p.approvalSHA256}','${p.backendTree}','${p.inputSHA256}','${p.keyId}','${p.origin}',TIMESTAMPTZ '${WAYPOINT_AUDIT_GRANT_EXPIRES_AT}',clock_timestamp(),LEAST(TIMESTAMPTZ '${WAYPOINT_AUDIT_GRANT_EXPIRES_AT}',date_trunc('milliseconds',clock_timestamp())+interval '9 minutes'));
END $$;
COMMIT;
`;
}
