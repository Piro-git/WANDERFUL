# Regional hiking archives

This optional server input supplies walking forks for Phase 7 and nearby hints for selected hiking loop stops during a map outage. Routing, stop checks and route acceptance still run. Junction tiles have no place names. An optional second archive supports named hiking stops. Neither archive supplies forest polygons, navigation geometry or current access guarantees.

## Build or refresh

Use Python 3.10+ and osmium-tool. Supply current, sorted, timestamped OpenStreetMap PBF extracts from one refresh. The same regional inputs already downloaded for the places importer can be reused before they are deleted. The filtered places export alone has lost the topology.

```sh
python3 -B scripts/osm-junctions/test_build.py
python3 -B scripts/osm-junctions/test_publish.py
python3 scripts/osm-junctions/build.py /path/to/private-output /path/to/extracts/*.osm.pbf
python3 -B scripts/osm-junctions/publish.py /path/to/private-output
```

Include the entire intended coverage on each run. Regions can be anywhere. Every run replaces the index, so a subset will reduce coverage. Keep the output and temporary workspace outside Git and use one writer per directory. The builder needs scratch space for filtered ways and a temporary SQLite index. Measure memory, disk, runtime, artifact size and transfer limits before enabling a large area.

The builder keeps only selected trail tags, shared nodes, way references and source metadata. A missing referenced node, barrier or conditional access can remove a whole way from the candidate pool. Very dense tiles can exceed the limits below and stop a build. Overlapping inputs must agree on versions and their snapshot times must be within five minutes. Missing timestamps, stale data and empty builds fail before switching the index. The oldest source timestamp governs age. Rerunning the command refreshes the same directory without invalidating in-flight reads.

### Optional short walking connections

Add `--loop-connectors` to the junction build command to include short OSM footways and steps for automatic hiking loop ranking. Existing archives still work. Build into a separate directory and check size and coverage before switching sources. This option increases temporary disk usage and can push dense tiles over the existing limits. No change to public Overpass queries is required.

The builder stores cumulative distance along complete ways up to 120 m, including interior shared nodes. It keeps direct trail contacts and one neighboring connector way. Only common node IDs connect ways. Sidewalks and crossings tagged via `footway`, conditional access, barriers and incomplete ways are excluded. The builder also drops records carrying `disused:highway` in both modes. Connector records supply no routing stops, permissions or navigation lines. Their presence does not establish that the router will use them.

## Serving

Set the backend environment variable `DYNAMIC_HIKING_JUNCTIONS_ARCHIVE` to an absolute directory on a server with a volume, or to a trusted HTTPS directory URL. The directory needs only two public objects per current generation.

- `current.json` lists the snapshot time, schema version, generation hash and sorted tiles. Serve it with a short cache lifetime. The runtime checks for changes every five minutes on warm HTTPS instances.
- `<generation>.bin` is the concatenation of individually gzipped tiles. The filename is the SHA-256 digest of the complete file. Serve it as an immutable binary object with HTTP byte ranges, correct 206 and Content-Range responses, and no content transformation or additional compression. The client refuses whole-file responses to range requests.

The final command above is offline. It verifies source age, index limits, tile order, chunk checksums and the complete archive digest. Before exposing any archive, include attribution to [OpenStreetMap contributors](https://www.openstreetmap.org/copyright) and the data license. See [NOTICE.txt](NOTICE.txt) for Geofabrik extracts. Adapt the notice if using another source.

The HTTPS origin receives index and byte-range requests. Ranges can reveal an approximate area. No prompt, user identity, precise anchor or route is sent in those requests. Use an operator-controlled origin without redirects, signed query strings or embedded credentials. The public Overpass fallback still has its own existing query behavior.

## Optional named hiking stops

The name archive uses the ordinary [places export](../osm-places/extract.sh). Use a fresh scratch directory for each export so previous inputs cannot remain in the merge. The scheduled job already prepares these files.

```sh
sh scripts/osm-places/extract.sh /path/to/fresh-places /path/to/extracts/*.osm.pbf
python3 -B scripts/osm-junctions/test_places.py
python3 -B scripts/osm-junctions/build_places.py /path/to/private-output /path/to/fresh-places
python3 -B scripts/osm-junctions/publish.py /path/to/private-output --places
```

Set `DYNAMIC_HIKING_PLACES_ARCHIVE` on the backend to the absolute output directory or an operator-controlled HTTPS directory. It can share the junction directory. The reader uses a separate `places.json` manifest (schema 2), immutable binaries and a separate 8 MiB compressed cache. Tiles span 1/8 degree on each axis. A single HTTP range can include multiple tiles. The host can infer an approximate area. The name comparison runs on the backend. Ordinary external place lookups can still transmit names and coordinates.

For interactive hikes the existing regional database retains priority. When it cannot answer, the optional archive checks mapped name tags within the requested circle, at most 20 km from the lookup anchor. It accepts known spelling variants, skips typo matching and reconciles identities across tile boundaries. Conflicting identities or 12 matches are ambiguous. Missing coverage, expired or damaged data and unusable results leave the usual external sources available. The Geoapify name query on interactive hikes examines one page of up to 20 results. A full page still cannot establish a unique match. Other activities retain the six-result limit.

A name match supplies an OSM identity with its source date and mapped coordinates. Coverage depends on the loaded extracts and the places filter. A map match cannot establish that the route reaches a place, the path is open or that overnight stays are available. Keep the existing routing, access checks and wish review. In the combined rollout the Phase 5 planner submits explicit names before route selection.

## Optional scheduled publication

The existing [daily places job](../../.github/workflows/osm-places-refresh.yml) can reuse its downloaded extracts at 03:17 UTC. The new steps are off by default. They run only on main when enabled, after a successful download, even if the places import later fails. A manual run also requires the junctions checkbox and the full list of extracts. **Manual dispatch still refreshes the places database.** For a standalone staging test, run the commands above in a private directory and publish only to a staging bucket.

The initial hosting choice is [Cloudflare R2 Standard](https://developers.cloudflare.com/r2/pricing/). The three Geofabrik extracts from 2026-12-16 produced 44.8 MB of binary data and a 406 kB index. Fourteen daily generations and their manifests take about 0.64 GB at this size. Check the account's shared quotas, public traffic, Actions minutes and billing settings before enabling. Storage limits alone cannot prevent charges.

1. Prepare a dedicated public-data-only bucket with a [custom HTTPS domain](https://developers.cloudflare.com/r2/data-access/public-buckets/). Serve the prefix `junctions/` without redirects, transformations, extra compression or forced caching of JSON. Configure a [14-day expiry](https://developers.cloudflare.com/r2/buckets/object-lifecycles/) for that prefix to remove old binaries and manifests. The writer refreshes the active objects on each successful run. Keep one writer per bucket.
2. Use [AWS CLI v2](https://developers.cloudflare.com/r2/examples/aws/aws-cli/) with a bucket-scoped R2 object read/write token. Set repository secrets `JUNCTIONS_R2_ACCESS_KEY_ID` and `JUNCTIONS_R2_SECRET_ACCESS_KEY`. The workflow maps these to `AWS_ACCESS_KEY_ID` and `AWS_SECRET_ACCESS_KEY` only for the final step. Never put them into the backend or app.
3. Set repository variables `R2_ACCOUNT_ID`, `JUNCTIONS_R2_BUCKET` and `DYNAMIC_HIKING_JUNCTIONS_ARCHIVE` (for example `https://maps.example.org/junctions/`). For standalone publication, supply these variables and the two AWS environment variables in a protected environment and explicitly run `python3 -B scripts/osm-junctions/publish.py /path/to/private-output --publish`.
4. Verify the hosted path in staging, including a real range read and a second refresh. Only after approval, enable scheduled publication with the repository variable `JUNCTIONS_R2_ENABLED=true`. The backend needs its own archive URL setting. Check the workflow and snapshot age daily. Disable the writer by unsetting the flag. This leaves the ordinary places job running.

To opt in to names separately, also set the repository variable `HIKING_PLACES_ARCHIVE_ENABLED=true`. The same main-branch and dispatch restrictions apply. The name steps depend on successful extraction and can run even if a places upload or the junction build fails. Standalone publication uses the same protected environment, bucket and `--places --publish` flags. Both manifests count against the same storage ceiling. Verify the name archive independently with an explicit destination and the primary source offline. Roll back the names by unsetting the backend name variable or restoring the previous fresh name manifest over `places.json`. Keep the junction pointer separate.

The publisher refuses older snapshots, loss of more than 10% of previously covered cells, truncated listings and a projected prefix over 4 GB. These are conservative operational limits for this pilot. Use a separate bucket for a deliberate coverage change. It publishes the notice and binary, checks the first and last tiles anonymously over HTTPS, then writes a recovery manifest and switches `current.json` last. Failures before that switch preserve the old pointer. A failed final public index check can indicate a cache issue **after** the switch. Inspect the origin before retrying. To restore a fresh generation, stop the writer, verify its binary and copy the matching `<generation>.json` over `current.json` with the same no-cache headers. Allow five minutes for warm readers to update.

## Validation and rollback

- Test on a staging backend with the Phase 7 client and a 5 km forest loop in a covered area. Repeat with public Overpass unavailable. Check the two sourced shaping targets, empty highlight list and accepted geometry. Test an uncovered start and an explicit destination separately.
- The index is bounded at 4 MiB, each decoded tile at 2 MiB and fewer than 6,000 records. A read uses at most 40 cells, eight ranges, 2 MiB compressed and 12 MiB expanded. The server caches at most 8 MiB of compressed chunks per transport and checks SHA-256 per chunk. Requests near the poles or beyond those limits fall back.
- On a failed index refresh a still-fresh cached index can be reused. Corruption, missing ranges, stale maps or unusable pairs leave the earlier local snapshot and public lookup available. The maximum source age is seven days. The older `DYNAMIC_HIKING_JUNCTIONS_FILE` setting still accepts one small Overpass JSON response.
- To roll back, restore a known-good, fresh index with its binary or unset the archive setting. Keep production rollout separate from testing. Neither file belongs in the iPhone app.

## Terrain tiles and regions

`build_terrain.py` creates three more archives beside the trail forks. They use the same immutable binaries, checksums, freshness limit and range reads. Set `DYNAMIC_HIKING_TERRAIN_ARCHIVE` on the backend to their directory. Nothing is enabled by default.

```sh
python3 -B scripts/osm-junctions/test_terrain.py
python3 -B scripts/osm-junctions/build_terrain.py /path/to/private-output /path/to/extracts/*.osm.pbf
python3 -B scripts/osm-junctions/publish.py /path/to/private-output --terrain walks
python3 -B scripts/osm-junctions/publish.py /path/to/private-output --terrain woods
python3 -B scripts/osm-junctions/publish.py /path/to/private-output --terrain water
```

Every `name.osm.pbf` needs its outline `name.poly` beside it. Geofabrik, BBBike and OpenStreetMap France publish both.

- `woods.json` (schema 3) holds sampled woodland, one bit per 0.0001 degree. That is the precision route samples are rounded to, so the answer equals the source polygon except exactly on an edge. Polygons are assembled from the whole region before they are divided into tiles, which keeps large woods. Clearings are decided by their own tags. A second plane marks points outside the outline and areas that could not be assembled. Those and missing tiles are **unknown**, never "no woodland", and the existing online check follows.
- `water.json` (schema 7) holds the waterside in the same bitmap: points within 60 m of a river, canal, lake, reservoir or the coast, or within 35 m of a stream. Seasonal and covered water, basins and pools are left out, and so are ponds under 2,000 square metres. The distance is to the mapped bank, or to the mapped line where a river has no bank. It says nothing about a view of the water, access to it or its quality.
- `walks.json` (schema 8) holds a contracted walking network. Each connection has its length, way kind, SAC rating from T2, woodland share, waterside share, roadside share and an estimated router cost in both directions. The roadside share is the part within 25 m of a road from `tertiary` up, or within 60 m of a motorway or trunk road, because a cycle path beside such a road is no quieter than the road. Tunnels and roads closed to public traffic do not count. The backend still reads schema 5, which has neither share, and schema 6, which has no roadside share. The tiles are packed in binary columns. The backend uses them to choose which two turns of an automatic hiking loop deserve a routing call, and to add the mapped SAC rating to a measured Geoapify route, because Geoapify uses such paths without reporting them. They never supply geometry, statistics, access or a stop. Without them the previous estimate remains and ratings stay unknown.

The cost estimate in `router_cost.py` follows the published default walking costs of the open-source router Valhalla, including slope. Measured Geoapify routes fit it closely, but Geoapify does not document it. Another router may need other values. Elevation comes from the public [Terrain Tiles on AWS](https://registry.opendata.aws/terrain-tiles/), which cover the whole world. The builder downloads the one-degree tiles it needs, about 25 MB each when unpacked. `--heights DIR` keeps them for the next build. A failed download stops the build instead of assuming level ground. A gap inside a tile counts as level. `NOTICE.txt` carries the required attributions and is published beside the archives.

### Many regions

Build and refresh each region on its own. A failed or stale region does not affect the others.

```sh
python3 -B scripts/osm-junctions/refresh.py europe/austria australia-oceania/new-zealand --output /path/to/maps
```

This downloads one Geofabrik extract at a time, builds trail forks, walking network, woodland and waterside, verifies them and adds the region to `regions.json`. Point `DYNAMIC_HIKING_JUNCTIONS_ARCHIVE` and `DYNAMIC_HIKING_TERRAIN_ARCHIVE` at that `regions.json`, as an absolute path or HTTPS URL. The backend loads the catalog, then only the regions around the start, at most four. Near a border it combines them. Old generations stay in a local directory and need occasional removal.

`--publish` uploads to the R2 bucket described above, below `junctions/<region>/`, and lists the region only after its public range checks pass. The catalog has one writer. `--rotate 3` refreshes a third of the list per daily run and stays inside the seven-day age limit. [hiking-map-refresh.yml](../../.github/workflows/hiking-map-refresh.yml) does this when the repository variable `HIKING_MAPS_ENABLED` is `true` and `HIKING_MAP_REGIONS` lists the Geofabrik paths. Check Actions minutes, R2 storage and the 4 GB guard in `publish.py` first.

## Optional local woodland data

Interactive hiking can read one regional polygon snapshot from an absolute server path in `DYNAMIC_HIKING_FOREST_SNAPSHOT`. This requires a mounted file. It is independent of the junction archive. Neither service is enabled by these instructions. No regional data belongs in Git.

Use a current, complete, timestamped OSM extract covering a buffer beyond the intended service rectangle. Verify source checksum and inspect relation completeness, especially at boundaries. With osmium-tool and Node 22, run from repository root in an environment where the following variables refer to the public source, private scratch space, its actual UTC source timestamp and an interior rectangle in decimal degrees.

```sh
osmium tags-filter "$SOURCE" wr/landuse=forest wr/natural=wood -o "$WORK/woods.osm.pbf"
osmium export --geometry-types=polygon "$WORK/woods.osm.pbf" -f geojson -o "$WORK/woods.json"
node backend/scripts/build-forest-snapshot.js "$WORK/woods.json" "$WORK/next.json" "$SNAPSHOT" "$WEST" "$SOUTH" "$EAST" "$NORTH"
```

Check polygon export for incomplete rings before atomically replacing the mounted file. Assemble polygons from the complete regional source before narrowing the area. A small raw PBF clip can omit enclosing woods even well inside the coverage rectangle. If output exceeds 12 MiB, filter assembled polygons by intersection with the coverage area, preserving holes and enclosing polygons. Verify against the regional source before publishing. Keep the source notice with the files. Data © [OpenStreetMap contributors](https://www.openstreetmap.org/copyright), ODbL 1.0. Coverage is operator supplied, so exclude uncertain borders. A rectangle cannot span the antimeridian. Refresh within seven days of the source timestamp.

The reader checks every sample of both paths before returning local shares. Missing, stale, invalid or out-of-coverage data falls back to the existing online check where available. During a known access outage, the local-only check returns unknown on a miss. Mapped woodland is a sample estimate and does not establish canopy, path legality or quality.
