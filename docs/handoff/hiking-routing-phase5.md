# Hiking routing phase 5

Local writer on `codex/hiking-routing-phase5`, based on verified main `4cabc8b`.
Backend draft for review. Phases 1–4 are separate drafts (#95–97, #99).

## Goal and decisions

- Protect explicit `mustVisitPlaces` in interactive hiking. Reuse a unique mapped match or use the existing bounded name resolver before the first selection. Share lookup limits and cancellation with model tools. No extra model turn or new provider. The default name search radius is capped at 20 km from the start.
- Insert missing confirmed destinations into the validated proposal before routing. Keep prior required IDs and protect distinct required categories when making room within three stops. Preserve the signed model history. Geometry, local restrictions and hard constraints still apply. A known mandatory routing failure blocks silent deletion.
- Use the existing wish card for missing, ambiguous, unchecked, excluded or too distant places. Keep explicit wishes within the 16-item client limit. Some identity and access guards are also in phase 2.
- Explain omitted optional proposals in the primary route guide in German or English. Only named map records actually proposed for routing or resolved are included. Unverified model text and the full discovery list stay out. Overflow is counted. No optional idea becomes a required wish. Variants retain their own coverage and do not inherit primary guide notes.

## Checks

Node 22, local fixtures only. No live credentials, paid requests, iOS changes, Xcode checks or deployment.

- On both main and this branch in backend, `npm ci --ignore-scripts` and `npm run build` passed. `npm test -- --test-concurrency=2 --test-reporter=tap` passed 2,588 on main and 2,608 here including all 20 new tests. Both skipped 18 and failed only the same historical range check in `stagingPhase1V2DiffCheckEvidence.test.js` for trailing whitespace in three landing-page evidence files. The phase 5 diff passes `git diff --check`.
- On both from the root, `node --test backend/quality-gates/routeAcceptance.test.js` passed 10/10 and `node backend/scripts/configure-research-app.js --check` passed.
- A temporary integration of the five drafts matched the automatic Git merge tree. Its backend build passed and 530/530 selected tests passed across hiking, dynamic research, routing, guide, fallback and wish coverage.

## Next

Fetch the branch and read this handoff. Compare end-to-end prompts on device with the manual workflow before rollout. Check map resolution, correct access and guide text with a named destination, an ambiguous stop and an optional detour. The map match is bounded and does not establish current access. Broad forest coverage and independent daily routing remain later work.
