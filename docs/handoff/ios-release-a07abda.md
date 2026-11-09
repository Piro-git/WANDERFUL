# iOS personal-test installation — 2026-11-09

- Branch: `codex/ios-release-a07abda`.
- Status: installation complete; visible saved-route smoke test awaiting owner confirmation.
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
- Visible app and existing saved-route detail: owner confirmation requested; not yet verified. Available device tools cannot tap the physical iPhone UI.
- Full unit/UI suites and the historical baseline comparison were deliberately not run for this installation task. Earlier test failures are not resolved or reclassified by this receipt.
- New place-type planning was not exercised because live planning was explicitly excluded.

Next action: confirm on the iPhone that the app is visible and an existing route opens from Saved with its map and data, without starting a new planning request. Record the result here when available.
