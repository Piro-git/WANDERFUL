import {ROUTE_ACCEPTANCE_INPUT_SHA256} from './routeAcceptanceRequest.js';
const reject=()=>{throw new TypeError('acceptance_activation_invalid');};
const quote=v=>"'"+v.replaceAll("'","''")+"'";
function checked(p,now){
 if(!/^[a-f0-9]{64}$/.test(p?.approvalSHA256??'')||!/^[a-f0-9]{40}$/.test(p?.backendTree??'')||!/^[A-Za-z0-9_-]{43}$/.test(p?.keyId??'')||p.origin!=='https://backend-zeta-amber-69.vercel.app'||p.inputSHA256!==ROUTE_ACCEPTANCE_INPUT_SHA256||!Number.isSafeInteger(now))reject();
}
const stamp=n=>{if(!Number.isSafeInteger(n))reject();return "to_timestamp("+n+"/1000.0)";};
export function routeAcceptanceActivationSQL(p,{now=Date.now()}={}){
 checked(p,now);if(p.expiresAt-now<120000||p.expiresAt-now>600000||p.grantExpiresAt<p.expiresAt||p.grantExpiresAt-now>86400000)reject();
 return `BEGIN;
SELECT pg_advisory_xact_lock(78261642489301);
DO $$ BEGIN
 IF current_user<>'postgres' OR EXISTS(SELECT 1 FROM wanderful_owner_budget_v1.route_acceptance) OR EXISTS(SELECT 1 FROM wanderful_owner_v1.leases WHERE released_at IS NULL AND expires_at>clock_timestamp()) OR (SELECT cost FROM wanderful_owner_v1.windows WHERE scope='wanderful-live-wave-20261003:google' AND identity_hash='global') IS DISTINCT FROM 12 THEN RAISE EXCEPTION 'Exact unused acceptance baseline required';END IF;
END $$;
INSERT INTO wanderful_owner_budget_v1.route_acceptance(phase,approval_sha256,backend_tree,input_sha256,key_id,origin,grant_expires_at,activated_at,expires_at) VALUES
('operator',${quote(p.approvalSHA256)},${quote(p.backendTree)},${quote(p.inputSHA256)},${quote(p.keyId)},${quote(p.origin)},${stamp(p.grantExpiresAt)},clock_timestamp(),${stamp(p.expiresAt)}),
('phone',${quote(p.approvalSHA256)},${quote(p.backendTree)},${quote(p.inputSHA256)},${quote(p.keyId)},${quote(p.origin)},${stamp(p.grantExpiresAt)},NULL,NULL);
COMMIT;
`;
}
export function routeAcceptanceContinuationSQL(p,{now=Date.now()}={}){
 checked(p,now);if(p.expiresAt-now<120000||p.expiresAt-now>600000)reject();
 return `BEGIN;
SELECT pg_advisory_xact_lock(78261642489301);
DO $$ BEGIN
 IF current_user<>'postgres' OR EXISTS(SELECT 1 FROM wanderful_owner_v1.leases WHERE released_at IS NULL AND expires_at>clock_timestamp()) THEN RAISE EXCEPTION 'Inactive operator continuation only';END IF;
END $$;
INSERT INTO wanderful_owner_budget_v1.route_acceptance(phase,approval_sha256,backend_tree,input_sha256,key_id,origin,grant_expires_at,activated_at,expires_at)
SELECT 'continuation',${quote(p.approvalSHA256)},${quote(p.backendTree)},${quote(p.inputSHA256)},${quote(p.keyId)},${quote(p.origin)},grant_expires_at,clock_timestamp(),${stamp(p.expiresAt)} FROM wanderful_owner_budget_v1.route_acceptance WHERE phase='operator';
COMMIT;
`;
}
export function routeAcceptanceCompletionSQL(p,{now=Date.now()}={}){
 checked(p,now);if(p.expiresAt-now<120000||p.expiresAt-now>600000)reject();
 return `BEGIN;
SELECT pg_advisory_xact_lock(78261642489301);
DO $$ BEGIN
 IF current_user<>'postgres' OR EXISTS(SELECT 1 FROM wanderful_owner_v1.leases WHERE released_at IS NULL AND expires_at>clock_timestamp()) THEN RAISE EXCEPTION 'Inactive operator continuation only';END IF;
END $$;
INSERT INTO wanderful_owner_budget_v1.route_acceptance(phase,approval_sha256,backend_tree,input_sha256,key_id,origin,grant_expires_at,activated_at,expires_at)
SELECT 'completion',${quote(p.approvalSHA256)},${quote(p.backendTree)},${quote(p.inputSHA256)},${quote(p.keyId)},${quote(p.origin)},grant_expires_at,clock_timestamp(),${stamp(p.expiresAt)} FROM wanderful_owner_budget_v1.route_acceptance WHERE phase='continuation';
COMMIT;
`;
}
export function routeAcceptanceSourceReadSQL(p,{now=Date.now()}={}){
 checked(p,now);if(p.expiresAt-now<120000||p.expiresAt-now>600000)reject();
 return `BEGIN;
SELECT pg_advisory_xact_lock(78261642489301);
DO $$ BEGIN
 IF current_user<>'postgres' OR EXISTS(SELECT 1 FROM wanderful_owner_v1.leases WHERE released_at IS NULL AND expires_at>clock_timestamp()) THEN RAISE EXCEPTION 'Inactive operator continuation only';END IF;
END $$;
INSERT INTO wanderful_owner_budget_v1.route_acceptance(phase,approval_sha256,backend_tree,input_sha256,key_id,origin,grant_expires_at,activated_at,expires_at)
SELECT 'source_read',${quote(p.approvalSHA256)},${quote(p.backendTree)},${quote(p.inputSHA256)},${quote(p.keyId)},${quote(p.origin)},grant_expires_at,clock_timestamp(),${stamp(p.expiresAt)} FROM wanderful_owner_budget_v1.route_acceptance WHERE phase='completion';
COMMIT;
`;
}
export function routeAcceptanceRevisionSQL(p,{now=Date.now()}={}){
 checked(p,now);if(p.expiresAt-now<120000||p.expiresAt-now>600000)reject();
 return `BEGIN;
SELECT pg_advisory_xact_lock(78261642489301);
DO $$ BEGIN
 IF current_user<>'postgres' OR EXISTS(SELECT 1 FROM wanderful_owner_v1.leases WHERE released_at IS NULL AND expires_at>clock_timestamp()) THEN RAISE EXCEPTION 'Inactive operator continuation only';END IF;
END $$;
INSERT INTO wanderful_owner_budget_v1.route_acceptance(phase,approval_sha256,backend_tree,input_sha256,key_id,origin,grant_expires_at,activated_at,expires_at)
SELECT 'revision',${quote(p.approvalSHA256)},${quote(p.backendTree)},${quote(p.inputSHA256)},${quote(p.keyId)},${quote(p.origin)},grant_expires_at,clock_timestamp(),${stamp(p.expiresAt)} FROM wanderful_owner_budget_v1.route_acceptance WHERE phase='source_read';
COMMIT;
`;
}
export function routeAcceptanceGeometrySQL(p,{now=Date.now()}={}){
 checked(p,now);
 // The exact SQL is hashable before approval: the database creates a nine-minute
 // window after approval, capped by the inherited fixed grant, never renewed.
 return `BEGIN;
SELECT pg_advisory_xact_lock(78261642489301);
DO $$ BEGIN
 IF current_user<>'postgres' OR EXISTS(SELECT 1 FROM wanderful_owner_v1.leases WHERE released_at IS NULL AND expires_at>clock_timestamp()) OR NOT EXISTS(SELECT 1 FROM wanderful_owner_budget_v1.route_acceptance WHERE phase='revision' AND grant_expires_at>=clock_timestamp()+interval '270 seconds') THEN RAISE EXCEPTION 'Inactive inherited grant with full job and receipt reserve required';END IF;
END $$;
INSERT INTO wanderful_owner_budget_v1.route_acceptance(phase,approval_sha256,backend_tree,input_sha256,key_id,origin,grant_expires_at,activated_at,expires_at)
SELECT 'geometry',${quote(p.approvalSHA256)},${quote(p.backendTree)},${quote(p.inputSHA256)},${quote(p.keyId)},${quote(p.origin)},grant_expires_at,clock_timestamp(),LEAST(grant_expires_at,date_trunc('milliseconds',clock_timestamp())+interval '9 minutes') FROM wanderful_owner_budget_v1.route_acceptance WHERE phase='revision';
COMMIT;
`;
}
export function routeAcceptanceSelectionSQL(p,{now=Date.now()}={}){
 checked(p,now);
 // The exact SQL is hashable before approval: the database creates a nine-minute
 // window after approval, capped by the inherited fixed grant, never renewed.
 return `BEGIN;
SELECT pg_advisory_xact_lock(78261642489301);
DO $$ BEGIN
 IF current_user<>'postgres' OR EXISTS(SELECT 1 FROM wanderful_owner_v1.leases WHERE released_at IS NULL AND expires_at>clock_timestamp()) OR NOT EXISTS(SELECT 1 FROM wanderful_owner_budget_v1.route_acceptance WHERE phase='geometry' AND grant_expires_at>=clock_timestamp()+interval '270 seconds') THEN RAISE EXCEPTION 'Inactive inherited grant with full job and receipt reserve required';END IF;
END $$;
INSERT INTO wanderful_owner_budget_v1.route_acceptance(phase,approval_sha256,backend_tree,input_sha256,key_id,origin,grant_expires_at,activated_at,expires_at)
SELECT 'selection',${quote(p.approvalSHA256)},${quote(p.backendTree)},${quote(p.inputSHA256)},${quote(p.keyId)},${quote(p.origin)},grant_expires_at,clock_timestamp(),LEAST(grant_expires_at,date_trunc('milliseconds',clock_timestamp())+interval '9 minutes') FROM wanderful_owner_budget_v1.route_acceptance WHERE phase='geometry';
COMMIT;
`;
}
export function routeAcceptanceStageBudgetSQL(p,{now=Date.now()}={}){
 checked(p,now);
 // The exact SQL is hashable before approval: the database creates a nine-minute
 // window after approval, capped by the inherited fixed grant, never renewed.
 return `BEGIN;
SELECT pg_advisory_xact_lock(78261642489301);
DO $$ BEGIN
 IF current_user<>'postgres' OR EXISTS(SELECT 1 FROM wanderful_owner_v1.leases WHERE released_at IS NULL AND expires_at>clock_timestamp()) OR NOT EXISTS(SELECT 1 FROM wanderful_owner_budget_v1.route_acceptance WHERE phase='selection' AND grant_expires_at>=clock_timestamp()+interval '270 seconds') THEN RAISE EXCEPTION 'Inactive inherited grant with full job and receipt reserve required';END IF;
END $$;
INSERT INTO wanderful_owner_budget_v1.route_acceptance(phase,approval_sha256,backend_tree,input_sha256,key_id,origin,grant_expires_at,activated_at,expires_at)
SELECT 'stage_budget',${quote(p.approvalSHA256)},${quote(p.backendTree)},${quote(p.inputSHA256)},${quote(p.keyId)},${quote(p.origin)},grant_expires_at,clock_timestamp(),LEAST(grant_expires_at,date_trunc('milliseconds',clock_timestamp())+interval '9 minutes') FROM wanderful_owner_budget_v1.route_acceptance WHERE phase='selection';
COMMIT;
`;
}
export function routeAcceptanceSourceContextSQL(p,{now=Date.now()}={}){
 checked(p,now);
 // The exact SQL is hashable before approval: the database creates a nine-minute
 // window after approval, capped by the inherited fixed grant, never renewed.
 return `BEGIN;
SELECT pg_advisory_xact_lock(78261642489301);
DO $$ BEGIN
 IF current_user<>'postgres' OR EXISTS(SELECT 1 FROM wanderful_owner_v1.leases WHERE released_at IS NULL AND expires_at>clock_timestamp()) OR NOT EXISTS(SELECT 1 FROM wanderful_owner_budget_v1.route_acceptance WHERE phase='stage_budget' AND grant_expires_at>=clock_timestamp()+interval '270 seconds') THEN RAISE EXCEPTION 'Inactive inherited grant with full job and receipt reserve required';END IF;
END $$;
INSERT INTO wanderful_owner_budget_v1.route_acceptance(phase,approval_sha256,backend_tree,input_sha256,key_id,origin,grant_expires_at,activated_at,expires_at)
SELECT 'source_context',${quote(p.approvalSHA256)},${quote(p.backendTree)},${quote(p.inputSHA256)},${quote(p.keyId)},${quote(p.origin)},grant_expires_at,clock_timestamp(),LEAST(grant_expires_at,date_trunc('milliseconds',clock_timestamp())+interval '9 minutes') FROM wanderful_owner_budget_v1.route_acceptance WHERE phase='stage_budget';
COMMIT;
`;
}
export function routeAcceptanceItineraryMetricsSQL(p,{now=Date.now()}={}){
 checked(p,now);
 // The exact SQL is hashable before approval: the database creates a nine-minute
 // window after approval, capped by the inherited fixed grant, never renewed.
 return `BEGIN;
SELECT pg_advisory_xact_lock(78261642489301);
DO $$ BEGIN
 IF current_user<>'postgres' OR EXISTS(SELECT 1 FROM wanderful_owner_v1.leases WHERE released_at IS NULL AND expires_at>clock_timestamp()) OR NOT EXISTS(SELECT 1 FROM wanderful_owner_budget_v1.route_acceptance WHERE phase='source_context' AND grant_expires_at>=clock_timestamp()+interval '270 seconds') THEN RAISE EXCEPTION 'Inactive inherited grant with full job and receipt reserve required';END IF;
END $$;
INSERT INTO wanderful_owner_budget_v1.route_acceptance(phase,approval_sha256,backend_tree,input_sha256,key_id,origin,grant_expires_at,activated_at,expires_at)
SELECT 'itinerary_metrics',${quote(p.approvalSHA256)},${quote(p.backendTree)},${quote(p.inputSHA256)},${quote(p.keyId)},${quote(p.origin)},grant_expires_at,clock_timestamp(),LEAST(grant_expires_at,date_trunc('milliseconds',clock_timestamp())+interval '9 minutes') FROM wanderful_owner_budget_v1.route_acceptance WHERE phase='source_context';
COMMIT;
`;
}
export function routeAcceptanceIntentContractSQL(p,{now=Date.now()}={}){
 checked(p,now);
 // The exact SQL is hashable before approval: the database creates a nine-minute
 // window after approval, capped by the inherited fixed grant, never renewed.
 return `BEGIN;
SELECT pg_advisory_xact_lock(78261642489301);
DO $$ BEGIN
 IF current_user<>'postgres' OR EXISTS(SELECT 1 FROM wanderful_owner_v1.leases WHERE released_at IS NULL AND expires_at>clock_timestamp()) OR NOT EXISTS(SELECT 1 FROM wanderful_owner_budget_v1.route_acceptance WHERE phase='itinerary_metrics' AND grant_expires_at>=clock_timestamp()+interval '270 seconds') THEN RAISE EXCEPTION 'Inactive inherited grant with full job and receipt reserve required';END IF;
END $$;
INSERT INTO wanderful_owner_budget_v1.route_acceptance(phase,approval_sha256,backend_tree,input_sha256,key_id,origin,grant_expires_at,activated_at,expires_at)
SELECT 'intent_contract',${quote(p.approvalSHA256)},${quote(p.backendTree)},${quote(p.inputSHA256)},${quote(p.keyId)},${quote(p.origin)},grant_expires_at,clock_timestamp(),LEAST(grant_expires_at,date_trunc('milliseconds',clock_timestamp())+interval '9 minutes') FROM wanderful_owner_budget_v1.route_acceptance WHERE phase='itinerary_metrics';
COMMIT;
`;
}
export function routeAcceptanceRouteCorrectionSQL(p,{now=Date.now()}={}){
 checked(p,now);
 // The exact SQL is hashable before approval: the database creates a nine-minute
 // window after approval, capped by the inherited fixed grant, never renewed.
 return `BEGIN;
SELECT pg_advisory_xact_lock(78261642489301);
DO $$ BEGIN
 IF current_user<>'postgres' OR EXISTS(SELECT 1 FROM wanderful_owner_v1.leases WHERE released_at IS NULL AND expires_at>clock_timestamp()) OR NOT EXISTS(SELECT 1 FROM wanderful_owner_budget_v1.route_acceptance WHERE phase='intent_contract' AND grant_expires_at>=clock_timestamp()+interval '270 seconds') THEN RAISE EXCEPTION 'Inactive inherited grant with full job and receipt reserve required';END IF;
END $$;
INSERT INTO wanderful_owner_budget_v1.route_acceptance(phase,approval_sha256,backend_tree,input_sha256,key_id,origin,grant_expires_at,activated_at,expires_at)
SELECT 'route_correction',${quote(p.approvalSHA256)},${quote(p.backendTree)},${quote(p.inputSHA256)},${quote(p.keyId)},${quote(p.origin)},grant_expires_at,clock_timestamp(),LEAST(grant_expires_at,date_trunc('milliseconds',clock_timestamp())+interval '9 minutes') FROM wanderful_owner_budget_v1.route_acceptance WHERE phase='intent_contract';
COMMIT;
`;
}
export function routeAcceptancePhoneActivationSQL(p,{now=Date.now()}={}){
 checked(p,now);if(!/^[a-f0-9]{64}$/.test(p.phoneApprovalSHA256??'')||p.expiresAt-now<120000||p.expiresAt-now>1800000)reject();
 return `BEGIN;
SELECT pg_advisory_xact_lock(78261642489301);
DO $$ BEGIN
 IF current_user<>'postgres' OR EXISTS(SELECT 1 FROM wanderful_owner_v1.leases WHERE released_at IS NULL AND expires_at>clock_timestamp()) THEN RAISE EXCEPTION 'Inactive reviewed native activation required';END IF;
 UPDATE wanderful_owner_budget_v1.route_acceptance SET phone_approval_sha256=${quote(p.phoneApprovalSHA256)},activated_at=clock_timestamp(),expires_at=${stamp(p.expiresAt)} WHERE phase='phone' AND coalesce((SELECT approval_sha256 FROM wanderful_owner_budget_v1.route_acceptance WHERE phase='route_correction'),(SELECT approval_sha256 FROM wanderful_owner_budget_v1.route_acceptance WHERE phase='intent_contract'),(SELECT approval_sha256 FROM wanderful_owner_budget_v1.route_acceptance WHERE phase='itinerary_metrics'),(SELECT approval_sha256 FROM wanderful_owner_budget_v1.route_acceptance WHERE phase='source_context'),(SELECT approval_sha256 FROM wanderful_owner_budget_v1.route_acceptance WHERE phase='stage_budget'),(SELECT approval_sha256 FROM wanderful_owner_budget_v1.route_acceptance WHERE phase='selection'),(SELECT approval_sha256 FROM wanderful_owner_budget_v1.route_acceptance WHERE phase='geometry'),(SELECT approval_sha256 FROM wanderful_owner_budget_v1.route_acceptance WHERE phase='revision'),(SELECT approval_sha256 FROM wanderful_owner_budget_v1.route_acceptance WHERE phase='source_read'),(SELECT approval_sha256 FROM wanderful_owner_budget_v1.route_acceptance WHERE phase='completion'),(SELECT approval_sha256 FROM wanderful_owner_budget_v1.route_acceptance WHERE phase='continuation'),approval_sha256)=${quote(p.approvalSHA256)} AND coalesce((SELECT backend_tree FROM wanderful_owner_budget_v1.route_acceptance WHERE phase='route_correction'),(SELECT backend_tree FROM wanderful_owner_budget_v1.route_acceptance WHERE phase='intent_contract'),(SELECT backend_tree FROM wanderful_owner_budget_v1.route_acceptance WHERE phase='itinerary_metrics'),(SELECT backend_tree FROM wanderful_owner_budget_v1.route_acceptance WHERE phase='source_context'),(SELECT backend_tree FROM wanderful_owner_budget_v1.route_acceptance WHERE phase='stage_budget'),(SELECT backend_tree FROM wanderful_owner_budget_v1.route_acceptance WHERE phase='selection'),(SELECT backend_tree FROM wanderful_owner_budget_v1.route_acceptance WHERE phase='geometry'),(SELECT backend_tree FROM wanderful_owner_budget_v1.route_acceptance WHERE phase='revision'),(SELECT backend_tree FROM wanderful_owner_budget_v1.route_acceptance WHERE phase='source_read'),(SELECT backend_tree FROM wanderful_owner_budget_v1.route_acceptance WHERE phase='completion'),(SELECT backend_tree FROM wanderful_owner_budget_v1.route_acceptance WHERE phase='continuation'),backend_tree)=${quote(p.backendTree)} AND input_sha256=${quote(p.inputSHA256)} AND key_id=${quote(p.keyId)} AND origin=${quote(p.origin)} AND activated_at IS NULL;
 IF NOT FOUND THEN RAISE EXCEPTION 'Exact dormant phase required';END IF;
END $$;
COMMIT;
`;
}
export const routeAcceptanceBuildConfiguration=Object.freeze({buildCommand:"npm run build && node scripts/runReviewedRouteAcceptance.js && mkdir -p public && printf 'User-agent: *\\nDisallow: /\\n' > public/robots.txt"});
