# Migrating "Wanderful – Dein nächstes Abenteuer" to code

Rebuild this dashboard paywall as a framework paywall. Follow the
`superwall-framework` skill's migration playbook
(`references/migrate-from-editor.md`); this file is its input and is
deleted when the migration is done.

## Source

- Dashboard paywall: 267685 (`wanderful--dein-nchstes-abenteuer-24bb-2026-09-15`)
- Served document: https://user-content.superwalleditor.com/runtime/sha/e66a3eb544e8/store/document/PnRFpCTOt8YPAOChMBgS3
- Screenshot: https://paywall-screenshots.superwall.com/VzpVBl0nwUVC8aJfzpR9D.png
- Platform: ios
- Presentation: fullscreen

## Products

| Reference | Store | Identifier |
| --- | --- | --- |
| `annual` | app-store | `com.trailmind.app.premium.annual` |
| `weekly` | app-store | `com.trailmind.app.premium.weekly` |

## Inventory

- Pages: 1
- Drawers: 0
- Elements: stack ×60, text ×37, icon ×9, svg ×1
- Actions: open-url ×3, purchase ×2, set-product-index ×2, restore ×1, close ×1
- Product variables in text: `{{ params.privacy_policy_url }}`, `{{ products.annual.price }}`, `{{ products.weekly.price }}`
- Locales: none beyond the default

## What `config.ts` already carries

Name, platform, products, presentation, feature gating, scrolling, game
controller, on-device cache, background. Everything under `app/` is the
starter and has to be rebuilt from the source.

## Done when

- Every page, state and locale of the source is rebuilt, verified side by
  side against **Original** in the studio's Compare menu, in both schemes.
- The user has reviewed it and asked for the push.
- This file is deleted. The dashboard paywall keeps serving until a campaign
  points at the new one.
