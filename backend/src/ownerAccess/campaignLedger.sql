-- One reusable private ledger. Operator-only provisioning; no old table is changed.
BEGIN;
CREATE SCHEMA wanderful_owner_campaign_v1;
REVOKE ALL ON SCHEMA wanderful_owner_campaign_v1 FROM PUBLIC;
CREATE TABLE wanderful_owner_campaign_v1.runs (
  campaign_id text NOT NULL, stage text NOT NULL CHECK(stage IN ('http','phone')),
  manifest_sha256 text NOT NULL CHECK(manifest_sha256 ~ '^[a-f0-9]{64}$'), manifest jsonb NOT NULL,
  key_id text NOT NULL REFERENCES wanderful_owner_v1.keys(key_id), expires_at timestamptz NOT NULL,
  approval_sha256 text CHECK(approval_sha256 ~ '^[a-f0-9]{64}$'), armed_at timestamptz,
  state text NOT NULL DEFAULT 'pending' CHECK(state IN ('pending','running','passed','failed','unknown')),
  intent_request_id uuid, plan_request_id uuid, intent_lease_id uuid REFERENCES wanderful_owner_v1.leases DEFERRABLE INITIALLY DEFERRED,
  plan_lease_id uuid REFERENCES wanderful_owner_v1.leases DEFERRABLE INITIALLY DEFERRED, intent_verified boolean NOT NULL DEFAULT false,
  installation_id text REFERENCES wanderful_owner_v1.owners(installation_id), intent_projection jsonb,
  intent_result_sha256 text CHECK(intent_result_sha256 ~ '^[a-f0-9]{64}$'), plan_sha256 text CHECK(plan_sha256 ~ '^[a-f0-9]{64}$'),
  claimed_at timestamptz, deadline_at timestamptz, finished_at timestamptz,
  google_used integer NOT NULL DEFAULT 0 CHECK(google_used BETWEEN 0 AND 10),
  graphhopper_used integer NOT NULL DEFAULT 0 CHECK(graphhopper_used BETWEEN 0 AND 3),
  attempts jsonb NOT NULL DEFAULT '[]', capture jsonb NOT NULL DEFAULT '[]', result jsonb,
  PRIMARY KEY(campaign_id,stage), CHECK(jsonb_typeof(attempts)='array' AND jsonb_typeof(capture)='array'),
  CHECK(octet_length(capture::text)<=4194304), CHECK(octet_length(manifest::text)<=16384),
  CHECK(intent_projection IS NULL OR (jsonb_typeof(intent_projection)='object' AND octet_length(intent_projection::text)<=4096))
);
CREATE FUNCTION wanderful_owner_campaign_v1.guard() RETURNS trigger LANGUAGE plpgsql SET search_path=pg_catalog AS $$
DECLARE i integer; sibling record; g integer; h integer;
BEGIN
  PERFORM pg_advisory_xact_lock(78261642489301);
  IF TG_OP IN ('DELETE','TRUNCATE') THEN RAISE EXCEPTION 'Campaign history is immutable'; END IF;
  IF TG_OP='UPDATE' THEN
    IF NEW.campaign_id<>OLD.campaign_id OR NEW.stage<>OLD.stage OR NEW.manifest<>OLD.manifest OR NEW.manifest_sha256<>OLD.manifest_sha256 OR
      NEW.key_id<>OLD.key_id OR NEW.expires_at<>OLD.expires_at OR NEW.google_used<OLD.google_used OR NEW.graphhopper_used<OLD.graphhopper_used OR
      (OLD.intent_request_id IS NOT NULL AND NEW.intent_request_id IS DISTINCT FROM OLD.intent_request_id) OR
      (OLD.plan_request_id IS NOT NULL AND NEW.plan_request_id IS DISTINCT FROM OLD.plan_request_id) OR
      (OLD.intent_lease_id IS NOT NULL AND NEW.intent_lease_id IS DISTINCT FROM OLD.intent_lease_id) OR
      (OLD.plan_lease_id IS NOT NULL AND NEW.plan_lease_id IS DISTINCT FROM OLD.plan_lease_id) OR
      (OLD.claimed_at IS NOT NULL AND NEW.claimed_at IS DISTINCT FROM OLD.claimed_at) OR
      (OLD.deadline_at IS NOT NULL AND NEW.deadline_at IS DISTINCT FROM OLD.deadline_at) OR
      (OLD.intent_verified AND NOT NEW.intent_verified) OR
      (OLD.installation_id IS NOT NULL AND NEW.installation_id IS DISTINCT FROM OLD.installation_id) OR
      (OLD.intent_projection IS NOT NULL AND NEW.intent_projection IS DISTINCT FROM OLD.intent_projection) OR
      (OLD.intent_result_sha256 IS NOT NULL AND NEW.intent_result_sha256 IS DISTINCT FROM OLD.intent_result_sha256) OR
      (OLD.plan_sha256 IS NOT NULL AND NEW.plan_sha256 IS DISTINCT FROM OLD.plan_sha256) OR
      (OLD.state IN ('passed','failed','unknown') AND NEW IS DISTINCT FROM OLD) THEN RAISE EXCEPTION 'Campaign state cannot be reset'; END IF;
    IF NEW.state<>OLD.state AND NOT ((OLD.state='pending' AND NEW.state='running') OR (OLD.state='pending' AND NEW.state='failed' AND NEW.finished_at IS NOT NULL AND (NEW.result->>'reason') IS NOT DISTINCT FROM 'operator_stopped' AND (NEW.result->>'pass') IS NOT DISTINCT FROM 'false') OR (OLD.state='running' AND NEW.state IN ('passed','failed','unknown'))) THEN RAISE EXCEPTION 'Invalid campaign transition'; END IF;
    IF OLD.armed_at IS NOT NULL AND (NEW.armed_at IS DISTINCT FROM OLD.armed_at OR NEW.approval_sha256 IS DISTINCT FROM OLD.approval_sha256) THEN RAISE EXCEPTION 'Grant cannot be changed'; END IF;
    IF jsonb_array_length(NEW.capture)<jsonb_array_length(OLD.capture) THEN RAISE EXCEPTION 'Capture cannot be erased'; END IF;
    FOR i IN 0..jsonb_array_length(OLD.capture)-1 LOOP
      IF NEW.capture->i IS DISTINCT FROM OLD.capture->i THEN RAISE EXCEPTION 'Capture cannot be rewritten'; END IF;
    END LOOP;
    IF jsonb_array_length(NEW.attempts)<jsonb_array_length(OLD.attempts) THEN RAISE EXCEPTION 'Attempts cannot be erased'; END IF;
    FOR i IN 0..jsonb_array_length(OLD.attempts)-1 LOOP
      IF (NEW.attempts->i)-'outcome'-'httpStatus' IS DISTINCT FROM (OLD.attempts->i)-'outcome'-'httpStatus' OR
        ((OLD.attempts->i->>'outcome')<>'pending' AND NEW.attempts->i IS DISTINCT FROM OLD.attempts->i) THEN RAISE EXCEPTION 'Attempt cannot be refunded or rewritten'; END IF;
    END LOOP;
  ELSIF NEW.state<>'pending' OR NEW.google_used<>0 OR NEW.graphhopper_used<>0 OR NEW.attempts<>'[]'::jsonb OR NEW.capture<>'[]'::jsonb OR NEW.installation_id IS NOT NULL OR NEW.intent_projection IS NOT NULL OR NEW.intent_result_sha256 IS NOT NULL OR NEW.plan_sha256 IS NOT NULL THEN RAISE EXCEPTION 'Invalid initial campaign state';
  END IF;
  SELECT count(*) FILTER(WHERE x->>'provider'='google'),count(*) FILTER(WHERE x->>'provider'='graphhopper') INTO g,h FROM jsonb_array_elements(NEW.attempts) x;
  IF g<>NEW.google_used OR h<>NEW.graphhopper_used THEN RAISE EXCEPTION 'Counters disagree with charged attempts'; END IF;
  SELECT * INTO sibling FROM wanderful_owner_campaign_v1.runs WHERE campaign_id=NEW.campaign_id AND stage<>NEW.stage;
  IF FOUND AND (sibling.manifest_sha256<>NEW.manifest_sha256 OR sibling.manifest<>NEW.manifest OR sibling.google_used+NEW.google_used>20 OR sibling.graphhopper_used+NEW.graphhopper_used>6) THEN RAISE EXCEPTION 'Campaign cumulative bound'; END IF;
  IF NEW.armed_at IS NOT NULL AND (NEW.approval_sha256 IS NULL OR NEW.armed_at>=NEW.expires_at OR NEW.expires_at>NEW.armed_at+interval '30 minutes' OR NEW.armed_at>clock_timestamp()) THEN RAISE EXCEPTION 'Invalid grant'; END IF;
  IF NEW.stage='phone' AND NEW.armed_at IS NOT NULL AND (sibling.stage IS DISTINCT FROM 'http' OR sibling.state IS DISTINCT FROM 'passed') THEN RAISE EXCEPTION 'Phone remains gated'; END IF;
  IF NEW.intent_verified AND (NEW.installation_id IS NULL OR NEW.intent_projection IS NULL OR NEW.intent_result_sha256 IS NULL) THEN RAISE EXCEPTION 'Issued intent binding missing'; END IF;
  IF NEW.plan_request_id IS NOT NULL AND (NOT NEW.intent_verified OR NEW.plan_sha256 IS NULL) THEN RAISE EXCEPTION 'Native plan binding missing'; END IF;
  IF NEW.state='passed' AND (NOT NEW.intent_verified OR NEW.plan_request_id IS NULL OR NEW.result->>'pass' IS DISTINCT FROM 'true' OR NEW.finished_at IS NULL OR NEW.deadline_at IS NULL OR clock_timestamp()>=LEAST(NEW.deadline_at,NEW.expires_at) OR EXISTS(SELECT 1 FROM jsonb_array_elements(NEW.attempts) x WHERE x->>'outcome'='pending')) THEN RAISE EXCEPTION 'Incomplete or expired pass'; END IF;
  RETURN NEW;
END $$;
REVOKE ALL ON FUNCTION wanderful_owner_campaign_v1.guard() FROM PUBLIC;
CREATE TRIGGER campaign_write BEFORE INSERT OR UPDATE OR DELETE ON wanderful_owner_campaign_v1.runs FOR EACH ROW EXECUTE FUNCTION wanderful_owner_campaign_v1.guard();
CREATE TRIGGER campaign_no_truncate BEFORE TRUNCATE ON wanderful_owner_campaign_v1.runs FOR EACH STATEMENT EXECUTE FUNCTION wanderful_owner_campaign_v1.guard();
ALTER TABLE wanderful_owner_campaign_v1.runs ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON wanderful_owner_campaign_v1.runs FROM PUBLIC;
DO $$ DECLARE r text; BEGIN
  FOREACH r IN ARRAY ARRAY['anon','authenticated','service_role'] LOOP
    IF EXISTS(SELECT 1 FROM pg_roles WHERE rolname=r) THEN EXECUTE format('REVOKE ALL ON SCHEMA wanderful_owner_campaign_v1 FROM %I',r); EXECUTE format('REVOKE ALL ON ALL TABLES IN SCHEMA wanderful_owner_campaign_v1 FROM %I',r); END IF;
  END LOOP;
END $$;
CREATE POLICY campaign_runtime ON wanderful_owner_campaign_v1.runs TO wanderful_owner_runtime USING(true) WITH CHECK(true);
GRANT USAGE ON SCHEMA wanderful_owner_campaign_v1 TO wanderful_owner_runtime;
GRANT SELECT ON wanderful_owner_campaign_v1.runs TO wanderful_owner_runtime;
GRANT UPDATE(state,intent_request_id,plan_request_id,intent_lease_id,plan_lease_id,intent_verified,installation_id,intent_projection,intent_result_sha256,plan_sha256,claimed_at,deadline_at,finished_at,google_used,graphhopper_used,attempts,capture,result) ON wanderful_owner_campaign_v1.runs TO wanderful_owner_runtime;
COMMIT;
