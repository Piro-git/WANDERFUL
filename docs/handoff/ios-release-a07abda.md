# iOS personal-test installation — 2026-11-09

- Branch: `codex/ios-release-a07abda`.
- Status: complete; installation and device smoke test passed.
- Source installed: `a07abda2bb9d19bae7eb3eaa5a91c2f665f28856`, verified against GitHub `main` before building.

## Completed

- Built the unchanged source using `scripts/install-personal-iphone.sh` with the dedicated release cache and the existing ignored personal-test configuration.
- Installed **Wanderful Local 1.0 (build 1)**, bundle identifier `com.piroscheibe.wanderful.local`, on the requested paired physical iPhone.
- Confirmed the installed version with `devicectl`; launch succeeded and the app process remained running at the follow-up check.
- Deleted the dedicated release build cache after installation. Approximately 10 GiB remained free.
- No simulator was created, used or shut down. No app source changes, live planning requests, backend changes, deployments or merges were performed.

## Checks and remaining work

- Device build and installation: passed.
- Device launch and running process: passed.
- Visible app and existing saved-route detail: passed by owner confirmation on 2026-11-09. The owner confirmed that the app and an existing saved route open in response to the requested map-and-data check. This was a manual device check, not automated UI inspection.
- Full unit/UI suites and the historical baseline comparison were deliberately not run for this installation task. Earlier test failures are not resolved or reclassified by this receipt.
- New place-type planning was not exercised because live planning was explicitly excluded.

No remaining installation or smoke-test action. Live planning and broader regression testing remain outside this task's scope.
