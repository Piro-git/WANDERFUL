# Current iPhone acceptance handoff

Goal: complete the real free-text intent/research/routing flow on the physical phone, inspect source-matched Commons imagery and attribution, then verify the saved route and local packing state after an ordinary relaunch. That physical/live goal remains unaccepted.

Base: identified published `main` source `d850970a67c52b92a456ea893553a0c55e392851`; task branch `codex/iphone-acceptance-20261012`. The current user Main instructions override older branch references in AGENTS/CLOUD_HANDOFF/LATEST_SOURCE.

## Shared research contract integration

Integrated reviewed candidate `9dfefd3e6ca5daeca3076c940ba6f488a7b10de0` and parent `071c513f0d609867c956af21465749aab4f8b95c` through merge `45ee88d4ccad8f0746d8f7c83f48885f9f99a482`, preserving this handoff. The app tree is now `3ed49bd7f504662c4df272abe47f64b4d54aeef6`, and the backend tree is `2fa5c9998329bb271863f575868048fe409fa243`. Earlier byte-identical-app statements apply only to the prior base, not this candidate.

The candidate accepts documented optional research metadata and distinguishes a cited/read source from a sentence-bound passage. Unknown query counts, missing suggestions and absent passage spans must not become invented evidence. Route identity, measured geometry, separate packing state, supplied Google HTML and Commons credit behavior remain subject to their real contract and UI checks.

## Native offline validation

The complete iOS app, unit-test target and UI-test target built successfully on the existing iOS simulator (`build-for-testing`, exit 0, no compiler errors). Live configuration remained disabled; no physical install, signing operation or provider request was performed.

The final native unit run completed 87 tests with zero failures:

- `DynamicResearchPlanningClientTests`: 22, including optional metadata through the full route decoder, nested current-source attribution and legacy passages.
- `DynamicWebResearchTests`: 7.
- `SavedRouteStoreTests`: 49, including `testSourceOnlyResearchSavePreservesRouteAndSeparatePackingState` and legacy migration cases.
- `HikePreparationTests`: 9.

An earlier native run found one new test asserting equality of independently generated instruction presentation UUIDs. The test now checks instruction count/order and every provider field: text, street, distance, duration, sign and coordinate. Production code was unchanged by this test correction. The corrected full decoder suite passed in the final native unit run.

UI coverage was extended to capture source-only references in DE/EN at normal and largest text sizes and to check the accessibility of the unchanged supplied suggestions HTML. These extensions compiled but are not accepted as executed UI checks. The UI suite was interrupted during the long Commons-credit test when available local disk space fell below the monitored 512 MiB floor. Native suite results are recorded in retained execution logs; the interrupted test xcresults lack finalized metadata and cannot supply a complete structured UI report or reviewed screenshot set.

**Native/UI acceptance: FAIL / incomplete.** Build and the 87 unit tests passed; `DynamicEvidenceUITests` did not finish. Do not substitute syntax checks, isolated DTO tests or the partial screenshot attachment for full native UI acceptance.

## Remaining acceptance

Provide sufficient local disk capacity, then rerun the already compiled native suites and the complete `DynamicEvidenceUITests` suite. Export and visually review source-only DE/EN normal/largest-text screenshots, original research, missing/expired evidence, packing restart/language changes, supplied Google HTML and long Commons credits. All fixtures are synthetic; they do not prove real provider routes, stops, photo coverage or safety.

The original live planning allocation is exhausted. A new live planning window, provider allocation, physical installation or Generate action needs separate coordinator authorization. Optional weather, accounts, payments and additional AI calls remain outside this offline check. The exact discarded live provider-validation predicate is still unknown; offline contract acceptance does not establish the live failure's cause.

Physical route success, Commons motif/credit and saved packing persistence remain unaccepted. Missing exact-place photos must be shown honestly; do not promise photo coverage for every route. Preserve the existing physical app, Keychain and saved route/checklist identifiers. No uninstall, reset or speculative provider probe.

Only the coordinator issues human readiness and Generate instructions. Direct messages to other chats are not authorized by this handoff. Private signatures, device information, budgets, runtime records, screenshots and xcresults stay outside Git. This branch has not been merged to Main or published by this task.
