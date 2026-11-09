-- Read-only future preflight. Preserve output privately; do not execute setup on a mismatch.
SELECT jsonb_build_object(
 'now',clock_timestamp(),
 'global',(SELECT jsonb_object_agg(scope,cost) FROM wanderful_owner_v1.windows WHERE identity_hash='global'),
 'activeLeases',(SELECT count(*) FROM wanderful_owner_v1.leases WHERE released_at IS NULL AND expires_at>clock_timestamp()),
 'nonAcceptanceGraphHopper',(SELECT baseline_graphhopper+graphhopper_used FROM wanderful_owner_budget_v1.supplement WHERE singleton)+(SELECT graphhopper_used FROM wanderful_owner_budget_v1.entitlements WHERE sequence=2),
 'waveDefinitionMD5',md5(pg_get_functiondef('wanderful_owner_v1.guard_planning_wave()'::regprocedure)),
 'guards',(SELECT jsonb_object_agg(proname,md5(prosrc)) FROM pg_proc WHERE oid IN ('wanderful_owner_budget_v1.guard_route_acceptance_write()'::regprocedure,'wanderful_owner_budget_v1.guard_totals()'::regprocedure)),
 'phases',(SELECT jsonb_agg(to_jsonb(a)-'result_payload' ORDER BY phase) FROM wanderful_owner_budget_v1.route_acceptance a),
 'oldFiveRowsDigest',(SELECT md5(jsonb_agg(to_jsonb(a) ORDER BY phase)::text) FROM wanderful_owner_budget_v1.route_acceptance a WHERE phase IN ('operator','phone','continuation','completion','source_read')),
 'resultBytesValid',(SELECT bool_and(result_payload IS NULL OR result_sha256=encode(sha256(convert_to(result_payload,'UTF8')),'hex')) FROM wanderful_owner_budget_v1.route_acceptance),
 'historyRowsDigest',md5(jsonb_build_object(
  'supplement',(SELECT jsonb_agg(to_jsonb(a) ORDER BY singleton) FROM wanderful_owner_budget_v1.supplement a),
  'entitlements',(SELECT jsonb_agg(to_jsonb(a) ORDER BY sequence) FROM wanderful_owner_budget_v1.entitlements a),
  'protocol',(SELECT jsonb_agg(to_jsonb(a) ORDER BY singleton) FROM wanderful_owner_budget_v1.protocol_verification a),
  'generate',(SELECT jsonb_agg(to_jsonb(a) ORDER BY singleton) FROM wanderful_owner_budget_v1.generate_content_verification a)
 )::text)
) AS proof;
