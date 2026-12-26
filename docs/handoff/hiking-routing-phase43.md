# Hiking routing Phase 43 — a loop to a far named place

Branch `codex/hiking-routing-phase43`, stacked on Phase 42 (PR #144). Backend and app. Not merged, nothing deployed.

## What went wrong (phone, 26 December 2026)

The owner asked for a loop over the Brocken without a length. The answer was "no acceptable route" after 13.7 s.

The app plans every hiking loop without a stated length around an assumed 10 km. From Ilsenburg, the there-and-back walk to the Brocken is already 23 km. The search for another way back refuses anything above 1.2 times the wished length, so only the same way back was left, and that is rejected. The app would also have refused a longer route, because it checks 0.8 to 1.3 times the wished length itself.

Repeated on the Mac: an assumed length of 10, 15 or 20 km fails, no length gives a loop.

## Changed

- **Server** (`loopLength.js`): when the user named a place and the length was only assumed or came from the profile, the straight line there and back, times 1.6 for winding paths, is compared with 1.2 times that length. Above it, the length is dropped and the place decides. A near place keeps the usual length.
- **App**: sends the new client feature `open_loop_length` for such loops, accepts a longer route and does not show the assumed 10 km as the user's wish.
- A length or duration stated in the request stays binding, and so does every maximum. "10 km over the Brocken from Ilsenburg" therefore still finds nothing.
- Older apps do not send the feature and get the previous behaviour. **The backend must be deployed before an app that sends it**, as with `six_trip_stops`.

## Measured (openrouteservice, 26 December 2026)

| Request from Ilsenburg | Before | Now |
| --- | --- | --- |
| Over the Brocken, 10 km assumed, scripted model | none | 26.1 km, 908 m |
| Over the Brocken, 20 km assumed, scripted model | none | 26.1 km, 908 m |
| Over the Brocken, 10 km assumed, real Gemini, 17.4 s | none | 27.9 km, 1,068 m: Ilsestein, Brocken |

## Checks

- `npm run build`: 636 files, no failure.
- `npm test`: 2,854 tests, 2,835 passed, 18 skipped, 1 failed. `Phase 1 V2 committed-range diff-check evidence` also fails on `main`.
- iOS unit tests of the four affected classes: 148 passed. Not run: the other iOS tests, UI tests and a Release build.
- Installed on the owner's iPhone. The owner's result was not in when this was written.

## Open

- Tell the user when a stated length cannot reach the named place, instead of a general failure.
- Same as Phase 42: night villages depend on Overpass, local place tiles cover the Harz and Lüneburg only, the test map data expires on 27 December.
