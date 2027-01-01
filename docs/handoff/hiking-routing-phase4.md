# Hiking routing phase 4

Local writer on `codex/hiking-routing-phase4`, based on verified main `4cabc8b`.
Backend draft for review. Phases 1–3 are separate drafts (#95–97).

## Goal and decisions

- Improve the one-sentence hiking flow. Ask the intent model to propose a coherent start and end for an area. Keep proposals separate from the user's named requirements. The client still resolves locations before dynamic planning.
- Interactive hikes with flexible size, a named trail or multi-day wording get trip context in selection and review. Schema 3 carries the multi-day choice in words. The existing day count parser accepts a plain count with that signal and defaults an unspecified multi-day trip to two days. The one-day override wins.
- With no requested place categories, use the existing bounded map search for natural highlights. For A-to-B hikes compare up to two eligible IDs per third of the direct line, with named and required wishes first. The model still sees the complete records. These hints establish neither measured stages nor access.
- Short hikes (up to 8 km or 120 minutes, no named trail, fixed stop or multi-day indication) skip optional initial web research. Public Search grounding remains disabled. Private opt-in research gets trip context without adding coordinate fields. Current condition checks and existing budgets are unchanged.

## Checks

Node 22 on main and the branch, with synthetic fixtures only. No live provider calls, credentials, iOS changes, deployment or production switch.

- Backend `npm ci --ignore-scripts`, `npm run build`, `npm test -- --test-concurrency=2 --test-reporter=tap`. Install and build passed on both. Phase 4 passed 2,597 tests, main passed 2,588. Each had 18 skips and the same single failure in `stagingPhase1V2DiffCheckEvidence.test.js`. Three historical landing-page evidence files contain trailing whitespace. The phase 4 diff passes `git diff --check`.
- Root `node --test backend/quality-gates/routeAcceptance.test.js` and `node backend/scripts/configure-research-app.js --check` passed on both (10/10 route contracts).
- Applied phase 4 to a temporary integration of main and the three drafts. All 476 selected hiking, research, wish, stay and routing tests passed, including nine new fixtures.

## Next

Fetch the branch and read this handoff. Compare full on-device prompts against the manual workflow before rollout. Test real highlight choices, latency and query use for a vague three-day trip and a short local loop. Search remains bounded to a 20 km radius, three intermediate stops and two category lookups shared with stay research. No independent day routing, availability checks or verified forest coverage yet.
