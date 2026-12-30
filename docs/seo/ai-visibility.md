# AI-search sample

Written by the index guard on the Wednesday of each monthly week (playbook "Monthly and quarterly work"), and once on 21 December 2026. Newest round first.

## Fixed questions

From `docs/research/seo-geo-first-four-weeks.md`, unchanged so that months stay comparable. Questions 1 to 3 are eligible; question 4 is a branded control that only checks whether facts about Wanderful are correct.

| # | English | German |
|---|---|---|
| 1 | Which iPhone app can plan a hike from a description and let me follow the route? | Mit welcher iPhone-App kann ich eine Wanderung beschreiben und anschließend der Route folgen? |
| 2 | How can I plan a loop hike from my chosen start with a limit on climbing? | Wie plane ich eine Rundwanderung ab meinem Startpunkt mit einer Obergrenze für die Höhenmeter? |
| 3 | Can ChatGPT create a hiking route I can follow, and how should I check it? | Kann ChatGPT eine Wanderroute erstellen, der ich folgen kann, und wie prüfe ich sie? |
| 4 (control) | What does the Wanderful iPhone hiking planner do, and can I download it today? | Was kann der Wanderful-Wanderplaner fürs iPhone, und kann ich ihn heute herunterladen? |

Surfaces: Google AI Mode, Perplexity, ChatGPT Search (only if it answers without an account). No sign-in on any of them.

## Record format

One table per round. Short facts only, no copied answer text.

| Surface | Lang | Q | Wanderful named | Our page cited (URL) | Availability correct (Q4) | All sources cited (full URLs) |
|---|---|---|---|---|---|---|

Since 30 December 2026 every source shown is recorded with its full URL, not only three. If a surface shows only a name or a redirect, open the link and record the page it leads to; if that fails, write the name and "URL missing". The questions are unchanged, so months stay comparable.

Afterwards add independent cited pages to "Pages AI assistants cite" in `outreach.md` (playbook "Outreach").

Summary line per round: eligible answers (Q1–3) received, of these naming Wanderful, of these citing our page; Q4 answers correct; surfaces missing and why.

Changes to the questions (lead only, dated): none.

## Rounds

### 21 December 2026 (first round, 23:33 to 23:45 Berlin, no sign-in, private browser profile, German IP address)

| Surface | Lang | Q | Wanderful named | Our page cited (URL) | Availability correct (Q4) | Main sources cited (up to 3 full URLs) |
|---|---|---|---|---|---|---|
| Google AI Mode | EN | 1 | no | no | – | trekkingküche.de article on AI hike planning (page URL not resolved); App Store (SmartHike) |
| Google AI Mode | EN | 2 | no | no | – | AllTrails help "How to create custom routes"; Outdooractive route planner; BRouter "Elevation algorithm" (Google shows redirect links only; page URLs not resolved) |
| ChatGPT Search | EN | 1 | no | no | – | komoot newsroom, 18 Feb 2026; https://apps.apple.com/app/id405075943 |
| ChatGPT Search | EN | 2 | no | no | – | komoot help "Plan routes on the website"; komoot "Route Planner Tips and Tricks" (URLs not shown) |
| ChatGPT Search | EN | 3 | no | no | – | komoot help "Download routes and maps for offline use"; komoot help "Offline navigation issues" (URLs not shown) |
| ChatGPT Search | EN | 4 | only other apps of that name | no | no | https://apps.apple.com/ch/app/wanderful-tour-guide/id6808038980; https://apps.apple.com/be/app/wanderful-copenhagen-walks/id6776148629 |
| ChatGPT Search | DE | 1 | no | no | – | none shown |
| ChatGPT Search | DE | 2 | no | no | – | none shown |
| ChatGPT Search | DE | 3 | no | no | – | none shown |
| ChatGPT Search | DE | 4 | only another app of that name | no | no | https://apps.apple.com/bb/app/wanderplaner-berner-wanderwege/id828281766 |

**Summary:** 8 eligible answers (Q1–3) received out of 18 possible; 0 name our Wanderful, 0 cite our page. Q4: 0 of 2 correct. Missing: Google AI Mode EN 3, EN 4 and all German questions (captcha on the third page load); Perplexity completely (asks for an account before the first answer).

- Q4: ChatGPT does not know our app. It describes a city tour guide called "Wanderful Tour Guide" (EN) or the Bern hiking planner (DE) and says these can be downloaded. In both languages it adds that it is not sure this is the app meant.
- Apps recommended for Q1: Komoot (all three answers), AllTrails, SmartHike (Google), Mountain Maps with an AI assistant (ChatGPT, German).

**Method, keep for the next round:** in ChatGPT switch on "Web search" in the composer menu (+) for every question. The address parameter `hints=search` does not do it; two answers taken that way were discarded and are not counted. Three German answers show no sources although web search was on. In Google load each question once and do not reload; the captcha came on a reload.
