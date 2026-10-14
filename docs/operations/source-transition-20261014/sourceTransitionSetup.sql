-- OFFLINE PROPOSAL ONLY. Fresh diagnostic2Google/0GraphHopper, no route/phone PASS.
-- Existing cumulative63/21 and75/24 caps and all prior results remain unchanged.
BEGIN;
SELECT pg_advisory_xact_lock(78261642489301);
DO $check$ BEGIN
 IF current_user<>'postgres' OR (SELECT md5(prosrc) FROM pg_proc WHERE oid='wanderful_owner_budget_v1.guard_route_acceptance_write()'::regprocedure)<>'e95d3615f6fb339bff8e5ca99507e21e' OR (SELECT md5(prosrc) FROM pg_proc WHERE oid='wanderful_owner_budget_v1.guard_totals()'::regprocedure)<>'a333b477c4ae61a1ddd26667f6878e39' OR md5(pg_get_functiondef('wanderful_owner_v1.guard_planning_wave()'::regprocedure))<>'d8b7ecca4776f5ae4346f9b16298da6d' THEN RAISE EXCEPTION 'Exact reviewed guards required';END IF;
 IF (SELECT count(*) FROM wanderful_owner_budget_v1.route_acceptance)<>13 OR (SELECT md5(jsonb_agg(to_jsonb(a) ORDER BY phase)::text) FROM wanderful_owner_budget_v1.route_acceptance a) IS DISTINCT FROM '6243e07164100a708a3594b46fc771a0' THEN RAISE EXCEPTION 'Exact immutable thirteen-row history required';END IF;
 IF EXISTS(SELECT 1 FROM wanderful_owner_budget_v1.route_acceptance WHERE grant_expires_at IS DISTINCT FROM TIMESTAMPTZ '2026-10-14T14:07:20.536Z' OR result_payload IS NOT NULL AND result_sha256 IS DISTINCT FROM encode(sha256(convert_to(result_payload,'UTF8')),'hex')) THEN RAISE EXCEPTION 'Unchanged fixed grant and exact result bytes required';END IF;
 IF (SELECT sum(google_used) FROM wanderful_owner_budget_v1.route_acceptance)<>55 OR (SELECT sum(graphhopper_used) FROM wanderful_owner_budget_v1.route_acceptance)<>19 OR NOT EXISTS(SELECT 1 FROM wanderful_owner_budget_v1.route_acceptance WHERE phase='phone' AND activated_at IS NULL AND job_id IS NULL AND google_used=0 AND graphhopper_used=0 AND revoked_at IS NULL) THEN RAISE EXCEPTION 'Exact55/19 baseline and dormant phone required';END IF;
 IF (SELECT cost FROM wanderful_owner_v1.windows WHERE identity_hash='global' AND scope='wanderful-live-wave-20261003:google') IS DISTINCT FROM 16 OR (SELECT cost FROM wanderful_owner_v1.windows WHERE identity_hash='global' AND scope='wanderful-live-wave-20261003:graphhopper') IS DISTINCT FROM 10 OR (SELECT cost FROM wanderful_owner_v1.windows WHERE identity_hash='global' AND scope='wanderful-live-wave-20261003:requests') IS DISTINCT FROM 2 OR EXISTS(SELECT 1 FROM wanderful_owner_v1.leases WHERE released_at IS NULL AND expires_at>clock_timestamp()) THEN RAISE EXCEPTION 'Exact inactive global16/10/2 baseline required';END IF;
END $check$;
ALTER TABLE wanderful_owner_budget_v1.route_acceptance DROP CONSTRAINT route_acceptance_phase_check;
ALTER TABLE wanderful_owner_budget_v1.route_acceptance ADD CONSTRAINT route_acceptance_phase_check CHECK(phase IN ('operator','phone','continuation','completion','source_read','revision','geometry','selection','stage_budget','source_context','itinerary_metrics','intent_contract','route_correction','source_transition'));
ALTER TABLE wanderful_owner_budget_v1.route_acceptance ADD CONSTRAINT route_acceptance_source_transition_caps CHECK(phase<>'source_transition' OR (input_sha256='91c07096f6ada7fc498921f36683a6616d8cc2ef78350f8f0011e6a4b39e415c' AND google_used<=2 AND graphhopper_used=0 AND intent_used=0 AND requests_used=0 AND acceptance_pass IS DISTINCT FROM true AND expires_at<=activated_at+interval '9 minutes'));
-- Two exact-source edits only. The cumulative guard and the route-only phone
-- selector stay byte-identical. Unknown function bodies fail before any DDL.
DO $patch$ DECLARE src text; changed text; definition text; BEGIN
 SELECT prosrc,pg_get_functiondef(oid) INTO src,definition FROM pg_proc WHERE oid='wanderful_owner_budget_v1.guard_route_acceptance_write()'::regprocedure;
 IF md5(src)<>'e95d3615f6fb339bff8e5ca99507e21e' THEN RAISE EXCEPTION 'Reviewed write source required';END IF;
 changed=replace(src,E' IF TG_OP=''INSERT'' THEN\n',E' IF TG_OP=''INSERT'' THEN\n'||$branch$  IF NEW.phase='source_transition' THEN
   SELECT * INTO v FROM wanderful_owner_budget_v1.route_acceptance WHERE phase='route_correction';
   IF current_user<>'postgres' OR v.phase IS NULL OR v.result_sha256 IS DISTINCT FROM '1b38caa4b258edc088a9fc7e31d749bb2fe74badb699c930dbd7759ad91ff09f' OR v.acceptance_pass IS DISTINCT FROM false OR v.result_finished_at IS NULL OR v.google_used<>3 OR v.graphhopper_used<>1 OR v.revoked_at IS NOT NULL OR NEW.key_id<>v.key_id OR NEW.origin<>v.origin OR NEW.grant_expires_at<>v.grant_expires_at OR NEW.input_sha256<>'91c07096f6ada7fc498921f36683a6616d8cc2ef78350f8f0011e6a4b39e415c' OR EXISTS(SELECT 1 FROM wanderful_owner_budget_v1.route_acceptance WHERE backend_tree=NEW.backend_tree OR approval_sha256=NEW.approval_sha256 OR revoked_at IS NOT NULL) THEN RAISE EXCEPTION 'One fresh bound diagnostic after exact spent route correction only';END IF;
   IF NEW.created_at>clock_timestamp() OR NEW.activated_at IS NULL OR NEW.activated_at>clock_timestamp() OR NEW.expires_at IS NULL OR NEW.expires_at<clock_timestamp()+interval '150 seconds' OR NEW.expires_at>NEW.activated_at+interval '9 minutes' OR NEW.expires_at>NEW.grant_expires_at OR NEW.google_used<>0 OR NEW.graphhopper_used<>0 OR NEW.intent_used<>0 OR NEW.requests_used<>0 OR NEW.job_id IS NOT NULL OR NEW.claimed_at IS NOT NULL OR NEW.result_payload IS NOT NULL OR NEW.result_sha256 IS NOT NULL OR NEW.result_finished_at IS NOT NULL OR NEW.acceptance_pass IS NOT NULL OR NEW.revoked_at IS NOT NULL OR NEW.phone_approval_sha256 IS NOT NULL OR NEW.intent_lease_id IS NOT NULL OR NEW.plan_lease_id IS NOT NULL OR NEW.last_provider_lease_id IS NOT NULL THEN RAISE EXCEPTION 'Unused diagnostic with full job and receipt reserve only';END IF;
   RETURN NEW;
  END IF;
$branch$);
 changed=replace(changed,'''intent_contract'',''route_correction'') AND OLD.job_id IS NULL','''intent_contract'',''route_correction'',''source_transition'') AND OLD.job_id IS NULL');
 IF md5(changed)<>'ccb263b21cd87cd1ee8fba915a72377c' THEN RAISE EXCEPTION 'Exact diagnostic write patch required';END IF;
 EXECUTE replace(definition,src,changed);
END $patch$;
COMMIT;
