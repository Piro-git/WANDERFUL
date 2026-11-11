# Handoff: Trail Buddy redesign, round 2

Branch: `codex/trailbuddy-redesign-2`, based on freshly fetched `origin/main` / PR #9 merge `0cf33fc`. Sole writer; no merge, force-push, deployment or backend changes.

## Scope and decisions

- Extend round 1's existing Trail Buddy tokens, mascot, icons and card components to Saved, Profile/account/preferences/about, native onboarding/language, preparation, debug AI editor, secondary detail/research cards and the disabled paywall.
- Preserve onboarding order/state, routing, trust wording, unknown preferences and all product gates. No live planning. UI QA uses simulator-only offline fixtures, never product feature switches or owner data.
- Fix exact stop photos: require a JPEG/PNG/WebP **thumbnail**, allow other original formats; accept exact known Public domain/PD short names without a licence URL, linking the exact Commons file page. Author, identity, host and distance checks remain mandatory.

## Completed checkpoint

Photo resolver change reviewed. New synthetic fixture tests cover TIFF/PDF/SVG originals with PNG thumbnails, Public domain/PD without URL, non-raster/missing thumbnail MIME, unknown licence, missing author and an untrusted licence URL. Existing exact-identity and distance tests remain. The complete focused native rerun passed **151 tests**, including all 22 resolver cases and the new Trail Buddy contrast test.

An initial native run crashed in the weather snapshot test because its host lacked the newly required theme. The host was corrected and the 151-test rerun passed. An initial SwiftUI return-type compile error was also corrected. Historical full-suite baseline failures remain in `docs/design/trail-buddy/VERIFICATION.md`; this checkpoint does not claim a green full suite.

## Work in progress / next action

The design changes and simulator-only screen capture harness are implemented. The native build passes; light/dark/largest-type capture and interaction QA is in progress. Review actual captures, fix findings, run final native/interaction regressions and publish the QA checkpoint. A first light run stopped at a single map-toolbar tap that did not present its sheet; the final test uses bounded retries. Largest profile selections use stacked controls, weather/source targets are at least 44 points, and map snapshots separate increased-contrast cache entries. No final UI pass is claimed yet. Update the verification report and this handoff with final evidence.

Check free disk space before every build; stop below 4 GiB. Current task build data stays in the dedicated round-2 cache and must be deleted at the end. Old round-1 generated DerivedData was removed after a low-space pause; existing receipts and source were preserved. Only one simulator is used.

After the final reviewed commit is pushed: copy the ignored personal-test configuration only for a signed build, install as an update on Piro without uninstalling, launch normally and remove task build data/configuration. Never print or publish configuration/signing contents. If unreachable, ask the owner to connect/unlock the phone. Owner acceptance includes the bridge photo in their saved Yosemite route; no agent live planning.
