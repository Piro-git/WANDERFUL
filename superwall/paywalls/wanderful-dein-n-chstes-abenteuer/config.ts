import { definePaywall } from "superwall/config";

/*
 * Placement `personal_route_preview`: shown when the user opens their second
 * route. Rebuilt as code from the visual-editor paywall 267685, which keeps
 * serving until campaign 107450 points at this one (an owner decision).
 */
export default definePaywall({
  name: "Wanderful – Route preview (DE/EN)",
  platforms: ["ios"],
  products: {
    annual: "com.trailmind.app.premium.annual",
    weekly: "com.trailmind.app.premium.weekly",
  },
  // Same two colours as --color-bg in design/tokens.css: what shows behind a rubber-band scroll.
  background: { light: "#F7F5ED", dark: "#0F1712" },
  featureGating: "gated",
  localization: { defaultLocale: "en" },
});
