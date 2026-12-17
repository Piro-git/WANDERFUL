# Regional hiking junction archive

This optional server input supplies walking forks for Phase 7 and nearby hints for selected hiking loop stops during a map outage. Routing, stop checks and route acceptance still run. The archive has no place names, forest polygons, navigation geometry or current access guarantees.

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

## Serving

Set the backend environment variable `DYNAMIC_HIKING_JUNCTIONS_ARCHIVE` to an absolute directory on a server with a volume, or to a trusted HTTPS directory URL. The directory needs only two public objects per current generation.

- `current.json` lists the snapshot time, schema version, generation hash and sorted tiles. Serve it with a short cache lifetime. The runtime checks for changes every five minutes on warm HTTPS instances.
- `<generation>.bin` is the concatenation of individually gzipped tiles. The filename is the SHA-256 digest of the complete file. Serve it as an immutable binary object with HTTP byte ranges, correct 206 and Content-Range responses, and no content transformation or additional compression. The client refuses whole-file responses to range requests.

The final command above is offline. It verifies source age, index limits, tile order, chunk checksums and the complete archive digest. Before exposing any archive, include attribution to [OpenStreetMap contributors](https://www.openstreetmap.org/copyright) and the data license. See [NOTICE.txt](NOTICE.txt) for Geofabrik extracts. Adapt the notice if using another source.

The HTTPS origin receives index and byte-range requests. Ranges can reveal an approximate area. No prompt, user identity, precise anchor or route is sent in those requests. Use an operator-controlled origin without redirects, signed query strings or embedded credentials. The public Overpass fallback still has its own existing query behavior.

## Optional scheduled publication

The existing [daily places job](../../.github/workflows/osm-places-refresh.yml) can reuse its downloaded extracts at 03:17 UTC. The new steps are off by default. They run only on main when enabled, after a successful download, even if the places import later fails. A manual run also requires the junctions checkbox and the full list of extracts. **Manual dispatch still refreshes the places database.** For a standalone staging test, run the commands above in a private directory and publish only to a staging bucket.

The initial hosting choice is [Cloudflare R2 Standard](https://developers.cloudflare.com/r2/pricing/). The three Geofabrik extracts from 2026-12-16 produced 44.8 MB of binary data and a 406 kB index. Fourteen daily generations and their manifests take about 0.64 GB at this size. Check the account's shared quotas, public traffic, Actions minutes and billing settings before enabling. Storage limits alone cannot prevent charges.

1. Prepare a dedicated public-data-only bucket with a [custom HTTPS domain](https://developers.cloudflare.com/r2/data-access/public-buckets/). Serve the prefix `junctions/` without redirects, transformations, extra compression or forced caching of JSON. Configure a [14-day expiry](https://developers.cloudflare.com/r2/buckets/object-lifecycles/) for that prefix to remove old binaries and manifests. The writer refreshes the active objects on each successful run. Keep one writer per bucket.
2. Use [AWS CLI v2](https://developers.cloudflare.com/r2/examples/aws/aws-cli/) with a bucket-scoped R2 object read/write token. Set repository secrets `JUNCTIONS_R2_ACCESS_KEY_ID` and `JUNCTIONS_R2_SECRET_ACCESS_KEY`. The workflow maps these to `AWS_ACCESS_KEY_ID` and `AWS_SECRET_ACCESS_KEY` only for the final step. Never put them into the backend or app.
3. Set repository variables `R2_ACCOUNT_ID`, `JUNCTIONS_R2_BUCKET` and `DYNAMIC_HIKING_JUNCTIONS_ARCHIVE` (for example `https://maps.example.org/junctions/`). For standalone publication, supply these variables and the two AWS environment variables in a protected environment and explicitly run `python3 -B scripts/osm-junctions/publish.py /path/to/private-output --publish`.
4. Verify the hosted path in staging, including a real range read and a second refresh. Only after approval, enable scheduled publication with the repository variable `JUNCTIONS_R2_ENABLED=true`. The backend needs its own archive URL setting. Check the workflow and snapshot age daily. Disable the writer by unsetting the flag. This leaves the ordinary places job running.

The publisher refuses older snapshots, loss of more than 10% of previously covered cells, truncated listings and a projected prefix over 4 GB. These are conservative operational limits for this pilot. Use a separate bucket for a deliberate coverage change. It publishes the notice and binary, checks the first and last tiles anonymously over HTTPS, then writes a recovery manifest and switches `current.json` last. Failures before that switch preserve the old pointer. A failed final public index check can indicate a cache issue **after** the switch. Inspect the origin before retrying. To restore a fresh generation, stop the writer, verify its binary and copy the matching `<generation>.json` over `current.json` with the same no-cache headers. Allow five minutes for warm readers to update.

## Validation and rollback

- Test on a staging backend with the Phase 7 client and a 5 km forest loop in a covered area. Repeat with public Overpass unavailable. Check the two sourced shaping targets, empty highlight list and accepted geometry. Test an uncovered start and an explicit destination separately.
- The index is bounded at 4 MiB, each decoded tile at 2 MiB and fewer than 6,000 records. A read uses at most 40 cells, eight ranges, 2 MiB compressed and 12 MiB expanded. The server caches at most 8 MiB of compressed chunks per transport and checks SHA-256 per chunk. Requests near the poles or beyond those limits fall back.
- On a failed index refresh a still-fresh cached index can be reused. Corruption, missing ranges, stale maps or unusable pairs leave the earlier local snapshot and public lookup available. The maximum source age is seven days. The older `DYNAMIC_HIKING_JUNCTIONS_FILE` setting still accepts one small Overpass JSON response.
- To roll back, restore a known-good, fresh index with its binary or unset the archive setting. Keep production rollout separate from testing. Neither file belongs in the iPhone app.
