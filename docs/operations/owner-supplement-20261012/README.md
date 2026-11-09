# Proposed single additional phone planning allocation

Status: offline-tested proposal, not installed or activated. The deployed final research/native contract remains separate. This operation requires an exact Root review and explicit approval of its bounded scope before live execution.

## Scope and invariant

One additional native flow may admit at most one remote intent and one schema-3 plan. Every Google/GraphHopper fetch is reserved before invocation, including failures, timeouts and revisions. Extra bounds are 8 Google and 6 GraphHopper calls. The original global provider rows continue counting all usage and retain their original 16/10 ceilings. With the reviewed baseline 2 plans/4 Google/0 GH, this proposal can reach at most 3 cumulative plans/12 Google/6 GH; it does not silently grant the unused headroom.

The original `requests` row stays at 2, and its existing trigger/function is untouched. A separately visible singleton entitlement records the one additional plan. Its key, canonical origin, reviewed backend tree, approval SHA256 and <=30-minute expiry are immutable. It cannot be replaced, renamed, reset, deleted or truncated. No new wave/session/key namespace refreshes allowance. A deferred constraint checks original and supplemental provider totals in the same serialized transaction, blocking one-sided or hidden charges.

No TLS, RLS, P256, replay, concurrency or role-attribute check is bypassed. The existing runtime role receives only USAGE/SELECT and specific counter/lease-column UPDATE in the separate private schema; no INSERT/DELETE/TRUNCATE/DDL. Both new trigger functions are invoker functions with a fixed search path. Anonymous, authenticated and service-role access is explicitly revoked. The existing seven-table private auth schema remains unchanged apart from the additive cumulative-accounting constraint trigger on `windows`.

## Exact activation sequence after review

1. Independently review the candidate commit/backend tree, this SQL SHA256, fixture results and explicit 1/8/6 scope. Approve the additional allocation separately; do not infer it from the original exhausted wave.
2. Execute the reviewed `planningSupplementSetup.sql` once on the already selected existing project. It creates only the private entitlement table/functions/guards and narrow grants; it does not insert an allocation, change a password or mutate original counters.
3. Stage the reviewed runtime candidate with supplement disabled and private access closed. Verify exact uploaded source/modes, existing protection and credential/provider-free health/negative auth, then promote the same immutable build. Native payload/research contract and app tree are unchanged.
4. Confirm the user's current readiness, reachable unlocked original phone and valid existing profile. Only then freeze a new matching client/server expiry of at most 30 minutes, exact current source trees and reviewed public approval hash.
5. Use `prepareSupplementActivation` to generate the exact insert-only transaction and public Config values. It aborts unless the real original ledger is still 2/4/0, no active lease or existing supplement is present, and the same enrolled key remains active. Inspect/approve the concrete bytes before execution. No old counter is reset or ceiling raised.
6. Insert the one operator-approved row; set only the reviewed public supplement flags/hash/tree and matching owner expiry. Existing Google/GH/CA/DSN Secrets remain unchanged. Publish the same reviewed source without automatic alias assignment, verify source/protection/negative gates and promote. Check actual canonical private Ready, server UTC and exact expiry.
7. The native owner updates/signs only the same app's permitted metadata, preserves nested code, Keychain and all saved IDs, installs in-place and normally launches. Root matches the installed manifest and actual server before instructing exactly one immediate human Home Generate. No separate provider probe or optional schema-4/weather/AI-packing operation.
8. After the result, read both visible accounting parts and actual endpoint/closed-diagnostic chronology. A failed intent still consumes its one intent admission and provider costs; it cannot be retried under this allocation. Do not infer route/photo/Saved/packing acceptance from HTTP200.

## Rollback / expiry

Revoke the singleton irreversibly using the generated transaction and turn both supplement and private-owner activation flags off. Already reserved/in-flight work retains its spent costs; subsequent reservations fail. No consumed counter, expiry, source binding or lease is restored. Preserve the table/ledger for audit. The <=30-minute deadline also stops reservation and readiness automatically. Expired or unused allocation is not silently renewed; any follow-up is separately reviewed.

## Checks

Credential-free endpoint/auth/shared-contract/routing suites and real disposable local PostgreSQL cover opt-in/binding, schema-4 rejection, parallel 8/6 bounds, cumulative 16/10, old request cap/guard preservation, missing or wrong source/hash/key/origin/expiry, private privileges, disabled guards, reset/delete/truncate/extension refusal and irreversible revocation. Production SQL/provider requests remain unperformed. See the private rollout receipt for actual dated results.
