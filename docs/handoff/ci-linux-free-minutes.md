# Task handoff

- Task / branch: CI on the free plan / `codex/ci-linux-free-minutes`
- Status: ready for review
- Last writer: local; handed off
- Goal: keep GitHub Actions inside the private repository's free minutes and make
  local checks the rule before every merge.

## Completed and decisions

- Since about 2026-11-20 no workflow starts: GitHub reports the included minutes
  or spending limit as exhausted. In November "Release review" ran about 200
  times (October: 15), on `macos-15`, where a minute counts ten times.
- `release-review.yml` now runs on `ubuntu-latest` (Node, git, python3 and
  openssl only) and skips changes limited to `wanderful-landing-trail-buddy/`
  and `output/`. The job id is now `backend`. It does not skip `docs/` or
  Markdown changes, because backend tests read files there (SQL setups under
  `docs/operations/`, helper `.mjs` scripts, release proofs and summaries under
  `docs/release/`), so a docs-only change can break them.
- The release verifier self-tests need macOS tools (`/usr/bin/plutil`,
  PlistBuddy, BSD `date -j`), so they moved to the new `release-verifier.yml`
  on `macos-15`. It runs only when the verifier scripts, `scripts/release-contract.json`
  or that workflow change, or by hand.
- `ui-localization.yml` already runs only on `codex/ui-localization-*` pushes or
  by hand; unchanged. `osm-places-refresh.yml` and `device-handoff.yml` already use
  Linux; unchanged.
- `AGENTS.md` gains "Test locally before every merge": which checks to run per
  area, compare against `origin/main`, merge with `--match-head-commit`, check the
  production deployment after a backend merge, push at checkpoints.

## Checks

- Both workflow files parse as YAML; triggers and runners read back as intended.
  YAML anchors were avoided on purpose.
- No code or test reads `release-review.yml`; `backend/test/worldwidePlaces.test.js`
  reads only `osm-places-refresh.yml`, which is unchanged.
- Backend imports checked for file-name case mismatches that would pass on macOS
  but fail on Linux: none. Backend tests spawn only git, openssl and python3.
- `python3 .agents/skills/device-handoff/scripts/test_git_state.py`: 12 tests OK.
- Not run: the backend suite on an actual Linux machine (no container runtime on
  this Mac, and Actions is blocked). The first run after the minutes reset is the
  real Linux check; if a test turns out to be macOS-specific, fix that test or
  move only it to the macOS workflow.

- Review 2026-11-28: the first version also skipped `docs/**` and `**/*.md`;
  narrowed after finding backend tests that read those paths. The xcresult
  extraction in `iosRuntimeReceipt.js` calls `xcrun`, but no test calls it.
  The checks on the PR's first push show "failure" with no steps: the jobs never
  started because of the billing block, not because of the change.

## Remaining and next action

Merged after review. After the monthly minutes reset, confirm that the first
"Release review" run on Linux is green and that the nightly OSM places refresh
runs again.

## Continuation

Fetch this task branch, preserve existing work, inspect its commit and read this
file before editing. Main may not include this unfinished task yet.
