# Task handoff — route paywall as a Superwall code surface

- Task / branch: `codex/route-paywall`
- Status: ready for owner review (draft PR). Pushed to Superwall as paywall **302366**
  (version 3, `live 0`): not promoted, not in any campaign, 267685 untouched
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
  line on a topographic map, stats caption) → headline → three outcomes → two plan rows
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

## Outcome round (2026-12-06, version 3)

The owner wanted the page to sell the outcome, not features. Changes, nothing else moved
(layout, colours, plans, legal text, links and behaviour are as before):

- The three feature bullets became three outcomes: a bold result and one lighter line on the pain
  it removes, same 32pt mint icon boxes. EN / DE:
  - "Your next adventure, planned in a minute" / "One sentence, not an evening of research." —
    "Dein Abenteuer, in einer Minute geplant" / "Ein Satz statt eines Abends voller Recherche."
  - "Routes that fit you" / "Your distance, your climb — nothing to rebuild." —
    "Routen, die zu dir passen" / "Deine Distanz, dein Anstieg – kein Nachbauen."
  - "Stay on track, phone in your pocket" / "Route guidance works with the screen locked." —
    "Auf Kurs, das Handy in der Tasche" / "Routenführung auch bei gesperrtem Bildschirm."
  The brief's longer explanations were shortened so each line fits one row on iPhone 17 in both
  languages (measured: the original German lines all wrapped and pushed the weekly plan under
  the CTA). No new factual claims. New icon `FitIcon` (elevation profile); `MultiDayIcon` removed.
- Dropped: the fourth line "Multi-day trips, planned day by day". With it, the weekly plan's
  bottom edge on iPhone 17 with a route (656) ran into the CTA's fade (653), and the trial
  timeline sat fully under the CTA. Without it the weekly plan ends at 604.
- Trial timeline step 1: "Today — full access, no payment" / "Heute – voller Zugriff, keine Zahlung".
- No "Day 5 — we remind you" step (see the finding below).
- No "Cancel anytime in your Apple Account" line: the fine print directly under the CTA already
  says where and when to cancel, so it would repeat it, and iPhone 17 has no spare height.
- Layout tweaks to keep the fit rules: outcome rows 8px apart; on tall phones (≥ 900pt) the hero
  is 400:176 instead of 400:190, because German Pro Max with a route otherwise scrolled 11px.

### Trial reminder: finding (not built)

The framework can declare `notifications.trialReminder` in `config.ts`; on `freeTrial_start` the
paywall asks the SDK to schedule a local notification (no app code). But it is not reliable from
this paywall alone: SuperwallKit asks for notification permission right after the trial starts
(Superwall's "Trial Reminder Notifications" doc), and the app has no notification permission flow
of its own. A user who declines gets no reminder, so "we remind you" would be a promise the app
can't keep for everyone. To offer it honestly the owner would need to decide on: (1) adding
`notifications.trialReminder` (e.g. 2 days before the end of the 7-day trial, EN/DE copy in
`messages/`), (2) accepting the system permission prompt right after the purchase, and (3)
wording the timeline step conditionally ("we'll remind you if notifications are on") or only
after permission is known. The app pins SuperwallKit 4.16.1, which already schedules relative to
the trial end (needs ≥ 4.10.7). Test in sandbox, where the delay is minutes instead of days.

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
- Outcome round (version 3): `npm ci` (superwall 2.8.0, Node 22), `npm run typecheck` pass;
  `superwall push --id wanderful-dein-n-chstes-abenteuer`: version 3, no diagnostics, `live 0`.
  Studio matrix measured in the preview frame (route params via a host `template_variables`
  message with the full device/user/products records; products for the unpriced case as the
  array form): iPhone SE, iPhone 17, 17 Pro Max, 320×640; light and dark; EN and DE; with and
  without a route; trial-eligible and not; unpriced; worst-case CHF prices; `fontScale` 3.
  Results: no horizontal overflow anywhere; Pro Max scrolls 0 in every case (28pt spare in
  German with a route); iPhone 17 shows both plans at rest in every case (weekly ends 604 with a
  route, CTA at 669; the timeline's second step sits under the CTA fade and scrolls into view);
  SE scrolls under the pinned CTA; each outcome is one title row + one body row on iPhone 17 in
  both languages and on SE in German; at the largest text the fine print moves into the page as
  before; unpriced shows "Price in App Store", no badge and "Day 7 — first charge" without a
  price. Screenshots were taken with headless Chrome against the local studio and quantized
  to 128 colours (each < 30 KB).
- Not checked: a real iPhone (tap feel, real SF Rounded rendering, real `fontScale` values from
  SuperwallKit, store sheet), landscape (the app is portrait), Android (not a target).
  No iOS build was run; the app code is unchanged.

Screenshots (studio, sample USD prices, version 3): `docs/release/paywall/route-promax-light-en.png`,
`route-promax-dark-de.png`, `route-17-light-en.png`, `generic-se-light-en.png`,
`route-se-dark-de.png`, `route-se-largest-text-en.png`.

## Remaining and next action

- Owner review in the studio (link above; Compare › Original shows 267685 beside it), then
  decide on promotion and the campaign switch. Delete
  `superwall/paywalls/wanderful-dein-n-chstes-abenteuer/MIGRATION.md` once satisfied.
- Owner decisions open from the outcome round: the trial reminder (finding above), and whether
  the German "Anstieg" (chosen to fit one line) should read "Höhenmeter" again.
- To ship (owner decision, not done): in `superwall/` run `npx superwall promote` (makes
  version 3 of 302366 live and applies its settings: gated, fullscreen, both products). Then
  in campaign 107450 point the variant that shows 267685 at 302366. Pointing it back at 267685
  rolls back. Archive 267685 only after that.
- Check once on a device (Preview QR in the studio, or after promotion) with a sandbox build.
- The app side (another agent) adds `activity`, `ascent_m`, `duration_min` and `route_shape`
  to the `personal_route_preview` params.

## Continuation

Fetch this task branch, preserve existing work, inspect its commit and read this file before
editing. Main may not include this unfinished task yet.
