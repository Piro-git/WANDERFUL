# Geometric backtracking: length-based verification

This is an offline correction of demonstrated validator defects. It does not establish the geometry or first rejection reason of a previous live run, nor live provider, Wikimedia or iPhone acceptance.

## Failure and resulting behaviour

The old metric selected up to 160 vertices by index and counted opposing segment midpoints within 45 m. Adding collinear vertices could change a 4.2-km loop with 200 m of repeated traversal from accepted (0.333) to rejected (0.981). Conversely, a fully repeated 2-km out-and-back could be accepted (0.089) when only the outbound leg was densely sampled. Distinct parallel paths 30 m apart were classified as repeated.

`backtrackingGeometry.js` measures the union of reverse-direction shared arc intervals, divided by total traversed length. Both traversals of a shared arc contribute their length; multiple overlaps never count an interval twice. The loop/P2P rejection thresholds remain 0.45/0.35. All other provenance, statistics, waypoint, shape, detour, access, difficulty and target gates remain in place. The `resample` helper used elsewhere is unchanged.

The measurement definition changes deliberately; retaining the numeric thresholds does not make the old and new metrics interchangeable. Its closed version is `reverse_arc_length_v2`.

## Geometry and numerical limits

Coordinates define minor great-circle segments on the same 6,371,000 m sphere used by existing route validation. Zero-length duplicate vertices are ignored (sub-micrometre numerical differences are treated as coincident); antipodal/ambiguous arcs are unavailable. The metric uses horizontal route geometry, not elevation or road identifiers.

A symmetric plane-distance tolerance of 0.02 m and normal-alignment dot product of at least 0.9999999999 distinguish numerically coincident arcs. These are calculation tolerances, not a 45-m corridor or a claim of physical road identity. Tests distinguish parallel paths even 0.1 m apart. Curved or displaced representations outside the tolerance are different input geometry, not a collinear subdivision. Topological identity, permission, trail safety, and surface quality are not inferred. Vertically separate paths with coincident horizontal geometry remain indistinguishable and conservatively count as shared. Sub-tolerance distinctions cannot be resolved by this metric.

Long segments are split into at-most-100-m arcs for an Earth-centred 3D spatial hash. Boxes include arc sagitta and numerical padding, including around poles and the date line. The denominator and interval unions retain actual lengths; there is no per-segment weighting or fixed trimming loss. End-point-only intersections have zero shared interval. Matching is independent of traversal orientation, vertex count and collinear subdivisions within the computation limits.

Work limits: at most 200,000 input vertices, 100,000 indexed pieces, 1,000,000 candidate comparisons and 10,000 km total length. Exceeding any bound produces `backtracking_evidence_unavailable`, never acceptance or a fabricated zero. Such inputs may differ in computational availability despite representing an otherwise simple route. Limits are protective, not a promise of support for all geometry densities. The union list has at most twice the bounded number of candidate comparisons. No quadratic all-pairs scan over an unbounded input occurs.

For explicit `repeatedPath`, both dynamic routing and research-led routing use the same interval calculation in either direction (`shared_arc_length_v1`), preserving the existing 0.02 tolerance. This also prevents repeating an entire circuit in the same direction from being treated as zero shared path. Incomplete analysis rejects the constraint. This is geometry evidence under the existing tolerance, not proof of distinct OSM ways or absolute absence of all repeated centimetres.

## Feedback and privacy

On excessive backtracking the validator returns only validated geometric evidence: version, ratio, unchanged threshold, total geometric length and repeated length. Values are finite, bounded and mutually consistent. Router and planner revalidate the evidence against route type and an actually exceeded threshold. No provider distance, time, ascent or descent is disclosed from an early rejected route; the router's later flat-3D check is not bypassed.

Revision feedback asks for a different spatial circuit from existing complete discovered records and explains that simply reversing the itinerary does not remove shared paths. Coordinates remain selection hints; GraphHopper must measure the result. There is no new model call or deterministic fabricated routing. The prompt explicitly avoids resolving an already discovered place again. This is a targeted selection hint, not proven live latency improvement.

Private completion evidence includes at most five route attempts: ordinal, router acceptance, closed rejection reason, duration, and optional valid backtracking failure evidence. Router acceptance does not imply that later current-information/quality/media gates passed. Provider exceptions retain a failed-attempt row without raw error text. Timings aggregate only closed phases: web, model, search, resolve, route, currentInformation, quality, access, evidence and media. Source-document lookups are part of evidence, not separate provider traces. Numbers are capped at 150,000 ms per recorded phase/attempt. Both endpoint projection and private logger independently filter fields. These records are not placed in public route or error payloads; raw prompts, source names, coordinates, IDs, provider messages and secrets are excluded. Route geometry/ordered IDs still are not retained, so exact historical route reconstruction remains unavailable.

## Regression and performance evidence

Credential-free Node 22 tests cover the eleven original probes plus a point crossing, reversed and duplicate-point variants, general-latitude great-circle subdivisions, interval union with multiple passes, unchanged P2P thresholds, explicit repeatedPath in both callers, date-line/polar geometry, narrow parallel arcs, the existing published native fixture, malformed evidence and resource exhaustion. Flow tests use the real validator/router, a scripted two-attempt correction, fixed budgets, a controlled clock, no unchecked height/statistics forwarding, both private boundaries and endpoint public-output checks. Existing dynamic, LLM, private-diagnostic and research-led tests are included.

Focused run: 411 tests passed, zero failures/skips. On this Mac under concurrent test load, 10,001 points over 100 km completed in 43.03 ms with 10,000 pieces and 56,127 comparisons. A pathological 20,001-point repeated 1-m segment exhausted the comparison bound in 289.60 ms and rejected. Earlier isolated measurements were about 11 ms and 177 ms. These are fixture observations, not portable latency guarantees.

The prior live plan spent 110,462 ms before completing current-information, quality or media; only 9,538 ms remained against 120,000 ms. This patch does not raise timeouts, budgets or provider limits and does not prove the complete success path fits that time. Controlled-clock tests preserve the existing revision deadline blocker. Meaningful future latency assessment needs the new phase evidence from a separately authorized run; a wall-clock reservation redesign would be a separate change, not an unreviewed expansion here.

No SQL, deployment, domain, provider-account or native app configuration is changed. No real provider request or iPhone build is part of these tests.

## Update 2026-12-02: corridor measure (`reverse_corridor_length_v3`)

This update supersedes the statements above that only arcs within 2 cm count and that paths 0.1 m apart stay distinct. An independent offline review showed a 7.5 km retrace measuring 0 % when the coordinates were rounded to 6 decimals or the return was offset by 1–3 m. The bike circuit retry then accepted it as a loop.

The ratio is now the union of the exact intervals above and *corridor runs*:

- The route is resampled every 10 m along straight geographic segments, as it is drawn. For routes over 1,000 km the spacing grows to keep at most 100,000 samples.
- A sample matches when it lies within 4 m of another part of the route. Headings over a 40 m window must differ by at least 150°. For `repeatedPath`, a same-direction pass at most 30° apart and more than 80 m away along the route also counts.
- Runs shorter than 50 m are incidental: crossings, switchback apexes and stop approaches. The exact measure still counts those. Each run is trimmed by 4 m at both ends, so a path that merely ends near another adds nothing.
- A 3D grid bounds the work to 2,000,000 segment checks. Exceeding it fails closed with `backtracking_evidence_unavailable`, like the other limits.

Rounded and 0–3.5 m offset returns now measure above 0.99. Returns 5.6 m, 8 m and 30 m away still measure 0, and so do the genuine loop, crossing and published fixtures. A U-turn apex has no defined heading, so a fully offset out-and-back measures about 0.97 rather than 1. The 0.45 loop and 0.35 one-way thresholds are unchanged. Evidence recorded as `reverse_arc_length_v2` is still accepted under its own version. The `repeatedPath` metric is now `shared_corridor_length_v2`.

An audit ran the old and new metrics on every route measured by `npm test` and the acceptance gates. It also covered all 69 line geometries in the repository's JSON fixtures. Only one existing fixture changed: `unreachable_stop` in `llmFirstPlanning.test.js`, from 0 to 0.34. Its return leg runs within 10 m of the outbound line and converges on the far stop, so counting the shared part is correct. It was and still is rejected first as `waypoint_not_reached`. No previously accepted route is now rejected. A 20,001-point, 100 km genuine loop measures in about 100 ms on this Mac. That is a fixture observation, not a latency guarantee.
