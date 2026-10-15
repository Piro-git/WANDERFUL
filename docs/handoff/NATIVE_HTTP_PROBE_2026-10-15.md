# Native HTTP acceptance probe — 15 October 2026

## Current status

The inactive probe is integrated into the existing native acceptance branch. The complete device app built successfully before the final integration fixes. The complete simulator app plus unit/UI test targets built successfully again after those fixes. Final iOS regression acceptance is blocked by the Mac's measured disk/swap pressure; it is not a live-provider or route acceptance result.

The first linked iOS run executed 34 selected tests: 31 passed and three failed. It exposed an evidence-directory reuse bug and an unsigned-simulator Keychain entitlement assumption. The directory bug is corrected. Signer tests now use a typed isolated storage fixture, retaining the real signer logic without touching actual Keychain entries; enrollment, missing/locked/corrupt identities and unchanged existing identity are covered. The corrected 37-test selection compiled in the full simulator build; its execution was stopped before any test because boot/runner allocation reached the disk floor. Preserve the failed/interrupted logs as diagnostics, not as a successful current suite.

No phone signing, installation, launch, real Keychain access, provider request, external SQL, deployment, access exception or new approval window occurred. Historical 87 unit/8 UI checks and standalone 12 component checks are separate older evidence. They do not replace the pending linked regression result.

## Implementation

`OwnerCampaignBinding` checks the sealed package, reviewed source/native identity, exact origin, same expiry, fixed finite limits, exact intent and four response headers. It requires the existing schema-2 manifest; the actual plan remains late-bound server-side after remote intent and native geocoding. Swift raw body SHA256 and backend canonical parsed-JSON SHA256 are deliberately distinct; arbitrary floating plan bodies are not canonicalized with the integer-only Swift helper.

`OwnerNativeHTTPProbeView` invokes the ordinary `PlannerViewModel` and its production clients/geocoder/encoder/decoder. It presents no route UI or Generate control. The explicit launch argument alone does nothing: signed metadata, a fresh matching local package/permit, valid private configuration and existing identity are all required. A durable exclusive marker precedes key access/HTTP and survives failure/relaunch. There is no signature-return bridge, key export, operator authorizer or paid retry loop.

`OwnerCampaignRuntime` records only ordinary intent/plan body bytes and closed private evidence. It excludes auth bodies/headers, tokens, signatures and remote prose. Files use complete protection and 0600/0700 permissions; existing files are never overwritten. Immutable injected dependencies allow isolated fixture tests without modifying the shared/live runtime.

The live `OwnerAccessKeychainSigner` keeps its prior service/account, nonsynchronizing storage and WhenUnlockedThisDeviceOnly accessibility. With a configured campaign it requires an existing key; missing/locked/corrupt state never rotates the approved identity. The typed storage boundary enables deterministic tests; the default remains the real system Keychain. Release contains no probe/runtime and ordinary unconfigured behavior is preserved.

## Default inactive build

The reviewed build has all 13 existing remote/provider/account flags false, empty owner origin/expiry and no campaign/permit metadata pins. Bundle identity remains `com.piroscheibe.wanderful.local`, version/build `1.0`/`1`. No fresh epoch is selected during compilation.

Only after final code/test review and separate external approval may the integrator prepare a private copy of the device product. The local container file is `Library/Application Support/WanderfulCampaign/package.json`, exactly `{manifest, intent}`. Manifest/native identity must match the actual committed source/build. Intent must come from the real encoder; a synthetic format fixture is not a live seal input. Actual plan bytes come from the normal remote-intent/native-geocoder composition and must be compared with the immutable backend row using its exact Node canonical JSON helper.

Signed metadata allowlist for a future copy:

- `WANDERFUL_OWNER_ACCESS_ORIGIN`, `WANDERFUL_OWNER_ACCESS_EXPIRES_AT`.
- `REMOTE_INTENT_ENABLED`, `RESEARCH_GUIDED_PLANNING_ENABLED`, `ROUTABLE_HIGHLIGHT_ACCESS_ENABLED`.
- `WANDERFUL_OWNER_CAMPAIGN_PACKAGE_SHA256`, `WANDERFUL_OWNER_CAMPAIGN_STAGE`, `WANDERFUL_OWNER_CAMPAIGN_APPROVAL_SHA256`.
- `WANDERFUL_NATIVE_SOURCE_COMMIT`, `WANDERFUL_NATIVE_HTTP_PROBE_ENABLED`, `WANDERFUL_NATIVE_HTTP_PROBE_PERMIT_SHA256`.

All other optional capabilities remain as reviewed; bundle, version, signing/keychain identity and stored user data must not be changed. The raw package file hash is distinct from the manifest's canonical object hash. The HTTP permit is exactly `{schemaVersion:1,packageSHA256,approvalSHA256,expiresAt,executionApproved:true}` and has its own signed raw-file hash. The only probe argument is `--wanderful-native-http-probe`.

## Signing and ordered rollout

Compilation, signing and execution are separate. Recheck actual profile/identity before any later phone operation; do not infer validity from a dated receipt. Use the existing same-bundle profile/keychain groups and legitimate identity, without uninstall/reset or new enrollment. New unsigned nested code must first receive legitimate signatures. Keep the initially signed debug dylib, preview dylib and frameworks unchanged for later metadata-only stage changes.

Changing Info requires a new outer signature and can change signature bytes in the main executable. Do not promise identical whole-file SHA256 for that signed stub across stages. Compare unchanged compiled source/build inputs and actual program payload, preserve already signed nested binaries byte-for-byte, and record fresh outer/main hashes/signature verification per artifact. No signing operation is proved by a metadata-only plan.

1. Finish the linked iOS regression gate and build the final source for device; review and commit the exact source.
2. Root reviews the one actual immutable backend/access/source/config/deployment/native/input/SQL package and obtains the required fresh finite external authorization. Old consumed/expired grants remain stopped. A proposed allowance is not authorization.
3. Bind the exact approved package/origin/expiry/permit on a private copy, sign/read back and perform one same-identity **in-place HTTP-probe installation before the real HTTP child**. Source/binary provenance and the four endpoint families must match. No browser login or project credential substitutes for native access.
4. Execute the one explicitly approved ordinary native HTTP probe. Stop on failure, uncertainty, expiry or clarification. Root independently checks actual backend row/capture/spend, original native body canonical hashes, decoded geometry/stats, research and positive source-bound licensed/reachable media. The probe is the HTTP child, not an extra hidden provider run.
5. Only on actual HTTP pass plus separate Root review/arm, prepare the phone-stage metadata copy of the same reviewed source, preserve nested payload, sign/install/read back, then launch normally with empty arguments. Root alone issues the human Generate instruction. Verify map, named highlights, actual photo/credit, save once and packing persistence after ordinary reopen.

## Remaining dependency

No further simulator start/build is permitted while the measured disk floor persists. Provide at least 4 GiB free before boot, then run the compiled targeted iOS tests without rebuilding. Do not delete products/results/logs/source/packages/user data or system swap to satisfy that gate. The current final simulator build and source inputs are preserved privately so the run can resume. If source changes, rerun the affected build/checks and bind the new source before any external step.
