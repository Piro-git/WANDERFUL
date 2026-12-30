# Wanderful V1 routing integration

- Branch `codex/app-store-v1-routing` on `codex/app-store-v1-readiness`. Draft, 2026-12-29.
- This is a separate, optional release candidate for the existing hiking stack. No deployment, hosting, database change or provider selection.

## Completed and decisions

- The [phase 44 handoff](hiking-routing-phase44.md) names this branch for integration. It now includes [phase 45](hiking-routing-phase45.md) at `dad57fc`. Kept the new onboarding and version 3 planning consent with the potential routing recipients. The integration leaves the existing GitHub schedules unchanged.
- The parent supplies the multi-day correction and test, localized support, test prices, compact keyboard fix and GPX longitude correction. The optional stack adds open and closer start suggestions, handling of named places and user wishes, including measured water and forest shares where available. Always check that an explicit start remains fixed.
- GraphHopper remains the default. The strict offline submission check flags any path calculator different from the one named in the public policies and App Review notes. Private experiments can still exercise other providers.
- The new client sends `hiking_providers` and, for multi-day hikes, `six_trip_stops`. Roll out the compatible server before distributing this client. Test upgrades from older apps and permission renewal.

## Checks

- The earlier phase 40 integration passed 2,835 backend tests. The phase 45 integration at `3e54a6b` passed a locked Node 22 install, 644-file build, 2,876 backend tests with 19 skips, 10 route acceptance tests, 24 map-data tests, generated app configuration and offline public configuration. The site reproduced and passed its 14-page check. The [parent handoff](app-store-v1-readiness.md) records the main comparison.
- Local PostgreSQL 17 and PostGIS 3.6.4 passed all 56 integration cases. The additional 19 synthetic operator suites matched main, including the account test pass and 54 failing subtests across 13 files (67 with parent tests). No remote database or owner data used.
- All four copy tests, three screenshot tests, four URL tests, 91 verifier cases plus stale-report recovery and 27 offline iPhone verifier cases passed. The exported 40-file pack matched the parent. Simulator and archive checks for the combined code are still open. No live routing or physical-device acceptance is claimed.

## Remaining and next action

Review the routing diff separately from the launch prerequisites. Resolve provider rights, coordinates, attribution, GPX licensing, map hosting and live acceptance before changing the public configuration. The phase 45 regional water measurements use private map data dated December 28. Confirm current public coverage and the missing-data fallback. The earlier saved provider comparisons cannot qualify the public launch service.

## Continuation

Fetch both branches and current main, check local work and read both task handoffs before editing. Keep private evidence outside Git.
