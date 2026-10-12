# Backend production / phone rollout handoff

Task branch: `codex/backend-phone-20261012`. One backend writer; native signing/install and GitHub backup have separate owners. Reviewed source `674d11d` was safely fast-forwarded from the prior local checkpoint and deployed on the existing canonical target with private access closed. The app/native research contract is unchanged by the pending budget proposal.

The original shared planning ledger is exhausted for planning admissions and was neither reset nor renamed. A conditional, default-off runtime and SQL proposal adds one visible, immutable entitlement while keeping original provider totals/caps. See `docs/operations/owner-supplement-20261012/README.md` for exact operation, bounds and rollback. No new live allowance, database change, test expiry, signing action or provider probe occurred.

Offline checks cover the relevant auth, budget, shared research, endpoint, routing/media and operator cases plus a disposable loopback PostgreSQL cluster. Private production receipts, actual device/runtime/ledger metadata and source/deployment hashes are held outside public Git. Independent review of the precise new backend candidate is required before deployment/SQL activation. The separate GitHub backup owner must publish the checkpoint; a local commit is not a completed remote handoff.

Next: Root reviews the bounded additional 1-plan/8-Google/6-GH scope and exact SQL/runtime bytes, then coordinates current phone readiness and a matching <=30-minute window. The final iPhone app stays with the native owner. Actual research, measured route geometry, correct Commons match/credits or honest no-photo state, and Saved/packing persistence still need the real authorized phone flow.
