# German localization

Goal: German and English throughout the app, selected during onboarding and in Profile. Branch starts from origin/main 5a526e3; no production changes.

## Inventory and sequence (source audit; not a visual acceptance test)

- Language selection and Profile language preference: implemented; selection persists and injects SwiftUI locale. The selection button now reflects the pending choice.
- Onboarding: partially translated in this checkpoint. Page headings, descriptions, many choices and trust text now use catalog lookup. Dynamic recap/“so far” sentences, activity labels, hours and VoiceOver/interpolated strings still require localization and tests. Inspect all eight pages in both languages.
- Home and planning: partially localized; audit dynamic model strings, composer, errors, examples and accessibility. Do not translate user-entered place names.
- Route suggestions, detail, guidance, research and weather: partially localized; weather has its own translated catalog. Audit dynamic copy, provider instructions and stored routes; provider text may remain in its original language. Verify safety wording and units.
- Saved routes, preparation, profile/account, premium and AI edit: static catalog coverage exists but dynamic strings and newer screens need a full walkthrough. Account and premium include missing static entries.
- System prompts, external Superwall screens and provider content require separate verification; don't claim they follow app language without checking their configuration.

Catalog presence is not proof of screen coverage: SwiftUI `Text(String)` displays a verbatim value and interpolated/model-generated text needs explicit handling. Prioritize onboarding completion, then home/planning, route flows, and remaining tabs. Add focused language-switch tests and simulator walkthroughs for both languages at each stage.

## Checks and next action

Build and test results are reported in the task receipt. Continue with dynamic onboarding summaries and accessibility; then audit each screen and update this inventory with verified results. Avoid translating user data or inventing route facts.
