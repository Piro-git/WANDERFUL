# Start from here

Branch `codex/home-start-from-here` is the source for PR #20. It includes the current `main` and uses the online-planning consent from PR #18.

The Home action opens an activity and distance sheet. It requests a fresh, precise device location once, then uses Apple Maps to name the start. The coordinates reach the planner only after online-planning permission. The planner keeps the chosen coordinates through clarification or a retry and still resolves typed starts normally. The number of available loops depends on the routing result.

Closing the sheet or turning off online planning cancels lookup work. The view also ignores a late result from a cancelled task. Core Location callbacks belong to the requesting manager. Stale or inaccurate readings and denied or restricted access get a recoverable message. Users can type a place instead.

The focused simulator checks use a synthetic location, including a fixture that returns a result even after cancellation. The public-site source validator and eight template tests pass. Physical-device GPS, system permission prompts and spoken VoiceOver remain untested.
