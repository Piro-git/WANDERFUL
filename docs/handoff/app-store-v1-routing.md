# Wanderful V1 routing integration

- Branch `codex/app-store-v1-routing` on `codex/app-store-v1-readiness`. Draft, 2026-12-29.
- This is a separate, optional release candidate for the existing hiking stack. No deployment, hosting, database change or provider selection.

## Completed and decisions

- Merged the hiking work through phase 40 (`83a2383`). Kept the new onboarding and version 3 planning consent with all potential routing recipients. The integration leaves the existing GitHub schedules unchanged.
- The parent now includes the phase 41 multi-day fix and its regression test (`0bd669b`), plus localized support, updated test prices and the compact keyboard changes. Phases 42–44 remain on their own branches. This review does not select new trip lengths or start points.
- GraphHopper remains the default. The strict offline submission check flags any path calculator different from the one named in the public policies and App Review notes. Private experiments can still exercise other providers.
- The new client sends `hiking_providers` and, for multi-day hikes, `six_trip_stops`. Roll out the compatible server before distributing this client. Test upgrades from older apps and permission renewal.

## Checks

The integrated phase 40 candidate passed the locked Node 22 install, 637-file build, 2,835 backend tests with 19 skips, 10 route acceptance tests, 22 map-data tests, generated app configuration, offline public configuration and store copy checks. The site reproduced and passed its 14-page check. The [parent handoff](app-store-v1-readiness.md) records the main comparison. The local account integration and 56 PostgreSQL 17 and PostGIS 3.6.4 checks passed. The exported 40-file pack matched the parent. All four copy tests, two screenshot tests and four URL tests passed. Simulator checks for the combined code are still open. No live routing or physical-device acceptance is claimed.

## Remaining and next action

Review the routing diff separately from the launch prerequisites. Resolve provider rights, coordinates, attribution, GPX licensing, map hosting and live acceptance before changing the public configuration. The earlier saved provider comparisons are not evidence for the public launch service.

## Continuation

Fetch both branches and current main, check local work and read both task handoffs before editing. Keep private evidence outside Git.
