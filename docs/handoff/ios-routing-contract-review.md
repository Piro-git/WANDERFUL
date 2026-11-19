# iOS routing contract review

Branch `codex/review-ios-routing-contract-1811` carries the native response compatibility fix from the November 13 iOS clearance worktree onto November 18 main. It accepts the original V2 identity and the backend's exact product-shaping identity, and adds four known planning limitation codes. The regression corpus includes a rejected unknown limitation with valid lineage hashes.

The current backend regenerated all five synthetic fixtures and 47 backend contract tests passed. The source change and its regression coverage are independent of the older test-harness edits and StoreKit investigation.
