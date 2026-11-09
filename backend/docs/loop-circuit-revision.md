# Preserve sourced loop shape during waypoint correction

## Observed failure and boundaries

The 14 October waypoint acceptance run failed after 7 Google and 3 GraphHopper calls. Both measured missed targets were removed (request-local references 1 and 3). The second itinerary retained only reference 2, producing a 9,354.20 m route with reverse-arc ratio 0.989132 against the unchanged 0.45 limit. This is evidence of this particular rejected geometry, not a claim that every one-highlight trip must retrace its path.

The local provider contract is explicit: `dynamicResearch/routing.js` constructs `[start, ...sourceTargets, start]`, `routeValidation.js` validates the standard via-point loop, and `graphHopperProvider.js` emits those points without a round-trip algorithm. Removing two of three targets leaves no separate return-side shaping point. No round-trip fallback is added, and no coordinate, routing threshold, provider budget, quality gate or deadline changes.

## Narrow correction behavior

After a multi-stop loop has proven missed targets and only one original target survives, a deletion-only correction selecting that survivor alone returns `loop_circuit_underspecified` before reserving a provider route. Existing selection-turn limits still apply. If no other eligible mapped candidate exists, it stops with an honest failure. This is an under-specified repair check, not proof that a different path between those points is impossible.

The preceding failure response already supplies at most six alternatives from the registered source pool, excluding known failed and access-excluded identities. It identifies retained IDs, bearings and straight-line distances and orders alternatives by angular separation from the retained targets. This is a bounded selection aid, not proof of connected paths, reachability, access or actual hiking distance. Other disclosed candidates remain available; collinear candidates are not excluded. The model must choose a sourced itinerary; GraphHopper, waypoint approach, distance, reverse arcs, conditions and quality still decide acceptance.

Initial single-target loop proposals remain subject to the existing router checks. A single attraction with additional mapped route-shaping points remains possible. Required identities are still mandatory; a proven missed required stop fails. Point-to-point removal of an optional failed stop remains possible. No synthetic waypoints, shifted coordinates, regional constants, arbitrary minimum-highlight count or deterministic researched-route bypass is introduced.

## Context reduction and the remaining latency gap

The failed live plan took 136,482 ms before conditions, quality and photos. Recorded phase times were web 44,765 ms; model 71,323 ms; source search 1,990 ms; name resolution 3,981 ms; routing 9,089 ms; access 4,309 ms. Web plus model alone used 116,088 ms. Four model requests were 49,595, 55,423, 75,577 and 93,155 bytes; corresponding durations were 9,399, 28,444, 27,306 and 6,176 ms. The receipt establishes two name-resolution calls but does not preserve their names or complete request bodies. It cannot prove those particular calls were redundant or attribute the complete 43,560-byte growth to a specific field. Opaque provider steps must remain intact.

The small lossless change addresses a reproducible duplicate: complete registered source records are emitted once, while subsequent identical-search or known-ID resolution results reference that earlier record. Original source evidence, facts, limitations, source coordinates, required flags and all provider steps/signatures remain available. Previously emitted results are never rewritten. A later inconsistent identity cannot overwrite the original. A bounded category search does not establish unique named identity, so explicit name resolution still uses the resolver; this change does not pretend an ambiguous name is resolved locally.

Offline measurements:

- Five repeated large fixture records: 459 bytes of reference response versus 10,869 bytes with duplicates, saving 10,410 bytes.
- Real Gemini adapter request in production composition with synthetic HTTP: 15,302 bytes versus 16,031 bytes with the already known record duplicated, saving 729 bytes. Three scripted selection turns were retained; no claimed live turn reduction.
- A sourced repair composition uses two scripted selection turns and reaches real routing validation, current-information extraction, quality review, Wikimedia license handling and matching image HEAD checks. A collapse composition avoids the second provider route.

These measurements demonstrate payload reduction and a prevented unshaped routing request, not a live latency improvement. They do not close the 120-second performance requirement or establish that the current source pool contains a valid 15 km loop. More useful circuit choice may avoid repair work, but no live success or provider-speed guarantee is claimed. No extra diagnostic fields, SQL phase, deployment, API allowance or iPhone activation is part of this change.

## Validation

Three regressions reproduced the missing singleton guard, absent immediate circuit alternatives and repeated full-record output before the fix. Afterward, 408 backend tests pass with zero skips, including required-stop protection, honest no-alternative failure, unchanged initial single-highlight behavior, one-highlight-plus-shaping-point selection, point-to-point correction, source identity immutability, opaque history preservation, backtracking and distance rejection, current conditions, quality, media and acceptance contracts. Provider HTTP is synthetic; the native-flow tests use a local HTTP server, not an iOS build or physical device.

All previous operator files and immutable live receipts remain unchanged. Product review is required before considering any new live action.
