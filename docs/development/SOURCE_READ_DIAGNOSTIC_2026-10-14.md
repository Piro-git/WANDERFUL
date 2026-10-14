# Search-to-read diagnostic candidate — 2026-10-14

Status: offline candidate only. This change does not explain or fix the observed HTTP 400. No activation, deployment, SQL or live attempt is included.

## Problem and change

The same production search/read code has returned HTTP 200 and HTTP 400 on different runs. Existing receipts retain only counts and a bounded RPC classification. They cannot establish whether a failed read contained Google grounding redirects, whether the provider quoted a supplied URL, or whether `unclassified` hides a generic error versus a different message.

`sourceReadTransitionDiagnostic.js` is an inert library using the real `createStagedGenerateContentWebResearch` adapter and its validators. It reuses the existing fixed public operator scenario, never a captured personal request. It accepts no arbitrary request or alternate endpoint. There is no CLI entry point, environment access, default fetch, database connection or build hook. An operator would have to inject separately authorized provider IO and a durable reservation callback. There are at most two Google dispatches: one Search, followed only after validated search evidence by one Read. No intent/geocode/route/quality/photo calls, retries, alternate bodies or URL fetches are added. The existing per-call limit is 60 seconds, bounded by a 120-second harness cancellation; no production timeout changes.

The production read adapter supplies its already-validated URLs to the existing bounded error parser **in memory only**. The parser retains closed observations and drops the body/message/URLs. The successful request body, model, tools, grounding checks and retrieval identity checks are unchanged.

## Retained observations and their meaning

| Observation | Purpose | Limit |
| --- | --- | --- |
| Fixed stage, validated request, Content/Part counts, declared tool | Bind observations to the real Search→Read boundary | Local schema validation is not proof of provider acceptance |
| URL count; Google grounding redirect count; other HTTPS count | Exclude the recognized literal Google grounding-redirect form when its count is zero | Other HTTPS may itself redirect, including an unrecognized encoded form; no destination is resolved or guessed |
| Counts with query, fragment, or length over 2048 characters | Identify URL-form differences without storing parameters or lengths per source | These are lexical features, not documented rejection thresholds |
| Exact generic error category; missing/empty/non-string/oversized/present message state | Distinguish an uninformative generic rejection from undisclosed wording | No error wording is returned |
| Count of complete requested URL strings literally appearing in the bounded error message; subset that are Google grounding redirects | Establish whether the error text refers lexically to a supplied input | Substring equality is not attribution of blame; surrounding prose is discarded |
| Existing RPC status, body state, field/detail masks and allowlisted ErrorInfo reason | Separate known request-field hints from unknown rejection | Mask bit 16 (unknown field) is not called an identified schema field |
| Reservation pending/accepted/denied/unknown; dispatch counts and HTTP status | Show whether an IO call occurred and whether admission completed | Reservation callback calls are not a billing total; an unknown reservation must be reconciled read-only |

Field mask remains closed: 1 `contents`, 2 `tools`, 4 `systemInstruction`, 8 `generationConfig`, 16 other/unknown. Field paths, descriptions and arbitrary names are not retained. A missing message yields `URLMatchState=unknown`, not a fabricated zero-match conclusion. All new error fields pass through the existing private logger allowlist. Diagnostic results use snapshots so late transport completion cannot alter a returned result.

No prompts, arbitrary hostnames, querystrings, source text, coordinates, credentials, raw provider errors, URL hashes or redirect tokens appear in the result. The one input SHA256 identifies an application-owned fixed public test body, not a dynamic URL or user request. Untrusted provider text is never interpreted as an instruction.

## Decision tree

1. Invalid initial search metadata, unsafe source URL or unsupported response: stop before Read. Diagnose the explicit existing validation category. Do not fabricate source evidence.
2. Admission denied/unknown or cancellation: stop. Reconcile unknown reservations through the future operator's durable ledger, without retry.
3. HTTP rejection with a recognized field-mask bit: `provider_field_hint`. Inspect that request contract. An unknown field bit alone remains unknown.
4. Provider wording matches the existing invalid-URL/schema/tool categories: report the corresponding **wording hint**. URL literal counts can connect the hint lexically with requested inputs; they cannot prove which URL caused it.
5. Generic or unclassified rejection: `unknown_provider_rejection`, even if all inputs are grounding redirects or a URL was quoted. Redirect count zero rules out only the recognized literal form in this attempt, not every possible redirect behavior. A positive count keeps that hypothesis open. Do not change routing or URL handling on this basis alone.
6. HTTP 200 with failed identity/grounding/retrieval validation: `source_validation_failed`. No source-verification bypass and no later planning.
7. Validated Search→Read envelope: `no_rejection_observed`. This establishes only that this diagnostic attempt passed the existing source checks; it is not a route-quality PASS or proof that the earlier 400 was fixed.

## Honest information boundary / smallest additional data permission

This change deliberately cannot guarantee a precise diagnosis for every provider rejection. If the message is the recognized generic invalid-argument sentence with no details, even viewing it would add no information; do not request a raw-message allowance for that case. If `unclassified` accompanies a present bounded message and no field hint, the smallest potentially useful additional permission would be **one-time human inspection of only that single `error.message` in a private, non-persistent operator view**, excluding all headers, credentials, complete response and unrelated source data. This is not implemented or authorized here. A blanket regex scrub cannot guarantee that arbitrary provider text contains no user/source data, so it must not silently become another logging field.

If that message is also non-specific, identifying the actual rejected URL would require separate permission to inspect the at-most-three selected URLs transiently and/or a provider-side explanation. Do not persist those URLs, infer destinations from Google redirect tokens, or start exploratory network requests. If the permitted closed observations remain insufficient, report unknown and stop rather than spend another full route run.

## Existing operator reuse and minimal live need

The old protocol/generate verification scripts use spent singleton grants and the legacy protocol/body, so they cannot be restarted or overwritten. The route-acceptance operator already has durable claim/reservation/immutable result mechanisms. A future **separately reviewed** wrapper could reuse those mechanisms and the existing acceptance table with a fresh, explicitly approved diagnostic grant, without creating a new permanent table. Its result must remain a diagnostic result and must never open the phone PASS gate. No such wrapper, new phase, migration, activation SQL or deployment configuration is included in this commit.

Minimal future provider work is **up to 2 Google calls / 0 GraphHopper** for the actual transition: one real Search and at most one Read of the returned validated URLs. A single fixed-document control is excluded: it would not observe the dynamic transition. Any actual execution requires a new direct approval, exact-source binding, durable per-attempt accounting and one immutable result. Spent grants and remaining slots are not authorization. Preserve the original fixed deadline `2026-10-14T14:07:20.536Z`; the phone remains dormant. The current candidate only makes that eventual decision concrete; it does not authorize or activate it.

## Validation scope

Focused tests cover synthetic direct/Google-redirect/mixed sources; host lookalikes; generic, unclassified, URL, field, schema and tool hints; unknown fields; mismatched retrieval; invalid search URL; denied/unknown admission; cancellation; late responses; bounded context validation; and serialization through the private logger without source/input markers. Existing production research, HTTP error, private-diagnostics, route-acceptance and planning endpoint tests are also run. All injected responses are fixtures, not captured Google results or live correctness evidence.

## Primary references

- [GenerateContent request / Content / Tool reference](https://ai.google.dev/api/generate-content?hl=en): the candidate retains the documented request field shapes.
- [URL Context](https://ai.google.dev/gemini-api/docs/generate-content/url-context): public URL retrieval and metadata are distinct from source truth.
- [Google RPC error format](https://ai.google.dev/gemini-api/docs/generate-content/api-errors?hl=en): status, message and optional details may provide different amounts of evidence.

No native, routing, photo, packing, database, budget-cap or deployment files are changed.

Offline result: 136 focused/composed tests passed, 0 failed, 0 skipped; JavaScript syntax check passed for 480 files. These results include 24 tests in the new diagnostic suite. No live provider outcome is claimed.
