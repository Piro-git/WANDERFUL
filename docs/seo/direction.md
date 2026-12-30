# Direction

Set by the SEO lead every Friday, short update on Tuesday. The analyst, content agent and outreach agent read this first. It sets the order of work inside the playbook's rules; it cannot change those rules or an owner decision.

HOLD: #103 until the index check on 6 January 2027 has ended the brake

## Current direction (25 December 2026, SEO lead)

Situation: 2 of 10 content pages indexed; 1 impression in 7 days (36 before), 101 in 28 days. The two indexed pages lost their impressions too, so the index is not the only cause. The fall starts on 12 Dec, inside Google's December core update (2 to 18 Dec; spam update 8 to 9 Dec): a possible cause, not proven. The brake stays on.

1. **Get the loop repair live (PR #138).** Reason: it is the only change that gives Google something new before the check, and the review found a dead end in the Edale loop. Content fixes it on Tue 29 Dec, review Wed 30 Dec is the earliest merge, the guard then requests indexing for both loop URLs. Check: 6 Jan 2027.
2. **Links from outside, without more work for the owner.** Reason: four drafts are unsent and no link is known. Outreach on Wed 30 Dec may write one draft for blue News (row 8, its article of 17 Dec loses news value) and **parks draft 2 (Bondringo) for it**, so the number waiting stays four. Its text goes into the dashboard. Check: 8 Jan 2027.
3. **Leave the pages alone until the check.** Reason: changed pages need a recrawl before they can be judged, and two content PRs are open (the playbook allows no third). Thu 31 Dec: content only finishes #138 if still needed, otherwise no PR. PR #103 stays held. If the announced January core update is running on 6 Jan, the result is provisional. Check: 6 Jan 2027.

**Update Tue 29 Dec (something broke):** the control desk did not run from 26 Dec 05:18 to 29 Dec 13:25, so the missed runs of the guard and analyst (Mon 28) and content (Tue 29) still wait; it should catch them up once no SEO run is active. PR #138 was unchanged at 13:00. Earliest merge is now Fri 1 Jan (18 hours after the fix). Google will then have only days until 6 Jan: judge the loop pair only after a recrawl or 21 days (playbook "Before adding a page"), not on 6 Jan if it has not been read again. The rest of items 1 to 3 stands.

## Three bets

Limits: playbook "Three bets". The lead updates this table every Friday.

| Bet | Start | Count so far | Next check |
|---|---|---|---|
| A · AI route test to media and blogs | not started, waits for the owner's first mail | 0 sent, 0 replies, 0 links | Fri after the first mail |
| B · Route check on our site | not started, queue 9, after the index check | – | 8 Jan 2027 (decide on building it) |
| C · AI guides | 6 Jan 2027 | 25 Dec: 2 of 10 indexed, 101 impressions in 28 days (99 of them before 12 Dec) | 5 Feb 2027 (on 8 Jan the 28-day comparison is skewed by early December) |

## Notes and open questions

- **Next for the analyst (Mon 21 Dec):** follow the playbook; replace the ich-geh-wandern source in the queue 6 row (note from 14 Dec); research queue 4 (ChatGPT route to GPX) as the next AI row. No new rows that would need a new page before 6 Jan.
- **Waiting for the owner (one question per update, in this order):**
  - **Asked in the lead thread on 30 Dec:** is the short fact sheet in `facts.md` right (four sentences, DE and EN)? "Ja" means: write "approved (date)" into the file; from then on the wording may be used. No page changes before 6 Jan.
  1. Outreach drafts 3 (Bergwelten) and 4 (Skurka Adventures) in `outreach.md`, both on the AI route test: sent, yes or no? The owner has the texts since 21 Dec and sends them personally. Asked on Tue 22 Dec. "Ja" means both were sent: mark them sent in `outreach.md` and start bet A with that date. Answered 23 Dec: not sent yet. Do not ask again; the drafts stay ready in the dashboard.
  - **Asked on Fri 25 Dec (question id `2026-12-25-repo-privat`):** GitHub reports the repository as public (outreach and lead, 23 Dec), while `AGENTS.md` says private, so `codex/seo-ops` with drafts and search numbers is readable by anyone. Make it private again, yes or no? Recommendation: yes. Checked 25 Dec: public, 0 forks, 1 star, no branch protection or Pages. Going private limits Actions minutes again (tests run locally anyway) and breaks the repo link in two backend User-Agent strings for outsiders. "Ja" means: `gh repo edit Piro-git/WANDERFUL --visibility private --accept-visibility-change-consequences`, then confirm the visibility, that Vercel is still connected to the repo, and that `/healthz` answers. Whoever receives the answer does this. Asked again on Tue 29 Dec (still public); do not ask a third time, it stays in this list.
  2. Outreach draft 1 (Wandermagazin): send it, yes or no? Recommendation: yes, after 3 and 4. Draft 2 (Bondringo) is parked for blue News (25 Dec).
  3. Quarter goals for January to March 2027 (playbook "Monthly and quarterly work"): agree to the lead's proposal? Ask on Fri 8 Jan, after the index check of 6 Jan and the first monthly Monday.
  4. Homepage proposal (playbook "Monthly and quarterly work"): only once a month of sign-up data exists (measured since 21 Dec 2026), so not before 5 Feb 2027; the lead adds the concrete proposal here.
  5. App Store name: other apps called "Wanderful" are listed (guard, 21 Dec). Decide name and subtitle before the App Store entry is prepared; not urgent.

## Past decisions

Newest first: date, decision, reason, what would show that it was wrong, date of the check.

- 2026-12-30 · Owner: rules from the AI SEO roadmap built in (sub-questions per AI topic on one page, first sentence answers each heading, every cited URL recorded, fact sheet, best-of lists from February) · AI answers never name us · wrong if articles get longer without being more useful · check 5 Feb 2027
- 2026-12-30 · Owner: control desk three times a day instead of hourly, Google helper on the Mac every 12 hours · no dashboard order had ever been given, cloud runs are rarely missed · wrong if orders or missed runs wait longer than a day · check 8 Jan 2027
- 2026-12-30 · Owner: finished mails open with one button in the dashboard · four drafts unsent, copying took three steps · wrong if still no mail is sent by 8 Jan (then friction was not the reason) · check 8 Jan 2027
- 2026-12-30 · Cloud switched on (owner opened GitHub access and network access) · runs were lost while the Mac slept · wrong if cloud runs fail or are refused more often than on the Mac, or Google work waits longer than 3 days · check 8 Jan 2027
- 2026-12-25 · One draft for blue News replaces the Bondringo draft; no content change besides finishing #138 before 6 Jan · four drafts unsent, fresh article, recrawl needed before judging · wrong if the owner sends none of the four drafts by 8 Jan either, or blue News is stale by then · check 8 Jan 2027
- 2026-12-22 · Repair the loop guide now instead of waiting · a recrawled page stayed out · PR #138 written, not yet live (one review finding) · check 6 Jan 2027
- 2026-12-23 · Outreach: AI sources instead of new drafts · done: three targets (rows 8 to 10), no draft · checked 25 Dec 2026
- 2026-12-22 · Owner: all agents and the control desk run in the Claude cloud, only Google work stays on the Mac · runs were lost while the Mac slept · wrong if cloud runs fail or are refused more often than on the Mac, if Google work waits longer than 3 days, or if the work gets worse · check 8 Jan 2027
- 2026-12-22 · Owner: dashboard to see and steer the team, control desk every hour · threads were hard to overview · wrong if orders stay open for more than a day while the Mac is awake, or the owner does not use it · check 8 Jan 2027
- 2026-12-21 · Owner: catch up missed runs, contact pages that AI assistants cite first, test three bets and double the best one, merge PR #91 · runs were lost while the Mac slept, no known links, sign-ups were not measured · wrong if the catch-up starts runs twice or no mail is sent by 8 Jan · check 8 Jan 2027
- 2026-12-21 · Owner: all SEO agents may use the owner's Search Console (read every report; actions only "Request indexing" and "Validate fix"); the lead watches Google's status dashboard on Fridays and makes a monthly homepage proposal once sign-ups are measured · the owner wants the team to see everything an agency would see · wrong if an agent changes a Search Console setting or the extra reading crowds out the weekly work · check 8 Jan 2027
- 2026-12-21 · Owner: monthly and quarterly agency work added (quarter goals and review, quarterly full audit, pages close to page one, competitor watch, links report read-only in Search Console, AI-search sample, monthly report) · the weekly process covered only new guides · wrong if the monthly runs fail or crowd out the weekly work · check 8 Jan 2027 (first monthly week)
- 2026-12-20 · Owner: autopilot. Two updates a week (Tue, Fri), other runs quiet, second mandatory approval dropped, skills `seo-audit` and `ai-seo` added · the setup was hard to follow · wrong if problems go unnoticed or the updates get long · check 16 Jan 2027
- 2026-12-18 · Index repair first, no new guides, PR #103 held · 3 of 10 content pages indexed, brake active · wrong if pages return without changes (then the drop was a fluctuation and the brake can end) · check 6 Jan 2027
- 2026-12-18 · Outreach limited to one draft (Live for the Outdoors) · run of 16 Dec failed, owner has two unsent drafts · wrong if the owner has already sent both and wants more · check 25 Dec 2026
- 2026-12-14 · Start value: AI topics first, queue 1 then 2, outreach builds the target list · owner decision · result: queue 1 merged 16 Dec (#92), queue 2 in PR #103, target list built (5 rows, 2 drafts) · checked 18 Dec 2026: done as planned
