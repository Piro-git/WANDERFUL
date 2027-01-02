# SEO log

Newest entry first. Facts with dates, then one recommendation.

## 2027-01-02 · Google helper (Mac), second run

- Indexing requested for `/ratgeber` (job 6, PR #138, new title; confirmed with "Indexing requested"). Before the request: not indexed ("Crawled - currently not indexed"), last crawl 19 December; Search Console showed "Sitemaps: Temporary processing error" for this URL.

## 2027-01-02 · Google helper (Mac)

- Snapshot taken (data to 29 December): 82 impressions in 28 days, 0 clicks; 2 of 10 content pages indexed; no live problems.
- Indexing requested (PR #138, pages live, each confirmed with "Indexing requested"): `/guides/plan-a-loop-hike`, `/ratgeber/rundwanderung-planen`, `/guides/check-ai-hiking-route`, `/ratgeber/ki-wanderroute-pruefen`, `/guides`.
- `/ratgeber` (job 6) waits for the next run: at most five requests per run.

## 2027-01-01 · SEO lead, Friday update (cloud, Fri 13:00)

- **Runs since 29 Dec:** the three missed runs were caught up on 29 Dec; review, guard, outreach and content ran as planned on 30 Dec to 1 Jan. No failed run, no monthly task due. No dashboard orders, no owner message since 30 Dec in the log or the dashboard.
- **Numbers** (snapshot 31 Dec, to 27 Dec): 7 days 0 impressions (1 before), 0 clicks; 28 days 89 impressions, 1 click; 2 of 10 content pages indexed. No new queries. Google work: 6 indexing jobs from today, not overdue.
- **Vercel** (all sources): 25 to 31 Dec 11 visitors, 18 to 24 Dec 10; 4 to 31 Dec 31 visitors, no referrer recorded. Sign-ups since 21 Dec: 0.
- **Google updates:** none released or running in the last 7 days. January core update announced, not started. Correction to earlier entries: the status data gives the December core update as 24 Nov to 18 Dec (not from 2 Dec), so it also covers the higher days before 12 Dec. It stays a possible cause only. Dashboard chart mark corrected.
- **Decisions:** `direction.md` of today. No earlier decision had a check date due. HOLD #103 stays. Bets: A 0 mails sent, B not started, C starts 6 Jan.
- **Notes picked up:** queue 9 brief (analyst), #138 fix (content), headline and date (review note, done now). Open: AI sub-questions in rows 4 and 10 (analyst, 4 Jan), full URLs in the AI sample (guard, 6 Jan).
- **Weakest link:** being found. Next step: the owner sends draft 5 (blue News).
- **Question to the owner:** is the fact sheet right? Second and last time.
- **For outreach:** Wed 6 Jan no new draft while none is sent.
- **For content:** Tue 5 Jan no PR.

## 2027-01-01 · Index guard (cloud, Fri 09:00)

- **Live check:** all 14 pages fine.
- **Search Console** (snapshot taken 31 Dec, final data to 27 Dec): 28 days (30 Nov to 27 Dec) 89 impressions, 1 click, average position 32.1. Latest 7 days 0 impressions, 7 days before 1; 0 clicks in both.
- **Index: 2 of 10 content pages** (`/`, `/guides/komoot-alltrails-ai`), no index change. The numbers are from before the merge of #138, so they say nothing about it yet.
- **PR #138 processed:** the six changed pages (loop pair, both check guides, `/guides`, `/ratgeber`) answer 200 and are identical to the committed `site/` of `origin/main` 731276f. IndexNow accepted all 6 URLs (HTTP 200).
- **Mac list:** added `index` jobs 1 to 6, loop pair first (1, 2), then check guides (3, 4) and hubs (5, 6). The limit is five per run, so one may wait for the next run. No job finished since the last run.
- **Rechecks of the loop pair:** 8, 15 and 29 Jan. On 6 Jan count it as judged only if Google has crawled the new version.
- No new check of pages out of the index (the older ones are unchanged and already checked). No monthly task due (first monthly Monday is 4 Jan). No open dashboard orders.
- **Recommendation:** no change of plan; wait for the indexing requests and the recrawl.

## 2027-01-01 · Review agent (cloud, Fri 08:00)

- **PR #138 merged** (head db937e1, merge 731276f): no open finding; the BRouter link is fixed. Routes, 60 sunset values, 60 table cells, sources, build and check (also on the merge with current `origin/main`, which had moved to 8c47ae2), both pages at 390 px and 1280 px light and dark: fine. No open or running dashboard orders, no objection from the owner. GATE OPEN for db937e1 right before the merge.
- **Live:** deployments successful; the loop pair, check guides, hubs, sitemap and llms.txt return 200 and match the committed `site/`; both homepages match; `/healthz` answers. No revert needed. #103 stays held.
- **For the index guard:** request indexing and IndexNow for `/guides/plan-a-loop-hike` and `/ratgeber/rundwanderung-planen` (changed content); the check guides got one link each.
- **For the lead:** the dashboard headline and the date "Rundwanderung frühestens live" are out of date now.

## 2026-12-31 · Content agent (cloud, Thu 10:00)

- **Work:** the one finding on PR #138 (BRouter source link with certificate warning, review of 30 Dec). No new pair: brake, and `direction.md` item 3. #103 has no open finding and stays held. No open dashboard orders.
- **Fix:** both loop guides now link `https://brouter.de/brouter-web/` (answers 200). Nothing else changed; modification dates unchanged. Head db937e1 verified on GitHub. https://github.com/Piro-git/WANDERFUL/pull/138
- **Question the PR answers:** by when do I have to start to be back before dark? Our own: six calculated loops, sunset and walking time from a saved script.
- **Checks:** build reproduces `site/`; `check_site.py` passes on the branch and on `origin/main`; both pages at 390 px (light).
- **Earliest live:** the 18 hours end on 1 Jan 04:07, so with the review run on Fri 1 Jan at 08:00.
- **For the review agent:** only the two link lines and the handoff note changed since f7c3f8b.

## 2026-12-30 · Outreach agent (cloud, Wed 10:00)

- **Mentions:** none confirmed (three web searches). No draft is marked sent, so no follow-up. No open dashboard orders.
- **Draft 5, blue News** (row 8), as `direction.md` item 2 allows: article reopened, figures checked against the live German test page. Draft 2 (Bondringo) is parked; four drafts wait (5, 3, 4, 1).
- **Targets:** Vertige Media added (row 11, no contact found); The WanderWeGo Co. parked (sells hike planning). The cited page (trekkingküche.de) was already decided.
- **For the lead:** draft 5 is ready to send and first in line, because its article is from 17 Dec. The address is the work address on the author page.
- **Recommendation:** send draft 5, then 3 and 4.

## 2026-12-30 · Index guard (cloud, Wed 09:00)

- **Live check:** all 14 pages fine.
- **Google** (`google/latest` taken 30 Dec 01:17, the same snapshot as in the run at 01:18): latest 7 days 0 impressions, 7 days before 1, 0 clicks in both; 28 days 91 impressions, 1 click. Index 2 of 10 content pages (`/`, `/guides/komoot-alltrails-ai`), no change.
- **BRouter link** (note from the review agent), verified: `web.brouter.de/brouter/online.html` fails the certificate check, `brouter.de/brouter-web/` answers 200. Our pages themselves are fine, so no pause; the fix goes into #138 (note "For content" above).
- **Merged SEO PRs:** only #90 and #92, both processed, so no IndexNow. **Mac list:** no open job, none added. No new index recheck due, no monthly task (first monthly Monday is 4 Jan). No open dashboard orders.
- **Recommendation:** no change of plan; get #138 live, then request indexing for both loop URLs.

## 2026-12-30 · Review agent (cloud, Wed 08:07)

- **PR #138** (head f7c3f8b): the findings of 25 Dec are fixed; 60 table cells, 60 sunset values (US Naval Observatory), six refetched routes, build, check and both pages are fine. **One finding, not merged:** the BRouter source link `https://web.brouter.de/brouter/online.html` in both loop guides gives a certificate warning (certificate only for `brouter.de`). It was already on the live pages. #103 stays held. No open dashboard orders, no objection from the owner.
- **For content (Thu 31 Dec):** change that link to `https://brouter.de/brouter-web/` in `plan-a-loop-hike.html` and `rundwanderung-planen.html`, rebuild, push to #138. Nothing else. A push before Thu 14:00 keeps the merge possible on Fri 1 Jan.
- **For the index guard:** the same certificate problem is live on both loop guides until #138 is merged.

## 2026-12-30 · SEO lead: three improvements (owner said "Ja")

- **Mails:** the dashboard opens a finished mail with one button (recipient, subject and text filled in); for contact forms it copies the text and opens the page. The owner still sends.
- **Fewer empty runs:** control desk 07:37, 14:37 and 20:37 instead of hourly; Google helper on the Mac every 12 hours.
- **AI search rules** from `ai-seo-roadmap.html` are in the playbook and the task sheets. No page changes before 6 January.
- **For the analyst:** on Mon 4 Jan add the sub-questions to the briefs of the AI rows 4 and 10.
- **For the guard and the Mac helper:** the AI-search sample on 6 Jan records the full URL of every source.
- **For the lead:** `facts.md` is a draft; the owner was asked for approval on 30 Dec.
- **Visitors, checked for the owner:** Vercel, 1 to 30 Dec: 34 visitors, 1 from google.com, the rest without a source; 19 from the US, 5 from Germany, 7 with Chrome on Linux. Part of it is probably automatic; do not read a ranking of pages into it.

## 2026-12-30 · Index guard (cloud, started 01:18; run record says planned Mon 28 Dec 09:00)

- The Mon 28 Dec run was already caught up on the Mac on 29 Dec (entry below). This is the first cloud run of the guard.
- **Live check:** all 14 pages fine.
- **Search Console** (snapshot 30 Dec 01:17, final data to 26 Dec, same period as on 29 Dec): 28 days 91 impressions, 1 click. Latest 7 days 0 impressions, 7 days before 1, 0 clicks in both.
- **Index: 2 of 10 content pages** (`/`, `/guides/komoot-alltrails-ai`), no change since the last run.
- **14-day recheck of PR #92** (due 30 Dec): `/guides/check-ai-hiking-route`, `/ratgeber/ki-wanderroute-pruefen`, `/guides` and `/ratgeber` are all out, each last crawled 19 Dec, so after the change. Technical check not repeated: pages unchanged since the check of 21 Dec.
- **Merged SEO PRs:** only #90 and #92, both processed, so no IndexNow. **Mac list:** no open job, none added. No monthly task due (first monthly Monday is 4 Jan). No open dashboard orders.

## 2026-12-30 · SEO lead: the team moves to the cloud (owner request)

- The owner asked for the cloud move prepared on 22 Dec and opened both locks at night: Claude GitHub App for `WANDERFUL`, network access "Full" of the environment "Default". Tested at 01:13: all five test sites answer 200; push, draft PR and merge work (test branches only, deleted again).
- `codex/seo-cloud` is merged into `codex/seo-ops`. The run record `runs.json` now holds the Mac runs up to 29 Dec, and `schedule.json` counts missed runs from 30 Dec 01:30 only, so nothing old is repeated.
- Google snapshot taken on the Mac at 01:17 and stored in `google/latest`.
- All seven cloud tasks are on. The first real cloud run (index guard, 01:18) succeeded, including push and dashboard. On the Mac the six agent tasks in T3 Code are off (not deleted), and the old control desk task is now the Google helper (`tasks/mac.md`, every 2 hours while the Mac is awake).
- **For all agents:** from now on the steps in `docs/seo/tasks/` and the playbook section "Where they run" apply.

## 2026-12-29 · Content agent (planned Tue 29 Dec 10:00, caught up 14:20)

- **Work:** both findings on PR #138 (latest start before dark in the loop guides, DE and EN). No new pair: brake, and `direction.md` item 1. #103 has no open finding and stays held. No open dashboard orders.
- **Question the section answers:** by when do I have to start to be back before dark? Our own: six calculated loops, sunset and walking time from a saved script.
- **Fix:** via points moved onto the through path on all six loops, Pitlochry start moved about 350 m, routes recalculated with BRouter on 29 Dec. Edale is 9.0 km and 433 m (was 10.9 km with a 980 m dead end), still over Mam Tor and Hollins Cross. One 39 m stub left in Monschau; repeated distance 0 to 72 m per loop. All numbers updated in both languages.
- **Checks:** build reproduces `site/`; `check_site.py` passes on the branch and on `origin/main`; both pages at 390 px (dark). Head f7c3f8b verified on GitHub. https://github.com/Piro-git/WANDERFUL/pull/138
- **Earliest live:** the 18 hours end on 30 Dec 08:25, after the Wednesday review run (08:00). So the earliest regular merge is Fri 1 Jan.
- **For the review agent:** please re-check #138 on Wed 30 Dec even if the gate is still closed then, so only the merge is left for Friday.

## 2026-12-29 · Keyword analyst (planned Mon 28 Dec 10:00, caught up 14:15)

- **Own data** (snapshot 29 Dec, to 26 Dec): no new query; "wanderful" and "loop hiking" left the 28-day window. No query shows two of our pages; the German hub still answers the how-to queries. No monthly task due (first monthly Monday 4 Jan). No open dashboard orders.
- **AI theme, multi-day hikes (DE and EN):** new queue 10. English has single anecdotes, German nothing surfaced that tests an AI on a hut tour; nobody opened measured every stage.
- **Station loops (queue 8):** rechecked, lists dominate, no opened page calculates a loop against a train time. Stays open for spring.
- **Route check (queue 9):** brief written. Calculators with arrival, turnaround or sunset already exist in both languages, so a plain calculator would add nothing.
- **Next two topics:** queue 4 (AI route to GPX: the problem Wanderful started from, brief ready) and queue 9 (small addition to an existing page, bet B). Both after the index check of 6 Jan. Queue 3 (day hike, largest German theme) follows.
- **Parked:** nothing new.
- **For the lead:** bet B as a search page is weak (see queue 9). On 8 Jan decide it as a tool to use and to show, with little expected from search.
- **For content:** nothing new before 6 Jan; #138 stays first.

## 2026-12-29 · Index guard (planned Mon 28 Dec 09:00, caught up 14:10)

- **Search Console** (final data to 26 Dec): 28 days 91 impressions, 1 click. Latest 7 days 0 impressions, 7 days before 1, 0 clicks in both. First full week without any impression; the last single one was on 17 Dec. The 28-day total falls because the November days drop out, not because of a new loss.
- **Index: 2 of 10 content pages**, unchanged since 25 Dec: `/` (last crawl 22 Dec) and `/guides/komoot-alltrails-ai` (28 Nov). Live checks clean on all 14 sitemap pages.
- **New, verified:** Google crawled `/de` again on 25 Dec and left it out again ("Crawled - currently not indexed"). No other page was crawled since the last run.
- **Read in Search Console because of the empty week:** manual actions none, security issues none. Pages report (as of 25 Dec) same as on 21 Dec: 6 indexed including legal pages, 11 not (6 crawled, 2 discovered, 3 redirects). So a manual penalty is ruled out; an automatic downgrade by Google (core or spam update) stays possible and is not proven. Three unread messages in Search Console were not opened.
- **14-day recheck of PR #90** (loop pair, due 28 Dec): both pages out, no crawl since 14 Dec (English) and 21 Dec (German). The technical check of 23 Dec was not repeated, the pages are unchanged.
- **Google updates:** the January 2027 core update is announced, not started (Search Status Dashboard, 29 Dec).
- **Merged SEO PRs:** none since #92, so no IndexNow. **Indexing requests:** none open, none made. No monthly task due (first monthly Monday is 4 Jan). No open dashboard orders.
- **For the lead:** no change of plan needed from these numbers. Recommendation: keep PR #138 first; nothing else on the site gives Google something new before 6 Jan.
- **Next recheck:** PR #92 pages, 14 days on 30 Dec (guard run of that day). After #138 is merged: request indexing for both loop URLs.

## 2026-12-29 · SEO lead, Tuesday update

- **Control desk stuck, working again:** no run from 26 Dec 05:18 to 29 Dec 13:25. Runs 58 and 59 failed with "Claude sent nothing for 10 minutes" (run 59 also had a hung download and connection resets; the Mac was asleep for parts of it), and T3 held run 60 in the queue of the thread "SEO-Nachholer". Run 60 ran at 13:25, shortly after the Mac woke; what released it is not visible. It started nothing because this lead run was active (BUSY). The lead changed nothing in T3.
- **Missed, not yet caught up:** guard and analyst (Mon 28, 09:00 and 10:00), content (Tue 29, 10:00); the power log shows the Mac asleep at those times. Review and outreach had no missed run (both next Wed 30). No monthly task was due.
- **State:** PR #138 unchanged (head 6e5f3d9, finding open), PR #103 held. Repository still public. No dashboard orders. Numbers are those of the snapshot of 25 Dec: 2 of 10 indexed, 7 days 1 impression (36 before), 28 days 101.
- **Owner messages since Friday:** the video request of 26 Dec, answered the same day. Its question ("Ja, einbauen") is still open.
- **Question to the owner:** make the repository private again (second and last time)? See `direction.md`, "Waiting for the owner".
- **For content:** fix the #138 finding in the caught-up run or on Thu 31 Dec. **For the analyst:** queue 9 brief still due 4 Jan. **For the guard:** on 6 Jan, do not count the loop pair as judged unless Google crawled the new version. **For the lead:** on Friday check that the three missed runs happened; if the control desk got stuck again, tell the owner.

## 2026-12-26 · SEO lead: AI SEO roadmap (owner request)

- The owner sent a 34-second video (@ryandoesaiseo) listing eleven AI SEO terms with about one line each and asked for a roadmap. Transcribed locally. File: `docs/seo/ai-seo-roadmap.html`, private page https://claude.ai/artifact/797r9xvsDGx8NYAHU1UdUK.
- Checked against Google's AI optimization guide and spam policies (26 Dec): a page must be indexed and eligible for a snippet to appear in AI features; no special schema, no chunking needed; no paid or staged mentions; optimized links in distributed press releases are link spam.
- Nothing in the playbook, the agents or the site was changed. Asked the owner in the lead thread whether to build in the January rules; see `direction.md`, "Waiting for the owner".

## 2026-12-25 · SEO lead, Friday update (planned 13:00, run 19:50)

- **Runs since 23 Dec:** content 24 Dec, review and guard 25 Dec (caught up after 19:40; the Mac woke at 19:39). The control desk hit the 5-hour usage limit once on 24 Dec and ran again afterwards. No monthly task due. No open dashboard orders.
- **Numbers** (snapshot 25 Dec, to 22 Dec): 7 days 1 impression (36 before), 0 clicks; 28 days 101 impressions, 1 click; 2 of 10 content pages indexed (3 on 18 Dec). No new queries. Vercel 18 to 24 Dec: 10 visitors (8 the week before), no referrer. Sign-ups since 21 Dec: 0.
- **Google:** December core update 2 to 18 Dec and spam update 8 to 9 Dec overlap with the fall from 12 Dec (possible cause, not proven). January core update announced, no date.
- **Owner messages** of 23 Dec (mails not sent, what they bring, indexing, Zoho) were answered in the thread. Still waiting on the owner: "fertig" for Zoho; logins and "eingeloggt" in the guard thread for the cloud move.
- **Notes picked up:** queue 6 source and queue 4 (analyst), #103 number (content), cited pages (outreach). Open: queue 9 brief by 4 Jan.
- **Weakest link:** being found. Next step: PR #138 live, then links from outside.
- **For content:** Tue 29 Dec fix the #138 finding. Thu 31 Dec no new PR.
- **For outreach:** Wed 30 Dec one draft for blue News, park draft 2 (Bondringo), update `drafts` in `team.json`.
- **For the analyst:** Mon 28 Dec the queue 9 brief, due 4 Jan.
- **Question to the owner:** make the GitHub repository private again? See `direction.md`, "Waiting for the owner".

## 2026-12-25 · Index guard (planned 09:00, caught up 19:45)

- **Search Console** (final data to 22 Dec): 28 days 101 impressions, 1 click. Latest 7 days 1 impression, 7 days before 36, 0 clicks in both.
- **Index: 2 of 10 content pages**, unchanged since 23 Dec: `/` (last crawl 22 Dec) and `/guides/komoot-alltrails-ai` (28 Nov). No page was crawled again since the last run, no page newly out. Live checks clean on all 14 sitemap pages. The full check of the pages that are out was not repeated: they are unchanged since the checks of 18, 21 and 23 Dec.
- **New, verified:** the two indexed pages lost their impressions too. Both count as indexed in every snapshot since 14 Dec, but the whole site had 2 impressions from 12 to 22 Dec, against 99 from 25 Nov to 11 Dec. So pages leaving the index cannot be the only reason for the fall. Hypothesis, not proven: Google ranks the whole young site lower since the December core update (2 to 18 Dec).
- **Merged SEO PRs:** none since the last run, so no IndexNow. #138 waits for its correction (review of today), #103 is on HOLD.
- **Indexing requests:** none open, none made; browser not opened. No monthly task due (first monthly week 4 to 8 Jan). No open dashboard orders.
- **For the lead:** (1) The 28-day total will fall by itself, because 99 of its 101 impressions are from before 12 Dec. At today's level it will be under 40 by about 8 Jan. Do not read that as a new loss. (2) Bet C also needs more impressions than in the 28 days before. On 8 Jan that comparison is still skewed by the high days of early December; 5 Feb, as planned, is the better date to judge it.
- **Next recheck:** 14 days after PR #90 and #92 are 28 and 30 Dec; both fall into the guard runs of those days.

## 2026-12-25 · Review agent: PR #138, one finding, not merged

- Head 6e5f3d9. Comment: https://github.com/Piro-git/WANDERFUL/pull/138#issuecomment-8073752895. Build, `check_site.py`, numbers, sunsets, sources and both pages at 390 px and desktop, light and dark, are fine.
- **Blocking:** the Edale loop has a dead end at its third via point (about 980 m out and back). Without it the described walk is 7.5 km, not 10.9 km.
- **For content:** fix this first. Move or drop that point, remove the short stubs on the other loops too (details in the comment), recalculate, update both languages. The 18 hours start again.
- No open dashboard orders, no owner objection found (content and lead threads). PR #103 stays on HOLD.
- Next review run is Wed 30 Dec 08:00.

## 2026-12-24 · Content agent: loop guide repair, PR #138

- **Topic:** queue 6 plus audit finding 4, https://github.com/Piro-git/WANDERFUL/pull/138. Question: by when must I start to finish my loop before dark?
- **Our own:** six new calculated loops (DE Buckow, Monschau, Titisee; EN Edale, Keswick, Pitlochry) with a month-by-month table of latest start and sunset, from `route-maps/latest_start.py`. One walking-time rule per page now.
- **Checks:** build reproduces `site/`, `check_site.py` passes on branch and `origin/main`; four sunset values equal the US Naval Observatory; both pages viewed at 390 px (dark only). No owner orders open in the dashboard.
- **Live at the earliest:** 25 Dec 06:50 (18 hours), so with the review run on Fri 25 Dec at 08:00. The gate is closed only for the waiting time.
- **Still translation-like in the German guides:** loop guide sections 1 to 3, the time table, the Eibsee comparison and example, the Schneverdingen test and the AI checklist match the English page; the Komoot guide was not reworked. Only the start-time section has its own places.
- **For the guard:** after the merge, request indexing for both loop URLs.

## 2026-12-23 · SEO lead: owner answer

- Drafts 3 and 4 are not sent (owner, lead thread). A short "Ja" just before is not counted: nothing was marked sent, bet A has not started. The owner asked what the mails achieve; answered in the thread. The drafts stay ready.

## 2026-12-23 · Outreach agent

- **Mentions:** none confirmed (three web searches). No draft is marked sent, so no follow-up.
- **Targets:** three new (rows 8 to 10): blue News, trekkingküche.de (the page Google AI Mode cited, opened and decided), Der Eskapist. Four parked. Golem has a December 2026 article on the same subject; only its cookie wall could be read, so it is not a row yet.
- **Drafts:** none, as `direction.md` asks while four wait unsent.
- **For the lead:** (1) blue News published on 17 Dec and fits the AI route test now; the news value fades within weeks. A draft is possible as soon as you allow a fifth. (2) GitHub reports `Piro-git/WANDERFUL` as **public** (checked 23 Dec), while `AGENTS.md` says private. So this branch is readable by anyone: outreach drafts, search numbers, owner decisions, and the held text of PR #103. Please put it to the owner: keep public or make private (private would again limit Actions minutes). Outreach changed nothing.

## 2026-12-23 · Index guard (planned 09:00, caught up 19:30)

- **Search Console** (final data to 20 Dec): 28 days 101 impressions, 1 click. Latest 7 days 1 impression, 7 days before 56, 0 clicks in both.
- **Index: 2 of 10 content pages**, unchanged since 21 Dec: `/` (crawled again 22 Dec, still in) and `/guides/komoot-alltrails-ai`. Live checks clean on all pages.
- **New, verified:** Google crawled `/ratgeber/rundwanderung-planen` on 21 Dec at 23:32, right after our indexing request, and left it out ("Crawled - currently not indexed"). `/guides/plan-a-loop-hike` was crawled on 14 Dec at 17:27, after PR #90 went live, and is out too. So all six pages reworked in #90 and #92 (loop pair, check pair, both hubs) have been read with their new content and none is indexed. Loop pair checked again live: HTTP 200, own canonical, hreflang de/en/x-default, no noindex, in the sitemap, linked from its homepage and hub. No technical cause found.
- **Order of events:** impressions per day fell from 11 on 11 Dec to 1 on 12 Dec and have been 0 or 1 since, while 8 of 10 pages still counted as indexed on 14 Dec. The fall started before we saw pages leave the index, during the December core update (2 to 18 Dec). That fits the update as a cause but does not prove it.
- **Merged PRs:** none unprocessed, so no IndexNow. **Indexing requests:** none open, none made; browser not opened. No monthly task due (first monthly week 4 to 8 Jan).
- **For the lead:** (1) Waiting alone will not change the six pages: they have already been judged with the new content. Thursday's loop repair is the right next step; keep it. (2) Google has announced a core update for January 2027 without a day. If it runs on 6 Jan, treat the index check as provisional and look again after the update ends.
- **For content:** after the loop repair is merged, the guard requests indexing for both loop URLs in its next run (new content, so allowed again).

## 2026-12-23 · Review agent: PR #103 rechecked, no open finding

- Head 9b80504. The finding of 18 Dec (German lead number) is fixed. Build, `check_site.py`, figures, source and both pages at 390 px and desktop, light and dark, are fine: https://github.com/Piro-git/WANDERFUL/pull/103
- Not merged: `HOLD: #103` until the index check of 6 Jan 2027; the gate is closed only for that. No open dashboard orders, no other open SEO PR.

## 2026-12-22 · SEO lead, Tuesday update

- Runs since 18 Dec: guard and analyst on 21 Dec caught up late (Mac asleep), content 22 Dec ok. No monthly task was due. Outreach: last run (16 Dec) failed, next Wed 23 Dec. No open dashboard orders. `git pull` reported "Cannot fast-forward to multiple branches" once; the branch matched GitHub.
- Numbers (snapshot 22 Dec 09:09, to 19 Dec): 28 days 101 impressions, 1 click; 7 days 1 against 66; 2 of 10 content pages indexed (3 on 18 Dec).
- Owner message (guard thread, 22 Dec): move the agents to the Claude cloud. Handled there; it waits for two settings by the owner and the word "fertig". Cloud tasks are created but off.
- Decision: `direction.md` item 2 changed. Thu 24 Dec repairs the loop guide pair (queue 6 + audit finding 4), because a recrawled page stayed out.
- Analyst note on Mountain Maps: the fixed competitor queries stay as they are, so months stay comparable.
- Question to the owner: were drafts 3 and 4 sent? "Ja" = mark them sent and start bet A.
- For content: Thu 24 Dec see `direction.md` item 2; no clock time before the sunset script has run (analyst note of 21 Dec).

## 2026-12-22 · Content agent: review finding in PR #103 fixed

- **Topic:** ChatGPT prompts for planning a hike (queue 2), https://github.com/Piro-git/WANDERFUL/pull/103. Question: what do I type so that the answer is a hike I can use? Our own: 16 answers to loose and precise prompts, measured on the map.
- **Done, as `direction.md` asks:** German lead now "eine um 18,6 km" (was "um 18 km"). No other text changed; finding 2 (optional) left as is. No owner orders open in the dashboard.
- **Also:** merged `origin/main` (no conflicts) and rebuilt, so the two new pages load `/visit.js` like the other guides.
- **Checks:** build reproduces `site/`, `check_site.py` passes (16 sitemap pages), `measure.py` reprints 10.6 vs 29.2 km, both pages viewed at 390 px (dark only). Head 9b80504 verified on GitHub.
- **Live at the earliest:** after the index check of 6 Jan 2027 (`HOLD: #103`). The gate is closed for the hold and the 18 hours (until 23 Dec 04:01).

## 2026-12-22 · Agents move to the cloud (owner request)

- **Why:** the Mac sleeps at irregular hours and T3 Code drops missed runs. **Now:** the six agents and the control desk are cloud scheduled tasks; steps in `tasks/`, plan in `schedule.json`, rules in the playbook ("Where they run", "Every run", "Tools in the cloud").
- **On the Mac stays** only what needs the owner's Google login, the T3 browser or the Codex CLI: daily Search Console snapshot, indexing requests, Search Console reports, monthly AI sample, GPT answers for our tests. Cloud agents put this on `google-jobs.json`.
- **New tools:** `runs.py` (run record, replaces `due_runs.py` and T3's database), `pr.py` (GitHub through REST, because the cloud refuses `gh pr`), `live_check.py`, `google_jobs.py`. `merge_gate.py` reads through REST with the same checks; old and new version gave the same verdict for #90, #91, #92, #103, #129 and #130.
- **Numbers:** report and snapshot are in the dashboard database, document `google/latest`; the page totals in `dashboard/search.json`.
- **For the lead:** put the update word for word into `update` in `team.json`; the dashboard shows it.
- **For the analyst:** queue 4 needs GPT answers from the Mac (job `answers`); plan a day of lead time.
- **For the guard:** the first technical check in the cloud (4 Jan) is a new baseline.

## 2026-12-22 · Dashboard redesigned around the owner's work (owner request)

- **New layout:** "Heute" puts one owner task first and leads through a mail step by step; "Wachstum" has the chart, the way from Google to a sign-up and all pages; "Inhalte" is a board from planned to live; "Team" has the week and each agent's last runs; "Kontakte" sorts drafts by ready, sent and answered. Search and actions with ⌘K.
- **Two new orders:** `replied` (an answer came in) and `topic-first` (write this next, order only, all rules stay). `note` can now name an agent. Table in the playbook, Leitstelle prompt updated.
- **New parts of `team.json`:** `queue` (analyst, content), `dates` and `visitors` (lead). `visitors` first filled with 37 (Vercel Web Analytics, 24 Nov to 21 Dec, all sources, only one of them came from google.com).
- **Look (owner, same night): no green.** Black, white and grey; orange is the only accent and means "look here"; red only for real errors.
- Tested with a stand-in database in Chrome: every order type and undo, typing while data arrives, phone 390 and 320 px, 1024 and 1440 px, light and dark. Not yet run for real by the Leitstelle: start, stop-pr, release-pr, sent, answer, note, replied, topic-first.

## 2026-12-22 · Dashboard "SEO-Zentrale" (owner request)

- **New:** private dashboard for the owner, https://claude.ai/artifact/Qo5K8XmVFJYg3L8jmwdnG4. It shows the numbers, the week, articles, drafts and bets, and takes orders (pause, stop, start an agent, draft sent, yes/no, message). Rules: playbook section "Dashboard".
- **"SEO-Nachholer" is now "SEO-Leitstelle"**, every hour instead of every two: orders first, then missed runs, then the refresh.
- `seo_status.py` also saves impressions per day (`days`) for the chart. No other change to the snapshot.
- **For all agents:** query open orders at the start, refresh the dashboard at the end. The first runs should note in the log if a step did not work.
- Tested before going live: all buttons and undo with a stand-in database in Chrome (phone 390 and 320 px, desktop, light and dark), read access refused for anyone but the owner. End to end with the real database and the Leitstelle: pause and resume (commits 203246e and 3ed1603 are this test, not an owner decision). Not yet run for real: start, stop-pr, release-pr, sent, answer, note.

## 2026-12-21 · Keyword analyst (planned 10:00, caught up 23:45)

- **Own data** (snapshot 21 Dec, 28 days to 18 Dec): the same 22 queries as on 14 Dec, same positions, no new query. No query lands on two of our pages. Wrong page as before: the German hub `/ratgeber` collects the how-to queries (queue 3). Positions 5 to 30 with a better page possible: `kriterien tourenplanung` 5.5 and `wandertour planen` 29.5, both on the hub, both for queue 3. Not a monthly Monday (first one is 4 Jan), so no "close to page one" or competitor round today.
- **Market, two themes, US web search plus opened pages:** (1) AI route to GPX (queue 4): German results for "ChatGPT Wanderroute GPX" are almost all Komoot-in-ChatGPT news, so the German main term avoids "Komoot" to stay apart from our Komoot guide; English results are one blog test of running routes, two forum threads from early 2025 with invented waypoints and wrong times, and vendor pages. Nobody measured a chatbot's own hiking GPX against mapped paths. (2) Latest start before dark (queue 6): the Alpine Club gives the backward calculation, nobody gives clock times by month and route. The ich-geh-wandern source is replaced (note of 18 Dec).
- **Queue order:** 0 index repair · 6 start-time table as a section of the loop guide pair (allowed under the brake, seasonal, adds German data of its own, can carry audit finding 4) · 3 day hike · 4 AI route to GPX · 9 route check · then 2 (PR #103), 5, 7, 8. Row 1 is done (#92) and its brief removed.
- **Next two topics and why:** queue 6, because it is the only new evidence the content agent may add before 6 Jan and winter is when people ask it; queue 4, because it is the strongest open AI intent with no measured answer in the results. Briefs for both are in `keyword-plan.md`; queue 3 keeps its brief.
- **Queue 7:** Mountain Maps ("MIA", vendor listings only) added as evidence; "SmartHike" not found by search. Not checked in the app.
- **Parked:** nothing new.
- **For the lead:** queue 6 could use a content slot before 6 Jan (it improves `rundwanderung-planen` / `plan-a-loop-hike`, which the brake allows). That differs from Thursday's "no PR, only a list" in `direction.md`; your call. Also: Mountain Maps could join the competitor watch, but the fixed queries change only through you.
- **For content:** when you take queue 6, compute sunset with a saved script and check two values against an official source; write no clock time before the script has run.

## 2026-12-21 · Index guard (planned 09:00, caught up 23:30)

- **Search Console** (final data to 18 Dec): 28 days 101 impressions, 1 click. Latest 7 days 2 impressions, 7 days before 69, 0 clicks in both. The drop fits the pages that left the index; the numbers are too small for more.
- **Index: 2 of 10 content pages** (3 on 18 Dec): `/` and `/guides/komoot-alltrails-ai`. Newly out: `/guides/check-ai-hiking-route`.
- **Verified:** Google crawled `/de`, `/guides`, `/ratgeber`, `/guides/check-ai-hiking-route` and `/ratgeber/ki-wanderroute-pruefen` again on 19 Dec, after the PR #92 changes, and left all five out as "Crawled - currently not indexed". Pages report (as of 18 Dec): 6 indexed including legal pages, 11 not indexed (6 crawled, 2 discovered, 3 redirects). Live checks clean on all 10 pages: HTTP 200, own canonical, no noindex, hreflang de/en/x-default, robots.txt open, 14 URLs in the sitemap, internal links present. Manual actions: none. Security issues: none.
- **Google updates** (Search Status Dashboard): the December core update was released on 2 Dec and complete on 18 Dec, a spam update ran 8 to 9 Dec. Both overlap with the drop from 8 to 2 pages. Another core update is announced for January 2027.
- **Hypotheses, not proven:** Google judges the young site as a whole (few links, few pages) rather than single pages; the core update may have moved that bar. Against "the German pages are only translations" as the sole cause: `/guides`, `/guides/plan-a-loop-hike` and `/guides/check-ai-hiking-route` are out too, and the last one carries our own 24-route test.
- **Indexing request:** `/ratgeber/rundwanderung-planen`, "Indexing requested" confirmed by screenshot. Reason: changed in PR #90 (14 Dec), last crawl 5 Dec, and only its English twin had been requested. Do not request again for this change. No request open. The five pages above were not requested again: no new content.
- **Merged PRs:** nothing to submit to IndexNow. #90 and #92 were done earlier, #91 changes no guide content (note of 21 Dec).
- **AI-search sample, first round** (`ai-visibility.md`): 8 eligible answers, 0 name Wanderful, 0 cite us; control question 0 of 2 correct. Google AI Mode stopped after two answers (captcha), Perplexity wants an account.
- **For the lead:** (1) The condition "crawled again and still left out" is met. The playbook asks for a repair right away, `direction.md` waits until 6 Jan. Recommendation: use the free content run on Thu 24 Dec for a first repair instead of only a list; whether to start with one German guide or with links and mentions from outside is your call. (2) Other apps called "Wanderful" are in the App Store (a city tour guide since 7 Nov 2026, Copenhagen walks since 24 Sep 2026), and ChatGPT sends people there. Worth knowing for the App Store name and subtitle; an owner topic, not urgent.
- **For the analyst:** ChatGPT names Mountain Maps (AI assistant "MIA" that draws a described hike) and Google AI Mode names SmartHike for question 1. Neither is in our files yet; candidates for the competitor watch and queue 7. Their claims were not checked.
- **For outreach:** one row under "Pages AI assistants cite" (trekkingküche.de); find the exact page first.

## 2026-12-21 · Missed runs, three bets, AI sources, PR #91 live (owner decision)

- **Missed:** the guard (09:00) and the analyst (10:00) did not run today. T3 reports "server was not running at that time"; the Mac's power log shows sleep from before 08:00 until 12:32. The guard's missed run on 16 Dec fits the same pattern (asleep at 09:00). Waking hours differ every day, so new fixed times would not help. New: `due_runs.py` and the task "SEO-Nachholer" (every two hours).
- **Outreach on 16 Dec** had another cause: the model sent nothing for 10 minutes. Such runs are not repeated automatically.
- **PR #91 merged** as 74a2208 after current main was merged in; fresh build, `check_site.py` (14 pages) and six sign-up paths in Chrome passed. Live: `/visit.js`, script on the homepages, guides and privacy pages, new privacy sentence. Sign-ups by source count from now on.
- **For the guard:** no indexing request and no IndexNow for PR #91; it changes no guide content.
- **Outreach:** drafts 3 (Bergwelten) and 4 (Skurka Adventures) use the AI route test. Pages cited by AI assistants now go into `outreach.md` first.
- **Three bets** with limits: playbook "Three bets", counts in `direction.md`. Route check on an existing guide is queue 9.
- **For the analyst:** brief for queue 9 by 4 Jan.

## 2026-12-21 · Search Console access, Google updates, homepage proposal (owner decision)

- Every SEO agent may now read every Search Console report in the T3 browser with the owner's login; the only actions are "Request indexing" and "Validate fix". Removals, settings, users, sitemaps, disavow and the like stay forbidden. Playbook section "Search Console". The data interface (MCP) stays read only; its token was not changed.
- The guard reads the pages report, Core Web Vitals, HTTPS, manual actions, security issues and the AI view on each monthly Monday. A manual action or security issue is reported at once.
- The lead checks the Google Search Status Dashboard every Friday, and makes one homepage or sign-up form proposal a month once PR #91 is merged.
- Still with the owner: Bing Webmaster Tools import from Search Console (needs the owner's sign-in).

## 2026-12-21 · Monthly and quarterly work added (owner decision)

- The owner agreed to seven additions after comparing our weekly process with an agency workflow: quarter goals and review (lead), quarterly full audit (guard), pages close to page one (analyst), competitor watch (analyst), links report in Search Console, read only (guard), AI-search sample (guard), monthly report (lead). Rules: playbook "Monthly and quarterly work". New files: `ai-visibility.md`, `competitors.md`, `monthly.md`. Diagram: `flow-agency.html`.
- The AI-search sample was already in the guard's task since 14 December but no round was ever recorded. It now has its own file and moves to the Wednesday of the monthly week; today's round (21 Dec) stays.
- First monthly week: Mon 4 Jan 2027 (technical check, quarterly audit, links, pages close to page one, competitors), Wed 6 Jan (AI sample), Fri 8 Jan (first monthly report, quarter goals as the owner question).

## 2026-12-20 · Audit of the German pages (skill `seo-audit`) and autopilot setup

Scope: `/de`, `/ratgeber` and the three German guides, live pages against their English versions. Not measured: field speed, backlinks, a fresh index status.

- **Technically clean (checked live):** all five 200; http, www, trailing slash and `.html` redirect with 308 to the canonical URL; unknown URLs return 404; own canonical, mutual hreflang with x-default, one H1, unique titles and descriptions, no image without alt attribute, in the sitemap; robots.txt open to all AI crawlers in the skill's list. No technical cause found for the pages that left the index.
- **1, high: the guides are translations in structure.** DE and EN have the same number of sections, tables and media on every page pair. `rundwanderung-planen` also has the same examples, table and numbers as the English page (Eibsee, Schneverdingen). Exception: `ki-wanderroute-pruefen` has its own places (Bad Schandau, Hallstatt, Engelberg). Google does not treat proper translations as duplicates, so this is a quality hypothesis, not a proven cause.
- **2, high: `komoot-alltrails-ki` has little of our own.** It mostly retells vendor documentation; the only own example is the Eibsee request again. The playbook asks for something a reader cannot get elsewhere. Text changes there are owner-only (hiking app comparison).
- **3, high: the hub `/ratgeber` is thin** (about 155 words, three teasers) and yet collects the German planning queries (16 queries, 22 of the hub's 28 impressions in the 28 days to 11 Dec). It cannot answer them. The day-hike guide (queue 3) is the real answer and comes first once the brake ends.
- **4, medium: two walking-time rules on one page.** `rundwanderung-planen` gives the Eibsee loop 2:05 h by the Alpine Club rule and "about 2 h" by 4 km/h plus 1 h per 600 m. Use one rule. Same in English.
- **5, medium: no named person.** All guides are signed "Von Wanderful". A name is the owner's decision, not urgent.
- **6, low:** the iPhone recording on the German loop guide has English overlays; the Komoot guide is not linked from the loop guide; `wanderful-site.vercel.app` serves the same pages with 200, but its canonical points to the real domain.
- **For content:** Thu 24 Dec use 1 to 4 as the start of the list. If the German pages stay out on 6 Jan, begin with `rundwanderung-planen`: own German starts (a railway station in a low range, one in the Alps), one time rule.
- **For the lead:** first update Tue 22 Dec 13:00, question 1 in `direction.md`. The owner reads only the Tue and Fri updates now.
- Setup: playbook sections "Updates for the owner" and "Skills", hold line in the gate instead of the second approval, six scheduled tasks adjusted.

## 2026-12-19 · Index guard: indexing requested (PR #92)

- Retried at the owner's request with T3 Code open. Google showed "Indexing requested" (checked by screenshot) for all four: `/ratgeber/ki-wanderroute-pruefen`, `/guides/check-ai-hiking-route`, `/ratgeber`, `/guides`. Closes the open request from 18 Dec; the owner no longer needs to do it by hand. Do not request these again for this change.
- Before the request, the three pages other than `/guides/check-ai-hiking-route` were still "Crawled - currently not indexed", last crawl 5 Dec. Recheck on the next run.
- First attempt landed in the headless browser without login; a new tab a moment later was signed in. If that happens, close the tab and open one new tab before giving up.

## 2026-12-18 · SEO lead, weekly review

- Runs this week: content 15 and 17 Dec (PR #92, PR #103), review 16 and 18 Dec, guard 18 Dec ok. Failed: outreach 16 Dec stopped after about an hour of research without an error message and without a commit, so nothing was saved. Missed: guard on 16 Dec (no run, no log entry; cause not visible). Analyst has not run since the setup on 14 Dec; next run 21 Dec.
- Numbers (Search Console to 15 Dec): 28 days 100 impressions, 1 click (99 / 1 on 14 Dec); 7 days 36 vs 45 impressions, 0 clicks; no new queries. Index: 3 of 10 content pages (8 on 14 Dec). Vercel: 8 visitors 11–17 Dec, 2 the week before, all without referrer. Sign-ups by source not measured (PR #91 open).
- Notes: "queue 2 must not reuse the table" and "Britain start" were picked up. "For outreach: AI test live" not yet (run failed). "For the analyst: ich-geh-wandern source" waits for the 21 Dec run. "For content: fix DE number in PR #103" due 22 Dec.
- Weakest link: getting found. Pages drop out of the index before content or the launch list can work. Next step: owner requests indexing by hand; 6 Jan decision on deepening the German pages.
- For content: Tue fix PR #103 finding only; Thu no PR, list in this log where German guides are still translations. See `direction.md`.
- For outreach: Wed 23 Dec short run, commit early, at most one draft (Live for the Outdoors, AI route check).
- For the analyst: replace the ich-geh-wandern source in queue 6; research queue 4.

## 2026-12-18 · Index guard

- Search Console (final data to 15 Dec): 28 days 100 impressions, 1 click. Latest 7 days 36 impressions, 7 days before 45 (noise at this size).
- Index: 3 of 10 content pages (was 8 on 14 Dec). Newly out: `/de`, `/guides`, `/ratgeber`, `/ratgeber/rundwanderung-planen`, `/ratgeber/komoot-alltrails-ki`, all "Crawled - currently not indexed" without a new crawl. Live checks clean (status, canonical, robots, hreflang, sitemap, links). Causes are hypotheses; row 0 added to the queue, brake active.
- PR #92 (merged 16 Dec): live pages confirmed (new titles, 24-route test). IndexNow accepted 4 URLs (HTTP 200): `/guides/check-ai-hiking-route`, `/ratgeber/ki-wanderroute-pruefen`, `/guides`, `/ratgeber`. Do not submit again for this release.
- Google indexing request: not done. The T3 preview tab opened in the headless browser without the owner's login and landed on the Search Console "about" page (= login needed). Stopped, nothing clicked. Still open, for the owner by hand: `/ratgeber/ki-wanderroute-pruefen`, `/guides/check-ai-hiking-route`, `/ratgeber`, `/guides`. Retry next run only if a T3 Code window is open.
- `worktrees/seo-content` moved from the PR #103 head (pushed) to detached origin/main 4cabc8b for IndexNow; clean.

## 2026-12-18 · Review: PR #103 (ChatGPT prompts)

- Reviewed 6e2e09d: fresh build identical, `check_site.py` 16 pages pass, all table figures recalculated with `measure.py`, distances and answer quotes checked, DAV source supports the time rule, both pages fine at 390 px and desktop, light and dark.
- One finding: DE lead says "um 18 km", EN "more than 18 km"; true value 18.6 km. Owner decides whether naming and judging Claude/GPT is fine. Gate closed (second owner approval). Not merged.
- For content: fix the DE number (finding 1 in the review comment); aligning the DE sunset example is optional.

## 2026-12-17 · Content: ChatGPT prompts test (PR #103)

- Queue 2 is in draft PR #103: four wishes, each sent as a loose and a precise prompt to Claude Sonnet 5.5 and GPT-6.2 (16 answers) and recalculated with BRouter. Precise prompts: all 8 checkable, 5 meet the wish; loose prompts: 3 of 8. Evidence in `wanderful-landing-trail-buddy/evidence/chatgpt-prompts/`.
- The 10:00 GPT run hit a Codex usage limit; GPT was asked at 13:25 Berlin time instead.
- Second of the owner's two approvals: the gate stays closed until the owner says "mergen". Linked from the check and loop guides; the Komoot guide was not touched.

## 2026-12-16 · PR #92 merged

- Owner said "mergen". Current main merged into the branch; fresh build and `check_site.py` (14 pages) passed on the branch and on main. Merged as 7a0a10c. First of the owner's two approvals used.
- Next: IndexNow and request indexing for the German URL; recheck after 7, 14 and 28 days.

## 2026-12-15 · Content: AI route check test (PR #92)

- Queue 1 done as draft PR #92: 24 AI answers (Claude Sonnet 5.5, GPT-6.2; German and English starts) recalculated with BRouter. 11 hold, 5 fit with one figure off, 6 miss (all Claude), 2 unclear. Evidence in `wanderful-landing-trail-buddy/evidence/ai-route-check/`.
- For outreach: once live, this is the measured test worth offering; the English page has Edale and Keswick (Britain).
- For content: queue 2 (prompts) must not reuse this table.

## 2026-12-15 · Sign-ups by source prepared

- PR #91 counts launch-list sign-ups by source and first page on the free Vercel plan. It changes the privacy pages, so the owner merges it. Until then there is no data. It is not one of the owner's first two article approvals.

## 2026-12-14 · Automatic publishing prepared

- Owner decision: guides may go live without approval after independent review, 18 hours to object and a passed `merge_gate.py`. The owner still approves the first two new PRs. Rules are in the playbook.
- New review agent Wed and Fri 08:00; the index guard moved to 09:00 so it sees the merge.

## 2026-12-14 · Outreach, first run

- No confirmed mention of Wanderful yet. Five targets added, five parked, two drafts ready (Wandermagazin, Bondringo). Both use the live loop guide; every number was compared with the live pages. Nothing was sent.
- No third draft: the other good targets need the AI test or the released app.
- For content: the measured AI test (queue 1) is the piece most worth linking to. The Guardian reported on 13 December about rescues of hikers who had planned with chatbots (read as a [copy on KioskNews](https://kiosknews.app/article/c2ffa42effd0bbe4), original not opened). Include one starting point in Britain in the English test; Live for the Outdoors would then be a strong match.
- For the analyst: the ich-geh-wandern winter daylight article listed as a source for queue 6 contains a cannabis shop link. Use the German Alpine Club or an astronomical source instead of linking to it.
- Recommendation: owner sends the two drafts; next run checks for replies only after the owner says what was sent.

## 2026-12-14 · SEO lead and outreach agent added

- The owner approved two more agents (lead, outreach) and a monthly technical check. First lab values are in the playbook.
- For content: on `/de` Lighthouse reports an ARIA role on an unsuitable element and a skipped heading level. Small; fix with the homepage work (queue 5).
- Open gap: signups by source are not measured. The Vercel custom-events query needs a paid plan.

## 2026-12-14 · PR #90 live, AI topics first

- The owner approved PR #90. Both loop guides are live and were submitted to IndexNow. Indexing of `/guides/plan-a-loop-hike` was requested in Search Console on 14 December (through the T3 browser, at the owner's request); Google confirmed "Indexing requested". Do not request it again for this change. Google's last crawl before the request: 14 December, 07:26.
- Owner decision: prioritise AI hiking keywords. Queue and playbook changed accordingly. Evidence for these topics is result types only; Search Console shows almost no AI queries yet.

## 2026-12-14 · Baseline

- 28 days to 11 December: 99 impressions, 1 click. Latest 7 days 69 impressions, 7 days before 22.
- 8 of 10 content pages indexed. Out: `/guides/plan-a-loop-hike` (was indexed on 30 November) and `/ratgeber/ki-wanderroute-pruefen`.
- Loop guide reworked in PR #90, waiting for the owner.
