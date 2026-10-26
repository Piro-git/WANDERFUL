-- Loads osm_places over the REST API with a dedicated load token, so the
-- refresh needs neither the database password nor the service key. Requests
-- run under the anon role's short statement timeout, so a load is many small
-- batches into a new load_id and publishing only moves the snapshot pointer.
-- Searches keep reading the previous load until then.

alter table osm_places.places add column if not exists load_id integer not null default 0;
alter table osm_places.places drop constraint if exists places_pkey;
alter table osm_places.places add primary key (load_id, osm_type, osm_id);
alter table osm_places.snapshot add column if not exists load_id integer not null default 0;

create sequence if not exists osm_places.load_seq;

-- One row: sha256 of the load token and the load currently being uploaded.
create table if not exists osm_places.loader (
  singleton boolean primary key default true check (singleton),
  token_hash bytea not null check (length(token_hash) = 32),
  pending_load integer
);
alter table osm_places.loader enable row level security;

create or replace function public.osm_places_load(
  token text, action text, load integer default null, rows jsonb default null,
  osm_base timestamptz default null, region text default null)
returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $$
#variable_conflict use_variable
declare
  state osm_places.loader;
  affected integer;
begin
  select * into state from osm_places.loader for update;
  if state is null or token is null or sha256(convert_to(token, 'UTF8')) <> state.token_hash then
    raise exception 'invalid_load_token' using errcode = '28000';
  end if;

  if action = 'begin' then
    update osm_places.loader set pending_load = nextval('osm_places.load_seq') where singleton returning pending_load into affected;
    return jsonb_build_object('load', affected);
  end if;

  if action = 'cleanup' then
    -- Drops superseded and abandoned loads in bounded steps.
    delete from osm_places.places p
    where p.ctid in (
      select q.ctid from osm_places.places q
      where q.load_id <> coalesce((select s.load_id from osm_places.snapshot s), 0)
        and q.load_id is distinct from state.pending_load
      limit 2000);
    get diagnostics affected = row_count;
    return jsonb_build_object('deleted', affected);
  end if;

  if load is null or load is distinct from state.pending_load then
    raise exception 'invalid_load' using errcode = '22023';
  end if;

  if action = 'rows' then
    if jsonb_typeof(rows) <> 'array' or jsonb_array_length(rows) not between 1 and 2000 then
      raise exception 'invalid_load_rows' using errcode = '22023';
    end if;
    -- Each row is the CSV record of scripts/osm-places/transform.py as strings.
    insert into osm_places.places (load_id, osm_type, osm_id, version, edited_at, geom, kinds, names, tags)
    select load, r->>0, (r->>1)::bigint, (r->>2)::integer, (r->>3)::timestamptz,
           trailmind_gis.st_setsrid(trailmind_gis.st_makepoint((r->>5)::float8, (r->>4)::float8), 4326),
           (r->>6)::text[], (r->>7)::text[], (r->>8)::jsonb
    from jsonb_array_elements(rows) r;
    get diagnostics affected = row_count;
    return jsonb_build_object('inserted', affected);
  end if;

  if action = 'publish' then
    if osm_base is null or osm_base > now() + interval '5 minutes'
       or region is null or region !~ '^[a-z0-9/_-]{2,120}$' then
      raise exception 'invalid_load_snapshot' using errcode = '22023';
    end if;
    insert into osm_places.snapshot (singleton, osm_base, region, loaded_at, load_id)
    values (true, osm_base, region, now(), load)
    on conflict (singleton) do update
      set osm_base = excluded.osm_base, region = excluded.region,
          loaded_at = excluded.loaded_at, load_id = excluded.load_id;
    update osm_places.loader set pending_load = null where singleton;
    select count(*) into affected from osm_places.places p where p.load_id = load;
    return jsonb_build_object('published', affected);
  end if;

  raise exception 'invalid_load_action' using errcode = '22023';
end;
$$;

revoke all on function public.osm_places_load(text, text, integer, jsonb, timestamptz, text) from public;
grant execute on function public.osm_places_load(text, text, integer, jsonb, timestamptz, text) to anon, service_role;

-- Searches read only the published load.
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
  current_load integer := (select s.load_id from osm_places.snapshot s);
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
      where p.load_id = current_load
        and p.geom operator(trailmind_gis.&&) trailmind_gis.st_makeenvelope(west, south, east, north, 4326)
        and kind = any(p.kinds)
        and (kind = any(stay) or cardinality(p.names) > 0)
      order by p.osm_type, p.osm_id
      limit per_kind
    ) picked));
end;
$$;

create or replace function public.osm_place_resolve(
  south float8, west float8, north float8, east float8, place_name text)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  current_load integer := (select s.load_id from osm_places.snapshot s);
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
      where p.load_id = current_load
        and p.names @> array[place_name]
        and p.geom operator(trailmind_gis.&&) trailmind_gis.st_makeenvelope(west, south, east, north, 4326)
      order by p.osm_type, p.osm_id
      limit 6
    ) picked));
end;
$$;
