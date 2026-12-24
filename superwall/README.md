# Wanderful paywalls (Superwall framework)

Each directory under `paywalls/` is one surface: React pages in `app/`, products and settings
in `config.ts`, copy in `messages/<locale>.ts`. `superwall.lock` binds them to the Superwall
app (52425, iOS); commit it and `superwall.d.ts`, never edit either by hand.

| Paywall | Placement | Notes |
| --- | --- | --- |
| `paywalls/wanderful-dein-n-chstes-abenteuer` | `personal_route_preview` | Route paywall, DE/EN. The directory name was chosen by `superwall create --from 267685`; the dashboard name is set in `config.ts`. |

```bash
npm ci                    # once; node_modules stays out of git
npx superwall dev         # the studio on :6100
npm run typecheck
npm test                  # offline paywall tests in English and German
npx superwall push        # seals a version; production untouched
```

Promoting a version or switching campaign 107450 to it is an owner decision; see
`docs/handoff/route-paywall.md` in the repository root.

## For coding agents

Follow the `superwall-framework` skill (layout, insets, mobile design, the CLI) and read
`DESIGN.md` first. Docs: `curl -sL https://superwall.com/docs/framework/llms.txt`.

## Local tooling

Use Node 22.12 or newer on the Node 22 line. The scoped npm override keeps
the HTML parser in jsdom on the [patched release](https://github.com/advisories/GHSA-wp8c-jm64-5g84).
The parser loads as an ES module from jsdom. Remove the override when the
pinned Superwall tooling and jsdom both use an unaffected parser by default.

## Release check

Use the app build that handles `wanderful_retry_prices` with this paywall.
When a selected price is missing, the purchase action is replaced by a retry.
The callback asks the app to present the same gated route again after dismissal.
Test this with both products, missing prices and a returning subscriber in
TestFlight. A retry must never initiate a transaction. Keep event collection
and Apple Search Ads attribution off and test the campaign without attribution.
