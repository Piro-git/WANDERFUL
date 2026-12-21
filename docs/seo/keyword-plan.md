# Keyword plan

Maintained by the keyword analyst. The content agent takes the first open row that is not waiting for a date. No search volumes are available; evidence is our own Search Console data and a look at the results pages.
Status: open, in PR #, live (date), parked. Last review: 14 December 2026.

How the results pages were checked: a web search tool that reports US results, plus opening the leading pages. It shows which pages and page types come up. It is not a Google ranking for Germany.

## Existing pages

Queries are from 28 days to 11 December 2026, with average position. Most rows have one to three impressions, so positions are hints only.

| Page (DE / EN) | Intent | Queries seen | Status |
|---|---|---|---|
| `/de` / `/` | AI hiking route planner, iPhone app | wanderful 6 | live |
| `/ratgeber/rundwanderung-planen` / `/guides/plan-a-loop-hike` | Plan a loop by distance, climb and available time | loop hiking 48.5, hiking loop 55 | live, reworked 14 Dec 2026 (PR #90); English page was not indexed before the change, recheck 21 and 28 Dec |
| `/ratgeber/ki-wanderroute-pruefen` / `/guides/check-ai-hiking-route` | Can AI plan a hike, how to check it | none disclosed; English page 4 impressions at 22.5 | live; German page crawled 5 Dec and not indexed, see queue 1 |
| `/ratgeber/komoot-alltrails-ki` / `/guides/komoot-alltrails-ai` | Komoot and AllTrails in ChatGPT | komoot claude 9, komoot chatgpt 49 | live |
| `/ratgeber` / `/guides` (hubs) | Overview of the guides | German: 16 queries, 22 of the hub's 28 impressions. How-to: kriterien tourenplanung 5.5, wandertour planen 29.5, wanderwege planen 41.3, wanderroute planen 47, wanderung planen 51, planung wanderung 65. Tool: routenplaner wandern 33, routenplaner wanderung 37, wanderrouten planer 39, tourenplaner wandern 79. Measuring: wanderstrecke messen 96, tourenplanung berechnung 98.5. English: hike planner 66 | live; the hubs stand in for a missing article, see queue 3 |

No disclosed query shows two of our pages. The wrong-page problem is the German hub answering how-to queries.

## Queue

| # | Topic (one intent) | Main term DE / EN | Close variants | Evidence (14 Dec 2026) | Our own contribution | Links to set | Status |
|---|---|---|---|---|---|---|---|
| 0 | Index repair before new pages (index guard, 18 Dec 2026) | — | — | Search Console 18 Dec: only 3 of 10 content pages indexed (`/`, `/guides/check-ai-hiking-route`, `/guides/komoot-alltrails-ai`). Since 14 Dec out: `/de`, `/guides`, `/ratgeber`, `/ratgeber/rundwanderung-planen`, `/ratgeber/komoot-alltrails-ki` (all "Crawled - currently not indexed", last crawls 25 Nov to 6 Dec, so dropped without a new crawl). Verified clean: HTTP 200, own canonical, no noindex, robots.txt allows all, hreflang de/en/x-default, all in sitemap, linked from `/de`. Hypotheses only: Google judges the young site as thin overall; DE and EN pairs read as near duplicates; hubs overlap with the guides | Brake applies (playbook: under 60% of guides older than 21 days indexed): only improve existing pages, no new guide. Judge after the recrawl of the 16 Dec changes or on 6 Jan 2027. If the German guides stay out after a recrawl, deepen the German pages so they stand on their own (German examples and starts, not a translation) | — | open, waits for recrawl or 6 Jan 2027 |
| 1 | Index repair: can AI plan a hike, and what does it get wrong | KI Wanderung planen / can ChatGPT plan a hike | Wanderroute mit ChatGPT, Tourenplanung mit KI / AI hiking route, ChatGPT hiking route | German page left out after the 5 Dec crawl. Results: magazine tests, rescue reports, a Bergwelten Q&A, PeakVisor's product page. The opened pages tell single anecdotes; none shows a repeatable test against a map | Fixed prompts, real answers, every answer measured on the map | To and from the loop guide, the Komoot guide and the day-hike guide and queue 2 | merged #92 (16 Dec 2026, owner said "mergen") |
| 2 | ChatGPT prompts for planning a hike | ChatGPT Prompt Wanderung / ChatGPT hiking prompts | KI Prompt Wanderung planen, Wandern mit ChatGPT / AI prompts for hiking | Results mix prompt libraries, a vendor guide and travel blogs; what surfaced gives general advice. No own impressions yet | Prompt templates tested against a map: the same wish as a loose and a precise prompt, both results measured | From the check guide, the Komoot guide and both hubs | in PR #103; agent review 18 Dec 2026: one finding open (DE "um 18 km" vs EN "more than 18 km", true 18.6 km); no owner approval needed (decision 20 Dec 2026); held until the index check on 6 Jan 2027 (brake) |
| 3 | Plan a day hike step by step | Wanderung planen / how to plan a day hike | Wandertour planen, Wanderroute planen, Kriterien Tourenplanung / plan a hike | Largest German theme in our data, and only the hub appears. Results: Alpenverein, ich-geh-wandern, Bergwelten, Utopia; English: AllTrails, REI, SectionHiker, Mammut, Outside. German head term is hard, long-tail variants are realistic. English is weak for us | One wish carried through to a checked route with a first miss and a correction, all numbers shown | From both hubs, the loop guide and the AI guide; to the same guides and the launch list | open |
| 4 | Get a ChatGPT route onto a map | ChatGPT Wanderroute GPX / ChatGPT hiking route GPX | KI Route in Karte übertragen / AI route to GPX | Forum threads and vendor pages report GPX problems; people move routes by hand. This is the problem Wanderful started from. No own impressions yet | Ask assistants for a GPX file, measure how far its points lie from mapped paths, show a way that works | From the check guide and the prompts guide | open, needs research |
| 5 | Homepages for the AI app intent | KI-Wander-App, KI-Wanderplaner / AI hiking app, AI hike planner, AI hiking route generator | KI Routenplaner Wandern / AI trail planner | German title is already "KI-Wander-App fürs iPhone", English "AI Hiking Route Planner for iPhone". No such query disclosed yet | Show the real iPhone recording and one request with its measured result near the top | Descriptive links from every guide | open, small change; keep the titles until there is data |
| 6 | Latest start time to be back before dark | Wanderung späteste Startzeit / latest start time for a hike | vor Dunkelheit zurück, Wanderung Winter Tageslicht, Umkehrzeit / hike before sunset, turnaround time | Results mix general winter tips and calculators. ich-geh-wandern gives the formula and one Brocken example; Trail Hiking Australia has a calculator where you type in the sunset. No opened page gives a table of clock times by month and route length. No own impressions yet. Season: useful until March, again from October | Table of latest start times by month and place for the calculated loops, from a saved script | From the AI guide (section on arrival time), the loop guide (time table) and the day-hike guide | open |
| 7 | AI hiking apps compared | KI-Wander-Apps im Vergleich / best AI hiking apps | KI Wanderplaner, KI Routenplaner Wandern / AI hike planner, AI trail app | Results: news about AllTrails, HiiKER TrailGPT, Komoot in ChatGPT, PeakVisor. Several articles, few same-request tests seen. Established media are strong | One identical request per app, results measured. Only with apps we can really use; subscriptions are not bought for this. Disclose that we make Wanderful | From the homepages, the Komoot guide and the check guide | open, needs the owner's iPhone for app tests |
| 8 | Loop hike from a railway station | Rundwanderung ab Bahnhof / hike from train station | Wandern mit der Bahn / walks from train stations | Earlier look: regional tour lists, little on planning your own. Not rechecked on 14 Dec; check before writing. Best published before spring | Calculated loops from several stations with a timetable buffer | From the loop guide and the day-hike guide | open, needs research |
| 9 | Route check on an existing guide (bet B, not a new page) | KI-Wanderroute prüfen / check AI hiking route | passt die Route in meine Zeit, Gehzeit ChatGPT Route / is this hike realistic | Our test: 6 of 24 AI routes missed the request, several in walking time or climb. Calculators exist (see Parked); none seen that checks an assistant's numbers against the reader's own limits. Research this before building | The reader enters distance, climb, start time and latest return; the page works out walking time by the Alpine Club rule, arrival and what is over the limit, in the browser, nothing sent or stored. Same rule as the time table in the loop guide, with tests. Planning aid, no safety promise | On `ki-wanderroute-pruefen` / `check-ai-hiking-route`, section "five minutes"; launch list next to the result | open, not before the index check of 6 Jan 2027; analyst writes the brief by 4 Jan |

Ordered by the owner's AI priority of 14 December 2026 (see the playbook).

## Briefs

### 1. Can AI plan a hike? (queue 1, repair of the existing pair, start now)

- **Reader's question:** I asked ChatGPT for a hike. Can I walk what it says?
- **Answer in two sentences (expected, to be confirmed by the test):** A chatbot can turn a wish into a plan, but without map data it can get places, distances and climb wrong. Check start, distance, climb and access on a map before you go.
- **Why the page may be left out (hypothesis):** the German page explains its checks with Springfield and Yosemite, examples carried over from English. It shows no actual AI answer, although the title asks about one.
- **Sections:** short answer · what we asked and what came back (table) · where the answers missed · how to check your own route in five minutes (keep the three existing checks, shortened) · a prompt that gives you something checkable · method and limits.
- **Own evidence:** write six prompts before the first run: three named starting points in German-speaking countries, each with one distance-and-climb loop and one return-by-time loop. Run each once in two assistants with web search off. `claude` and `codex` are installed on this Mac; name the exact model and say that this is not the ChatGPT app. Save prompts, full answers, date and model in the repository. Look up every named place in OpenStreetMap, route the named points with BRouter (as `route-maps/compare_loops.py` on PR #90 does) and compare distance and climb with the claim. Report "x of 12 answers", unclear cases included. If the answers turn out to be good, say so and change the short answer.
- **Keep:** URL and intent. English needs the same study, with examples that suit English readers. Do not repeat the time table from the loop guide; link to it.
- **Sources to open:** [Beobachter test, Sept 2025](https://www.beobachter.ch/konsum/reisen/chatgpt-gib-mir-tipps-fur-einen-ausflug-am-wochenende-837952) · [Bergwelten on AI planning](https://www.bergwelten.com/a/tourenplanung-mit-ki) · [PeakVisor](https://peakvisor.com/en/news/plan-hikes-chatgpt-claude.html) (vendor) · [GovTech on the Tatra rescue, July 2026](https://www.govtech.com/question-of-the-day/should-you-let-ai-plan-your-hiking-route).

### 2. ChatGPT prompts for planning a hike (queue 2, new pair)

- **Reader's question:** What do I type so that the answer is a hike I can use?
- **Answer in two sentences (to be confirmed by the test):** Name an exact start, the time or distance, a climb limit and the return point, and ask for waypoints you can look up. Then put those waypoints on a map, because the prompt cannot replace map data.
- **Sections:** the prompt to copy · what each part does · loose against precise prompt (table with measured results) · prompts for loop, return by a set time and public transport · what no prompt can fix · how to check the answer (link to the check guide).
- **Own evidence:** two wishes, each as a loose and a precise prompt, once in two assistants. Save prompts, answers, date and model; measure as in brief 1. Do not reuse brief 1's table. If the precise prompt is no better, say so.
- **Keep apart from the check guide:** that page owns "can I trust it". This one owns "what do I type".

### 3. Plan a day hike step by step (queue 3, new pair)

- **Reader's question:** I have a free day and a rough wish. How do I get to a route that fits?
- **Answer in two sentences:** Start with the time you have and your slowest walker, turn that into a distance and a climb limit, then look for a route from a fixed starting point. Check walking time, daylight, access and weather, and change one thing at a time when the route does not fit.
- **Sections (German wording):** Kurzantwort · Wunsch in Zahlen übersetzen · Startpunkt festlegen · Route suchen oder berechnen · Kriterien der Tourenplanung: passt sie? (table: criterion, our value, limit, result) · Was wir geändert haben · Plan B und Umkehrzeit · Checkliste zum Kopieren.
- **What the others leave open:** Alpenverein explains the time rule and the 3x3 method, ich-geh-wandern gives six general tips, Mammut and Outside lean on gear and packing. None of the opened guides carries one wish through to a finished route with numbers.
- **Own evidence:** choose a start other than Eibsee, which the loop guide uses. Fix the wish first (for example five hours including breaks, at most 400 m of climb, back at the station). Calculate a first route with BRouter, record where it misses, change one point and calculate again. Save both routes and the script; show distance, climb, walking time and arrival for each. Call them calculated, not walked.
- **Keep apart from the loop guide:** that page owns "which loop fits my time" and comparing loops. This one owns the order of decisions. Link to the time table instead of copying it. No gear list.
- **English:** write "how to plan a day hike" for English readers and expect little from the head term at first.
- **Watch out:** the Alpenverein itself uses two climbing speeds, 300 m per hour on its planning page and 400 m per hour in the late-start article. Name the one used.
- **Sources to open:** [Alpenverein, planning a mountain hike](https://www.alpenverein.de/Gehzeitrechner/) · [Alpenverein, 3x3 method](https://www.alpenverein.de/artikel/das-ist-tourenplanung_82118fe9-ae5f-4fec-9dcf-36e8241cac25) · [Alpenverein, started too late](https://www.alpenverein.de/artikel/bergwandercheck-zu-spaet-aufgebrochen_4a87cc81-c939-4aa9-97be-a7aca2165281) · [ich-geh-wandern tips](https://www.ich-geh-wandern.de/tipps-fuer-die-planung-einer-gelungenen-wandertour) · [Mammut](https://www.mammut.com/it/en/stories-guides/how-to-plan-a-hike-tips-and-guidelines-to-keep-you-safe) · [Outside](https://www.outsideonline.com/2424284/how-plan-day-hike). AllTrails blocked automated reading (403); open it in a browser.

### Sources for the latest start time row

[ich-geh-wandern, winter daylight](https://www.ich-geh-wandern.de/acht-stunden-licht-kaum-zwei-stunden-sonne-wie-viel-wintertag-bleibt-der-wandertour) · [Trail Hiking Australia calculator](https://www.trailhiking.com.au/calculators/hiking-time-calculator/) and [feasibility planner](https://www.trailhiking.com.au/calculators/hike-feasibility-planner/) · [Washington Trails Association](https://www.wta.org/news/signpost/staying-safe-when-days-are-short)

## Parked

| Topic | Reason | Look again when |
|---|---|---|
| Walking-time calculator (Gehzeit berechnen / hiking time calculator), was queue 3 | Crowded with finished calculators: [Bergfreunde](https://www.bergfreunde.de/gehzeit-rechner/), [Outdoor Renner](https://www.outdoor-renner.de/blog/gehzeit-wandern-trekking-berrechnen.html), [Omni](https://www.omnicalculator.com/sports/hiking-time), [MiniWebtool](https://miniwebtool.com/de/wanderzeit-rechner/). Our special angle, time available to possible loop, is already the table in PR #90, so a second page would compete with it | The loop guide gets impressions for time queries; then add a calculator there |
| Routenplaner wandern, Tourenplaner wandern, hike planner | People want a tool they can use now. The app is not released; the homepages own this intent | Launch |
| Wanderstrecke messen | Wants a map measuring tool, which we do not offer; positions near 96 | The product offers it |
| Tourenplanung berechnung | Unclear intent, position 98.5; the time rule in the day-hike guide covers what fits | More impressions |
