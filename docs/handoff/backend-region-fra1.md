# Backend region: Frankfurt (fra1)

Branch `codex/backend-region-fra1`, based on `origin/main`.

## Goal

Run the backend's Vercel functions in Frankfurt (`fra1`) instead of the project default Washington, D.C. (`iad1`, seen on the production deployment on 2026-11-22). The backend database (Supabase) is already in `eu-central-1` (Frankfurt), so requests no longer cross the Atlantic, and route prompts and coordinates stay in the EU for the privacy policy.

## State

- `"regions": ["fra1"]` added to `backend/vercel.json` and the three one-off configs (`vercel.campaign.json`, `vercel.route-acceptance.json`, `vercel.source-transition.json`), so a one-off deployment doesn't fall back to the US region.
- No code changes.

## Verification

- `npm run build` (JavaScript check): 584 files, no failures.
- `npm test`: 2459 tests, 2441 passed, 18 skipped, 0 failed.
- Not verified: a deployment. Production deploys automatically from `main` after merge; check that the new production deployment lists `fra1` and that route planning works from the app.

## Next

- After merge: confirm the region on the production deployment, then change the landing page privacy policy from "Washington, D.C. (USA)" to "Frankfurt am Main".
