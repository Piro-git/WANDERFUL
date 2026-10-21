# Backend phone continuation

- Task / branch: `codex/backend-phone-20261012`
- Status: ready for source review; live integration remains open.
- Last writer: local backend owner; checkpointed for Root coordination.
- Goal: preserve normal private authentication while completing a real AI/routing flow within the existing cumulative provider allowance.

## Completed and decisions

Continued the previously reviewed 625-file public backend source on this existing task branch. Imported source matches its verified file hashes and modes, except the changes described below. Private configuration and execution receipts were excluded. Earlier source identities remain historical; deployment requires a new proof generated from this committed candidate.

The private intent callback now records the existing closed diagnostic projection after the parser classifies an error, before the public endpoint drops private fields. The original error and public response contract are preserved. A throwing logger cannot change the result. The earlier provider failure event remains and may accompany the enriched event.

Gemini 3.8 Flash intent extraction explicitly selects `generation_config.thinking_level: low`. Other models and planning/quality phases are unchanged. The 15-second deadline, response bounds and output schema remain. This targets avoidable default reasoning latency; it does not prove the cause of the previous live failure.

Every campaign provider reservation now checks the sum of all campaign counters under the existing global transaction advisory lock against 20 Google / 6 GraphHopper. Failed and unknown attempts stay charged, across campaigns and keys. Original manifests, per-phase caps, SQL schema, roles, RLS and terminal-state guards remain unchanged. A previously charged 1/0 therefore leaves at most 19/6 for all later campaigns together.

## Checks

- Node 22: 150 focused tests passed across intent, private diagnostics, campaign contracts/replay, owner authentication, Vercel mounting and synthetic route composition.
- Disposable PostgreSQL 17 on localhost: actual private HTTP/P256 composition and cross-campaign concurrent reservation checks passed. Each final Google/GraphHopper slot has one winner; terminal unknown counters and older rows remain unchanged. External providers were synthetic.
- JavaScript build check: 521 files parsed without failure.
- Initial new test expectations and fixture pool cleanup were corrected; the existing runtime connection limit was preserved.
- No provider request, deployment, cloud database mutation or device acceptance was performed by this work unit.

## Remaining and next action

Generate a fresh source proof from the clean committed branch. Root performs the narrowly scoped preview upload with the existing protected operator inputs and the bounded database target/restore pair. Native prepares and installs the corrected normal app first. Root then coordinates readiness and activation; do not reuse expired campaigns, reset claims or create a fresh provider allowance. Actual latency and real route/media results remain unverified until that coordinated run.

## Continuation

Fetch this branch, inspect its actual commit and preserve local changes before continuing. Main does not necessarily contain this task. Private runtime evidence and operator inputs remain outside Git.

References: [Google Gemini 3.8 Flash defaults and thinking levels](https://ai.google.dev/gemini-api/docs/whats-new-gemini-3.8), [PostgreSQL transaction advisory locks](https://www.postgresql.org/docs/current/explicit-locking.html#ADVISORY-LOCKS).
