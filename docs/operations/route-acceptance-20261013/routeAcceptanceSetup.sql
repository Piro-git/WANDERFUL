-- Inactive proposal: one complete operator acceptance + one dormant phone acceptance.
-- Original Google16/GH10 guard is unchanged. At most20 additive Google attempts
-- are visible here after the remaining4 original Google slots are consumed.
BEGIN;
SELECT pg_advisory_xact_lock(78261642489301);
DO $$ BEGIN
 IF current_user<>'postgres' OR to_regclass('wanderful_owner_budget_v1.route_acceptance') IS NOT NULL THEN RAISE EXCEPTION 'One reviewed setup only';END IF;
 IF md5(pg_get_functiondef('wanderful_owner_v1.guard_planning_wave()'::regprocedure))<>'d8b7ecca4776f5ae4346f9b16298da6d' OR (SELECT md5(prosrc) FROM pg_proc WHERE oid='wanderful_owner_budget_v1.guard_totals()'::regprocedure)<>'a7c040b4e65dc3ff986515ec02bb94c9' THEN RAISE EXCEPTION 'Reviewed existing guards required';END IF;
 IF (SELECT coalesce(max(cost),0) FROM wanderful_owner_v1.windows WHERE identity_hash='global' AND scope='wanderful-live-wave-20261003:google')<>12 OR (SELECT coalesce(max(cost),0) FROM wanderful_owner_v1.windows WHERE identity_hash='global' AND scope='wanderful-live-wave-20261003:graphhopper')<>0 OR (SELECT coalesce(max(cost),0) FROM wanderful_owner_v1.windows WHERE identity_hash='global' AND scope='wanderful-live-wave-20261003:requests')<>2 OR EXISTS(SELECT 1 FROM wanderful_owner_v1.leases WHERE released_at IS NULL AND expires_at>clock_timestamp()) THEN RAISE EXCEPTION 'Inactive exact baseline12/0 required';END IF;
 IF NOT EXISTS(SELECT 1 FROM wanderful_owner_budget_v1.generate_content_verification WHERE singleton AND google_used=1 AND result_finished_at IS NOT NULL AND full_research_valid=false AND readback_authorized=false) THEN RAISE EXCEPTION 'Previous job stays consumed';END IF;
END $$;
CREATE TABLE wanderful_owner_budget_v1.route_acceptance (
 phase text PRIMARY KEY CHECK(phase IN ('operator','phone')),
 approval_sha256 text NOT NULL CHECK(approval_sha256 ~ '^[a-f0-9]{64}$'),
 backend_tree text NOT NULL CHECK(backend_tree ~ '^[a-f0-9]{40}$'),
 input_sha256 text NOT NULL CHECK(input_sha256 ~ '^[a-f0-9]{64}$'),
 key_id text NOT NULL REFERENCES wanderful_owner_v1.keys(key_id),
 origin text NOT NULL CHECK(origin='https://backend-zeta-amber-69.vercel.app'),
 created_at timestamptz NOT NULL DEFAULT clock_timestamp(),
 grant_expires_at timestamptz NOT NULL CHECK(grant_expires_at>created_at AND grant_expires_at<=created_at+interval '24 hours'),
 activated_at timestamptz,expires_at timestamptz,
 phone_approval_sha256 text CHECK(phone_approval_sha256 ~ '^[a-f0-9]{64}$'),
 google_used integer NOT NULL DEFAULT 0 CHECK(google_used BETWEEN 0 AND 12),
 graphhopper_used integer NOT NULL DEFAULT 0 CHECK(graphhopper_used BETWEEN 0 AND CASE WHEN phase='operator' THEN 4 ELSE 3 END),
 job_id uuid,claimed_at timestamptz,
 intent_used integer NOT NULL DEFAULT 0 CHECK(intent_used IN (0,1)),
 requests_used integer NOT NULL DEFAULT 0 CHECK(requests_used IN (0,1)),
 intent_lease_id uuid,plan_lease_id uuid,last_provider_lease_id uuid,
 result_payload text CHECK(octet_length(result_payload)<=2097152),
 result_sha256 text CHECK(result_sha256 ~ '^[a-f0-9]{64}$'),
 acceptance_pass boolean,result_finished_at timestamptz,revoked_at timestamptz,
 CHECK((activated_at IS NULL)=(expires_at IS NULL)),
 CHECK(expires_at>activated_at AND expires_at<=activated_at+CASE WHEN phase='operator' THEN interval '10 minutes' ELSE interval '30 minutes' END AND expires_at<=grant_expires_at),
 CHECK((job_id IS NULL)=(claimed_at IS NULL)),
 CHECK((intent_used=0)=(intent_lease_id IS NULL)),CHECK((requests_used=0)=(plan_lease_id IS NULL)),
 CHECK(requests_used<=intent_used),
 CHECK(phase='phone' OR (intent_used=0 AND requests_used=0 AND last_provider_lease_id IS NULL AND phone_approval_sha256 IS NULL)),
 CHECK((result_finished_at IS NULL AND result_payload IS NULL AND result_sha256 IS NULL AND acceptance_pass IS NULL) OR (result_finished_at IS NOT NULL AND result_payload IS NOT NULL AND result_sha256 IS NOT NULL AND acceptance_pass IS NOT NULL)),
 CHECK(acceptance_pass IS DISTINCT FROM true OR COALESCE((google_used>=6 AND graphhopper_used>=1 AND (result_payload::jsonb->>'state')='routed' AND (result_payload::jsonb->'acceptance'->>'hasLicensedPlacePhoto')='true' AND (result_payload::jsonb->'acceptance'->>'sourceAndGeometryValidated')='true' AND (result_payload::jsonb->'acceptance'->>'remoteIntent')='true' AND (result_payload::jsonb->'acceptance'->>'planWithinNativeDeadline')='true' AND (result_payload::jsonb->'acceptance'->>'photoReachabilityVerified')='true'),false))
);
ALTER TABLE wanderful_owner_budget_v1.route_acceptance ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON wanderful_owner_budget_v1.route_acceptance FROM PUBLIC,anon,authenticated,service_role;
CREATE POLICY route_acceptance_runtime ON wanderful_owner_budget_v1.route_acceptance TO wanderful_owner_runtime USING(true) WITH CHECK(true);
GRANT SELECT ON wanderful_owner_budget_v1.route_acceptance TO wanderful_owner_runtime;
GRANT UPDATE(google_used,graphhopper_used,job_id,claimed_at,intent_used,requests_used,intent_lease_id,plan_lease_id,last_provider_lease_id,result_payload,result_sha256,acceptance_pass,result_finished_at) ON wanderful_owner_budget_v1.route_acceptance TO wanderful_owner_runtime;
CREATE FUNCTION wanderful_owner_budget_v1.guard_route_acceptance_write() RETURNS trigger LANGUAGE plpgsql SET search_path=pg_catalog AS $$
DECLARE v wanderful_owner_budget_v1.route_acceptance%ROWTYPE; changed text[];
BEGIN
 PERFORM pg_advisory_xact_lock(78261642489301);
 IF TG_OP IN ('DELETE','TRUNCATE') THEN RAISE EXCEPTION 'Acceptance history immutable';END IF;
 IF TG_OP='INSERT' THEN
  IF current_user<>'postgres' OR NEW.created_at>clock_timestamp() OR NEW.grant_expires_at<=clock_timestamp() OR NEW.google_used<>0 OR NEW.graphhopper_used<>0 OR NEW.job_id IS NOT NULL OR NEW.intent_used<>0 OR NEW.requests_used<>0 OR NEW.result_finished_at IS NOT NULL OR NEW.revoked_at IS NOT NULL OR NEW.last_provider_lease_id IS NOT NULL OR NEW.phone_approval_sha256 IS NOT NULL THEN RAISE EXCEPTION 'Unused reviewed grant only';END IF;
  IF NEW.phase='operator' AND (NEW.activated_at IS NULL OR NEW.activated_at>clock_timestamp() OR NEW.expires_at<=clock_timestamp()) OR NEW.phase='phone' AND NEW.activated_at IS NOT NULL THEN RAISE EXCEPTION 'Operator active, phone dormant only';END IF;
  RETURN NEW;
 END IF;
 IF ROW(NEW.phase,NEW.approval_sha256,NEW.backend_tree,NEW.input_sha256,NEW.key_id,NEW.origin,NEW.created_at,NEW.grant_expires_at) IS DISTINCT FROM ROW(OLD.phase,OLD.approval_sha256,OLD.backend_tree,OLD.input_sha256,OLD.key_id,OLD.origin,OLD.created_at,OLD.grant_expires_at) THEN RAISE EXCEPTION 'Immutable grant identity and ceiling';END IF;
 IF NEW.revoked_at IS DISTINCT FROM OLD.revoked_at THEN
  IF current_user<>'postgres' OR OLD.revoked_at IS NOT NULL OR NEW.revoked_at IS NULL OR to_jsonb(NEW)-'revoked_at' IS DISTINCT FROM to_jsonb(OLD)-'revoked_at' THEN RAISE EXCEPTION 'Irreversible operator revocation only';END IF;RETURN NEW;
 END IF;
 IF NEW.activated_at IS DISTINCT FROM OLD.activated_at OR NEW.expires_at IS DISTINCT FROM OLD.expires_at OR NEW.phone_approval_sha256 IS DISTINCT FROM OLD.phone_approval_sha256 THEN
  SELECT * INTO v FROM wanderful_owner_budget_v1.route_acceptance WHERE phase='operator';
  IF current_user<>'postgres' OR OLD.phase<>'phone' OR OLD.activated_at IS NOT NULL OR OLD.revoked_at IS NOT NULL OR v.acceptance_pass IS DISTINCT FROM true OR v.revoked_at IS NOT NULL OR v.result_finished_at IS NULL OR v.backend_tree<>NEW.backend_tree OR v.approval_sha256<>NEW.approval_sha256 OR v.key_id<>NEW.key_id OR NEW.phone_approval_sha256 IS NULL OR NEW.activated_at IS NULL OR NEW.activated_at>clock_timestamp() OR NEW.expires_at<=clock_timestamp() OR to_jsonb(NEW)-ARRAY['activated_at','expires_at','phone_approval_sha256'] IS DISTINCT FROM to_jsonb(OLD)-ARRAY['activated_at','expires_at','phone_approval_sha256'] THEN RAISE EXCEPTION 'One phone activation only after genuine reviewed operator PASS';END IF;RETURN NEW;
 END IF;
 IF current_user<>'wanderful_owner_runtime' OR OLD.revoked_at IS NOT NULL OR OLD.result_finished_at IS NOT NULL OR OLD.activated_at IS NULL THEN RAISE EXCEPTION 'Active unfinished runtime phase required';END IF;
 IF NEW.result_finished_at IS DISTINCT FROM OLD.result_finished_at THEN
  IF NEW.result_sha256 IS DISTINCT FROM encode(sha256(convert_to(NEW.result_payload,'UTF8')),'hex') OR OLD.job_id IS NULL OR NEW.result_finished_at IS NULL OR NEW.result_finished_at>clock_timestamp() OR NEW.result_finished_at<OLD.claimed_at OR clock_timestamp()>OLD.expires_at+interval '2 minutes' OR (OLD.phase='phone' AND OLD.requests_used<>1) OR to_jsonb(NEW)-ARRAY['result_payload','result_sha256','acceptance_pass','result_finished_at'] IS DISTINCT FROM to_jsonb(OLD)-ARRAY['result_payload','result_sha256','acceptance_pass','result_finished_at'] THEN RAISE EXCEPTION 'Exactly one bounded result';END IF;RETURN NEW;
 END IF;
 IF clock_timestamp()>=OLD.expires_at THEN RAISE EXCEPTION 'Expired phase';END IF;
 IF OLD.phase='operator' AND OLD.job_id IS NULL THEN
  IF NEW.job_id IS NULL OR NEW.claimed_at IS NULL OR NEW.claimed_at>clock_timestamp() OR NEW.claimed_at<OLD.activated_at OR to_jsonb(NEW)-ARRAY['job_id','claimed_at'] IS DISTINCT FROM to_jsonb(OLD)-ARRAY['job_id','claimed_at'] THEN RAISE EXCEPTION 'One untouched operator claim';END IF;RETURN NEW;
 END IF;
 IF OLD.phase='phone' AND OLD.intent_used=0 AND NEW.intent_used=1 THEN
  IF NEW.job_id IS NULL OR NEW.claimed_at IS NULL OR NEW.claimed_at>clock_timestamp() OR NEW.claimed_at<OLD.activated_at OR NEW.intent_lease_id IS NULL OR to_jsonb(NEW)-ARRAY['job_id','claimed_at','intent_used','intent_lease_id'] IS DISTINCT FROM to_jsonb(OLD)-ARRAY['job_id','claimed_at','intent_used','intent_lease_id'] THEN RAISE EXCEPTION 'One native intent';END IF;RETURN NEW;
 END IF;
 IF OLD.phase='phone' AND OLD.intent_used=1 AND OLD.requests_used=0 AND NEW.requests_used=1 THEN
  IF NEW.plan_lease_id IS NULL OR to_jsonb(NEW)-ARRAY['requests_used','plan_lease_id'] IS DISTINCT FROM to_jsonb(OLD)-ARRAY['requests_used','plan_lease_id'] THEN RAISE EXCEPTION 'One native plan';END IF;RETURN NEW;
 END IF;
 IF OLD.job_id IS NULL OR NEW.job_id IS DISTINCT FROM OLD.job_id OR NEW.claimed_at IS DISTINCT FROM OLD.claimed_at THEN RAISE EXCEPTION 'No new/replayed job';END IF;
 IF NEW.google_used=OLD.google_used+1 AND NEW.graphhopper_used=OLD.graphhopper_used THEN changed=ARRAY['google_used','last_provider_lease_id'];
 ELSIF NEW.graphhopper_used=OLD.graphhopper_used+1 AND NEW.google_used=OLD.google_used THEN changed=ARRAY['graphhopper_used','last_provider_lease_id'];
 ELSE RAISE EXCEPTION 'Exactly one paid attempt, no reset/no-op';END IF;
 IF to_jsonb(NEW)-changed IS DISTINCT FROM to_jsonb(OLD)-changed THEN RAISE EXCEPTION 'Reservation cannot alter identity/results';END IF;
 IF OLD.phase='phone' AND (NEW.last_provider_lease_id IS DISTINCT FROM CASE WHEN OLD.requests_used=1 THEN OLD.plan_lease_id ELSE OLD.intent_lease_id END) THEN RAISE EXCEPTION 'Actual phase lease required';END IF;
 RETURN NEW;
END $$;
CREATE TRIGGER route_acceptance_write BEFORE INSERT OR UPDATE OR DELETE ON wanderful_owner_budget_v1.route_acceptance FOR EACH ROW EXECUTE FUNCTION wanderful_owner_budget_v1.guard_route_acceptance_write();
CREATE TRIGGER route_acceptance_no_truncate BEFORE TRUNCATE ON wanderful_owner_budget_v1.route_acceptance FOR EACH STATEMENT EXECUTE FUNCTION wanderful_owner_budget_v1.guard_route_acceptance_write();
CREATE OR REPLACE FUNCTION wanderful_owner_budget_v1.guard_totals() RETURNS trigger LANGUAGE plpgsql SET search_path=pg_catalog AS $$
DECLARE s wanderful_owner_budget_v1.supplement%ROWTYPE; f wanderful_owner_budget_v1.entitlements%ROWTYPE; v wanderful_owner_budget_v1.protocol_verification%ROWTYPE; n wanderful_owner_budget_v1.generate_content_verification%ROWTYPE; g integer;h integer;r integer; ag integer;ah integer; a wanderful_owner_budget_v1.route_acceptance%ROWTYPE;
BEGIN
 IF TG_TABLE_NAME='windows' THEN IF NEW.scope NOT IN ('wanderful-live-wave-20261003:google','wanderful-live-wave-20261003:graphhopper','wanderful-live-wave-20261003:requests') THEN RETURN NULL;END IF;END IF;
 PERFORM pg_advisory_xact_lock(78261642489301);
 SELECT coalesce(sum(google_used),0),coalesce(sum(graphhopper_used),0) INTO ag,ah FROM wanderful_owner_budget_v1.route_acceptance;
 SELECT * INTO s FROM wanderful_owner_budget_v1.supplement WHERE singleton;
 SELECT * INTO f FROM wanderful_owner_budget_v1.entitlements WHERE sequence=2;
 SELECT * INTO v FROM wanderful_owner_budget_v1.protocol_verification WHERE singleton;
 SELECT * INTO n FROM wanderful_owner_budget_v1.generate_content_verification WHERE singleton;
 SELECT COALESCE(max(cost) FILTER(WHERE scope='wanderful-live-wave-20261003:requests'),0),COALESCE(max(cost) FILTER(WHERE scope='wanderful-live-wave-20261003:google'),0),COALESCE(max(cost) FILTER(WHERE scope='wanderful-live-wave-20261003:graphhopper'),0) INTO r,g,h FROM wanderful_owner_v1.windows WHERE identity_hash='global';
 IF r<>2 OR g<>s.baseline_google+s.google_used+COALESCE(f.diagnostic_used,0)+COALESCE(f.google_used,0)+COALESCE(v.google_used,0)+COALESCE(n.google_used,0)+LEAST(ag,4) OR h<>s.baseline_graphhopper+s.graphhopper_used+COALESCE(f.graphhopper_used,0)+ah OR g>16 OR h>10 OR ag>24 OR ah>7 THEN RAISE EXCEPTION 'Cumulative old+all-phase accounting mismatch'; END IF;
 IF s.intent_used=1 AND NOT EXISTS(SELECT 1 FROM wanderful_owner_v1.leases l JOIN wanderful_owner_v1.sessions ss USING(token_hash) WHERE l.lease_id=s.intent_lease_id AND l.scope='intent' AND ss.key_id=s.key_id) THEN RAISE EXCEPTION 'Prior intent link missing';END IF;
 IF s.requests_used=1 AND NOT EXISTS(SELECT 1 FROM wanderful_owner_v1.leases l JOIN wanderful_owner_v1.sessions ss USING(token_hash) WHERE l.lease_id=s.plan_lease_id AND l.scope='intent' AND ss.key_id=s.key_id) THEN RAISE EXCEPTION 'Prior plan link missing';END IF;
 IF f.sequence IS NOT NULL THEN
  IF f.intent_used=1 AND NOT EXISTS(SELECT 1 FROM wanderful_owner_v1.leases l JOIN wanderful_owner_v1.sessions ss USING(token_hash) WHERE l.lease_id=f.intent_lease_id AND l.scope='intent' AND ss.key_id=f.key_id) THEN RAISE EXCEPTION 'Followup intent/key link missing';END IF;
  IF f.requests_used=1 AND NOT EXISTS(SELECT 1 FROM wanderful_owner_v1.leases l JOIN wanderful_owner_v1.sessions ss USING(token_hash) WHERE l.lease_id=f.plan_lease_id AND l.scope='intent' AND ss.key_id=f.key_id) THEN RAISE EXCEPTION 'Followup plan/key link missing';END IF;
 END IF;
 IF TG_TABLE_NAME='supplement' AND TG_OP='UPDATE' THEN
 IF NEW.google_used+NEW.graphhopper_used>OLD.google_used+OLD.graphhopper_used THEN
 IF NOT EXISTS(SELECT 1 FROM wanderful_owner_v1.leases l JOIN wanderful_owner_v1.sessions ss USING(token_hash) JOIN wanderful_owner_v1.keys k ON k.key_id=ss.key_id JOIN wanderful_owner_v1.owners o ON o.installation_id=ss.installation_id WHERE l.lease_id=s.last_provider_lease_id AND ss.key_id=s.key_id AND l.released_at IS NULL AND l.expires_at>clock_timestamp() AND ss.expires_at>clock_timestamp() AND ss.revoked_at IS NULL AND k.revoked_at IS NULL AND o.revoked_at IS NULL) THEN RAISE EXCEPTION 'Prior active provider lease required';END IF;
 END IF;
 END IF;
 IF TG_TABLE_NAME='entitlements' AND TG_OP='UPDATE' THEN
  IF NEW.google_used+NEW.graphhopper_used>OLD.google_used+OLD.graphhopper_used THEN
   IF NOT EXISTS(SELECT 1 FROM wanderful_owner_v1.leases l JOIN wanderful_owner_v1.sessions ss USING(token_hash) JOIN wanderful_owner_v1.keys k ON k.key_id=ss.key_id JOIN wanderful_owner_v1.owners o ON o.installation_id=ss.installation_id WHERE l.lease_id=f.last_provider_lease_id AND ss.key_id=f.key_id AND l.released_at IS NULL AND l.expires_at>clock_timestamp() AND ss.expires_at>clock_timestamp() AND ss.revoked_at IS NULL AND k.revoked_at IS NULL AND o.revoked_at IS NULL) THEN RAISE EXCEPTION 'Actual active native provider lease required';END IF;
  END IF;
 END IF;
 IF EXISTS(SELECT 1 FROM wanderful_owner_budget_v1.route_acceptance) THEN
  IF (SELECT count(*) FROM wanderful_owner_budget_v1.route_acceptance)<>2 OR (SELECT count(DISTINCT ROW(approval_sha256,backend_tree,input_sha256,key_id,origin,grant_expires_at)) FROM wanderful_owner_budget_v1.route_acceptance)<>1 THEN RAISE EXCEPTION 'Exactly two matched acceptance phases';END IF;
 END IF;
 FOR a IN SELECT * FROM wanderful_owner_budget_v1.route_acceptance WHERE phase='phone' LOOP
  IF a.intent_used=1 AND NOT EXISTS(SELECT 1 FROM wanderful_owner_v1.leases l JOIN wanderful_owner_v1.sessions ss USING(token_hash) WHERE l.lease_id=a.intent_lease_id AND ss.key_id=a.key_id AND l.scope='intent') OR a.requests_used=1 AND NOT EXISTS(SELECT 1 FROM wanderful_owner_v1.leases l JOIN wanderful_owner_v1.sessions ss USING(token_hash) WHERE l.lease_id=a.plan_lease_id AND ss.key_id=a.key_id AND l.scope='intent') THEN RAISE EXCEPTION 'Real native lease links required';END IF;
  IF TG_TABLE_NAME='route_acceptance' AND TG_OP='UPDATE' THEN
  IF NEW.phase='phone' AND NEW.google_used+NEW.graphhopper_used>OLD.google_used+OLD.graphhopper_used THEN
   IF NOT EXISTS(SELECT 1 FROM wanderful_owner_v1.leases l JOIN wanderful_owner_v1.sessions ss USING(token_hash) JOIN wanderful_owner_v1.keys k ON k.key_id=ss.key_id JOIN wanderful_owner_v1.owners o ON o.installation_id=ss.installation_id WHERE l.lease_id=a.last_provider_lease_id AND ss.key_id=a.key_id AND l.released_at IS NULL AND l.expires_at>clock_timestamp() AND ss.expires_at>clock_timestamp() AND ss.revoked_at IS NULL AND k.revoked_at IS NULL AND o.revoked_at IS NULL) THEN RAISE EXCEPTION 'Live native lease required for paid IO';END IF;
  END IF;
  END IF;
 END LOOP;
 RETURN NULL;
END $$;
CREATE CONSTRAINT TRIGGER route_acceptance_totals AFTER INSERT OR UPDATE ON wanderful_owner_budget_v1.route_acceptance DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION wanderful_owner_budget_v1.guard_totals();
REVOKE ALL ON FUNCTION wanderful_owner_budget_v1.guard_route_acceptance_write() FROM PUBLIC,anon,authenticated,service_role;
COMMIT;
