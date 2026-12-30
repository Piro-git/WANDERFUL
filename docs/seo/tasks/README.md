# Task sheets and where they run

Each file here holds the complete steps of one agent. The scheduled task itself only names the role, the start commands and the permissions, so a change of the steps is a commit on `codex/seo-ops`, not a change of the task. Times are Berlin time.

| Sheet | Runs | Cloud task | Schedule |
| --- | --- | --- | --- |
| `review.md` | Wed, Fri 08:00 | `trig_012J7igbxjNkkgfNcjEsD5yL` | `0 8 * * 3,5` |
| `guard.md` | Mon, Wed, Fri 09:00 | `trig_01YYPN4c6qbbQ9FyefCr91zM` | `0 9 * * 1,3,5` |
| `keywords.md` | Mon 10:00 | `trig_01SioSTfd2RA6WBuBsL8XGoM` | `0 10 * * 1` |
| `outreach.md` | Wed 10:00 | `trig_01GEMowYqXfghFYqwpBTQNgB` | `0 10 * * 3` |
| `content.md` | Tue, Thu 10:00 | `trig_01C48kMCkf9uW1SLfYj8qzsM` | `0 10 * * 2,4` |
| `lead.md` | Tue, Fri 13:00 | `trig_01TNodaRWy1KKFX8yKJrHrSv` | `0 13 * * 2,5` |
| `desk.md` | daily 07:37, 14:37, 20:37 | `trig_01DR89DPEVyQ5HUhQ9CReBNs` | `37 7,14,20 * * *` |
| `mac.md` | every 12 hours; if the Mac sleeps then, as soon as it wakes | none, T3 Code task on the Mac | interval |

The owner sees, pauses and deletes the cloud tasks at https://claude.ai/code/routines. A cloud session cannot change them. All use Claude Sonnet 5.6, the repository `Piro-git/WANDERFUL`, the environment "Default" and, of the connectors, only the two Vercel reading tools. If a schedule changes, change `../schedule.json` too, because the desk finds missed runs with it.

## What the cloud needs

1. The Claude GitHub App with access to this repository. Without it every push is refused with 403.
2. Network access "Full" in the environment. Without it no normal website can be opened, including getwanderful.app.

The Google login stays on the Mac and is never copied to the cloud. Work that needs it goes on the job list `../google-jobs.json` (`google_jobs.py`).

## Going back to the Mac

Pause the seven cloud tasks at the address above first, then enable the six agent tasks in T3 Code again. The old control desk task became the Google helper; its earlier prompt is saved on the Mac in `~/Library/Application Support/Wanderful/t3-task-backup/`. Never let both sets run at the same time.
