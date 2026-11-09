# Supabase: OSM places ranking v2 applied (2026-11-09)

Migration file: `supabase/migrations/20261107120000_osm_places_ranking_v2.sql`
Project: `mbvzwsrtqcrwhvykugcd`

## What happened

- The owner applied the migration on 2026-11-09 by hand in the Supabase SQL editor. Two `apply_migration` attempts through the connector had been declined.
- **It is not recorded in `supabase_migrations.schema_migrations`.** If someone later runs `supabase db push` or replays all migrations, that run will try to apply this file again. The re-run fails at `create function public.osm_place_search(...)` because the new signature already exists. The database is not damaged by this. Mark the version as applied instead, e.g. with `supabase migration repair --status applied 20261107120000`.

## Checks before applying

- The old function signatures matched the `drop function` statements exactly.
- Grants were unchanged (anon, authenticated, service_role).
- `osm_places.element` builds its output from explicit fields, so the new `name_keys` column does not leak into responses.
- `osm_places_load` inserts an explicit column list, so the generated column does not break loads.
- A dry run of the `name_key` expression over all 217,776 name/variant pairs ran without errors.

## Verification after applying

- All 5 helper functions exist. `name_keys` is filled for 108,140 of 108,265 rows; the remaining rows have no names. The GIN index exists.
- `osm_place_search` and `osm_place_resolve` have their new signatures. They are still `security definer` with an empty `search_path`, and their grants are unchanged.
- Old behaviour is unchanged: Brocken 1, Roßtrappe 1, Harz waterfall+viewpoint search 30. These are the same numbers as before the migration.
- New behaviour works:
  - fuzzy "Rostrappe" finds Roßtrappe and Rosstrappe;
  - fuzzy "Ilsefaelle" finds Ilsefälle;
  - an Ilsenburg–Brocken corridor search with 1 km finds 8 places;
  - the `castle` kind returns results.
- The live backend uses the new RPC form automatically, because it falls back only when the migration is missing. No deploy was needed.
