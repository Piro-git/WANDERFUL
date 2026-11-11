# Trail Buddy design references

These are the final mockups the user approved on 2026-11-02 to 2026-11-06 in the T3 design chat "Explore Three Wanderful Home Designs". They are screenshots of the published HTML mockups, recovered from the chat attachments after the `/tmp/wanderful-concepts` originals were lost.

| File | Screen | Notes |
|---|---|---|
| `01-home.png` | Home (hybrid v5) | Returning user and first launch. Tab bar: Explore, raised Plan button with the mountain icon, Saved. Profile is the "P" avatar. |
| `02-icons-and-chips.png` | v3 icon sheet and setting chips | Own icon set and the editable Hike/Loop/km chips. The v3 home layout shown here is superseded by v5. |
| `03-loading-and-results-v1.png` | Loading steps and first results layout | The loading steps are still valid. The results layout is superseded by `04`. |
| `04-results.png` | Route results | One full card per route. Wikimedia photos come first and can be swiped, and the last page is the Apple Maps route. The card shows only the label, distance, time and ascent. |
| `05-route-detail.png` | Route detail | Photo pager, stats, elevation, along the way, your request vs. what was matched, weather (behind `ROUTE_WEATHER_ENABLED`, off by default), and "Before you go". |
| `06-navigation.png` | Navigation | Komoot-style heading-up map, turn banner, and bottom bar with the mascot on the progress bar. The "Ask your guide" sheet needs a sourced-facts backend that does not exist yet. |

## Design rules from the design chat

- The scene, the mascot and the frame can be playful. Anything that states a fact about a route stays sober.
- Requested but unverified wishes use a dashed sand-coloured chip ("requested · not verified").
- Route labels come only from real stats: Closest match, Shorter loop, More elevation.
- Photos appear only when they come from a verified Wikidata/Commons match with full attribution. If there is no match, the card opens on the map.
- Mockup numbers, weather values and facts are illustrative. They are not app data.
