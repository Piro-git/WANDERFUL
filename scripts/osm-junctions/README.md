# Regional hiking junction archive

This optional server input supplies walking forks for Phase 7 and nearby hints for selected hiking loop stops during a map outage. Routing, stop checks and route acceptance still run. The archive has no place names, forest polygons, navigation geometry or current access guarantees.

## Build or refresh

Use Python 3.10+ and osmium-tool. Supply current, sorted, timestamped OpenStreetMap PBF extracts from one refresh. The same regional inputs already downloaded for the places importer can be reused before they are deleted. The filtered places export alone has lost the topology.

```sh
python3 -B scripts/osm-junctions/test_build.py
python3 scripts/osm-junctions/build.py /path/to/private-output /path/to/extracts/*.osm.pbf
```

Include the entire intended coverage on each run. Regions can be anywhere. Every run replaces the index, so a subset will reduce coverage. Keep the output and temporary workspace outside Git and use one writer per directory. The builder needs scratch space for filtered ways and a temporary SQLite index. Measure memory, disk, runtime, artifact size and transfer limits before enabling a large area.

The builder keeps only selected trail tags, shared nodes, way references and source metadata. A missing referenced node, barrier or conditional access can remove a whole way from the candidate pool. Very dense tiles can exceed the limits below and stop a build. Overlapping inputs must agree on versions and their snapshot times must be within five minutes. Missing timestamps, stale data and empty builds fail before switching the index. The oldest source timestamp governs age. Rerunning the command refreshes the same directory without invalidating in-flight reads.

## Serving

Set the backend environment variable `DYNAMIC_HIKING_JUNCTIONS_ARCHIVE` to an absolute directory on a server with a volume, or to a trusted HTTPS directory URL. The directory needs only two public objects per current generation.

- `current.json` lists the snapshot time, schema version, generation hash and sorted tiles. Serve it with a short cache lifetime. The runtime checks for changes every five minutes on warm HTTPS instances.
- `<generation>.bin` is the concatenation of individually gzipped tiles. The filename is the SHA-256 digest of the complete file. Serve it as an immutable binary object with HTTP byte ranges, correct 206 and Content-Range responses, and no content transformation or additional compression. The client refuses whole-file responses to range requests.

For object storage, publish the binary first, verify a byte range, then publish the matching index last. Retain the previous binary while readers and caches can still use it. Monitor refresh success, storage usage and source age. Refresh at least daily for headroom. There is no scheduled job, public upload, storage subscription or database migration in this change. The existing places workflow is unchanged. Before exposing any archive, include attribution and applicable data license notices for [OpenStreetMap contributors](https://www.openstreetmap.org/copyright).

The HTTPS origin receives index and byte-range requests. Ranges can reveal an approximate area. No prompt, user identity, precise anchor or route is sent in those requests. Use an operator-controlled origin without redirects, signed query strings or embedded credentials. The public Overpass fallback still has its own existing query behavior.

## Validation and rollback

- Test on a staging backend with the Phase 7 client and a 5 km forest loop in a covered area. Repeat with public Overpass unavailable. Check the two sourced shaping targets, empty highlight list and accepted geometry. Test an uncovered start and an explicit destination separately.
- The index is bounded at 4 MiB, each decoded tile at 2 MiB and fewer than 6,000 records. A read uses at most 40 cells, eight ranges, 2 MiB compressed and 12 MiB expanded. The server caches at most 8 MiB of compressed chunks per transport and checks SHA-256 per chunk. Requests near the poles or beyond those limits fall back.
- On a failed index refresh a still-fresh cached index can be reused. Corruption, missing ranges, stale maps or unusable pairs leave the earlier local snapshot and public lookup available. The maximum source age is seven days. The older `DYNAMIC_HIKING_JUNCTIONS_FILE` setting still accepts one small Overpass JSON response.
- To roll back, restore a known-good, fresh index with its binary or unset the archive setting. Keep production rollout separate from testing. Neither file belongs in the iPhone app.
