-- Better-known places first, a corridor for one-way routes, spelling-tolerant
-- names and more highlight kinds for the self-hosted OSM places.
--
-- Backward compatible with backend code that predates it: the previous
-- parameters keep working (new ones default to null/false), a call without a
-- corridor still searches the whole box, and resolution without `fuzzy` still
-- returns exact names only, at most 6, in the previous order. The new backend
-- needs this migration for corridor searches and fuzzy resolution, so apply it
-- before deploying that backend.
--
-- The name functions mirror placeNameKey, withinEdits, placeProminence and
-- distanceToSegmentMeters in backend/src/dynamicResearch/places.js; change
-- both together. A changed name_key also needs the generated column rebuilt.

-- Spelling-tolerant key of one name: lower case, ä/ö/ü as ae/oe/ue (or as a/o/u
-- when transliterate is false), ß as ss, accents, a leading article and
-- separators removed, and a trailing (Wasser)Fall/Fälle/Falls folded to "fall".
create or replace function osm_places.name_key(value text, transliterate boolean)
returns text
language sql
immutable
strict
parallel safe
set search_path = ''
as $$
  select regexp_replace(
           regexp_replace(
             regexp_replace(
               regexp_replace(
                 normalize(replace(
                   case when transliterate
                     then replace(replace(replace(lower(normalize(value, nfc)), 'ä', 'ae'), 'ö', 'oe'), 'ü', 'ue')
                     else lower(normalize(value, nfc)) end,
                   'ß', 'ss'), nfd),
                 '[\u0300-\u036f]', '', 'g'),
               '^(der|die|das|the)\s+', ''),
             '[\s\-‐‑‒–—―''’‘`´.,_/()&+:;!?"„“”«»]', '', 'g'),
           '(wasser)?(faelle|falle|falls|fall)$', 'fall')
$$;

create or replace function osm_places.name_keys(names text[])
returns text[]
language sql
immutable
parallel safe
set search_path = ''
as $$
  select coalesce(array_agg(distinct key order by key), '{}')
  from unnest(names) as n(name)
  cross join lateral (values (osm_places.name_key(n.name, true)), (osm_places.name_key(n.name, false))) as k(key)
  where k.key <> ''
$$;

-- True when a and b differ by at most maximum single-character edits.
create or replace function osm_places.within_edits(a text, b text, maximum integer)
returns boolean
language plpgsql
immutable
strict
parallel safe
set search_path = ''
as $$
declare
  la integer := length(a);
  lb integer := length(b);
  previous integer[];
  current integer[];
  best integer;
begin
  if abs(la - lb) > maximum then
    return false;
  end if;
  previous := array(select generate_series(0, lb));
  for i in 1..la loop
    current := array[i];
    best := i;
    for j in 1..lb loop
      current := current || least(previous[j + 1] + 1, current[j] + 1,
        previous[j] + case when substr(a, i, 1) = substr(b, j, 1) then 0 else 1 end);
      best := least(best, current[j + 1]);
    end loop;
    if best > maximum then
      return false;
    end if;
    previous := current;
  end loop;
  return previous[lb + 1] <= maximum;
end;
$$;

-- Planar metres from a point to the segment from-to (a point when both are equal)
-- on an equirectangular projection at the segment's mean latitude.
create or replace function osm_places.segment_distance(
  lat float8, lon float8, from_lat float8, from_lon float8, to_lat float8, to_lon float8)
returns float8
language sql
immutable
strict
parallel safe
set search_path = ''
as $$
  with scaled as (
    select 6371000 * pi() / 180 as scale, cos((from_lat + to_lat) / 2 * pi() / 180) as c),
  projected as (
    select ((to_lon - from_lon) - 360 * floor(((to_lon - from_lon) + 180) / 360)) * c * scale as sx,
           (to_lat - from_lat) * scale as sy,
           ((lon - from_lon) - 360 * floor(((lon - from_lon) + 180) / 360)) * c * scale as qx,
           (lat - from_lat) * scale as qy
    from scaled),
  clamped as (
    select sx, sy, qx, qy,
           case when sx * sx + sy * sy > 0
             then least(1, greatest(0, (qx * sx + qy * sy) / (sx * sx + sy * sy))) else 0 end as t
    from projected)
  select sqrt((qx - t * sx) ^ 2 + (qy - t * sy) ^ 2) from clamped
$$;

-- Wikidata/Wikipedia link 4, photo 2, name 1.
create or replace function osm_places.prominence(tags jsonb, names text[])
returns integer
language sql
immutable
parallel safe
set search_path = ''
as $$
  select (case when coalesce(tags ->> 'wikidata', '') <> '' or coalesce(tags ->> 'wikipedia', '') <> '' then 4 else 0 end)
       + (case when coalesce(tags ->> 'image', '') <> '' or coalesce(tags ->> 'wikimedia_commons', '') <> '' then 2 else 0 end)
       + (case when cardinality(names) > 0 then 1 else 0 end)
$$;

-- Computed for every loaded row, so the loader and its token stay unchanged.
alter table osm_places.places add column if not exists name_keys text[]
  generated always as (osm_places.name_keys(names)) stored;
create index if not exists places_name_keys_idx on osm_places.places using gin (name_keys);

-- Category search, per kind ranked by prominence and then by distance to the
-- corridor line (or to the box centre without one).
drop function if exists public.osm_place_search(float8, float8, float8, float8, text[], integer);
create function public.osm_place_search(
  south float8, west float8, north float8, east float8, kinds text[], per_kind integer,
  line_from_lat float8 default null, line_from_lon float8 default null,
  line_to_lat float8 default null, line_to_lon float8 default null, corridor_meters float8 default null)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  allowed constant text[] := array['viewpoint', 'peak', 'waterfall', 'lake', 'hut', 'landmark',
    'castle', 'cave', 'gorge', 'rock', 'food', 'swimming', 'spring',
    'alpine_hut', 'wilderness_hut', 'campsite', 'emergency_shelter'];
  stay constant text[] := array['alpine_hut', 'wilderness_hut', 'campsite', 'emergency_shelter'];
  current_load integer := (select s.load_id from osm_places.snapshot s);
  has_line boolean := num_nonnulls(line_from_lat, line_from_lon, line_to_lat, line_to_lon, corridor_meters) = 5;
  a_lat float8 := coalesce(line_from_lat, (south + north) / 2);
  a_lon float8 := coalesce(line_from_lon, (west + east) / 2);
  b_lat float8 := coalesce(line_to_lat, (south + north) / 2);
  b_lon float8 := coalesce(line_to_lon, (west + east) / 2);
begin
  if not osm_places.valid_bounds(south, west, north, east)
     or kinds is null or cardinality(kinds) not between 1 and 6
     or not kinds <@ allowed
     or per_kind is null or per_kind not between 1 and 80
     or num_nonnulls(line_from_lat, line_from_lon, line_to_lat, line_to_lon, corridor_meters) not in (0, 5)
     or has_line and (line_from_lat not between -90 and 90 or line_to_lat not between -90 and 90
       or line_from_lon not between -180 and 180 or line_to_lon not between -180 and 180
       or corridor_meters not between 250 and 20000) then
    raise exception 'invalid_place_search' using errcode = '22023';
  end if;
  return osm_places.response((
    select jsonb_agg(picked.element order by picked.score desc, picked.distance, picked.osm_type, picked.osm_id)
    from unnest(kinds) as kind
    cross join lateral (
      select osm_places.element(p) as element, p.osm_type, p.osm_id, ranked.score, ranked.distance
      from osm_places.places p
      cross join lateral (
        select osm_places.prominence(p.tags, p.names) as score,
               osm_places.segment_distance(trailmind_gis.st_y(p.geom), trailmind_gis.st_x(p.geom), a_lat, a_lon, b_lat, b_lon) as distance
      ) ranked
      where p.load_id = current_load
        and p.geom operator(trailmind_gis.&&) trailmind_gis.st_makeenvelope(west, south, east, north, 4326)
        and kind = any(p.kinds)
        and (kind = any(stay) or cardinality(p.names) > 0)
        and (not has_line or ranked.distance <= corridor_meters)
      order by ranked.score desc, ranked.distance, p.osm_type, p.osm_id
      limit per_kind
    ) picked));
end;
$$;

-- Named resolution. Without fuzzy: exact names as before. With fuzzy: exact
-- names together with spelling variants, best-known first; only when there are
-- none, names within a small edit distance. At most 12; the backend decides
-- whether the records describe one place and treats a full answer as ambiguous.
drop function if exists public.osm_place_resolve(float8, float8, float8, float8, text);
create function public.osm_place_resolve(
  south float8, west float8, north float8, east float8, place_name text, fuzzy boolean default false)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  current_load integer := (select s.load_id from osm_places.snapshot s);
  wanted text[];
  wanted_key text;
  edits integer;
  parts text[];
  found jsonb;
begin
  if not osm_places.valid_bounds(south, west, north, east)
     or place_name is null or length(place_name) not between 1 and 180 or fuzzy is null then
    raise exception 'invalid_place_resolve' using errcode = '22023';
  end if;
  if not fuzzy then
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
  end if;

  wanted := osm_places.name_keys(array[place_name]);
  select jsonb_agg(picked.element order by picked.score desc, picked.osm_type, picked.osm_id) into found
  from (
    select osm_places.element(p) as element, p.osm_type, p.osm_id, osm_places.prominence(p.tags, p.names) as score
    from osm_places.places p
    where p.load_id = current_load
      and (p.names @> array[place_name] or p.name_keys operator(pg_catalog.&&) wanted)
      and p.geom operator(trailmind_gis.&&) trailmind_gis.st_makeenvelope(west, south, east, north, 4326)
    order by score desc, p.osm_type, p.osm_id
    limit 12
  ) picked;
  if found is not null or cardinality(wanted) = 0 then
    return osm_places.response(found);
  end if;

  -- One edit from 6 characters, two from 12. Of edits + 1 disjoint parts of the
  -- key at least one survives unchanged, so the substring test loses no match.
  wanted_key := osm_places.name_key(place_name, true);
  edits := case when length(wanted_key) >= 12 then 2 when length(wanted_key) >= 6 then 1 else 0 end;
  if edits = 0 then
    return osm_places.response(null);
  end if;
  parts := array(
    select substr(wanted_key, 1 + (i * length(wanted_key)) / (edits + 1),
                  ((i + 1) * length(wanted_key)) / (edits + 1) - (i * length(wanted_key)) / (edits + 1))
    from generate_series(0, edits) as i);
  select jsonb_agg(picked.element order by picked.score desc, picked.osm_type, picked.osm_id) into found
  from (
    select osm_places.element(p) as element, p.osm_type, p.osm_id, osm_places.prominence(p.tags, p.names) as score
    from osm_places.places p
    where p.load_id = current_load
      and p.geom operator(trailmind_gis.&&) trailmind_gis.st_makeenvelope(west, south, east, north, 4326)
      and exists (
        select 1 from unnest(p.name_keys) as k(key)
        where abs(length(k.key) - length(wanted_key)) <= edits
          and exists (select 1 from unnest(parts) as part(value) where strpos(k.key, part.value) > 0)
          and osm_places.within_edits(wanted_key, k.key, edits))
    order by score desc, p.osm_type, p.osm_id
    limit 12
  ) picked;
  return osm_places.response(found);
end;
$$;

revoke all on function public.osm_place_search(float8, float8, float8, float8, text[], integer, float8, float8, float8, float8, float8) from public;
revoke all on function public.osm_place_resolve(float8, float8, float8, float8, text, boolean) from public;
grant execute on function public.osm_place_search(float8, float8, float8, float8, text[], integer, float8, float8, float8, float8, float8) to anon, authenticated, service_role;
grant execute on function public.osm_place_resolve(float8, float8, float8, float8, text, boolean) to anon, authenticated, service_role;
