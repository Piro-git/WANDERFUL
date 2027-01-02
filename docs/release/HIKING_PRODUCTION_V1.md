# Hiking planner in production (V1)

As of 2 January 2027, code at fbc00ab. **[M]** = measured on the Mac with the real planner in its public configuration, real map files and synthetic provider answers. **[C]** = read in the code. **[E]** = estimate. Nothing was tested on Vercel or against a live path service.

## Finding

**The launch is blocked until this is set up.** The code fits Vercel, but production has no source for the map data, and the default path service does not fit the new app.

- **No map data online.** The planner reads forks, walking network, woodland, waterside and place names from archives at three addresses (`backend/src/dynamicResearch/composition.js:115-119`). So far these files exist only on one Mac. Files older than 7 days are ignored (`junctionArchive.js:222`).
- **The refresh job is gone.** `.github/workflows/hiking-map-refresh.yml` and the archive steps of `osm-places-refresh.yml` were lost in merge 88831f8. Both still exist on `origin/codex/hiking-routing-phase47`.
- **GraphHopper cannot carry the new app.** It is the default (`backend/src/routing/hikingProviders.js:22`). Its free plan allows 5 points per request and [no commercial production use unless agreed](https://www.graphhopper.com/terms/); the smallest paid plan costs [69 €/month](https://www.graphhopper.com/pricing/). The code also limits GraphHopper edits to 5 points on any plan (`routeEditing/routeEditor.js:15`).
- **The release check forbids the alternative.** `backend/scripts/check-public-lane-config.js:130-134` and `LAUNCH_V1_SCOPE_2026-11.md:75-78` require GraphHopper for the submission.
- **Missing settings go unnoticed** (fixed on 2 January 2027 on `codex/app-store-launch`, check `hiking_provider`). `/readyz` checks neither the openrouteservice key nor the map addresses (`operations/productionConfiguration.js:92-95`).

| Setting [M] | Loop from here | 3-day tour | Edits of a 3-day tour (9 points) |
|---|---|---|---|
| openrouteservice + maps | works, 1–2 path requests | works, 3 requests | all kinds answered, 1–4 requests |
| same, no maps, public Overpass up | works, 4–5 requests, no highlights | not run | all except "more woodland" |
| same, no maps, Overpass down | error 503 | error 503 | not run |
| GraphHopper, 5 points | no route, perhaps due to the synthetic paths | error 503 | points, reverse, days refused; rest no change |

Time and size fit Vercel's limits: a plan took up to 5.5 s without real network and AI waiting times, 566 MB of memory including the test harness, and 4.5 MB of map reads [M]. The limits are 180 s (our setting) and 2 GB. The code is 11.5 MB of 250 MB.

## Recommended setup

**openrouteservice for paths, Cloudflare R2 for the map files, GitHub Actions for the refresh.** The R2 publisher already exists in `scripts/osm-junctions/`.

1. **Restore the two workflows** from `origin/codex/hiking-routing-phase47`.
2. **Cloudflare (owner):** one R2 bucket for public map data only, with a custom domain from the same Cloudflare account. `getwanderful.app` is managed by Vercel, so use a small separate domain. Delete files under `junctions/` after 14 days. Create a write token for this bucket only.
3. **GitHub variables:** `R2_ACCOUNT_ID`, `JUNCTIONS_R2_BUCKET`, `DYNAMIC_HIKING_JUNCTIONS_ARCHIVE=https://<maps-domain>/junctions/`, `HIKING_MAP_REGIONS` (space-separated Geofabrik paths), `HIKING_MAPS_ENABLED=true`, `JUNCTIONS_R2_ENABLED=true`, `HIKING_PLACES_ARCHIVE_ENABLED=true`. **Secrets:** `JUNCTIONS_R2_ACCESS_KEY_ID`, `JUNCTIONS_R2_SECRET_ACCESS_KEY`.
4. **First fill from the Mac,** because the jobs run only on `main`: `refresh.py <regions> --publish`, then `build_places.py` and `publish.py --places --publish`. Check one range request and the published `NOTICE.txt`.
5. **Vercel variables,** set before the new backend reaches `main` (`GRAPHHOPPER_API_KEY` stays required at startup):
   ```
   DYNAMIC_HIKING_PROVIDER=openrouteservice
   DYNAMIC_HIKING_LOOP_PROVIDER=            (empty)
   OPENROUTESERVICE_API_KEY=<key>
   DYNAMIC_HIKING_JUNCTIONS_ARCHIVE=https://<maps-domain>/junctions/regions.json
   DYNAMIC_HIKING_TERRAIN_ARCHIVE=https://<maps-domain>/junctions/regions.json
   DYNAMIC_HIKING_PLACES_ARCHIVE=https://<maps-domain>/junctions/
   ```
6. **Prove it after deployment:** a loop, a 3-day tour and an edit inside coverage, a loop outside it.

**First regions:** the German states one by one, Austria and Switzerland. This is a starting capacity, not a product boundary; add regions once the daily run is stable. They need about 5 GB including the 14-day history [E]. Place names cover only the three states in `osm-places-refresh.yml` until that list grows too.

**Load at 30 plans a day:** at most 135 MB and 2,200 map requests a day [E], far inside R2's free 10 million reads a month. openrouteservice's free plan gives [2,000 requests a day and 40 a minute](https://account.heigit.org/info/plans). A plan needs at most about 9, an edit by words at most about 16 [C]. At the decided 540 units a day, the budget caps use at about 1,440 even if it all goes on word edits. Five heavy plans in the same minute can hit the minute limit.

**Budget conflict:** plans and edits share `ROUTE_GLOBAL_MAX_COST`. At 360 units, 30 plans leave nothing for edits. For 30 plans plus 45 simple edits, set `DYNAMIC_RESEARCH_DAILY_REQUEST_LIMIT=45` and `ROUTE_GLOBAL_MAX_COST=540`. This also permits 45 plans with their AI cost. The owner decided on 45/540 on 2 January 2027. HeiGIT sells no larger plan: beyond 2,000 requests a day only self-hosting or another provider remains.

## Monthly cost

- **This setup: about 1 €.** openrouteservice, R2 and GitHub Actions (public repository) cost 0 €. The domain costs about 10–15 € a year (price not checked). R2 is [free up to 10 GB, then $0.0185 per GB](https://developers.cloudflare.com/r2/pricing/); all of Europe would cost about $0.35 [E].
- **Vercel Pro: $20, needed anyway.** Hobby is [for personal or non-commercial use only](https://vercel.com/legal/terms).

**Alternatives**
- Vercel Blob: the publisher must be rewritten, and the free 10,000 reads are too few.
- Supabase Storage: files stop at 50 MB, and 5 GB of traffic is shared with the live database.
- GraphHopper Basic: 69 €, and the 5-point limit in our code still has to go.

## Outside the covered regions

Any place can still be requested. The planner asks the public Overpass server for nearby forks, with a 256 KB answer limit (`access.js:224`), and openrouteservice calculates the path.

- **Often:** a normal loop without highlights, woodland or waterside details, using more path requests. **I found nothing in the code that tells the user map data is missing.**
- **Dense areas:** longer loops can fail. Rebuilt answers for 10 km loops in Vienna (601 KB) and Takao (263 KB) exceeded the limit; 5 km loops worked [M].
- **Overpass down:** an error asking the user to try again. Expired map files count as an uncovered region.
- **Quota used up:** planning says it is busy. Edits wrongly say "Versuch es in einer Minute noch mal".

## Still to build

S = up to 30 lines, M = up to 150, tests included [E]. Before launch:

1. Restore both workflows in `.github/workflows/`: S, 91 existing lines.
2. Allow openrouteservice in `backend/scripts/check-public-lane-config.js`, `LAUNCH_V1_SCOPE_2026-11.md`, both policies and the review notes: S plus text.
3. Fail `/readyz` without the key or map addresses, in `productionConfiguration.js`: S. Add the three map variables to `backend/config.example.env`: S.
4. Say openly when detailed map data is missing, in `planner.js`, `composition.js` and the app's route view: M.
5. Runs, rides, stroller and wheelchair hikes always use GraphHopper (`hikingProviders.js:23-25`). Move them to openrouteservice profiles there and in `routeEditor.js`, or hide them: M.

**Soon after:** correct the daily-quota text (`RouteEditorWords.swift:126`, S); raise the Overpass limit for dense areas (`access.js:224`, S, measure memory first); alert when map data is older than 5 days (M).

## Licences and personal data

- Map files: OpenStreetMap, ODbL 1.0, attribution and share-alike. `NOTICE.txt` must stay beside them.
- openrouteservice results: CC BY-SA 4.0. HeiGIT staff [confirmed commercial use](https://ask.openrouteservice.org/t/8079) of the free plan, which has no uptime guarantee. What share-alike means for saved and exported routes is open.
- HeiGIT's [terms](https://account.heigit.org/info/tos) prohibit sending personal data. We send coordinates, language and route options, no name or account ID (`hikingProviders.js:84-90`). Whether a GPS start counts is a legal question, not settled here.
