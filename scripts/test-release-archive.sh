#!/usr/bin/env zsh

# Self-tests for scripts/release-archive.sh. A throwaway Git repository and
# stand-ins for xcodebuild, xcrun, pgrep, df and date replace everything that
# would build, sign or talk to Apple. No network, no account, no Xcode build.

set -euo pipefail
unsetopt BG_NICE

readonly SOURCE_ROOT="${0:A:h:h}"
work="$(mktemp -d "${TMPDIR:-/tmp}/wanderful-release-test.XXXXXX")"
work="${work:A}"
trap 'rm -rf -- "$work"' EXIT

readonly REPO="${work}/repo" BIN="${work}/bin" STATE="${work}/state" OUT="${work}/out"
readonly REAL_PATH="$PATH"
mkdir -p "$REPO/scripts" "$REPO/backend/scripts" "$REPO/Configuration" \
  "$REPO/TrailMind/Services" "$REPO/TrailMind.xcodeproj" "$BIN" "$STATE"

cp "$SOURCE_ROOT/scripts/release-archive.sh" "$SOURCE_ROOT/scripts/release-contract.json" "$REPO/scripts/"
cp "$SOURCE_ROOT/backend/scripts/configure-research-app.js" "$REPO/backend/scripts/"
print -r -- '{"type":"module"}' > "$REPO/backend/package.json"
cp "$SOURCE_ROOT/.gitignore" "$REPO/.gitignore"
print -r -- '{"staging":null,"production":{"baseURL":"https://api.getwanderful.app/","verificationReceipt":"docs/test-receipt"}}' \
  > "$REPO/Configuration/ResearchDeployment.json"
( cd "$REPO" && node backend/scripts/configure-research-app.js >/dev/null )

# The real verifier has its own tests. This one checks what it is handed.
cat > "$REPO/scripts/verify-release-artifact.sh" <<EOF
#!/usr/bin/env zsh
set -u
app="\$2/Products/Applications/TrailMind.app"
[[ "\$1" == distribution-signed-archive && "\$TRAILMIND_EXPECTED_TEAM_IDENTIFIER" == 8H37XAAK9S &&
   "\$(<"\$app/TrailMind")" == distribution-signed && -s "\$2/Info.plist" &&
   -d "\$2/dSYMs/TrailMind.app.dSYM" ]] || { print -r -- BAD-INPUT; exit 3 }
if [[ -e "$STATE/verifier-refuses" ]]; then
  print -r -- '{"passed_check_count":3,"failed_check_ids":["entitlement_contract"]}' > "\$TRAILMIND_RELEASE_REPORT_PATH"
  exit 1
fi
print -r -- '{"passed_check_count":50,"failed_check_ids":[]}' > "\$TRAILMIND_RELEASE_REPORT_PATH"
EOF

cat > "$BIN/xcodebuild" <<'EOF'
#!/usr/bin/env zsh
set -eu
state="${0:A:h:h}/state"
print -r -- "$*" >> "$state/xcodebuild.calls"
env | cut -d= -f1 | sort > "$state/xcodebuild.environment"
value_of() { local i; for (( i = 1; i < $#argv; i++ )); do [[ "${argv[i]}" == "$wanted" ]] && print -r -- "${argv[i+1]}"; done; return 0 }
make_app() {
  mkdir -p "$1/SuperwallKit_SuperwallKit.bundle"
  print -r -- "$2" > "$1/TrailMind"
  cp "$state/app-info.json" "$1/Info.plist"; plutil -convert xml1 "$1/Info.plist"
  for manifest in "$1/PrivacyInfo.xcprivacy" "$1/SuperwallKit_SuperwallKit.bundle/PrivacyInfo.xcprivacy"; do
    print -r -- '{"NSPrivacyTracking":false}' > "$manifest"; plutil -convert xml1 "$manifest"
  done
}
case " $* " in
  *' -version '*) print -r -- 'Xcode 26.5'; print -r -- 'Build version 17F42' ;;
  *' -showBuildSettings '*) cat "$state/settings.json" ;;
  *' -exportArchive '*)
    wanted=-exportOptionsPlist; export_options="$(value_of "$@")"
    wanted=-exportPath; target="$(value_of "$@")"
    plutil -convert json -o "$state/options-$(plutil -extract destination raw "$export_options").json" "$export_options"
    if [[ -e "$state/export-fails" ]]; then cat "$state/export-fails"; exit 70; fi
    [[ "$(plutil -extract destination raw "$export_options")" == upload ]] && exit 0
    mkdir -p "$target"; scratch="$(mktemp -d)"
    make_app "$scratch/Payload/TrailMind.app" distribution-signed
    ditto -c -k --keepParent "$scratch/Payload" "$target/TrailMind.ipa"; rm -rf "$scratch" ;;
  *' archive '*)
    if [[ -e "$state/archive-fails" ]]; then cat "$state/archive-fails"; exit 65; fi
    wanted=-archivePath; archive="$(value_of "$@")"
    make_app "$archive/Products/Applications/TrailMind.app" development-signed
    mkdir -p "$archive/dSYMs/TrailMind.app.dSYM"; print -r -- x > "$archive/dSYMs/TrailMind.app.dSYM/x"
    plutil -create xml1 "$archive/Info.plist" ;;
  *) exit 64 ;;
esac
EOF
cat > "$BIN/xcrun" <<'EOF'
#!/usr/bin/env zsh
state="${0:A:h:h}/state"
print -r -- "$*" >> "$state/xcrun.calls"
[[ -e "$state/altool-says" ]] && cat "$state/altool-says"
exit 0
EOF
cat > "$BIN/pgrep" <<'EOF'
#!/usr/bin/env zsh
[[ -e "${0:A:h:h}/state/xcodebuild-running" ]]
EOF
cat > "$BIN/df" <<'EOF'
#!/usr/bin/env zsh
print -r -- 'Filesystem 1024-blocks Used Available Capacity Mounted'
print -r -- "/dev/disk 1 1 $(<"${0:A:h:h}/state/free-kb") 1% /"
EOF
cat > "$BIN/date" <<'EOF'
#!/usr/bin/env zsh
state="${0:A:h:h}/state"
[[ "$*" == '+%Y%m%d' ]] && { cat "$state/today"; exit 0 }
exec /bin/date "$@"
EOF
chmod +x "$BIN"/*

git -C "$REPO" init -q
git -C "$REPO" add -A
git -C "$REPO" -c user.name=test -c user.email=test@example.invalid commit -q -m fixture
readonly HEAD_COMMIT="$(git -C "$REPO" rev-parse HEAD)"

# A complete release configuration. Tests change single values of it.
reset_state() {
  rm -rf "$OUT" "$STATE"/*(N)
  print -r -- 99999999 > "$STATE/free-kb"
  print -r -- 20270102 > "$STATE/today"
  print -r -- '{"CFBundleIdentifier":"app.getwanderful.ios","WANDERFUL_PERSONAL_TEST_TOKEN":""}' > "$STATE/app-info.json"
  set_settings '{}'
}
set_settings() {
  jq -n --argjson change "$1" --slurpfile contract "$REPO/scripts/release-contract.json" '
    $contract[0] as $c | [{target: "TrailMind", buildSettings: ({
      PRODUCT_BUNDLE_IDENTIFIER: $c.product.bundle_identifier, MARKETING_VERSION: $c.product.marketing_version,
      CURRENT_PROJECT_VERSION: $c.product.build_number, SDK_VERSION: "26.5", DEVELOPMENT_TEAM: "8H37XAAK9S",
      CODE_SIGN_STYLE: "Automatic", CODE_SIGN_ENTITLEMENTS: "TrailMind/TrailMindRelease.entitlements",
      TRAILMIND_APP_ENVIRONMENT: "production", TRAILMIND_APP_ATTEST_ENVIRONMENT: "production",
      SWIFT_ACTIVE_COMPILATION_CONDITIONS: "TRAILMIND_ENV_PRODUCTION ", SUPERWALL_API_KEY: "pk_A1B2C3D4E5F6G7H8"
    } + $c.feature_flags + $c.service_configuration + $c.public_link_configuration + $change)}]
  ' > "$STATE/settings.json"
}

tests=0
LOG="${work}/last.log"
run() {
  local expected="$1" actual=0
  shift
  env PATH="$BIN:$REAL_PATH" XCODE_XCCONFIG_FILE=/leak.xcconfig WANDERFUL_PERSONAL_TEST_TOKEN=leak \
    zsh "$REPO/scripts/release-archive.sh" "$@" --output-root "$OUT" > "$LOG" 2>&1 || actual=$?
  tests=$((tests + 1))
  [[ "$actual" == "$expected" ]] || fail "expected exit ${expected}, got ${actual}: $*"
}
fail() { print -u2 -r -- "FAILED: $1"; sed 's/^/  /' "$LOG" >&2; exit 1 }
says() { grep -F -q -- "$1" "$LOG" || fail "missing text: $1" }
silent() { ! grep -F -q -- "$1" "$LOG" || fail "unexpected text: $1" }
never_called() { [[ ! -e "$STATE/$1.calls" ]] || ! grep -q -- "$2" "$STATE/$1.calls" || fail "$1 was called with $2" }
only_problem() { says 'Stopped. 1 precondition(s) missing:'; says "$1" }

base=(--commit "$HEAD_COMMIT" --last-uploaded-build none)

# Ready.
reset_state
run 0 check "${base[@]}"
says 'Ready to archive 1.0 (1). Nothing was built.'
never_called xcodebuild ' archive'
grep -q -x -E 'XCODE_XCCONFIG_FILE|WANDERFUL_PERSONAL_TEST_TOKEN' "$STATE/xcodebuild.environment" &&
  fail 'exported variables reached xcodebuild'
run 0 check --commit "${HEAD_COMMIT[1,8]}" --last-uploaded-build 0

# Source.
run 1 check --last-uploaded-build none;                    only_problem 'Name the commit'
run 1 check --commit main --last-uploaded-build none;      only_problem 'not a branch name'
run 1 check --commit 0123456789abcdef --last-uploaded-build none; only_problem 'not on the expected'
print -r -- x > "$REPO/untracked.txt"
run 1 check "${base[@]}";                                  only_problem 'uncommitted or untracked'
rm "$REPO/untracked.txt"
for leak in Configuration/PersonalTest.xcconfig Configuration/Local.xcconfig TrailMind/secret.p8; do
  print -r -- 'WANDERFUL_PERSONAL_TEST_TOKEN = do-not-print' > "$REPO/$leak"
  run 1 check "${base[@]}";                                only_problem "$leak"
  silent do-not-print
  rm "$REPO/$leak"
done

# Machine.
print -r -- 8388608 > "$STATE/free-kb"
run 1 check "${base[@]}";                                  only_problem 'Only 8 GB are free, 10 GB are needed.'
run 0 check "${base[@]}" --min-free-gb 7
reset_state; touch "$STATE/xcodebuild-running"
run 1 check "${base[@]}";                                  only_problem 'Another xcodebuild is running'

# Settings.
reset_state
set_settings '{"ROUTE_WEATHER_ENABLED":"false"}'
run 1 check "${base[@]}";                                  only_problem 'ROUTE_WEATHER_ENABLED is "false", the release contract needs "true".'
set_settings '{"INTENT_BACKEND_BASE_URL":""}'
run 1 check "${base[@]}";                                  only_problem 'INTENT_BACKEND_BASE_URL'
for key in '' pk_test_A1B2C3D4 sk_secret_value; do
  set_settings "{\"SUPERWALL_API_KEY\":\"$key\"}"
  run 1 check "${base[@]}";                                only_problem 'PRODUCTION_SUPERWALL_PUBLIC_SDK_KEY'
  silent sk_secret_value
done
set_settings '{"WANDERFUL_PERSONAL_TEST_TOKEN":"do-not-print"}'
run 1 check "${base[@]}";                                  only_problem 'WANDERFUL_PERSONAL_TEST_TOKEN is set'
silent do-not-print
set_settings '{"OTHER_SWIFT_FLAGS":"-D WANDERFUL_OWNER_PHONE_TEST"}'
run 1 check "${base[@]}";                                  only_problem 'switch on test code'
set_settings '{"CODE_SIGN_ENTITLEMENTS":"Configuration/PersonalTest.entitlements"}'
run 1 check "${base[@]}";                                  only_problem 'CODE_SIGN_ENTITLEMENTS'
print -r -- '[]' > "$STATE/settings.json"
run 1 check "${base[@]}";                                  says 'could not read the release settings'

# SDK deadline and build number.
reset_state
print -r -- 20270401 > "$STATE/today"
run 1 check "${base[@]}";                                  only_problem 'needs 27 or later'
set_settings '{"SDK_VERSION":"27.3"}'
run 0 check "${base[@]}"
reset_state
run 1 check --commit "$HEAD_COMMIT";                       only_problem '--last-uploaded-build'
run 1 check --commit "$HEAD_COMMIT" --last-uploaded-build 1; only_problem 'Build 1 is not higher'
set_settings '{"CURRENT_PROJECT_VERSION":"2"}'
run 1 check "${base[@]}";                                  only_problem 'the release contract says 1.0 (1)'
reset_state; mkdir -p "$OUT/old"; print -r -- '{"build_number":"3"}' > "$OUT/old/upload-receipt.json"
run 1 check "${base[@]}";                                  only_problem 'Build 3 was already uploaded'

# API key.
reset_state
key="${work}/AuthKey_TEST.p8"; print -r -- do-not-print > "$key"; chmod 600 "$key"
auth=(--api-key-path "$key" --api-key-id KEYID --api-issuer-id ISSUER)
run 0 check "${base[@]}" "${auth[@]}"; silent do-not-print
run 1 check "${base[@]}" --api-key-path "$key";            only_problem 'all three options'
run 1 check "${base[@]}" --api-key-path /nowhere.p8 --api-key-id K --api-issuer-id I; only_problem 'does not exist'
chmod 644 "$key"
run 1 check "${base[@]}" "${auth[@]}";                     only_problem 'chmod 600'
chmod 600 "$key"

# A missing precondition means that nothing is built.
set_settings '{"SUPERWALL_ENABLED":"false"}'
run 1 archive "${base[@]}"
never_called xcodebuild ' archive$'
[[ ! -d "$OUT" ]] || fail 'a release folder was created'

# Archive.
reset_state
run 0 archive "${base[@]}"
says 'Nothing was uploaded.'
release=("$OUT"/*(/N)); release="${release[1]}"
jq -e --arg commit "$HEAD_COMMIT" '.status == "verified" and .commit == $commit and .build_number == "1" and
  .dsym_count == 1 and .verifier.passed_check_count == 50 and (.ipa_sha256 | length) == 64' \
  "$release/receipt.json" >/dev/null || fail 'receipt'
jq -e 'length == 2' "$release/privacy-manifests/summary.json" >/dev/null || fail 'privacy manifests'
[[ -d "$release/TrailMind.xcarchive/dSYMs/TrailMind.app.dSYM" ]] || fail 'dSYMs'
jq -e '.method == "app-store-connect" and .teamID == "8H37XAAK9S" and .signingStyle == "automatic" and
  .manageAppVersionAndBuildNumber == false' "$STATE/options-export.json" >/dev/null || fail 'export options'
[[ ! -e "$STATE/options-upload.json" && ! -e "$STATE/xcrun.calls" ]] || fail 'archive uploaded something'
grep -q -- '-allowProvisioningUpdates DEVELOPMENT_TEAM=8H37XAAK9S archive$' "$STATE/xcodebuild.calls" || fail 'archive arguments'

# Upload needs its own confirmation.
run 1 upload --release-dir "$release";                     only_problem '--confirm-upload "1.0 (1)"'
run 1 upload --release-dir "$release" --confirm-upload yes; only_problem '--confirm-upload "1.0 (1)"'
[[ ! -e "$STATE/options-upload.json" ]] || fail 'uploaded without confirmation'
cp "$release/export/TrailMind.ipa" "$work/keep.ipa"; print -r -- x >> "$release/export/TrailMind.ipa"
run 1 upload --release-dir "$release" --confirm-upload '1.0 (1)'; only_problem 'not the verified one'
cp "$work/keep.ipa" "$release/export/TrailMind.ipa"

print -r -- 'error: No Accounts: Add a new account in Accounts settings.' > "$STATE/export-fails"
run 1 upload --release-dir "$release" --confirm-upload '1.0 (1)'; says 'Apple Accounts'
[[ ! -e "$release/upload-receipt.json" ]] || fail 'failed upload left a receipt'
rm "$STATE/export-fails"
run 1 upload --release-dir "$release" --confirm-upload '1.0 (1)'; only_problem 'already started'
rm "$release/upload-started"
run 0 upload --release-dir "$release" --confirm-upload '1.0 (1)'
says 'APP_ATTEST_ALLOWED_BUNDLE_VERSIONS'
jq -e '.destination == "upload"' "$STATE/options-upload.json" >/dev/null || fail 'upload options'
jq -e '.build_number == "1"' "$release/upload-receipt.json" >/dev/null || fail 'upload receipt'
run 1 upload --release-dir "$release" --confirm-upload '1.0 (1)'; only_problem 'already started'
run 1 archive "${base[@]}";                                only_problem 'Build 1 was already uploaded'

# API key: the exact verified IPA goes to altool, and the key itself stays unseen.
reset_state
run 0 archive "${base[@]}" "${auth[@]}"
grep -q -- "-authenticationKeyPath $key -authenticationKeyID KEYID -authenticationKeyIssuerID ISSUER" \
  "$STATE/xcodebuild.calls" || fail 'API key arguments'
release=("$OUT"/*(/N)); release="${release[1]}"
print -r -- '*** Error: UPLOAD FAILED' > "$STATE/altool-says"
run 1 upload --release-dir "$release" --confirm-upload '1.0 (1)' "${auth[@]}"; says 'The upload failed.'
rm "$STATE/altool-says" "$release/upload-started"
run 0 upload --release-dir "$release" --confirm-upload '1.0 (1)' "${auth[@]}"
grep -q -- "altool --upload-app -f $release/export/TrailMind.ipa" "$STATE/xcrun.calls" || fail 'altool arguments'
! grep -r -q do-not-print "$OUT" "$LOG" || fail 'key content was written'

# Refused, leaking, failing and rehearsed builds never become uploadable.
reset_state; touch "$STATE/verifier-refuses"
run 1 archive "${base[@]}";                                says 'refused this build'
release=("$OUT"/*(/N)); release="${release[1]}"
jq -e '.status == "refused" and .verifier.failed_check_ids == ["entitlement_contract"]' "$release/receipt.json" >/dev/null || fail 'refused receipt'
run 1 upload --release-dir "$release" --confirm-upload '1.0 (1)'; only_problem 'not verified'
reset_state
print -r -- '{"WANDERFUL_PERSONAL_TEST_TOKEN":"do-not-print"}' > "$STATE/app-info.json"
run 1 archive "${base[@]}";                                says 'personal test settings'; silent do-not-print
reset_state
print -r -- 'error: Cloud signing permission error' > "$STATE/archive-fails"
run 1 archive "${base[@]}";                                says 'Admin role'
reset_state; touch "$STATE/verifier-refuses"
set_settings '{"SUPERWALL_ENABLED":"false"}'
run 0 archive "${base[@]}" --rehearsal
says 'Note: SUPERWALL_ENABLED'; says 'cannot be uploaded'
release=("$OUT"/*(/N)); release="${release[1]}"
run 1 upload --release-dir "$release" --confirm-upload '1.0 (1)'; only_problem 'not verified'
set_settings '{"WANDERFUL_PERSONAL_TEST_TOKEN":"x"}'
run 1 archive "${base[@]}" --rehearsal;                    only_problem 'WANDERFUL_PERSONAL_TEST_TOKEN'

print -r -- "Release archive script: ${tests} runs passed."
