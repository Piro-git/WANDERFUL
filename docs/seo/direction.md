# Direction

Set by the SEO lead every Friday, short update on Tuesday. The analyst, content agent and outreach agent read this first. It sets the order of work inside the playbook's rules; it cannot change those rules or an owner decision.

HOLD: #103 until the index check on 6 January 2027 has ended the brake

## Current direction (18 December 2026, SEO lead; updated 20 December after the owner's autopilot decision)

Situation: only 3 of 10 content pages are indexed (8 on 14 Dec), so the playbook brake is on: improve existing pages, add no new page. Traffic is too small to read trends (36 vs 45 impressions a week, 8 visitors last week, all without referrer). Sign-ups by source are measured since 21 Dec (PR #91).

1. **Get the repaired pages recrawled (index repair, queue 0).** Reason: everything downstream depends on pages being in the index; Google indexing for the four PR #92 URLs was requested on 19 Dec; guard logs on 21 and 23 Dec whether Google crawled them after 16 Dec. Check: 6 Jan 2027 (queue 0 decision: deepen the German pages if they stay out after a recrawl).
2. **Content: no new guide until the index check, but repair now (changed Tue 22 Dec).** Reason: Google crawled `/ratgeber/rundwanderung-planen` on 21 Dec, after the 14 Dec change, and left it out; only 2 of 10 content pages are indexed. The playbook says to repair right away. Thu 24 Dec: one PR on the loop guide pair with queue 6 (latest start before dark, own German starts) and audit finding 4 of 20 Dec (one walking-time rule). It replaces the list-only run; note remaining translation-like parts of the German guides in `log.md`. PR #103 stays held until the 6 Jan check. Check: 6 Jan 2027.
3. **Outreach: AI sources instead of new drafts.** Reason: four drafts wait for the owner, so write none. Wed 23 Dec: check mentions, open the pages under "Pages AI assistants cite" if the guard has filled it, and turn good ones into targets. Live for the Outdoors stays an idea: no public contact page found. Check: 25 Dec 2026.

## Three bets

Limits: playbook "Three bets". The lead updates this table every Friday.

| Bet | Start | Count so far | Next check |
|---|---|---|---|
| A · AI route test to media and blogs | not started, waits for the owner's first mail | 0 sent, 0 replies, 0 links | Fri after the first mail |
| B · Route check on our site | not started, queue 9, after the index check | – | 8 Jan 2027 (decide on building it) |
| C · AI guides | 6 Jan 2027 | 18 Dec: 3 of 10 indexed, 100 impressions in 28 days | 8 Jan 2027, then 5 Feb 2027 |

## Notes and open questions

- **Next for the analyst (Mon 21 Dec):** follow the playbook; replace the ich-geh-wandern source in the queue 6 row (note from 14 Dec); research queue 4 (ChatGPT route to GPX) as the next AI row. No new rows that would need a new page before 6 Jan.
- **Waiting for the owner (one question per update, in this order):**
  1. Outreach drafts 3 (Bergwelten) and 4 (Skurka Adventures) in `outreach.md`, both on the AI route test: sent, yes or no? The owner has the texts since 21 Dec and sends them personally. Asked on Tue 22 Dec. "Ja" means both were sent: mark them sent in `outreach.md` and start bet A with that date. Answered 23 Dec: not sent yet. Do not ask again; the drafts stay ready in the dashboard.
  - **Ask next (Fri 25 Dec), before the items below:** GitHub reports the repository as public (outreach and lead, 23 Dec), while `AGENTS.md` says private, so `codex/seo-ops` with drafts and search numbers is readable by anyone. Make it private again, yes or no? Recommendation: yes; check first what depends on it being public (CI minutes, links).
  2. Outreach drafts 1 (Wandermagazin) and 2 (Bondringo): send them, yes or no? Recommendation: yes, after 3 and 4. Ask after question 1 is answered or dropped, with both texts ready to copy.
  3. Quarter goals for January to March 2027 (playbook "Monthly and quarterly work"): agree to the lead's proposal? Ask on Fri 8 Jan, after the index check of 6 Jan and the first monthly Monday.
  4. Homepage proposal (playbook "Monthly and quarterly work"): only once a month of sign-up data exists (measured since 21 Dec 2026), so not before 5 Feb 2027; the lead adds the concrete proposal here.
  5. App Store name: other apps called "Wanderful" are listed (guard, 21 Dec). Decide name and subtitle before the App Store entry is prepared; not urgent.

## Past decisions

Newest first: date, decision, reason, what would show that it was wrong, date of the check.

- 2026-12-22 · Owner: dashboard to see and steer the team, control desk every hour · threads were hard to overview · wrong if orders stay open for more than a day while the Mac is awake, or the owner does not use it · check 8 Jan 2027
- 2026-12-21 · Owner: catch up missed runs, contact pages that AI assistants cite first, test three bets and double the best one, merge PR #91 · runs were lost while the Mac slept, no known links, sign-ups were not measured · wrong if the catch-up starts runs twice or no mail is sent by 8 Jan · check 8 Jan 2027
- 2026-12-21 · Owner: all SEO agents may use the owner's Search Console (read every report; actions only "Request indexing" and "Validate fix"); the lead watches Google's status dashboard on Fridays and makes a monthly homepage proposal once sign-ups are measured · the owner wants the team to see everything an agency would see · wrong if an agent changes a Search Console setting or the extra reading crowds out the weekly work · check 8 Jan 2027
- 2026-12-21 · Owner: monthly and quarterly agency work added (quarter goals and review, quarterly full audit, pages close to page one, competitor watch, links report read-only in Search Console, AI-search sample, monthly report) · the weekly process covered only new guides · wrong if the monthly runs fail or crowd out the weekly work · check 8 Jan 2027 (first monthly week)
- 2026-12-20 · Owner: autopilot. Two updates a week (Tue, Fri), other runs quiet, second mandatory approval dropped, skills `seo-audit` and `ai-seo` added · the setup was hard to follow · wrong if problems go unnoticed or the updates get long · check 16 Jan 2027
- 2026-12-18 · Index repair first, no new guides, PR #103 held · 3 of 10 content pages indexed, brake active · wrong if pages return without changes (then the drop was a fluctuation and the brake can end) · check 6 Jan 2027
- 2026-12-18 · Outreach limited to one draft (Live for the Outdoors) · run of 16 Dec failed, owner has two unsent drafts · wrong if the owner has already sent both and wants more · check 25 Dec 2026
- 2026-12-14 · Start value: AI topics first, queue 1 then 2, outreach builds the target list · owner decision · result: queue 1 merged 16 Dec (#92), queue 2 in PR #103, target list built (5 rows, 2 drafts) · checked 18 Dec 2026: done as planned
