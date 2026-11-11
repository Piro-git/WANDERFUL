# Handoff: Trail Buddy redesign, round 2

Branch: `codex/trailbuddy-redesign-2`, based on freshly fetched `origin/main` / PR #9 merge `0cf33fc`. Sole writer. [Draft PR #12](https://github.com/Piro-git/WANDERFUL/pull/12), linked to this task thread. No main merge, force-push, deployment, backend/database change or live planning.

## Completed

- Extended the existing mint/ink tokens, rounded type, mascot, own icons and card components to Saved, Profile/account/preferences/about, onboarding/language/loading/recovery, preparation, the debug AI editor, secondary detail/research cards, photo sources and the disabled paywall. Native controls, onboarding order/state, stored models and product gates remain. No prices were added or Premium enabled.
- Added a contrasting berry token for numbered static-map stops, explicit trait resolution and an increased-contrast cache key. Static maps remain hidden from VoiceOver to avoid duplicate route actions; rendered pins are checked through screenshots.
- Fixed exact Commons photos: JPEG/PNG/WebP **thumbnail** required; TIFF/PDF/SVG originals allowed. Exact known Public domain/PD short names without a licence URL use the Commons file page. Author, P18/exact OSM identity, coordinates/distance, file identity and trusted hosts remain mandatory. New positive/negative fixture tests cover the reported archive shape.
- Largest-type review fixed overlapping decorative icons, narrow profile/copilot headers, truncated preference values and oversized onboarding actions. Full spoken action labels remain; visible accessibility-size actions are compact. Provider snippets retain their complete original HTML inside a light, scalable reading surface. Safety/source wording remains unchanged; unresolved wishes retain dashed sand treatment.

## Verification

- Final focused native run: **160 passed**, including all 22 photo resolver tests. Seven additional DynamicWebResearch tests passed in the final snippet check. The historical full-suite baseline limitations remain; no fully green full-suite claim.
- Main visual matrix passed in light, dark and accessibility5/Reduce Motion/Increase Contrast. Additional loaded-weather, expanded stays/research, photo-source and numbered-map captures cover all three variants. The final largest-type corrections and critical save/reopen, disabled-Premium and normal/largest onboarding rechecks passed.
- **61 representative JPEGs (9,132,159 bytes / 9.13 MB)** remain under `docs/design/trail-buddy/screenshots/round2-*`, reduced from 165 PNGs; `ROUND2_SCREENSHOTS.json` records dimensions, bytes and current/source hashes. These are synthetic offline fixtures, never live outdoor evidence. Detailed accepted checks and earlier candidate failures: `docs/design/trail-buddy/VERIFICATION.md`.
- Early weather snapshot host crash (missing theme), pre-acceptance compile errors, a transient map tap and an incorrect accessibility query for a hidden map were corrected. Two old UI tests expected tabs inside detail; they now return to results before changing tabs. Screenshot review, not existence assertions alone, found the final large-type layout fixes.
- Spoken VoiceOver and real GPS are not validated by simulator fixtures. At review the owner confirmed the El Capitan Bridge photo appears on the iPhone with its author.

## Personal-phone update and next action

The final signed personal-test build/update follows this source/docs checkpoint. Its exact installed commit, actual install/normal-launch outcome and cleanup receipt are recorded in **PR #12's description**, so the phone can be built from the final branch commit without a later documentation-only commit. Keep the same `com.piroscheibe.wanderful.local` identity and saved-data container; never uninstall. Copy the ignored personal configuration only for this build, keep monetization disabled, verify the signature/identity and remove the copied configuration and dedicated round-2 cache afterward.

The paired phone was reachable at the pre-build check. If it becomes unreachable, ask the owner to connect it by cable and unlock it. Owner acceptance: Saved and an existing route, Profile/preferences, packing state, distinct numbered map pins, and especially the **El Capitan Bridge photo in the existing saved Yosemite route**, including author/licence/source. No new live plan is needed for that review.

Disk space was checked before each build; an under-4-GiB pause was resolved by removing generated round-1 build/test packages while preserving source, published captures, summaries and handoff receipts. Only one simulator was used. No private configuration, signing material or runtime receipts belong in Git.

## PR #12 review follow-up

- Screenshot selection: 44 light, five dark and twelve accessibility5 review copies, JPEG quality 80, proportionally resized to 1800 px maximum. Every revised screen/state has a light capture; extra variants retain distinct contrast/reflow evidence. Removed all 165 round-2 PNGs in a normal new commit. No history rewrite; the owner intends to squash the PR.
- Archive provenance is carried explicitly by `CommonsRoutePhoto.originalMedia`, from Commons’ original MIME, through the resolver/service caches. No pixel or filename classification. JPEG/PNG/WebP originals remain ordinary photos; non-raster originals with valid raster previews are archive previews. Legacy stored metadata without original MIME stays explicitly unspecified. Route/card galleries use a stable ordinary-then-archive partition after decoding; later ordinary candidates are considered even after archives fill a page budget, and selected archives retain trailing slots instead of being displaced by extra nearby photos. If all ordinary images fail, the archive remains a valid cover. The stop strip explicitly keeps its original stop order. No source/credit or photo eligibility rule is loosened.

### Horsetail diagnosis — no resolver fallback added

The existing saved stop is **“Horsetail Fall viewing position”**, `osm:node:6297791485`, supplied via Geoapify. Its record has no Wikidata ID, Commons file or stored photo. Only the task-relevant record was inspected; no private route export is committed.

An authorized read-only exact query of [OSM node 6297791485](https://api.openstreetmap.org/api/0.6/node/6297791485.json) on 2026-11-11 returned version 2 (edit 2024-09-23). Its complete tags are `name=Horsetail Fall viewing position` and `tourism=viewpoint`. There is **no** `wikidata`, `wikimedia_commons`, `subject:wikidata`, `subject:*`, `wikipedia` or other structured depicted-object link. Thus there is no linked Wikidata entity on which to check P18/P180 or another relationship. The place name alone does not establish an unambiguous identity with the waterfall. No name lookup, nearby-object substitution, additional Wikidata/Commons search or live planning was performed.

The missing named photo is expected under the exact-identity rule. No depicted-object resolver path was added. Owner decision: supply/establish an authoritative structured relationship if a future “View of …” photo should be eligible. A dated public-only OSM fixture verifies the negative no-request case; a separately labelled synthetic exact Commons-file mapping is the positive control, not a claim that the actual node has that mapping.

Final focused validation: **103 native tests passed**, including archive ordering/page limits/fallbacks, exact media identity and 50 saved-route checks. All three photo UI methods passed (both-language sources, pager/map, largest German text); the pager/map check passed again after the final page-limit correction. The initial test callback actor-isolation crash was fixed and is recorded in VERIFICATION.md. CI and the new-head phone update are recorded in the PR receipt after this source/docs checkpoint. The signed Personal-Test build uses the separate temporary empty entitlements file and preserves the same app/container; never uninstall. Remove the copied private configuration and entire task cache (including temporary diagnosis copies) after the update.
