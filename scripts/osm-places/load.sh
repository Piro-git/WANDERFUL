#!/bin/sh
# Replaces osm_places.places with the rows from extract.sh in one transaction.
#
# Usage: OSM_PLACES_DATABASE_URL=... scripts/osm-places/load.sh <extract-dir> <region-label>
# The URL is the Supabase session pooler connection string. It is read from the
# environment only and never printed.
set -eu

DIR=$1
REGION=$2
: "${OSM_PLACES_DATABASE_URL:?Set OSM_PLACES_DATABASE_URL}"
SNAPSHOT=$(tr -d '[:space:]' < "$DIR/snapshot.txt")
case "$SNAPSHOT" in
  ????-??-??T??:??:??Z) ;;
  *) echo "Extract has no replication timestamp." >&2; exit 1 ;;
esac

psql "$OSM_PLACES_DATABASE_URL" -v ON_ERROR_STOP=1 -q \
  -v snapshot="$SNAPSHOT" -v region="$REGION" <<EOF
create temp table incoming (
  osm_type text, osm_id bigint, version integer, edited_at timestamptz,
  lat float8, lon float8, kinds text[], names text[], tags jsonb
);
\\copy incoming from '$DIR/places.csv' with (format csv)
begin;
-- Readers wait for the swap instead of seeing a partial table.
truncate osm_places.places;
insert into osm_places.places (osm_type, osm_id, version, edited_at, geom, kinds, names, tags)
select osm_type, osm_id, version, edited_at,
       trailmind_gis.st_setsrid(trailmind_gis.st_makepoint(lon, lat), 4326), kinds, names, tags
from incoming;
insert into osm_places.snapshot (singleton, osm_base, region, loaded_at)
values (true, :'snapshot', :'region', now())
on conflict (singleton) do update
  set osm_base = excluded.osm_base, region = excluded.region, loaded_at = excluded.loaded_at;
commit;
analyze osm_places.places;
select count(*) as rows, pg_size_pretty(pg_total_relation_size('osm_places.places')) as size from osm_places.places;
EOF
