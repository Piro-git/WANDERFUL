-- Reviewed operator step for the Apple account lane. Run once as `postgres` in
-- one session on the selected project, after the existing trailmind_app schema.
-- It creates the tables of migrations/012_apple_accounts.sql (identical
-- definitions, so a later ledger run of 012 is a no-op), plus a separate login
-- that can reach nothing else. App Attest's runtime role gets no access: its
-- admission probe rejects any grant outside its own manifest.
-- No password here. Set it afterwards with a locally computed SCRAM verifier.
BEGIN;
SET LOCAL statement_timeout = '30s';
DO $gate$ BEGIN
  IF EXISTS (SELECT 1 FROM pg_catalog.pg_roles WHERE rolname = 'wanderful_account_runtime')
    -- The V2 operator can SET ROLE to the owner without inheriting schema
    -- USAGE. Check for existing relations before that switch using the catalog.
    OR EXISTS (
      SELECT 1 FROM pg_catalog.pg_class c
      JOIN pg_catalog.pg_namespace n ON n.oid = c.relnamespace
      WHERE n.nspname = 'trailmind_app'
        AND c.relname IN ('apple_accounts', 'apple_account_sessions')
    )
    OR NOT EXISTS (SELECT 1 FROM pg_catalog.pg_namespace WHERE nspname = 'trailmind_app'
      AND nspowner = (SELECT oid FROM pg_catalog.pg_roles WHERE rolname = 'trailmind_app_owner'))
  THEN RAISE EXCEPTION 'apple_account_schema_gate_failed' USING ERRCODE = '42501'; END IF;
END $gate$;

CREATE ROLE wanderful_account_runtime LOGIN NOINHERIT NOSUPERUSER NOCREATEDB
  NOCREATEROLE NOREPLICATION NOBYPASSRLS CONNECTION LIMIT 8 PASSWORD NULL;
ALTER ROLE wanderful_account_runtime SET search_path = pg_catalog, trailmind_app, pg_temp;
ALTER ROLE wanderful_account_runtime SET statement_timeout = '5s';
ALTER ROLE wanderful_account_runtime SET idle_in_transaction_session_timeout = '10s';

SET LOCAL ROLE trailmind_app_owner;
CREATE TABLE trailmind_app.apple_accounts (
  account_id uuid PRIMARY KEY,
  apple_subject_hash text NOT NULL UNIQUE,
  email_ciphertext text,
  refresh_token_ciphertext text NOT NULL,
  created_at timestamptz NOT NULL DEFAULT clock_timestamp(),
  updated_at timestamptz NOT NULL DEFAULT clock_timestamp()
);
CREATE TABLE trailmind_app.apple_account_sessions (
  session_id uuid PRIMARY KEY,
  account_id uuid NOT NULL REFERENCES trailmind_app.apple_accounts(account_id) ON DELETE CASCADE,
  token_hash text NOT NULL UNIQUE,
  expires_at timestamptz NOT NULL,
  revoked_at timestamptz
);
CREATE INDEX apple_account_sessions_active_idx
  ON trailmind_app.apple_account_sessions (account_id, expires_at) WHERE revoked_at IS NULL;

REVOKE ALL ON trailmind_app.apple_accounts, trailmind_app.apple_account_sessions FROM PUBLIC;
ALTER TABLE trailmind_app.apple_accounts ENABLE ROW LEVEL SECURITY;
ALTER TABLE trailmind_app.apple_account_sessions ENABLE ROW LEVEL SECURITY;
GRANT USAGE ON SCHEMA trailmind_app TO wanderful_account_runtime;
GRANT SELECT, INSERT, UPDATE, DELETE
  ON trailmind_app.apple_accounts, trailmind_app.apple_account_sessions TO wanderful_account_runtime;
CREATE POLICY apple_accounts_runtime ON trailmind_app.apple_accounts
  FOR ALL TO wanderful_account_runtime USING (true) WITH CHECK (true);
CREATE POLICY apple_account_sessions_runtime ON trailmind_app.apple_account_sessions
  FOR ALL TO wanderful_account_runtime USING (true) WITH CHECK (true);
COMMIT;
