-- Offline proposal only: one selection11Google/3GraphHopper acceptance.
-- Actual32/11 stays immutable. Backend43/14, phone12/3, total55/17.
-- Original global16Google/10GraphHopper is unchanged; additive51Google/7GraphHopper.
BEGIN;
SELECT pg_advisory_xact_lock(78261642489301);
DO $$ BEGIN
 IF current_user<>'postgres' OR (SELECT md5(prosrc) FROM pg_proc WHERE oid='wanderful_owner_budget_v1.guard_route_acceptance_write()'::regprocedure)<>'5eb6aa6b72f33523378a3510a199bbe6' OR (SELECT md5(prosrc) FROM pg_proc WHERE oid='wanderful_owner_budget_v1.guard_totals()'::regprocedure)<>'73858db70f0109e7a21f5c44e2b15738' OR md5(pg_get_functiondef('wanderful_owner_v1.guard_planning_wave()'::regprocedure))<>'d8b7ecca4776f5ae4346f9b16298da6d' THEN RAISE EXCEPTION 'Exact reviewed continuation guards required';END IF;
 IF (SELECT count(*) FROM wanderful_owner_budget_v1.route_acceptance)<>7 OR NOT EXISTS(SELECT 1 FROM wanderful_owner_budget_v1.route_acceptance WHERE phase='operator' AND google_used=2 AND graphhopper_used=1 AND acceptance_pass=false AND result_finished_at IS NOT NULL AND result_sha256='b627ac2321403a3747b3f8222261890859acab7a7df3de37dce5ba7fa32532b4' AND revoked_at IS NULL AND grant_expires_at>clock_timestamp()) OR NOT EXISTS(SELECT 1 FROM wanderful_owner_budget_v1.route_acceptance WHERE phase='continuation' AND google_used=7 AND graphhopper_used=1 AND acceptance_pass=false AND result_finished_at IS NOT NULL AND result_sha256='c40c9e82ce621cb0773e16cb7c4b25be68481edd7e03c8e013d52a3f86b52a7d' AND revoked_at IS NULL AND grant_expires_at>clock_timestamp()) OR NOT EXISTS(SELECT 1 FROM wanderful_owner_budget_v1.route_acceptance WHERE phase='completion' AND google_used=3 AND graphhopper_used=1 AND acceptance_pass=false AND result_finished_at IS NOT NULL AND result_sha256='0a91594efdbd171c8a13140ceb6e5e4bf4ef7e3912ff0107b5e07f613e285906' AND revoked_at IS NULL AND grant_expires_at>clock_timestamp()) OR NOT EXISTS(SELECT 1 FROM wanderful_owner_budget_v1.route_acceptance WHERE phase='source_read' AND google_used=6 AND graphhopper_used=2 AND acceptance_pass=false AND result_finished_at IS NOT NULL AND result_sha256='f5576dfe31e6c6636aea2a826c4352f97c7763daf445d0474485ce61f5d35f69' AND revoked_at IS NULL AND grant_expires_at>clock_timestamp()) OR NOT EXISTS(SELECT 1 FROM wanderful_owner_budget_v1.route_acceptance WHERE phase='revision' AND google_used=7 AND graphhopper_used=3 AND acceptance_pass=false AND result_finished_at IS NOT NULL AND result_sha256='cefd52de281a1d99cb0d29dc8a1d1261f944d45ac04e9ed64047873044b4369c' AND revoked_at IS NULL AND grant_expires_at>clock_timestamp()) OR NOT EXISTS(SELECT 1 FROM wanderful_owner_budget_v1.route_acceptance WHERE phase='geometry' AND google_used=7 AND graphhopper_used=3 AND acceptance_pass=false AND result_finished_at IS NOT NULL AND result_sha256='50c59769365844865e1c15867a1a39b8f2e5a9ee0eec307cb0b22c2b15c98d58' AND revoked_at IS NULL AND grant_expires_at>clock_timestamp()) OR NOT EXISTS(SELECT 1 FROM wanderful_owner_budget_v1.route_acceptance WHERE phase='phone' AND activated_at IS NULL AND google_used=0 AND graphhopper_used=0 AND job_id IS NULL AND revoked_at IS NULL) THEN RAISE EXCEPTION 'Exact spent2/1 plus7/1 plus3/1 plus6/2 plus7/3 plus7/3 and dormant phone required';END IF;
 IF (SELECT coalesce(max(cost),0) FROM wanderful_owner_v1.windows WHERE identity_hash='global' AND scope='wanderful-live-wave-20261003:google')<>16 OR (SELECT coalesce(max(cost),0) FROM wanderful_owner_v1.windows WHERE identity_hash='global' AND scope='wanderful-live-wave-20261003:graphhopper')<>10 OR (SELECT coalesce(max(cost),0) FROM wanderful_owner_v1.windows WHERE identity_hash='global' AND scope='wanderful-live-wave-20261003:requests')<>2 OR EXISTS(SELECT 1 FROM wanderful_owner_v1.leases WHERE released_at IS NULL AND expires_at>clock_timestamp()) THEN RAISE EXCEPTION 'Exact inactive baseline16/10 required';END IF;
 IF (SELECT baseline_graphhopper+graphhopper_used FROM wanderful_owner_budget_v1.supplement WHERE singleton) IS DISTINCT FROM 0 OR (SELECT graphhopper_used FROM wanderful_owner_budget_v1.entitlements WHERE sequence=2) IS DISTINCT FROM 0 THEN RAISE EXCEPTION 'Exactly zero non-acceptance GraphHopper baseline required';END IF;
 IF EXISTS(SELECT 1 FROM wanderful_owner_budget_v1.route_acceptance WHERE grant_expires_at IS DISTINCT FROM TIMESTAMPTZ '2026-10-14T14:07:20.536Z' OR result_payload IS NOT NULL AND result_sha256 IS DISTINCT FROM encode(sha256(convert_to(result_payload,'UTF8')),'hex')) THEN RAISE EXCEPTION 'Unchanged fixed grant and exact result bytes required';END IF;
END $$;
ALTER TABLE wanderful_owner_budget_v1.route_acceptance DROP CONSTRAINT route_acceptance_phase_check;
ALTER TABLE wanderful_owner_budget_v1.route_acceptance ADD CONSTRAINT route_acceptance_phase_check CHECK(phase IN ('operator','phone','continuation','completion','source_read','revision','geometry','selection'));
ALTER TABLE wanderful_owner_budget_v1.route_acceptance ADD CONSTRAINT route_acceptance_selection_caps CHECK(phase<>'selection' OR (google_used<=11 AND graphhopper_used<=3 AND expires_at<=activated_at+interval '9 minutes'));
CREATE OR REPLACE FUNCTION wanderful_owner_budget_v1.guard_route_acceptance_write() RETURNS trigger LANGUAGE plpgsql SET search_path=pg_catalog AS $$
DECLARE v wanderful_owner_budget_v1.route_acceptance%ROWTYPE; changed text[];
BEGIN
 PERFORM pg_advisory_xact_lock(78261642489301);
 IF TG_OP IN ('DELETE','TRUNCATE') THEN RAISE EXCEPTION 'Acceptance history immutable';END IF;
 IF TG_OP='INSERT' THEN
  SELECT * INTO v FROM wanderful_owner_budget_v1.route_acceptance WHERE phase='geometry';
  IF NEW.phase<>'selection' OR v.result_sha256 IS DISTINCT FROM '50c59769365844865e1c15867a1a39b8f2e5a9ee0eec307cb0b22c2b15c98d58' OR v.revoked_at IS NOT NULL OR v.acceptance_pass IS DISTINCT FROM false OR v.google_used<>7 OR v.graphhopper_used<>3 OR NEW.key_id<>v.key_id OR NEW.origin<>v.origin OR NEW.input_sha256<>v.input_sha256 OR NEW.grant_expires_at<>v.grant_expires_at OR EXISTS(SELECT 1 FROM wanderful_owner_budget_v1.route_acceptance WHERE backend_tree=NEW.backend_tree OR approval_sha256=NEW.approval_sha256 OR revoked_at IS NOT NULL) THEN RAISE EXCEPTION 'One new exact-source selection job after consumed geometry only';END IF;
  IF current_user<>'postgres' OR NEW.created_at>clock_timestamp() OR NEW.grant_expires_at<=clock_timestamp() OR NEW.google_used<>0 OR NEW.graphhopper_used<>0 OR NEW.job_id IS NOT NULL OR NEW.intent_used<>0 OR NEW.requests_used<>0 OR NEW.result_finished_at IS NOT NULL OR NEW.revoked_at IS NOT NULL OR NEW.last_provider_lease_id IS NOT NULL OR NEW.phone_approval_sha256 IS NOT NULL THEN RAISE EXCEPTION 'Unused reviewed grant only';END IF;
  IF NEW.phase IN ('operator','continuation','completion','source_read','revision','geometry','selection') AND (NEW.activated_at IS NULL OR NEW.activated_at>clock_timestamp() OR NEW.expires_at<=clock_timestamp()) OR NEW.phase='phone' AND NEW.activated_at IS NOT NULL THEN RAISE EXCEPTION 'Operator active, phone dormant only';END IF;
  RETURN NEW;
 END IF;
 IF ROW(NEW.phase,NEW.approval_sha256,NEW.backend_tree,NEW.input_sha256,NEW.key_id,NEW.origin,NEW.created_at,NEW.grant_expires_at) IS DISTINCT FROM ROW(OLD.phase,OLD.approval_sha256,OLD.backend_tree,OLD.input_sha256,OLD.key_id,OLD.origin,OLD.created_at,OLD.grant_expires_at) THEN RAISE EXCEPTION 'Immutable grant identity and ceiling';END IF;
 IF NEW.revoked_at IS DISTINCT FROM OLD.revoked_at THEN
  IF current_user<>'postgres' OR OLD.revoked_at IS NOT NULL OR NEW.revoked_at IS NULL OR to_jsonb(NEW)-'revoked_at' IS DISTINCT FROM to_jsonb(OLD)-'revoked_at' THEN RAISE EXCEPTION 'Irreversible operator revocation only';END IF;RETURN NEW;
 END IF;
 IF NEW.activated_at IS DISTINCT FROM OLD.activated_at OR NEW.expires_at IS DISTINCT FROM OLD.expires_at OR NEW.phone_approval_sha256 IS DISTINCT FROM OLD.phone_approval_sha256 THEN
  SELECT * INTO v FROM wanderful_owner_budget_v1.route_acceptance WHERE phase='selection';
  IF current_user<>'postgres' OR OLD.phase<>'phone' OR OLD.activated_at IS NOT NULL OR OLD.revoked_at IS NOT NULL OR v.acceptance_pass IS DISTINCT FROM true OR v.revoked_at IS NOT NULL OR v.result_finished_at IS NULL OR v.phase IS NULL OR v.key_id<>NEW.key_id OR EXISTS(SELECT 1 FROM wanderful_owner_budget_v1.route_acceptance WHERE phase IN ('operator','continuation','completion','source_read','revision','geometry') AND revoked_at IS NOT NULL) OR NEW.phone_approval_sha256 IS NULL OR NEW.activated_at IS NULL OR NEW.activated_at>clock_timestamp() OR NEW.expires_at<=clock_timestamp() OR to_jsonb(NEW)-ARRAY['activated_at','expires_at','phone_approval_sha256'] IS DISTINCT FROM to_jsonb(OLD)-ARRAY['activated_at','expires_at','phone_approval_sha256'] THEN RAISE EXCEPTION 'One phone activation only after genuine reviewed operator PASS';END IF;RETURN NEW;
 END IF;
 IF current_user<>'wanderful_owner_runtime' OR OLD.revoked_at IS NOT NULL OR OLD.result_finished_at IS NOT NULL OR OLD.activated_at IS NULL THEN RAISE EXCEPTION 'Active unfinished runtime phase required';END IF;
 IF NEW.result_finished_at IS DISTINCT FROM OLD.result_finished_at THEN
  IF NEW.result_sha256 IS DISTINCT FROM encode(sha256(convert_to(NEW.result_payload,'UTF8')),'hex') OR OLD.job_id IS NULL OR NEW.result_finished_at IS NULL OR NEW.result_finished_at>clock_timestamp() OR NEW.result_finished_at<OLD.claimed_at OR clock_timestamp()>OLD.expires_at+interval '2 minutes' OR (OLD.phase='phone' AND OLD.requests_used<>1) OR to_jsonb(NEW)-ARRAY['result_payload','result_sha256','acceptance_pass','result_finished_at'] IS DISTINCT FROM to_jsonb(OLD)-ARRAY['result_payload','result_sha256','acceptance_pass','result_finished_at'] THEN RAISE EXCEPTION 'Exactly one bounded result';END IF;RETURN NEW;
 END IF;
 IF clock_timestamp()>=OLD.expires_at THEN RAISE EXCEPTION 'Expired phase';END IF;
 IF OLD.phase IN ('operator','continuation','completion','source_read','revision','geometry','selection') AND OLD.job_id IS NULL THEN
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
 IF r<>2 OR g<>s.baseline_google+s.google_used+COALESCE(f.diagnostic_used,0)+COALESCE(f.google_used,0)+COALESCE(v.google_used,0)+COALESCE(n.google_used,0)+LEAST(ag,4) OR h<>s.baseline_graphhopper+s.graphhopper_used+COALESCE(f.graphhopper_used,0)+LEAST(ah,10) OR g>16 OR h>10 OR ag>55 OR ah>17 THEN RAISE EXCEPTION 'Cumulative old+all-phase accounting mismatch'; END IF;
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
  IF (SELECT count(*) FROM wanderful_owner_budget_v1.route_acceptance WHERE phase IN ('operator','phone'))<>2 OR (SELECT count(DISTINCT ROW(approval_sha256,backend_tree,input_sha256,key_id,origin,grant_expires_at)) FROM wanderful_owner_budget_v1.route_acceptance WHERE phase IN ('operator','phone'))<>1 THEN RAISE EXCEPTION 'Exactly two matched acceptance phases';END IF;
 END IF;
 IF (SELECT coalesce(sum(google_used),0) FROM wanderful_owner_budget_v1.route_acceptance WHERE phase IN ('operator','continuation'))>12 OR (SELECT coalesce(sum(graphhopper_used),0) FROM wanderful_owner_budget_v1.route_acceptance WHERE phase IN ('operator','continuation'))>4 THEN RAISE EXCEPTION 'Backend total remains12Google/4GraphHopper';END IF;
 IF (SELECT coalesce(sum(google_used),0) FROM wanderful_owner_budget_v1.route_acceptance WHERE phase IN ('operator','continuation','completion'))>19 OR (SELECT coalesce(sum(graphhopper_used),0) FROM wanderful_owner_budget_v1.route_acceptance WHERE phase IN ('operator','continuation','completion'))>4 THEN RAISE EXCEPTION 'Backend total19Google/4GraphHopper';END IF;
 IF (SELECT coalesce(sum(google_used),0) FROM wanderful_owner_budget_v1.route_acceptance WHERE phase IN ('operator','continuation','completion','source_read'))>22 OR (SELECT coalesce(sum(graphhopper_used),0) FROM wanderful_owner_budget_v1.route_acceptance WHERE phase IN ('operator','continuation','completion','source_read'))>5 THEN RAISE EXCEPTION 'Backend total22Google/5GraphHopper';END IF;
 IF (SELECT coalesce(sum(google_used),0) FROM wanderful_owner_budget_v1.route_acceptance WHERE phase IN ('operator','continuation','completion','source_read','revision'))>30 OR (SELECT coalesce(sum(graphhopper_used),0) FROM wanderful_owner_budget_v1.route_acceptance WHERE phase IN ('operator','continuation','completion','source_read','revision'))>8 THEN RAISE EXCEPTION 'Backend total30Google/8GraphHopper';END IF;
 IF (SELECT coalesce(sum(google_used),0) FROM wanderful_owner_budget_v1.route_acceptance WHERE phase IN ('operator','continuation','completion','source_read','revision','geometry'))>37 OR (SELECT coalesce(sum(graphhopper_used),0) FROM wanderful_owner_budget_v1.route_acceptance WHERE phase IN ('operator','continuation','completion','source_read','revision','geometry'))>11 THEN RAISE EXCEPTION 'Backend total37Google/11GraphHopper';END IF;
 IF (SELECT coalesce(sum(google_used),0) FROM wanderful_owner_budget_v1.route_acceptance WHERE phase<>'phone')>43 OR (SELECT coalesce(sum(graphhopper_used),0) FROM wanderful_owner_budget_v1.route_acceptance WHERE phase<>'phone')>14 THEN RAISE EXCEPTION 'Backend total43Google/14GraphHopper';END IF;
 IF EXISTS(SELECT 1 FROM wanderful_owner_budget_v1.route_acceptance c JOIN wanderful_owner_budget_v1.route_acceptance o ON o.phase='operator' WHERE c.phase IN ('continuation','completion','source_read','revision','geometry','selection') AND (c.key_id<>o.key_id OR c.origin<>o.origin OR c.input_sha256<>o.input_sha256 OR c.grant_expires_at<>o.grant_expires_at)) THEN RAISE EXCEPTION 'Continuation cannot renew or change parent binding';END IF;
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
COMMIT;
