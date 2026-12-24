# Wanderful V1 routing integration

- Branch `codex/app-store-v1-routing` on `codex/app-store-v1-readiness`. Local work in progress, 2026-12-24.
- This is a separate, optional release candidate for the existing hiking stack. No deployment, hosting, database change or provider selection.

## Completed and decisions

- Merged the hiking work through phase 40 (`83a2383`). Kept the new onboarding and version 3 planning consent with all potential routing recipients. The integration leaves the existing GitHub schedules unchanged.
- GraphHopper remains the default. The strict offline submission check flags any path calculator different from the one named in the public policies and App Review notes. Private experiments can still exercise other providers.
- The new client sends `hiking_providers` and, for multi-day hikes, `six_trip_stops`. Roll out the compatible server before distributing this client. Test upgrades from older apps and permission renewal.

## Checks

The initial phase 38 integration passed JS build, 2,819 backend tests with 19 skips, all 10 route checks, 22 local map-data tests and the deployment configuration check. The new disclosure tests passed. Full phase 40 and simulator checks are in progress. The production dashboard, map hosting, paid providers and physical iPhone were not used.

## Remaining and next action

Review the routing diff separately from the launch prerequisites. Resolve provider rights, coordinates, attribution, GPX licensing, map hosting and live acceptance before changing the public configuration. The earlier saved provider comparisons are not evidence for the public launch service.

## Continuation

Fetch both branches and current main, check local work and read both task handoffs before editing. Keep private evidence outside Git.
