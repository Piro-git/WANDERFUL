# Task handoff

- Task / branch: privacy and launch provider review / `codex/privacy-launch`
- Status: in progress; owner and production facts required
- Last writer: local; checkpoint
- Goal: align release privacy, support, provider terms and App Privacy with the actual V1 data flows.

## Completed and decisions

- Added a current source-based release review and explicit open gates in `docs/release/app-store-v1/LAUNCH_PRIVACY_REVIEW_2026-11-13.md`.
- Removed an unverified categorical provider-contract assertion from the draft privacy template. Publication remains fail-closed.
- Recommended accounts and payments off for V1, pending owner confirmation. Defaults are off; final archive/deployment not verified. Existing deletion code is not evidence of complete deployed deletion.
- GraphHopper production tariff and agreement unknown; confirm commercial rights, redistribution, attribution, caching and data handling with the provider.

## Checks

- Public-site source validator passed; its eight Python unit tests passed.
- No signed archive, actual deployment, provider account, public pages, App Store Connect, physical device or legal review was inspected or changed.

## Remaining and next action

Obtain owner scope decision, operator/contact/domain details, GraphHopper package/permission and actual production processing, retention and contracts. Reconcile and approve the site and App Privacy answers for the final build, then publish through the authorized release procedure. No deployment, merge or external account changes occurred.

## Continuation

Fetch this task branch, inspect the commit and this file, preserve unrelated work, and verify current main and production evidence before continuing. Do not put secrets or private records in Git.
