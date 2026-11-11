# Progressive route photos

- Task / branch: `codex/progressive-route-photos`
- Status: draft review; integrate with the independent saved-route photo task
- Last writer: local
- Goal: show validated route photos progressively without delaying route results.

## Completed and decisions

- `RouteCardStopPhotoService` retains `loadGallery` and adds `loadGalleryUpdates` for incremental, main-actor updates. Stored, validated references are scheduled first; exact-stop resolution, nearby search and image loading are independent. A shared four-slot budget, in-flight request sharing, bounded decoded-image cache and cancellation-aware waiter tracking limit work across cards and detail.
- Cards and detail preserve visible pages and map selection as photos arrive. The stop strip retains route order and existing images on partial retries. Ordinary pages remain before archive previews, including across partial retries and full galleries; at least one archive slot is retained when space allows. Archive-only covers yield to ordinary images on retry. Photo and map selections are remapped by identity; drag or zoom during the initial interactive map marks it selected. The live map stays mounted outside the changing photo pages, with stable route identity and viewport size, so incoming photos do not recreate its MapKit state. Nearby photos remain unnamed and retain source/licence/author metadata.
- No persistent photo cache or saved-route view/store changes are included. Task 2 owns those; its existing `loadGallery` call remains compatible. Integration needs a combined test after both branches are available.
- Offline UI evidence: [card](evidence/progressive-route-photos/card.jpg), [detail](evidence/progressive-route-photos/detail.jpg), [map](evidence/progressive-route-photos/map.jpg). Images are synthetic test fixtures, not place photographs.

## Checks

- Simulator iPhone 17 Pro, iOS 26.5: 26 focused photo unit tests passed, including delayed metadata, delayed image and delayed nearby search; the first update occurred within the fixture's one-second bound while a later response was delayed 1.5 seconds. This is not a live-network speed claim.
- The preceding combined run passed 20 photo unit tests and two offline UI tests (source action in German/English, detail, and swipe to native map). The screenshots were visually reviewed; map attribution is visible. The photo tests also cover ordering, full-budget archive displacement, retry preservation, and selection remapping.
- Review follow-up: the combined rerun passed 26 photo unit tests and the interactive detail-map UI test. The first UI attempt failed while swiping the result card to its map; the same test passed on retry. A later pager change retains the live map across gallery updates. Two targeted UI tests passed for the result-card swipe and the detail map, including selected-marker continuity when switching to a photo and back. Camera continuity across an actual delayed-photo update has not been measured end-to-end.
- Full iOS suite, physical device and live provider evaluations were not run. The user noted ten existing baseline/environment failures in the full suite; this task did not verify that count. No deployment, database change or live planning was performed.

## Remaining and next action

- Review the draft PR and validate the combined saved-route and progressive-loader changes together, including older saved routes and alternative routes, before integration.
- Keep simulator builds serialized using the shared temporary reservation, check free disk space first, and release only the caller's own reservation.

## Continuation

Fetch this branch, preserve existing work, inspect its commit and read this file before editing. `main` does not yet contain this task.
