# Native Wikidata provenance — 21 October 2026

Continue on `codex/iphone-acceptance-20261012`. The normal-start fix remains intact. This change adds the explicitly agreed named-place fallback contract; it does not select a new backend deployment or activate network traffic.

## Changes

- `DynamicResearchStop.Source` decodes either the original OSM version/snapshot or a Wikidata entity revision, never a mixture. Wikidata ID, source URL, CC0 attribution, actual modified/retrieved timestamps, entity coordinate kind and declared P625 resolution are validated. New responses require a retrieval within 24 hours; saved source history remains readable without being rejuvenated.
- OSM freshness, GraphHopper geometry/order/distance, source-to-place web identity and exact photo filename/QID checks remain. Wikidata access can only be unknown without OSM references or access targets. Lodging evidence remains OSM-only.
- Source details distinguish OSM snapshot from Wikidata revision, modification and retrieval. The photo resolver uses Wikibase preferred rank, otherwise normal, rejects multiple best-rank claims and never falls back from an invalid preferred claim.
- The explicit photo licence `CC BY 3.0 de` maps to its German port URL. Only its exact observed English deed URL is canonicalized. Only the three observed Commons tracking key/value pairs are removed; unexpected or repeated query parameters are rejected. Fresh response photo URLs are canonical; historical stored-photo validation remains unchanged.

## Focused verification scope

Five new planning-contract tests cover identity/provenance/precision/freshness, geometry/access and exact photo licence binding. Three resolver tests cover dated public Ilsestein metadata, preferred-rank ambiguity and narrow licence/tracking normalization. One file-store roundtrip covers mixed Wikidata/legacy OSM evidence, photo attribution and separate packing state after reopening the store. Existing normal-start regressions are included in the coordinated validation.

At this source checkpoint, `git diff --check` and JSON fixture/catalog validation pass. Device build, simulator build and selected test execution are pending and must be reported using actual receipts. No signing, installation, physical app launch or provider action is part of this source change. Public metadata fixtures prove offline contract handling only; they do not prove a live route or iPhone acceptance.
