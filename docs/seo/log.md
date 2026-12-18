# SEO log

Newest entry first. Facts with dates, then one recommendation.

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
