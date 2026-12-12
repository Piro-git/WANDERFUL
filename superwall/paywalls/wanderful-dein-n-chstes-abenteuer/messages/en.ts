// English catalog, the default locale. Prices are never written here: they
// come from the store and are interpolated as {price}. Keys ending in _one /
// _other are chosen in code with Intl.PluralRules (the catalog has no plural engine).
export default {
  close: "Close",
  hero: {
    routeLabel: "The shape of your route",
  },
  stats: {
    distance: "{value} km",
    ascent: "{value} m ↑",
  },
  route: {
    loop: {
      hiking: "Loop hike",
      trailRunning: "Loop run",
      biking: "Loop ride",
      any: "Loop",
    },
    pointToPoint: {
      hiking: "One-way hike",
      trailRunning: "One-way run",
      biking: "One-way ride",
      any: "One-way route",
    },
    multiDay: {
      hiking: "Multi-day hike",
      trailRunning: "Multi-day run",
      biking: "Multi-day ride",
      any: "Multi-day trip",
    },
    any: {
      hiking: "Hike",
      trailRunning: "Trail run",
      biking: "Ride",
    },
  },
  headline: {
    route: "Open your route — and every one after",
    generic: "Open more routes with Premium",
  },
  // Outcomes, not features: what a trip looks like with the app. No claim beyond what the app does.
  outcomes: {
    request: {
      title: "Turn your idea into a route",
      body: "Say or type the trip you have in mind.",
    },
    fit: {
      title: "Routes that fit you",
      body: "Your distance, your climb — nothing to rebuild.",
    },
    track: {
      title: "Stay on track, phone in your pocket",
      body: "Route guidance works with the screen locked.",
    },
  },
  plans: {
    label: "Choose a plan",
    annual: "Yearly",
    weekly: "Weekly",
    perYear: "{price} / year",
    perWeek: "{price} / week",
    unpriced: "Price unavailable",
    retryHint: "The App Store hasn’t returned a price. Check your connection.",
    reopen: "Close this offer and open the route again.",
    trialEquivalent_one: "{days} day free · ≈ {price}/week",
    trialEquivalent_other: "{days} days free · ≈ {price}/week",
    trialOnly_one: "{days} day free",
    trialOnly_other: "{days} days free",
    equivalent: "≈ {price}/week",
    save: "Save {percent}%",
  },
  timeline: {
    label: "How the free trial works",
    today: "Today — full access, no payment",
    charge: "Day {days} — first charge of {price}",
  },
  cta: {
    trial_one: "Start {days} day free",
    trial_other: "Start {days} days free",
    annual: "Continue · {price} / year",
    weekly: "Continue · {price} / week",
    retry: "Retry prices",
  },
  legal: {
    trial_one: "Free for {days} day, then {price}/{period}.",
    trial_other: "Free for {days} days, then {price}/{period}.",
    priced: "{price}/{period}.",
    renewal:
      "Renews automatically until cancelled. Cancel at least 24 hours before the end of the period in your Apple Account settings. Payment is charged to your Apple Account.",
  },
  period: {
    year: "year",
    week: "week",
  },
  links: {
    restore: "Restore",
    terms: "Terms",
    privacy: "Privacy",
  },
  purchase: {
    failed: "The purchase didn't go through. Try again.",
  },
  restore: {
    restored: "Purchases restored.",
    failed: "No purchase to restore was found, or the App Store didn't answer. Try again.",
  },
} as const;
