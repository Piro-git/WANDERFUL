# Design system

Read this before building any surface here, and keep it in sync with `design/tokens.css`: a
change to the brand changes both. Every paywall's `theme.css` imports `design/tokens.css` and
`design/base.css`.

## Brand

Wanderful's calm outdoor register: Apple Maps clarity, Apple Fitness polish. Warm off-white
paper, graphite ink with a green cast, deep forest green for the one primary action, meadow
green for selection and icons, warm sand for small highlights. Values come from the app's
`TrailTheme` (`TrailMind/Theme/TrailTheme.swift`) and the landing site's palette
(`wanderful-landing-trail-buddy`). No decorative gradients; one hairline shadow at most.

## Colour

- `--color-bg` `#F7F5ED` / `#0F1712`: the page. The same two values are `background` in each
  paywall's `config.ts`, so a rubber-band scroll never flashes another colour.
- `--color-surface`: cards and plan rows. `--color-mint` / `--color-mint-strong`: selected rows
  and icon tiles.
- Ink: `--color-fg`, `--color-fg-secondary` (≥ 4.5:1 on the page in both schemes).
- `--color-forest` with `--color-on-forest`: the primary button only. In dark mode it flips to
  the light meadow green with dark ink, so the one CTA still leads.
- `--color-accent`: the selected edge, the radio, icons, the trial timeline.
- `--color-sand` with `--color-sand-ink`: the savings badge.
- Map: `--color-map`, `--color-contour`, `--color-route`, `--color-route-casing`.

## Type

- SF Pro Rounded through `ui-rounded` on iOS (what the app uses); the landing site's Nunito
  (latin subset, `assets/fonts`) where SF Rounded doesn't exist.
- Sizes in rem: `--text-xs` 12 (fine print), `--text-sm` 13 (links, secondary lines),
  `--text-md` 15 (benefits, labels), `--text-base` 17 (buttons, prices), `--text-title` fluid.
- Weights 600 / 700 / 800. Headlines 800 with −0.02em tracking. Prices use tabular figures.

## Shape and spacing

- Radii: 10 (icon tiles), 16 (buttons, plan rows), 24 (the hero card), full (pills, radios).
- Spacing steps of 4. Touch targets ≥ 44px; the primary button is 54px tall and full width.

## Controls

- `.button`: the primary action, once per screen. `.link`: quiet text actions under it.
  `.close`: the iOS close disc. `.notice`: one line of outcome copy.
- Every control presses to scale 0.96–0.98 in 80ms and settles in 200ms. Selection changes
  colour instantly and cross-fades a ring layer's opacity. Only `transform` and `opacity` move.

## Voice

- Short, plain and specific; say what the user gets. Sentence case, no exclamation marks.
- Never claim what the app doesn't do: no weather, offline maps, reviews or user counts.
- Prices come from the store (`{price}`), never typed into a catalog.
