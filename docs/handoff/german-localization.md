# German localization

Goal: German and English throughout the app, selected during onboarding and in Profile. Branch starts from origin/main 5a526e3; no production changes.

## Inventory and sequence (source audit; not a visual acceptance test)

- Language selection and Profile language preference: implemented; selection persists and injects SwiftUI locale. The selection button now reflects the pending choice.
- Onboarding: partially translated in this checkpoint. Page headings, descriptions, choices, trust text, German recap and “so far” summaries are localized. A simulator UI test covers the welcome, activity, distance and summary path in German. Inspect the remaining steps and accessibility in both languages; external onboarding requires separate review.
- Home and planning: composer headings, voice-input states/permission messages, common clarification questions, location-choice labels and fixed recovery titles/messages have German copy. Simulator UI tests cover composer in both languages, German no-route recovery and missing-start clarification. Remaining: dynamic regional/research questions, provider errors, route examples, all voice states and accessibility; preserve user-entered places and prompts.
- Route suggestions, detail, guidance, research and weather: partially localized; weather has its own translated catalog. Audit dynamic copy, provider instructions and stored routes; provider text may remain in its original language. Verify safety wording and units.
- Saved routes: empty, loading, unavailable and cleanup dialog copy localized; data-model recovery/errors and populated routes need review. Profile: the Trail Profile summary/editor now localizes dynamic activity, route-shape and preference labels, duration ranges and validation messages. Focused simulator UI tests cover the editor and populated summary in German and English; further accessibility and full Profile walkthroughs remain. Preparation, account, premium and AI edit: partial coverage; dynamic strings and newer screens need a walkthrough. Some account, premium and AI edit strings were added.
- System prompts, external Superwall screens and provider content require separate verification; don't claim they follow app language without checking their configuration.

Catalog presence is not proof of screen coverage: SwiftUI `Text(String)` displays a verbatim value and interpolated/model-generated text needs explicit handling. Prioritize onboarding completion, then home/planning, route flows, and remaining tabs. Add focused language-switch tests and simulator walkthroughs for both languages at each stage.

## Checks and next action

Simulator app build passed. German onboarding UI test passed; language selector and saved-empty UI tests passed. The first UI-test attempt failed due to disk space; a retry passed. Trail Profile editor and populated summary UI tests passed in German and English. Composer, no-route recovery and missing-start clarification UI tests passed. Next audit dynamic regional clarification and route suggestion/detail flows. Update this inventory with verified results. Avoid translating user data or inventing route facts.
