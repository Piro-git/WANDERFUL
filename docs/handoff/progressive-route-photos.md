# Progressive route photos

- Task / branch: `codex/progressive-route-photos`
- Status: draft review; integrate with the independent saved-route photo task
- Last writer: local
- Goal: show validated route photos progressively without delaying route results.

## Completed and decisions

- `RouteCardStopPhotoService` retains `loadGallery` and adds `loadGalleryUpdates` for incremental, main-actor updates. Stored, validated references are scheduled first; exact-stop resolution, nearby search and image loading are independent. A shared four-slot budget, in-flight request sharing, bounded decoded-image cache and cancellation-aware waiter tracking limit work across cards and detail.
- Cards and detail preserve visible pages and map selection as photos arrive. The stop strip retains route order and existing images on partial retries. Archive-only covers yield to ordinary images on retry; nearby photos remain unnamed and retain source/licence/author metadata. The map remains available immediately.
- No persistent photo cache or saved-route view/store changes are included. Task 2 owns those; its existing `loadGallery` call remains compatible. Integration needs a combined test after both branches are available.
- Offline UI evidence: [card](evidence/progressive-route-photos/card.jpg), [detail](evidence/progressive-route-photos/detail.jpg), [map](evidence/progressive-route-photos/map.jpg). Images are synthetic test fixtures, not place photographs.

## Checks

- Simulator iPhone 17 Pro, iOS 26.5: 23 focused photo unit tests passed, including delayed metadata, delayed image and delayed nearby search; the first update occurred within the fixture's one-second bound while a later response was delayed 1.5 seconds. This is not a live-network speed claim.
- The preceding combined run passed 20 photo unit tests and two offline UI tests (source action in German/English, detail, and swipe to native map). The screenshots were visually reviewed; map attribution is visible. The final stop-strip retry correction passed its own targeted unit test in the 23-test run.
- Full iOS suite, physical device and live provider evaluations were not run. The user noted ten existing baseline/environment failures in the full suite; this task did not verify that count. No deployment, database change or live planning was performed.

## Remaining and next action

- Complete the final targeted test of the stop-strip retry correction and review the draft PR. Validate the combined saved-route and progressive-loader changes together, including older saved routes and alternative routes, before integration.
- Keep simulator builds serialized using the shared temporary reservation, check free disk space first, and release only the caller's own reservation.

## Continuation

Fetch this branch, preserve existing work, inspect its commit and read this file before editing. `main` does not yet contain this task.
