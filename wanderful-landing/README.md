# Wanderful landing page

German-language, buildless landing page. Serve the contents of `dist/` from any static host. For a local preview, run `python3 -m http.server 8742 --directory dist` from this directory and open [the local page](http://127.0.0.1:8742/).

The two examples are stored in the page. Their maps are local SVGs and the route toggle needs no network access. The examples were routed with Valhalla on 2026-11-18 for this preview. The route lines and background use [OpenStreetMap data under ODbL](https://www.openstreetmap.org/copyright). The ascent figures are rounded from positive differences along Valhalla's sampled elevation profile. The card shows estimated walking times and ascent. The app's brand mark, mascot, and icons come from its Wanderful asset catalog, and the hero landscape is adapted to fit the web layout.

The landing page is a product preview. The primary action opens the demo. Replace it with a verified release destination once one is available.
