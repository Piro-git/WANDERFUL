# Release review fixture failures on Linux

- Branch `codex/fix-main-release-review-ci`, based on `origin/main` at `6fe2846`.
- Status ready for review once the draft PR's Linux run passes.

## Cause and fix

Runs `46861665001`, `46991577979`, and `47545272617` failed on the same 60 backend tests. Ubuntu lacked `/private/tmp`. That caused 59 direct `ENOENT` errors and one atomic receipt write failure. The affected fixtures covered dynamic research (9), owner diagnostics and phone flows (12), V4 identity and Git attestation (15), and staging admission, launch, session, and receipt I/O (24). The workflow already fetched full Git history.

The Ubuntu job now creates `/private/tmp` with mode `0700` and runner ownership before the fixtures run. V4 runtime artifacts and staging readiness receipts enforce this path in their code. Provisioning it in CI preserves those checks and the fixture assertions.

## Checks

- In a clean, full-history checkout on macOS, denied creation of the affected temp files with a process sandbox and ran the 11 affected test files. All 60 CI failures reproduced as the same failing cases, with macOS returning `EPERM` where Ubuntu returned `ENOENT`.
- Workflow YAML and shell syntax passed. A scratch directory created with the same `install` flags had the expected owner and mode `0700`.
- On Node 22.22.3, `npm ci --ignore-scripts --no-audit --no-fund` and `npm run build` passed in `backend/`. `npm test -- --test-concurrency=2 --test-reporter=tap` reported 2,560 passed, 0 failed, and 18 existing opt-in skips.
- `node --test backend/quality-gates/routeAcceptance.test.js` passed all 10 tests. `node backend/scripts/configure-research-app.js --check` passed.
- The release verifier and iOS are outside this workflow change.

## Next action

Use the draft PR's `Release review` result to confirm the Linux run.
