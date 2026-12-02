# Functional go/no-go results — V1, session 4 (2026-12-03) — in progress

Partial checkpoint. Production serves main `876927d` (PR #79), deployment
`dpl_P3WccqmozvPk7MfoMo4rSfGhqiE9`, READY. Starts are resolved with Apple's MapKit search
on macOS, using copies of the app's own resolver code.

| # | Result so far |
| --- | --- |
| 1 | ok ×2 (first try needed one intent retry after a timeout) |
| 4 | ok after one clarification tap (Apple returned a street in Oberhof) |
| 8 | broad-region clarification, then ok from the Basteibrücke |
| 18 | `422` ×2: no acceptable bike loop (distance, backtracking, stop snap) |
| 22 | `429` rate limited (GraphHopper) while trying a 29 km day loop |

The full write-up follows in this file.
