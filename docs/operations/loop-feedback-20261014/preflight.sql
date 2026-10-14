-- Read-only future preflight. Preserve output privately; do not execute setup on a mismatch.
SELECT jsonb_build_object(
 'now',clock_timestamp(),
 'loopFeedbackRemainingSeconds',extract(epoch FROM TIMESTAMPTZ '2026-10-14T16:00:00.000Z'-clock_timestamp()),
 'grantRemainingSeconds',(SELECT extract(epoch FROM grant_expires_at-clock_timestamp()) FROM wanderful_owner_budget_v1.route_acceptance WHERE phase='operator'),
 'loopFeedbackStartReady',(SELECT expires_at>=clock_timestamp()+interval '270 seconds' AND job_id IS NULL AND result_finished_at IS NULL AND revoked_at IS NULL FROM wanderful_owner_budget_v1.route_acceptance WHERE phase='loop_feedback'),
 'priorFullRouteRowDigest',(SELECT md5(to_jsonb(a)::text) FROM wanderful_owner_budget_v1.route_acceptance a WHERE phase='full_route'),
 'oldFifteenRowsDigest',(SELECT md5(jsonb_agg(to_jsonb(a) ORDER BY phase)::text) FROM wanderful_owner_budget_v1.route_acceptance a WHERE phase<>'loop_feedback'),
 'priorFiveRowsDigest',(SELECT md5(jsonb_agg(to_jsonb(a) ORDER BY phase)::text) FROM wanderful_owner_budget_v1.route_acceptance a WHERE phase IN ('operator','phone','continuation','completion','source_read')),
 'global',(SELECT jsonb_object_agg(scope,cost) FROM wanderful_owner_v1.windows WHERE identity_hash='global'),
 'activeLeases',(SELECT count(*) FROM wanderful_owner_v1.leases WHERE released_at IS NULL AND expires_at>clock_timestamp()),
 'nonAcceptanceGoogle',(SELECT baseline_google+google_used FROM wanderful_owner_budget_v1.supplement WHERE singleton)+(SELECT diagnostic_used+google_used FROM wanderful_owner_budget_v1.entitlements WHERE sequence=2)+(SELECT google_used FROM wanderful_owner_budget_v1.protocol_verification WHERE singleton)+(SELECT google_used FROM wanderful_owner_budget_v1.generate_content_verification WHERE singleton),
 'nonAcceptanceGraphHopper',(SELECT baseline_graphhopper+graphhopper_used FROM wanderful_owner_budget_v1.supplement WHERE singleton)+(SELECT graphhopper_used FROM wanderful_owner_budget_v1.entitlements WHERE sequence=2),
 'waveDefinitionMD5',md5(pg_get_functiondef('wanderful_owner_v1.guard_planning_wave()'::regprocedure)),
 'runtimeTableSecurity',(SELECT jsonb_build_object('rls',c.relrowsecurity,'postgresOwned',pg_get_userbyid(c.relowner)='postgres','runtimeSelect',has_table_privilege('wanderful_owner_runtime',c.oid,'SELECT'),'runtimeUnsafe',has_table_privilege('wanderful_owner_runtime',c.oid,'INSERT,DELETE,TRUNCATE,TRIGGER,REFERENCES')) FROM pg_class c WHERE c.oid='wanderful_owner_budget_v1.route_acceptance'::regclass),
 'guards',(SELECT jsonb_object_agg(proname,md5(prosrc)) FROM pg_proc WHERE oid IN ('wanderful_owner_budget_v1.guard_route_acceptance_write()'::regprocedure,'wanderful_owner_budget_v1.guard_totals()'::regprocedure)),
 'phases',(SELECT jsonb_agg(to_jsonb(a)-'result_payload' ORDER BY phase) FROM wanderful_owner_budget_v1.route_acceptance a),
 'oldSixRowsDigest',(SELECT md5(jsonb_agg(to_jsonb(a) ORDER BY phase)::text) FROM wanderful_owner_budget_v1.route_acceptance a WHERE phase IN ('operator','phone','continuation','completion','source_read','revision')),
 'oldSevenRowsDigest',(SELECT md5(jsonb_agg(to_jsonb(a) ORDER BY phase)::text) FROM wanderful_owner_budget_v1.route_acceptance a WHERE phase IN ('operator','phone','continuation','completion','source_read','revision','geometry')),
 'oldFourteenRowsDigest',(SELECT md5(jsonb_agg(to_jsonb(a) ORDER BY phase)::text) FROM wanderful_owner_budget_v1.route_acceptance a WHERE phase NOT IN ('full_route','loop_feedback')),
 'oldThirteenRowsDigest',(SELECT md5(jsonb_agg(to_jsonb(a) ORDER BY phase)::text) FROM wanderful_owner_budget_v1.route_acceptance a WHERE phase NOT IN ('source_transition','full_route','loop_feedback')),
 'oldTwelveRowsDigest',(SELECT md5(jsonb_agg(to_jsonb(a) ORDER BY phase)::text) FROM wanderful_owner_budget_v1.route_acceptance a WHERE phase IN ('operator','phone','continuation','completion','source_read','revision','geometry','selection','stage_budget','source_context','itinerary_metrics','intent_contract')),
 'oldElevenRowsDigest',(SELECT md5(jsonb_agg(to_jsonb(a) ORDER BY phase)::text) FROM wanderful_owner_budget_v1.route_acceptance a WHERE phase IN ('operator','phone','continuation','completion','source_read','revision','geometry','selection','stage_budget','source_context','itinerary_metrics')),
 'oldTenRowsDigest',(SELECT md5(jsonb_agg(to_jsonb(a) ORDER BY phase)::text) FROM wanderful_owner_budget_v1.route_acceptance a WHERE phase IN ('operator','phone','continuation','completion','source_read','revision','geometry','selection','stage_budget','source_context')),
 'oldNineRowsDigest',(SELECT md5(jsonb_agg(to_jsonb(a) ORDER BY phase)::text) FROM wanderful_owner_budget_v1.route_acceptance a WHERE phase IN ('operator','phone','continuation','completion','source_read','revision','geometry','selection','stage_budget')),
 'oldEightRowsDigest',(SELECT md5(jsonb_agg(to_jsonb(a) ORDER BY phase)::text) FROM wanderful_owner_budget_v1.route_acceptance a WHERE phase IN ('operator','phone','continuation','completion','source_read','revision','geometry','selection')),
 'resultBytesValid',(SELECT bool_and(result_payload IS NULL OR result_sha256=encode(sha256(convert_to(result_payload,'UTF8')),'hex')) FROM wanderful_owner_budget_v1.route_acceptance),
 'historyRowsDigest',md5(jsonb_build_object(
  'supplement',(SELECT jsonb_agg(to_jsonb(a) ORDER BY singleton) FROM wanderful_owner_budget_v1.supplement a),
  'entitlements',(SELECT jsonb_agg(to_jsonb(a) ORDER BY sequence) FROM wanderful_owner_budget_v1.entitlements a),
  'protocol',(SELECT jsonb_agg(to_jsonb(a) ORDER BY singleton) FROM wanderful_owner_budget_v1.protocol_verification a),
  'generate',(SELECT jsonb_agg(to_jsonb(a) ORDER BY singleton) FROM wanderful_owner_budget_v1.generate_content_verification a)
 )::text)
) AS proof;
