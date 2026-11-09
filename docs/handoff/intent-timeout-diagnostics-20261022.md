# Intent timeout, closed diagnostics and normal probe exit — 22 October 2026

Continue on `codex/iphone-acceptance-20261012`. Parent `8c587a6bfe4cfa829dd171c883dc9926c8a9497b` has an actual successful device build; its success-to-route transition still requires live observation. The eleven older unit cases belong to parent `c7ca85a85e87e147102eb4567176af208f46bbe7`.

## Change

The remote intent request timeout increases from 20 to 60 seconds. Existing outer parser/probe deadlines, authorization, same-body pre-provider session renewal and retry rules remain unchanged. The C11 record failed after 24.543 seconds without an accepted native intent receipt; a timeout fits that timeline but the old record cannot retrospectively prove the error category.

Private-owner diagnostics now persist only closed categories (`transport_timeout`, `response_binding`, `intent_receipt`, `http_status`, `other`), a closed operation (`auth`, `intent`, `plan`), optional numeric URL error code and bounded HTTP status. No error description, URL, header, credential or response content is added. A specific response-guard diagnostic survives the client's generic catch, and an existing permitted same-body session refresh clears a prior rejected response before the next attempt. Technical acceptance conditions and human UI/Save acceptance fields remain unchanged.

Every completed explicit probe returns to the existing AppShell with the same planner. Actual accepted suggestions remain in RAM. Existing failure or clarification states remain available, while a pre-planning permit failure returns to Home. Suggestions without actual technical acceptance are converted to the existing unverified-response recovery. Exit never starts another request; no button, import or replay mechanism is added.

## Prepared verification

Seven focused offline regression methods cover the 60-second request and absence of timeout retry, closed numeric transport diagnostics without sensitive error content, response binding and receipt guard categories, status/invalid-JSON categories, clearing after the existing session refresh, and default-off diagnostic inactivity. These methods are prepared but have not been executed at this checkpoint. `git diff --check` passes. Current source test results must not be inferred from historical parent tests. One incremental Device build may run only after checking current space and the existing DerivedData cache, with the 2 GiB floor. No simulator, download, signing, installation, app launch or provider call is part of this source preparation.

## Compile correction

The first current-source device build rejected a direct call from the probe View to the planner's file-private failure transition. A narrow private-owner-only `rejectUnacceptedOwnerProbeSuggestions()` method now performs that transition inside the planner's own file and leaves all other states untouched. The failed build is retained separately; it is not a PASS. The corrected source requires its own device build result.
