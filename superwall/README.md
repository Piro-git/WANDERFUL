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
npx superwall push        # seals a version; production untouched
```

Promoting a version or switching campaign 107450 to it is an owner decision; see
`docs/handoff/route-paywall.md` in the repository root.

## For coding agents

Follow the `superwall-framework` skill (layout, insets, mobile design, the CLI) and read
`DESIGN.md` first. Docs: `curl -sL https://superwall.com/docs/framework/llms.txt`.
