# Route quality bench

Runs real prompts through the real intent step and the research planner and records what happened.
Every number is a GraphHopper measurement or a state from the wish check. Nothing here judges
scenery, access or safety.

## Run

From `backend/`, with a local `.env` (gitignored) that sets `GOOGLE_API_KEY`, `GRAPHHOPPER_API_KEY`
and `DYNAMIC_RESEARCH_USER_AGENT`:

```bash
npm run eval:route-quality-bench -- --limit 3 --label "first try"
```

```bash
npm run eval:route-quality-bench -- --label "after change" --baseline evaluation/routeQualityBench/results/<earlier run>/summary.json
```

Without network, to check the case file and request shape:

```bash
npm run eval:route-quality-bench:dry-run
```

Options: `--case <id>` and `--tag <tag>` (repeatable), `--limit <n>`, `--research-mode web_and_map|mapped_places`
(the app sends `web_and_map`), `--output <dir>`, `--cases <file>`.

A live run costs provider quota. Cases run one after another. Per case the planner may use up to 16 model
turns plus the quality review and up to 5 GraphHopper route calls; those are upper bounds, not typical use.

## Output

Each run writes `results/<timestamp>/` (gitignored):

- `report.md` – summary table and one row per case
- `summary.json` – the rates and medians, usable as `--baseline` for the next run
- `results.json` – per-case measurements, without geometry, coordinates or provider bodies

## Differences from the app

- Anchors are fixed approximate coordinates instead of the app's geocoding.
- No saved hiking profile is applied, and hard avoidances are not derived from the prompt.
- The app's own response validation (endpoint distance, size frame) is not repeated here.

## Cases

`cases.json` holds the prompts and what the intent step should understand (`expect`). Lists must contain
the expected values; `not…` lists must not. Add cases freely; keep ids stable so runs stay comparable.
