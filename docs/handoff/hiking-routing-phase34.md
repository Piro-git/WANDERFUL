# Hiking routing Phase 34 — costly loops and one needless question

Branch `codex/hiking-routing-phase34` continues Phase 33 at dab861d and contains main 74a2208. Draft. No deployment, hosting, production setting or database change. **No Geoapify or Gemini call.** Everything about routes below is a prediction from the local tiles. A few public place names were sent to Apple's place search, which the app uses as well.

## Loop selection

Comparing all measured routes with their predictions showed a pattern. Outside Vienna nearly every wrong prediction cost the router more than 2.1 times its length (climbs, stairs). A small error there decides whether the router uses the way at all. The old search limits dropped many of these loops by accident, including good ones.

- The strict cost case now gets proportionally wider search limits, so such loops are compared again.
- Each loop carries its effort (cost divided by length). Above 2 it ranks lower, 0.3 per unit. Weights of 0.5 and 1 gave the same first choices but lost the second Thale loop below.

| Start | First choice in Phase 33 (measured) | First choice now (**predicted**, not measured) |
| --- | --- | --- |
| Lecco | 5,338 m, 26% retraced, 2/24 woodland | 5,202 m, 14%, 23% woodland |
| Thale | 5,251 m, 31%, 20/24 | the same loop. New second choice 5,108 m, 23%, 96% woodland |
| Rotorua | – | a loop already measured at 5,018 m, 0% |
| Vienna, Luxembourg, Harz, Lüneburg, Saxon Switzerland, Portland, Como, Takao, Vianden | – | unchanged |

Thale is therefore improved only for a second attempt. The loop search takes about 0.7 to 1.0 s for Lüneburg, before about 0.6 s.

**Correction to Phase 33:** the rule that kept the 36% route in the Thale town centre was not at fault. The alternative without retracing runs 1.8 km continuously along streets. From the town centre at most about half of a 5 km loop can lie in woodland. The rule stays unchanged.

## The question about Kurort Rathen

"Kurort Rathen, Sachsen" has exactly one match at Apple, named "Rathen". The word "Kurort" pushed the score just below the threshold. Titles that never tell two places apart (Kurort, Luftkurort, Erholungsort, Seebad and variants, "village of", "town of", "city of") are now ignored when names are compared. The threshold is unchanged. "Bad", "Stadt", "Dorf" and "Klein" are deliberately not in the list, because Stadt Wehlen and Dorf Wehlen are different places.

The app still asks for "Kurort Rathen" without a state, because Apple then answers with Traisen in Rhineland-Palatinate, and for "Neustadt, Sachsen", where Apple returns only Neustadt/Vogtland.

Known and unchanged: a state after the comma is not checked against the full address, so an exact name in another state can still be accepted.

## Checks

- Node 22.22.3 build: 622 files, no failure. `npm test`: 2,780 tests, 2,761 passed, 18 skipped, 1 failed (known Phase 1 V2 committed-range check, also fails on main). The new loop test fails when either change is removed.
- Route acceptance 10/10, research configuration check and `git diff --check` clean.
- iOS unit tests: 1,306 tests, 3 skipped, 3 failed. These are the same StoreKit tests as in Phase 33 (simulator StoreKit session).
- Debug and Release simulator builds succeed.
- Simulator, German app, local backend with all external calls blocked: "5 km Waldwanderung ab Kurort Rathen, Sachsen" no longer asks and reaches route planning. The route itself was blocked on purpose.
- Not run: full UI suite, physical iPhone, live routing.

## Next step

Return to the owner's original example, a three-day Harz hike with well-known highlights (Phase 35). The last ten phases dealt almost only with short loops. Decide on hosting for the iPhone test. A small live recheck of Lecco and Thale needs new approval. No raw tracks, map extracts, elevation tiles or keys are in Git.
