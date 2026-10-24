# Current iPhone acceptance handoff

The native offline research-contract and UI acceptance is complete. Real provider/physical-phone route success, source-matched Commons imagery and saved packing persistence on the personal phone remain unaccepted.

Base: published `main` source `d850970a67c52b92a456ea893553a0c55e392851`; task branch `codex/iphone-acceptance-20261012`. Current user Main instructions override older branch references in AGENTS/CLOUD_HANDOFF/LATEST_SOURCE.

## Source under review

Reviewed candidate `9dfefd3e6ca5daeca3076c940ba6f488a7b10de0` and parent `071c513f0d609867c956af21465749aab4f8b95c` were integrated through merge `45ee88d4ccad8f0746d8f7c83f48885f9f99a482`. Acceptance checkpoint `14efec2814b34ca4d3a649d25993f29aef89da74` preserved the initial handoff and corrected the volatile instruction-UUID assertion.

The tested app tree after the narrow UI correction is `6a360a0a0b1ba6676f9a11b2615d23a895f88e26`; unit-test tree `77c8cd76f6119e6c262841d403de086f9bc46162`; UI-test tree `c323378b99a6add328e174fb88716eeb49a839e5`; backend tree `2fa5c9998329bb271863f575868048fe409fa243`.

The contract accepts documented optional metadata and distinguishes a cited/read source from a sentence-bound passage. Unknown query counts, missing suggestions and absent passage spans must not become invented evidence. Route identity, measured geometry, separate packing state, supplied Google HTML and Commons attribution retain their existing contracts.

## Native validation

The complete iOS app and both native test targets built successfully, including the final UI change and assertions: exit 0, no compiler errors, locked packages, live configuration disabled. No physical install, signing action or provider request occurred.

The accepted native unit run completed 87 tests with zero failures:

- `DynamicResearchPlanningClientTests`: 22, including optional metadata through the full route decoder, nested current-source attribution and legacy passages.
- `DynamicWebResearchTests`: 7.
- `SavedRouteStoreTests`: 49, including `testSourceOnlyResearchSavePreservesRouteAndSeparatePackingState` and legacy migration cases.
- `HikePreparationTests`: 9.

The instruction regression checks count/order and every provider field: text, street, distance, duration, sign and coordinate. Per-decode presentation UUIDs are not provider payload. These unit suites were not repeated during the UI continuation; their model, service, saved-route and packing source was unchanged by the UI correction.

The complete `DynamicEvidenceUITests` suite finished with 7 passed, 0 failed, 0 skipped and a finalized xcresult. Coverage includes original research and excluded alternatives, source-only DE/EN at normal and largest text sizes, reachable source links, absent suggestions, missing/expired evidence, packing controls in both languages, restart/language persistence and long Commons credits with accessible source/license links. The supplied unchanged HTML was checked through native accessibility and actual rendering.

The separate `RouteCardPhotoUITests/testFallbacksAndPendingImageKeepRouteNavigable` run finished with 1 passed, 0 failed, 0 skipped and its own finalized xcresult. All five synthetic modes—no candidate, invalid attribution, offline, corrupt image and pending request—retained the route preview and navigation without an unsupported photograph/source action.

**Native offline acceptance: PASS.** This is 87 accepted unit checks plus 8 completed UI checks across separate runs, not a claim that one combined 95-test run occurred. Earlier interrupted results remain diagnostic evidence only.

## UI finding and visual proof

A real native failure showed that the outer research disclosure's accessibility identifier replaced its descendants' identifiers. The correction scopes both disclosure identifiers to their labels and assigns each source link an individual identifier. Existing layout, copy, research text/HTML and routing/persistence behavior were not redesigned. The complete corrected evidence suite passed.

Twenty-one PNG attachments were exported from the two finalized UI results and visually inspected: four source-only language/text-size views, four long-credit views, missing/expired evidence, three packing views, original research, supplied HTML and five fallback cards. Three automatic attachments captured a disclosure/compositor transition before all text was drawn. Separate full-resolution settled captures verify supplied HTML in DE/EN and the expired-evidence panel; transitional images remain retained and annotated rather than being counted as complete visual proof. The reviewed stable captures show the complete first source-scope explanation at largest text size, honest unavailable states and preserved packed status after restart/language change. All route/image data is explicitly synthetic.

Storage monitoring stayed active. Following the coordinator's authorized cleanup, only the same two previously authorized owned reproducible compiler caches were released after the required UI rebuild. Built products, source, package checkouts and all logs/results/screenshots were retained and product hashes rechecked. Evidence and fallback were finalized independently after simulator shutdown between phases. No extra unit run or speculative provider probe was used.

## Next rollout steps owned by the coordinator

1. Review and back up the final isolated branch with its exact source trees and private native proof. Review includes the two small UI identifier changes on top of the shared contract candidate. This task has not published, deployed or merged to Main.
2. Confirm the intended client/backend versions and obtain separate authorization for any new bounded live planning allocation and matching client/server window. The original live allocation is exhausted. Offline contract acceptance does not establish the exact cause of the discarded live provider response.
3. Only after that readiness, perform an authorized same-identity in-place phone update and one coordinated live flow. Verify real research/routing geometry and measured stats, source-matched Commons imagery/credit or an honest unavailable state, then saved route and packing persistence after ordinary relaunch. Preserve the existing app, Keychain and saved route/checklist identifiers; no uninstall/reset.

Optional weather, accounts, payments, extra AI calls and navigation features remain outside this acceptance. Do not claim real route/photo coverage or App Store readiness from fixture results. Only the coordinator issues human readiness/Generate instructions. Direct messages to other chats are not authorized. Private device/signing/budget/runtime records, screenshots and xcresults remain outside Git.


## 15 October continuation

The normal, default-inactive native HTTP probe is now integrated on this branch. See `NATIVE_HTTP_PROBE_2026-10-15.md` for implementation, exact metadata/signing boundaries and the unresolved final iOS regression resource gate. Complete app/test-target builds are actual Xcode evidence; interrupted test runs are not a current PASS. A real evidence-directory integration issue was fixed and recompiled. No physical install/launch or live provider step occurred. Technical coordination with the specifically designated Backend Owner was subsequently authorized by the human; the older blanket coordination sentence above is historical to the 12 October handoff.
