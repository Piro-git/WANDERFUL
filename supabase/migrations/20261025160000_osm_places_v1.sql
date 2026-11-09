-- Self-hosted copy of the OpenStreetMap places the route planner searches,
-- refreshed from Geofabrik extracts by scripts/osm-places. Replaces calls to
-- the public Overpass API, which refuses shared cloud egress under load.
-- Data: © OpenStreetMap contributors, ODbL-1.0.

create schema if not exists osm_places;
revoke all on schema osm_places from public, anon, authenticated;

create table if not exists osm_places.places (
  osm_type text not null check (osm_type in ('node', 'way', 'relation')),
  osm_id bigint not null check (osm_id > 0),
  version integer not null check (version >= 1),
  edited_at timestamptz not null,
  geom trailmind_gis.geometry(Point, 4326) not null,
  kinds text[] not null default '{}',
  names text[] not null default '{}',
  tags jsonb not null,
  primary key (osm_type, osm_id)
);
create index if not exists places_geom_idx on osm_places.places using gist (geom);
create index if not exists places_names_idx on osm_places.places using gin (names);

-- One row: the OSM replication time of the loaded extract (Overpass's
-- timestamp_osm_base). The planner rejects snapshots older than 7 days.
create table if not exists osm_places.snapshot (
  singleton boolean primary key default true check (singleton),
  osm_base timestamptz not null,
  region text not null,
  loaded_at timestamptz not null default now()
);

alter table osm_places.places enable row level security;
alter table osm_places.snapshot enable row level security;

-- Elements in the shape of an Overpass `out meta center` response.
create or replace function osm_places.element(p osm_places.places)
returns jsonb
language sql
immutable
set search_path = ''
as $$
  select jsonb_build_object('type', p.osm_type, 'id', p.osm_id, 'version', p.version,
           'timestamp', to_char(p.edited_at at time zone 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS"Z"'),
           'tags', p.tags)
      || case when p.osm_type = 'node'
           then jsonb_build_object('lat', trailmind_gis.st_y(p.geom), 'lon', trailmind_gis.st_x(p.geom))
           else jsonb_build_object('center', jsonb_build_object('lat', trailmind_gis.st_y(p.geom), 'lon', trailmind_gis.st_x(p.geom)))
         end
$$;

create or replace function osm_places.response(elements jsonb)
returns jsonb
language sql
stable
set search_path = ''
as $$
  select jsonb_build_object(
    'version', 0.6,
    'generator', 'wanderful-osm-places',
    'osm3s', jsonb_build_object(
      'timestamp_osm_base', (select to_char(osm_base at time zone 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS"Z"') from osm_places.snapshot),
      'copyright', 'The data included in this document is from www.openstreetmap.org. The data is made available under ODbL.'),
    'elements', coalesce(elements, '[]'::jsonb))
$$;

create or replace function osm_places.valid_bounds(south float8, west float8, north float8, east float8)
returns boolean
language sql
immutable
set search_path = ''
as $$
  -- 20 km radius bounds from places.js stay well inside these spans.
  select south between -90 and 90 and north between -90 and 90 and west between -180 and 180
     and east between -180 and 180 and south < north and west < east
     and north - south <= 0.5 and east - west <= 1.0
$$;

-- Category search: per kind, up to per_kind named records (stay kinds may be unnamed).
create or replace function public.osm_place_search(
  south float8, west float8, north float8, east float8, kinds text[], per_kind integer)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  allowed constant text[] := array['viewpoint', 'peak', 'waterfall', 'lake', 'hut', 'landmark',
    'alpine_hut', 'wilderness_hut', 'campsite', 'emergency_shelter'];
  stay constant text[] := array['alpine_hut', 'wilderness_hut', 'campsite', 'emergency_shelter'];
begin
  if not osm_places.valid_bounds(south, west, north, east)
     or kinds is null or cardinality(kinds) not between 1 and 6
     or not kinds <@ allowed
     or per_kind not between 1 and 80 then
    raise exception 'invalid_place_search' using errcode = '22023';
  end if;
  return osm_places.response((
    select jsonb_agg(picked.element order by picked.osm_type, picked.osm_id)
    from unnest(kinds) as kind
    cross join lateral (
      select osm_places.element(p) as element, p.osm_type, p.osm_id
      from osm_places.places p
      where p.geom operator(trailmind_gis.&&) trailmind_gis.st_makeenvelope(west, south, east, north, 4326)
        and kind = any(p.kinds)
        and (kind = any(stay) or cardinality(p.names) > 0)
      order by p.osm_type, p.osm_id
      limit per_kind
    ) picked));
end;
$$;

-- Exact-name resolution across the name keys places.js accepts.
create or replace function public.osm_place_resolve(
  south float8, west float8, north float8, east float8, place_name text)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  if not osm_places.valid_bounds(south, west, north, east)
     or place_name is null or length(place_name) not between 1 and 180 then
    raise exception 'invalid_place_resolve' using errcode = '22023';
  end if;
  return osm_places.response((
    select jsonb_agg(picked.element order by picked.osm_type, picked.osm_id)
    from (
      select osm_places.element(p) as element, p.osm_type, p.osm_id
      from osm_places.places p
      where p.names @> array[place_name]
        and p.geom operator(trailmind_gis.&&) trailmind_gis.st_makeenvelope(west, south, east, north, 4326)
      order by p.osm_type, p.osm_id
      limit 6
    ) picked));
end;
$$;

revoke all on function public.osm_place_search(float8, float8, float8, float8, text[], integer) from public;
revoke all on function public.osm_place_resolve(float8, float8, float8, float8, text) from public;
grant execute on function public.osm_place_search(float8, float8, float8, float8, text[], integer) to anon, authenticated, service_role;
grant execute on function public.osm_place_resolve(float8, float8, float8, float8, text) to anon, authenticated, service_role;
