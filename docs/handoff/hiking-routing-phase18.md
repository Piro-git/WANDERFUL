# Hiking phase 18 — highlights near the measured path

Draft branch `codex/hiking-routing-phase18` follows Phase 17 66b8832 and includes verified main 4cabc8b. No merge or deployment.

- Keep up to three routed stops, including mandatory ones, and Phase 17's internal junctions separate from optional nearby highlights. Use the existing intent and requested categories, a spread along the measured geometry and a 150 m separation. Single-day totals up to 3 through 6 km, 5 through 18 km and 7 beyond. Multi-day totals up to four per day, maximum 28. No minimum and no invented points.
- Hiking only. Use named, sourced OSM nodes within 50 m. Exclude failures, excluded access, duplicate names and identities, shaping nodes and unfulfilled named requirements. The registry works without further searches. An optional checked regional place archive can supplement it within one spare tool call and a one-second phase budget. Recheck each variant separately. Optional highlights drop before measured alternatives if the response is too large.
- The iOS app independently checks provenance, proximity and order. The expandable detail list focuses one selected point on the map. No extra visits, guidance arrivals or changes to comparisons. Save and reload separately from routed stops. Proximity does not confirm visibility, access or a visit.
- Offline check using the recorded 15.25 km Brocken geometry and local Phase 10 archive found Hermannsklippe, Bismarckklippe and Aussichtsplattform über der Brockenherberge alongside the original two stops. Data © [OpenStreetMap contributors](https://www.openstreetmap.org/copyright). No live provider calls or paid services. Regional coverage, source age and sparse records limit results.

## Verification

Node 22 locked install, build, 14 focused archive/selection tests, 10 route acceptance tests and research configuration passed. Backend 2,715 passed, 18 skipped, one historical stagingPhase1V2DiffCheckEvidence failure also observed previously on this main revision. Debug simulator build and 98 selected iOS client/storage tests passed.

The German multi-day UI test passed after extending it to open the highlight disclosure and map. Reviewed the simulator capture and corrected text contrast on the valley background. Release build, full iOS suites and fresh main comparison still due before merge. Next validate actual provider coverage in different regions, including routes without a regional archive.
