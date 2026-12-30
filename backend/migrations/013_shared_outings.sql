-- Shared outings belong to signed-in accounts. Titles, names, meeting points, routes and
-- invitation tokens arrive encrypted; the tables hold only random IDs and membership.
CREATE TABLE IF NOT EXISTS shared_outings (
  outing_id uuid PRIMARY KEY,
  document_ciphertext text NOT NULL,
  invite_hash text UNIQUE,
  revision integer NOT NULL DEFAULT 1,
  created_at timestamptz NOT NULL DEFAULT clock_timestamp(),
  updated_at timestamptz NOT NULL DEFAULT clock_timestamp()
);

CREATE INDEX IF NOT EXISTS shared_outings_updated_idx ON shared_outings (updated_at);

CREATE TABLE IF NOT EXISTS shared_outing_members (
  outing_id uuid NOT NULL REFERENCES shared_outings(outing_id) ON DELETE CASCADE,
  member_id uuid NOT NULL,
  account_id uuid NOT NULL REFERENCES apple_accounts(account_id) ON DELETE CASCADE,
  role text NOT NULL CHECK (role IN ('owner', 'member')),
  joined_at timestamptz NOT NULL DEFAULT clock_timestamp(),
  PRIMARY KEY (outing_id, member_id),
  UNIQUE (outing_id, account_id)
);

CREATE INDEX IF NOT EXISTS shared_outing_members_account_idx ON shared_outing_members (account_id);

CREATE TABLE IF NOT EXISTS shared_outing_routes (
  outing_id uuid NOT NULL REFERENCES shared_outings(outing_id) ON DELETE CASCADE,
  route_id uuid NOT NULL,
  payload_ciphertext text NOT NULL,
  PRIMARY KEY (outing_id, route_id)
);

REVOKE ALL ON shared_outings, shared_outing_members, shared_outing_routes FROM PUBLIC;
