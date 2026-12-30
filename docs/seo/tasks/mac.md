# Google helper on the Mac · T3 Code task, twice a day (every 12 hours, or as soon as the Mac wakes)

The cloud agents cannot use the owner's Google login, the browser of T3 Code or the Codex CLI. You do only this part. Most of the time there is nothing to do; then stop at once.

1. In the worktree `worktrees/seo-ops` (branch `codex/seo-ops`) run `git pull --ff-only`, then `python3 docs/seo/google_jobs.py due`. If it prints NOTHING DUE, finish. Otherwise read the playbook sections "Search Console", "After a merge" and "Monthly and quarterly work".
2. **SNAPSHOT:** run `docs/seo/seo_status.py` with the Search Console MCP's Python as its docstring shows (one to two minutes, 5 minute timeout). Commit `dashboard/search.json`. Write `docs/seo/dashboard/.out/google.json` to `google/latest` in the dashboard database with `db_write_files` (`set`, `ifVersion` from `db_get`). The snapshot holds search queries: never commit it.
3. **Jobs**, in the order of the list; at most five `index` jobs per run:
   - `index`: confirm the page is live, then request indexing exactly as "After a merge" describes.
   - `validate`: "Validate fix" for that issue, once.
   - `read`: open the reports the job names, only reading; write counts, reasons and changes into the log.
   - `links`: the monthly links report as the playbook describes.
   - `ai-sample`: the monthly round as the playbook and `ai-visibility.md` describe; record it there, update `ai` in `team.json`, and add cited pages to `outreach.md`.
   - `answers`: in `worktrees/seo-content` (only if it is clean) check out the branch the job names, run its `run_assistants.py` for the GPT half, commit the raw answers, push, verify, and detach the worktree again. Change no text. A usage limit means `retry`.
   Close every job with `google_jobs.py done <id> "<result>"`. If it could not be done now (login missing, captcha, quota, error), use `retry` with the reason; the list offers it again the next day. After the third try use `failed` and add a line "For the lead:" to `log.md`.
4. If jobs were done, add a log entry "Google helper (Mac)". Commit (end the message with the attribution line the session gives you), `git pull --rebase`, push and verify the push.
5. Refresh the dashboard (playbook "Dashboard", step 3).

The only actions in Search Console are "Request indexing" and "Validate fix". Never sign in, enter credentials, switch accounts or change a setting; stop at a login, captcha, quota message or error. If the tab opens without the owner's login, close it and open one new tab once. You change nothing on the site, merge nothing and contact nobody.

Finish with one line in simple German and settle the thread with `t3_thread_organize`. Leave it open only for a manual action or a security issue in Search Console, and then start with the problem and say what the owner should do.
