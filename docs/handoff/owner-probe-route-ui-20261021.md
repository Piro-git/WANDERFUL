# Owner probe to existing route UI — 21 October 2026

Continue on `codex/iphone-acceptance-20261012`. Parent source is `c7ca85a85e87e147102eb4567176af208f46bbe7`.

## Narrow change

The explicitly launched private HTTP probe now shows `AppShellView(planner: planner)` only after `OwnerCampaignRuntime.finish` returns actual technical acceptance and the same planner still contains `suggestionsReady`. The existing Plan flow therefore opens the generated route suggestions, detail map, licensed photos, Save and packing interfaces with the real result already in RAM. There is no second automatic generation, result import, saved-result injection, new control or replacement route.

Default and failure presentation remain unchanged. Probe permit, deadline, source/geometry/photo acceptance, authentication and once claims are unchanged. The technical receipt still explicitly records `phoneVisualAcceptance: false` and `savePackingAcceptance: false`; actual human UI and persistence acceptance remains separate. The result is not automatically saved, and this does not provide recovery after process termination: the user must use the ordinary Save action while viewing the successful result.

## Verification scope

`git diff --check` is required. This source change is to receive one signing-disabled current iPhone build using existing packages and the 2 GiB storage floor. No simulator or broad test rerun is included. The parent's eleven passed unit cases, aborted simulator UI run, and separately observed physical normal Home remain dated parent evidence; they do not prove this new success-to-UI transition. A genuine successful live plan and the subsequent human map/photo/Save/packing checks remain necessary. No signing, installation, app launch or provider run is performed by this source task.
