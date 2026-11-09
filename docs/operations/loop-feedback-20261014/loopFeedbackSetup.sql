-- OFFLINE PROPOSAL ONLY. Fresh loop feedback acceptance12Google/3GraphHopper. NO phone activation.
-- Proposed cumulative75/25 and87/28; all fifteen prior rows/grants/results unchanged.
BEGIN;
SELECT pg_advisory_xact_lock(78261642489301);
DO $check$ BEGIN
 IF current_user<>'postgres' OR (SELECT md5(prosrc) FROM pg_proc WHERE oid='wanderful_owner_budget_v1.guard_route_acceptance_write()'::regprocedure)<>'9fc570e29d5b589feb94ae05157a914d' OR (SELECT md5(prosrc) FROM pg_proc WHERE oid='wanderful_owner_budget_v1.guard_totals()'::regprocedure)<>'50e19384df1cfce4750c6af1a26ea2ec' OR md5(pg_get_functiondef('wanderful_owner_v1.guard_planning_wave()'::regprocedure))<>'d8b7ecca4776f5ae4346f9b16298da6d' THEN RAISE EXCEPTION 'Exact reviewed guards required';END IF;
 IF (SELECT count(*) FROM wanderful_owner_budget_v1.route_acceptance)<>15 OR (SELECT md5(jsonb_agg(to_jsonb(a) ORDER BY phase)::text) FROM wanderful_owner_budget_v1.route_acceptance a WHERE phase<>'full_route') IS DISTINCT FROM 'bb258a74c1ec715c3b5c94bc1ef62aea' OR (SELECT md5(to_jsonb(a)::text) FROM wanderful_owner_budget_v1.route_acceptance a WHERE phase='full_route') IS DISTINCT FROM '3063d38fca3cd1fa4e914ebe40fd8594' THEN RAISE EXCEPTION 'Exact immutable fifteen-row history required';END IF;
 IF EXISTS(SELECT 1 FROM wanderful_owner_budget_v1.route_acceptance WHERE grant_expires_at IS DISTINCT FROM CASE WHEN phase='full_route' THEN TIMESTAMPTZ '2026-10-14T16:00:00.000Z' ELSE TIMESTAMPTZ '2026-10-14T14:07:20.536Z' END OR result_payload IS NOT NULL AND result_sha256 IS DISTINCT FROM encode(sha256(convert_to(result_payload,'UTF8')),'hex')) THEN RAISE EXCEPTION 'Unchanged fixed grant and exact result bytes required';END IF;
 IF (SELECT sum(google_used) FROM wanderful_owner_budget_v1.route_acceptance)<>63 OR (SELECT sum(graphhopper_used) FROM wanderful_owner_budget_v1.route_acceptance)<>22 OR NOT EXISTS(SELECT 1 FROM wanderful_owner_budget_v1.route_acceptance WHERE phase='phone' AND activated_at IS NULL AND job_id IS NULL AND google_used=0 AND graphhopper_used=0 AND revoked_at IS NULL) THEN RAISE EXCEPTION 'Exact63/22 baseline and dormant phone required';END IF;
 IF (SELECT cost FROM wanderful_owner_v1.windows WHERE identity_hash='global' AND scope='wanderful-live-wave-20261003:google') IS DISTINCT FROM 16 OR (SELECT cost FROM wanderful_owner_v1.windows WHERE identity_hash='global' AND scope='wanderful-live-wave-20261003:graphhopper') IS DISTINCT FROM 10 OR (SELECT cost FROM wanderful_owner_v1.windows WHERE identity_hash='global' AND scope='wanderful-live-wave-20261003:requests') IS DISTINCT FROM 2 OR EXISTS(SELECT 1 FROM wanderful_owner_v1.leases WHERE released_at IS NULL AND expires_at>clock_timestamp()) THEN RAISE EXCEPTION 'Exact inactive global16/10/2 baseline required';END IF;
END $check$;
-- Same18:00Berlin deadline as full_route; all fifteen old rows remain unchanged.
ALTER TABLE wanderful_owner_budget_v1.route_acceptance DROP CONSTRAINT route_acceptance_phase_check;
ALTER TABLE wanderful_owner_budget_v1.route_acceptance ADD CONSTRAINT route_acceptance_phase_check CHECK(phase IN ('operator','phone','continuation','completion','source_read','revision','geometry','selection','stage_budget','source_context','itinerary_metrics','intent_contract','route_correction','source_transition','full_route','loop_feedback'));
ALTER TABLE wanderful_owner_budget_v1.route_acceptance ADD CONSTRAINT route_acceptance_loop_feedback_caps CHECK(phase<>'loop_feedback' OR (google_used<=12 AND graphhopper_used<=3 AND intent_used=0 AND requests_used=0 AND input_sha256='c73a3a6d32bfc825adc77726803a5a2217450857c0cc5d262ef68cb2898dafae' AND grant_expires_at=TIMESTAMPTZ '2026-10-14T16:00:00.000Z' AND expires_at<=activated_at+interval '9 minutes'));
DO $patch$ DECLARE src text; changed text; definition text; BEGIN
 SELECT prosrc,pg_get_functiondef(oid) INTO src,definition FROM pg_proc WHERE oid='wanderful_owner_budget_v1.guard_route_acceptance_write()'::regprocedure;
 IF md5(src)<>'9fc570e29d5b589feb94ae05157a914d' THEN RAISE EXCEPTION 'Exact prior write guard required';END IF;
 changed=replace(src,E' IF TG_OP=''INSERT'' THEN\n',E' IF TG_OP=''INSERT'' THEN\n'||$branch$  IF NEW.phase='loop_feedback' THEN
   SELECT * INTO v FROM wanderful_owner_budget_v1.route_acceptance WHERE phase='full_route';
   IF current_user<>'postgres' OR v.phase IS NULL OR v.result_sha256 IS DISTINCT FROM '1afdc96a475d0218b239e0d06a435fd60b2cb9db53269937b438c924b56a024c' OR v.acceptance_pass IS DISTINCT FROM false OR v.result_finished_at IS NULL OR v.google_used<>6 OR v.graphhopper_used<>3 OR v.revoked_at IS NOT NULL OR NEW.key_id<>v.key_id OR NEW.origin<>v.origin OR NEW.grant_expires_at IS DISTINCT FROM TIMESTAMPTZ '2026-10-14T16:00:00.000Z' OR NEW.input_sha256<>'c73a3a6d32bfc825adc77726803a5a2217450857c0cc5d262ef68cb2898dafae' OR EXISTS(SELECT 1 FROM wanderful_owner_budget_v1.route_acceptance WHERE backend_tree=NEW.backend_tree OR approval_sha256=NEW.approval_sha256 OR revoked_at IS NOT NULL) THEN RAISE EXCEPTION 'One separately approved loop feedback acceptance after exact full route FAIL only';END IF;
   IF NEW.created_at>clock_timestamp() OR NEW.activated_at IS NULL OR NEW.activated_at>clock_timestamp() OR NEW.expires_at IS NULL OR NEW.expires_at<clock_timestamp()+interval '270 seconds' OR NEW.expires_at>NEW.activated_at+interval '9 minutes' OR NEW.expires_at>NEW.grant_expires_at OR NEW.google_used<>0 OR NEW.graphhopper_used<>0 OR NEW.intent_used<>0 OR NEW.requests_used<>0 OR NEW.job_id IS NOT NULL OR NEW.claimed_at IS NOT NULL OR NEW.result_payload IS NOT NULL OR NEW.result_sha256 IS NOT NULL OR NEW.result_finished_at IS NOT NULL OR NEW.acceptance_pass IS NOT NULL OR NEW.revoked_at IS NOT NULL OR NEW.phone_approval_sha256 IS NOT NULL OR NEW.intent_lease_id IS NOT NULL OR NEW.plan_lease_id IS NOT NULL OR NEW.last_provider_lease_id IS NOT NULL THEN RAISE EXCEPTION 'Unused loop feedback with complete job and receipt reserve only';END IF;
   RETURN NEW;
  END IF;
$branch$);
 changed=replace(changed,'''source_transition'',''full_route'') AND OLD.job_id IS NULL','''source_transition'',''full_route'',''loop_feedback'') AND OLD.job_id IS NULL');
 IF md5(changed)<>'e23538423a070f85a8d7d89b0f5fc040' THEN RAISE EXCEPTION 'Exact new write guard required';END IF;
 EXECUTE replace(definition,src,changed);
 SELECT prosrc,pg_get_functiondef(oid) INTO src,definition FROM pg_proc WHERE oid='wanderful_owner_budget_v1.guard_totals()'::regprocedure;
 IF md5(src)<>'50e19384df1cfce4750c6af1a26ea2ec' THEN RAISE EXCEPTION 'Exact prior totals guard required';END IF;
 changed=replace(src,'ag>81 OR ah>25','ag>87 OR ah>28');
 changed=replace(changed,'WHERE phase<>''phone'')>69','WHERE phase<>''phone'')>75');
 changed=replace(changed,'WHERE phase<>''phone'')>22','WHERE phase<>''phone'')>25');
 changed=replace(changed,'Backend total69Google/22GraphHopper','Backend total75Google/25GraphHopper');
 IF md5(changed)<>'8c21990c81d3180a1de541d18c099e25' THEN RAISE EXCEPTION 'Exact new totals guard required';END IF;
 EXECUTE replace(definition,src,changed);
END $patch$;
COMMIT;
