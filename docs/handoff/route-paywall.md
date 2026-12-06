# Task handoff — route paywall as a Superwall code surface

- Task / branch: `codex/route-paywall`
- Status: ready for owner review (draft PR). Pushed to Superwall as paywall **302366**
  (version 2, `live 0`): not promoted, not in any campaign, 267685 untouched
- Studio: https://app.superwall.com/25958/52425/paywalls/302366/studio
- Last writer: local Mac agent; handed off
- Goal: the paywall for placement `personal_route_preview` (Superwall app 52425, project 28181)
  as a code-first surface in `superwall/`, German and English, replacing the visual-editor
  paywall 267685. The first route is free; this paywall appears when the user taps "Open" on
  their second route, so the hero is the route they just planned.

## Completed and decisions

- `superwall/` is a self-contained Superwall framework project (`superwall@2.8.0` pinned,
  React 19). Scaffolded with `superwall create --from 267685`, so `superwall.lock` records
  267685 as the origin (Compare › Original in the studio). The paywall directory name
  `wanderful-dein-n-chstes-abenteuer` was chosen by the CLI; it was kept because renaming it
  would mean hand-editing the lock. The dashboard name comes from `config.ts`:
  "Wanderful – Route preview (DE/EN)".
- One page, top to bottom: close (✕, 44pt, top right over the hero corner) → hero card (route
  line on a topographic map, stats caption) → headline → three benefits → two plan rows
  (yearly pre-selected) → trial timeline (yearly + trial-eligible only) → pinned actions (CTA,
  fine print, Restore · Terms · Privacy).
- Copy lives in `messages/en.ts` (default) and `messages/de.ts`; no string is a literal in JSX.
  Plural forms (`_one`/`_other`) are picked with `Intl.PluralRules`.
- Prices are never hardcoded. Yearly row: "{price} / year" is the strongest text in the row
  (3.1.2); under it "7 days free · ≈ {weeklyPrice}/week" only when the store reports trial
  eligibility (`useIntroductoryOffer().eligible === true` and `trialPeriodDays > 0`), else
  "≈ {weeklyPrice}/week". The per-week figure is the store's own `weeklyPrice`. Badge
  "Save {n}%" = floor(1 − annual.rawPrice / (weekly.rawPrice × 52)), hidden when either raw
  price is missing or the currencies differ. Unpriced rows read "Price in App Store"; the CTA
  then reads "Continue" and the fine print keeps only the renewal sentences.
- Purchase: `purchase(selected)`; `completed` → success haptic (the SDK dismisses),
  `failed` → one notice line ("The purchase didn't go through. Try again."), `abandoned` →
  nothing. No loading state. Restore: `await restore()`; copy covers both "nothing to restore"
  and a store error. Terms → Apple standard EULA; Privacy → `getwanderful.app/privacy` (EN) or
  `/datenschutz` (DE) by the active catalog locale. All links go through `openUrl`.
- Layout: the close button sits over the hero's top-right corner, and the route fitting keeps the
  line out of that corner. The hero grows on tall phones and shrinks on short ones. At a large
  text size (`device.fontScale` > 1.15) the fine print moves into the page just above the CTA,
  so only the CTA and the links stay pinned. Plan prices wrap under the label when there is no
  room beside it.
- Text size: a web view ignores Dynamic Type, so the layout scales `rem` by the host's
  `device.fontScale`, clamped to 0.9–1.35. German "Terms" is "Bedingungen" so the three links
  share one row on iPhone SE.
- Brand from `TrailMind/Theme/TrailTheme.swift` and the landing site palette; light and dark
  via `:root.dark`; `background` in `config.ts` matches `--color-bg` (`#F7F5ED` / `#0F1712`).
  Type is SF Pro Rounded (`ui-rounded`) on iOS with the site's Nunito latin subset as fallback.
- Settings carried over from 267685: iOS, fullscreen, `featureGating: "gated"`, both product
  slots. Not carried over on purpose: the template's leftover content (yoga copy, reviews, user
  counts, "50% off" offer) and the "Abo verwalten oder kündigen" link (the fine print names the
  Apple Account settings instead); the old Privacy link read `params.privacy_policy_url`, which
  the app never sends.

## Placement params contract (all optional)

| Param | Type | Use |
| --- | --- | --- |
| `route_type` | string: `loop`, `pointToPoint`, `multiDay` (the current Swift raw values `Loop`, `Point to point`, `Multi-day` are accepted too) | stats label; a loop draws no end dot |
| `activity` | string: `hiking`, `trailRunning`, `biking` (also `Hiking`, `Trail running`, `Biking`) | stats label ("Loop hike" / "Rundwanderung") |
| `distance_km` | number (or numeric string) | "14.2 km", locale-formatted |
| `ascent_m` | integer | "420 m ↑" |
| `duration_min` | integer | parsed, not shown (the approved stats line has no duration) |
| `route_shape` | string `"x,y x,y …"`, ≤ 64 integer points in a 0–1000 square, y down, no real coordinates | the hero line, fitted and centred with its proportions kept |
| `free_route_used` | bool | accepted, not used by the layout |

With no `route_shape` the hero shows the contour map with an abstract dotted trail and no
numbers. With neither shape nor distance the headline is the generic one ("Open more routes
with Premium" / "Mehr Routen öffnen mit Premium").

## Checks

- `npm install` (superwall 2.8.0, Node 22) and `npm run typecheck`: pass.
- `superwall dev` studio, checked by measuring the page in the studio's preview frame
  (positions, overflow, scroll height) and by screenshots:
  - iPhone SE (375×667), iPhone 17, iPhone 17 Pro Max, iPhone Duo (closed), and responsive
    320×640; light and dark; EN and DE; with route params (loop hike; point-to-point ride),
    without params (generic hero and headline); trial-eligible and ineligible; unpriced
    products; worst-case prices ("1.299,99 CHF"); the largest text size (`fontScale` 3,
    clamped to 1.35). No horizontal overflow anywhere. Pro Max fits without scrolling.
    iPhone 17 shows both plans at rest. On SE the page scrolls under the pinned CTA.
  - The studio's Variables panel only lists params the app has already sent (no `route_*`
    params yet), so the route params and `fontScale` were fed to the preview frame as a host
    `template_variables` message.
  - Purchase outcomes in the studio: failed shows the notice and the button stays enabled;
    abandoned changes nothing. Restore: restored and nothing-to-restore each show their copy.
    Terms, Privacy and close reach the host (`open_url`, `close`).
- Mobile-design audit: no `env()`, `position: fixed`, `transition: all`, `ease-in`,
  `scale(0)`, viewport-height boxes, storage or `<a href>`. Every `:hover` is pointer-gated,
  every control has `:active` and a haptic, tap targets are ≥ 44pt, entrances gate on
  `paywall_open`, reduced motion fades without movement, every string comes from
  `messages/`, `background` in config equals `--sw-background`, and the font is a 38 KB woff2
  subset.
- `superwall push`: version 1, then version 2 after fixing the one design-token diagnostic.
  No diagnostics remain.
- Not checked: a real iPhone (tap feel, real SF Rounded rendering, real `fontScale` values from
  SuperwallKit, store sheet), landscape (the app is portrait), Android (not a target).
  No iOS build was run; the app code is unchanged.

Screenshots (studio, sample USD prices): `docs/release/paywall/route-promax-light-en.png`,
`route-promax-dark-de.png`, `generic-se-light-en.png`, `route-se-largest-text-en.png`.

## Remaining and next action

- Owner review in the studio (link above; Compare › Original shows 267685 beside it), then
  decide on promotion and the campaign switch. Delete
  `superwall/paywalls/wanderful-dein-n-chstes-abenteuer/MIGRATION.md` once satisfied.
- To ship (owner decision, not done): in `superwall/` run `npx superwall promote` (makes
  version 2 of 302366 live and applies its settings: gated, fullscreen, both products). Then
  in campaign 107450 point the variant that shows 267685 at 302366. Pointing it back at 267685
  rolls back. Archive 267685 only after that.
- Check once on a device (Preview QR in the studio, or after promotion) with a sandbox build.
- The app side (another agent) adds `activity`, `ascent_m`, `duration_min` and `route_shape`
  to the `personal_route_preview` params.

## Continuation

Fetch this task branch, preserve existing work, inspect its commit and read this file before
editing. Main may not include this unfinished task yet.
