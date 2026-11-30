# Task handoff

- Task / branch: route weather UX / `claude/route-weather-ux` (based on `claude/launch-v1-scope`)
- Status: merged onto current main through `codex/route-weatherkit-v1` (2026-11-28); see `docs/handoff/route-weatherkit-v1.md`. The notes below describe the original branch, before main's route detail redesign.
- Last writer: local; handed off
- Goal: make route weather part of the trip plan instead of an on-demand widget.

## Completed

- One start time per route: `TrailRoute.plannedStartAt` (saved additively in
  `SavedRouteStore`), passed from Home "Plan for a date" into `RouteDetailView`.
  `RouteTripStartPicker` offers Today / Tomorrow / next weekend day / Other time and
  is shared by weather and the local reports recheck.
- `RouteWeatherCard` sits under the route stats, loads automatically for the start
  and shows a plain headline (`RouteWeatherOutlook`), sunset versus planned finish
  (`RouteDaylightNote`), an hourly strip at the point you reach each hour
  (`RouteWeatherPlan.timeline`), per-point details and the Apple Weather attribution.
- WeatherKit now also supplies precipitation chance and type, gusts, UV, symbol and
  sunrise/sunset (one optional daily request at the start point).
- Packing list: `RouteWeatherPackingSection` shows forecast reminders
  (`RouteWeatherPackingHint`) when a fresh forecast exists; no items are added.
- About, privacy inventory and V1 scope describe the automatic load and the
  sunrise/sunset request. German strings in `RouteWeather.xcstrings`.

## Checks

- Focused simulator tests (RouteWeather, AppEnvironment, PrivacyReleaseContent,
  SavedRouteStore, HikePreparation, ReleaseSurfaceTruth): all pass except the
  pre-existing `testRouteSuggestionsExposeOneCompleteOuterAccessibilityAction`
  failure that is also on `main`.
- Card snapshots reviewed in English, German, German at accessibility3 and without
  a start time.
- Not run: live WeatherKit (needs the paid team's App ID capability), full unit and
  UI suites, a rendered snapshot of the packing section.

## Next

Enable WeatherKit on the App ID, then accept on a signed device: live forecast,
light/dark attribution mark, offline state, sunset note, packing reminders.
