-- Reviewed operator step for shared outings. Run once as `postgres` in one session on the
-- selected project, after `apple-account-runtime-v1.sql` AND after a backend version that
-- knows these tables is live: an older account lane refuses a role that can reach them.
-- It creates the tables of migrations/013_shared_outings.sql (identical definitions, so a
-- later ledger run of 013 is a no-op) and opens them only to the account login.
BEGIN;
SET LOCAL statement_timeout = '30s';
DO $gate$ BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_catalog.pg_roles WHERE rolname = 'wanderful_account_runtime')
    OR pg_catalog.to_regclass('trailmind_app.apple_accounts') IS NULL
    OR pg_catalog.to_regclass('trailmind_app.shared_outings') IS NOT NULL
    OR pg_catalog.to_regclass('trailmind_app.shared_outing_members') IS NOT NULL
    OR pg_catalog.to_regclass('trailmind_app.shared_outing_routes') IS NOT NULL
    OR NOT EXISTS (SELECT 1 FROM pg_catalog.pg_namespace WHERE nspname = 'trailmind_app'
      AND nspowner = (SELECT oid FROM pg_catalog.pg_roles WHERE rolname = 'trailmind_app_owner'))
  THEN RAISE EXCEPTION 'shared_outings_schema_gate_failed' USING ERRCODE = '42501'; END IF;
END $gate$;

SET LOCAL ROLE trailmind_app_owner;
CREATE TABLE trailmind_app.shared_outings (
  outing_id uuid PRIMARY KEY,
  document_ciphertext text NOT NULL,
  invite_hash text UNIQUE,
  revision integer NOT NULL DEFAULT 1,
  created_at timestamptz NOT NULL DEFAULT clock_timestamp(),
  updated_at timestamptz NOT NULL DEFAULT clock_timestamp()
);
CREATE INDEX shared_outings_updated_idx ON trailmind_app.shared_outings (updated_at);
CREATE TABLE trailmind_app.shared_outing_members (
  outing_id uuid NOT NULL REFERENCES trailmind_app.shared_outings(outing_id) ON DELETE CASCADE,
  member_id uuid NOT NULL,
  account_id uuid NOT NULL REFERENCES trailmind_app.apple_accounts(account_id) ON DELETE CASCADE,
  role text NOT NULL CHECK (role IN ('owner', 'member')),
  joined_at timestamptz NOT NULL DEFAULT clock_timestamp(),
  PRIMARY KEY (outing_id, member_id),
  UNIQUE (outing_id, account_id)
);
CREATE INDEX shared_outing_members_account_idx ON trailmind_app.shared_outing_members (account_id);
CREATE TABLE trailmind_app.shared_outing_routes (
  outing_id uuid NOT NULL REFERENCES trailmind_app.shared_outings(outing_id) ON DELETE CASCADE,
  route_id uuid NOT NULL,
  payload_ciphertext text NOT NULL,
  PRIMARY KEY (outing_id, route_id)
);

REVOKE ALL ON trailmind_app.shared_outings, trailmind_app.shared_outing_members, trailmind_app.shared_outing_routes FROM PUBLIC;
ALTER TABLE trailmind_app.shared_outings ENABLE ROW LEVEL SECURITY;
ALTER TABLE trailmind_app.shared_outing_members ENABLE ROW LEVEL SECURITY;
ALTER TABLE trailmind_app.shared_outing_routes ENABLE ROW LEVEL SECURITY;
GRANT SELECT, INSERT, UPDATE, DELETE
  ON trailmind_app.shared_outings, trailmind_app.shared_outing_members, trailmind_app.shared_outing_routes TO wanderful_account_runtime;
CREATE POLICY shared_outings_runtime ON trailmind_app.shared_outings
  FOR ALL TO wanderful_account_runtime USING (true) WITH CHECK (true);
CREATE POLICY shared_outing_members_runtime ON trailmind_app.shared_outing_members
  FOR ALL TO wanderful_account_runtime USING (true) WITH CHECK (true);
CREATE POLICY shared_outing_routes_runtime ON trailmind_app.shared_outing_routes
  FOR ALL TO wanderful_account_runtime USING (true) WITH CHECK (true);
COMMIT;
