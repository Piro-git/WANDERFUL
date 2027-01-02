#!/usr/bin/env zsh

# From a clean commit to a signed, verified App Store build, and separately
# from that build to TestFlight.
#
#   scripts/release-archive.sh check   --commit <sha> --last-uploaded-build <number|none>
#   scripts/release-archive.sh archive --commit <sha> --last-uploaded-build <number|none>
#   scripts/release-archive.sh upload  --release-dir <dir> --confirm-upload "1.0 (1)"
#
# check    only looks. It stops with one plain sentence per missing precondition.
# archive  runs the same checks, archives, exports with automatic signing for
#          App Store Connect, runs the verifier and writes a receipt. It never
#          uploads. It may create Apple's distribution certificate and profile.
# upload   sends a verified build to App Store Connect. Nothing else does.
#
# Sign-in, for archive and upload (default: the account signed in to Xcode):
#   --api-key-path <AuthKey_X.p8> --api-key-id <id> --api-issuer-id <uuid>
#
# Other options:
#   --output-root <dir>   where releases are kept (default: ~/Wanderful-Releases)
#   --min-free-gb <n>     free disk space required (default: 10, an estimate)
#   --rehearsal           try signing before the release switches are on. Switch
#                         findings become notes and the build can never be
#                         uploaded with this script.
#
# Full sequence: docs/release/ARCHIVE_VERIFICATION.md

set -u
setopt PIPE_FAIL
unsetopt BG_NICE
umask 077

readonly ROOT="${0:A:h:h}"
readonly CONTRACT="${ROOT}/scripts/release-contract.json"
readonly VERIFIER="${ROOT}/scripts/verify-release-artifact.sh"
readonly TEAM_IDENTIFIER="8H37XAAK9S"
readonly SCHEME="TrailMind"

typeset -ga PROBLEMS=()
typeset -ga NOTES=()
typeset -ga PROVISIONING_ARGUMENTS=()

COMMAND=""
COMMIT=""
LAST_UPLOADED_BUILD=""
API_KEY_PATH=""
API_KEY_ID=""
API_ISSUER_ID=""
OUTPUT_ROOT="${HOME}/Wanderful-Releases"
MIN_FREE_GB=10
REHEARSAL=false
RELEASE_DIR=""
CONFIRM_UPLOAD=""
WORK_DIRECTORY=""
MARKETING_VERSION=""
BUILD_NUMBER=""
SDK_VERSION=""

problem() { PROBLEMS+=("$1") }
note() { NOTES+=("$1") }

# A missing switch blocks a release but not a rehearsal of the signing.
switch_problem() {
  if [[ "$REHEARSAL" == true ]]; then note "$1"; else problem "$1"; fi
}

die() {
  print -u2 -r -- "$1"
  exit 1
}

usage() {
  sed -n '3,27p' "${ROOT}/scripts/release-archive.sh" | sed -E 's/^# ?//'
}

stop_on_problems() {
  local item
  for item in "${NOTES[@]}"; do print -r -- "Note: ${item}"; done
  (( ${#PROBLEMS[@]} == 0 )) && return 0
  print -u2 -r -- "Stopped. ${#PROBLEMS[@]} precondition(s) missing:"
  for item in "${PROBLEMS[@]}"; do print -u2 -r -- "- ${item}"; done
  exit 1
}

# Build tools see only what they need. An exported variable such as
# XCODE_XCCONFIG_FILE can therefore not change a release build.
run_clean() {
  local -a environment
  environment=("PATH=${PATH}" "HOME=${HOME}" "USER=${USER:-}" "LOGNAME=${LOGNAME:-}"
    "TMPDIR=${TMPDIR:-/tmp}" "SHELL=/bin/zsh" "LANG=en_US.UTF-8")
  [[ -n "${DEVELOPER_DIR:-}" ]] && environment+=("DEVELOPER_DIR=${DEVELOPER_DIR}")
  env -i "${environment[@]}" "$@"
}

parse_arguments() {
  COMMAND="${1:-}"
  (( $# > 0 )) && shift
  case "$COMMAND" in
    check|archive|upload) ;;
    -h|--help|help) usage; exit 0 ;;
    *) usage >&2; exit 64 ;;
  esac
  local option
  while (( $# > 0 )); do
    option="$1"
    shift
    if [[ "$option" == "--rehearsal" ]]; then
      REHEARSAL=true
      continue
    fi
    (( $# > 0 )) || die "The option ${option} needs a value."
    case "$option" in
      --commit) COMMIT="$1" ;;
      --last-uploaded-build) LAST_UPLOADED_BUILD="$1" ;;
      --api-key-path) API_KEY_PATH="$1" ;;
      --api-key-id) API_KEY_ID="$1" ;;
      --api-issuer-id) API_ISSUER_ID="$1" ;;
      --output-root) OUTPUT_ROOT="${1:a}" ;;
      --min-free-gb) MIN_FREE_GB="$1" ;;
      --release-dir) RELEASE_DIR="${1:a}" ;;
      --confirm-upload) CONFIRM_UPLOAD="$1" ;;
      *) die "Unknown option ${option}." ;;
    esac
    shift
  done
}

check_tools() {
  local tool
  for tool in "$@"; do
    command -v "$tool" >/dev/null 2>&1 || problem "The tool ${tool} is not installed."
  done
  (( ${#PROBLEMS[@]} == 0 )) || stop_on_problems
}

uses_api_key() { [[ -n "${API_KEY_PATH}${API_KEY_ID}${API_ISSUER_ID}" ]] }

check_authentication() {
  PROVISIONING_ARGUMENTS=(-allowProvisioningUpdates)
  uses_api_key || return 0

  if [[ -z "$API_KEY_PATH" || -z "$API_KEY_ID" || -z "$API_ISSUER_ID" ]]; then
    problem "An API key needs all three options: --api-key-path, --api-key-id and --api-issuer-id."
    return 0
  fi
  API_KEY_PATH="${API_KEY_PATH:A}"
  if [[ ! -f "$API_KEY_PATH" || ! -r "$API_KEY_PATH" ]]; then
    problem "The API key file does not exist or cannot be read."
  else
    [[ "$API_KEY_PATH" == "${ROOT}"/* ]] &&
      problem "The API key file is inside the repository. Move it somewhere outside."
    [[ "$(stat -f '%Lp' "$API_KEY_PATH" 2>/dev/null)" == [0-7]00 ]] ||
      problem "Other users of this Mac can read the API key file. Run chmod 600 on it."
  fi
  PROVISIONING_ARGUMENTS+=(
    -authenticationKeyPath "$API_KEY_PATH"
    -authenticationKeyID "$API_KEY_ID"
    -authenticationKeyIssuerID "$API_ISSUER_ID"
  )
}

check_source() {
  local head expected stray
  head="$(git -C "$ROOT" rev-parse --verify HEAD 2>/dev/null)" || head=""
  if [[ -z "$head" ]]; then
    problem "This folder is not a Git checkout with a commit."
    return 0
  fi
  if [[ -z "$COMMIT" ]]; then
    problem "Name the commit to release with --commit."
  elif (( ${#COMMIT} < 7 )) || [[ "$COMMIT" == *[^0-9a-f]* ]]; then
    problem "--commit needs a commit ID with at least 7 characters, not a branch name."
  else
    expected="$(git -C "$ROOT" rev-parse --verify --quiet "${COMMIT}^{commit}" 2>/dev/null)" || expected=""
    [[ "$expected" == "$head" ]] ||
      problem "The checkout is on commit ${head[1,12]}, not on the expected ${COMMIT[1,12]}."
  fi
  [[ -z "$(git -C "$ROOT" status --porcelain 2>/dev/null)" ]] ||
    problem "The checkout has uncommitted or untracked files."

  # Xcode adds every file under TrailMind/ to the app, ignored or not, and the
  # personal test settings live in ignored files under Configuration/.
  stray="$(git -C "$ROOT" ls-files --others --ignored --exclude-standard -- TrailMind Configuration 2>/dev/null |
    grep -v -E '(^|/)\.DS_Store$' | tr '\n' ' ')"
  [[ -z "$stray" ]] ||
    problem "Files that Git ignores could reach the build: ${stray% }. Use a separate clean checkout."
}

check_machine() {
  local free_kb probe="$OUTPUT_ROOT"
  if [[ "$MIN_FREE_GB" != <1-> ]]; then
    problem "--min-free-gb needs a whole number."
  else
    while [[ ! -d "$probe" ]]; do probe="${probe:h}"; done
    free_kb="$(df -Pk "$probe" 2>/dev/null | awk 'NR == 2 { print $4 }')"
    if [[ "$free_kb" != <0-> ]]; then
      problem "The free disk space could not be read."
    elif (( free_kb < MIN_FREE_GB * 1048576 )); then
      problem "Only $(( free_kb / 1048576 )) GB are free, ${MIN_FREE_GB} GB are needed."
    fi
  fi
  [[ "$OUTPUT_ROOT" == "$ROOT" || "$OUTPUT_ROOT" == "${ROOT}"/* ]] &&
    problem "The output folder is inside the repository. Choose one outside."
  ! pgrep -x xcodebuild >/dev/null 2>&1 ||
    problem "Another xcodebuild is running. Wait until it has finished."
}

# Apple accepts iOS 26 SDK builds since 28 April 2026 and wants the iOS 27 SDK
# from April 2027 (developer.apple.com/app-store/submitting, read 2 January 2027).
check_sdk() {
  local major="${SDK_VERSION%%.*}" minimum=26
  (( $(date +%Y%m%d) >= 20270401 )) && minimum=27
  if [[ "$major" != <1-> ]]; then
    problem "The iOS SDK version could not be read."
  elif (( major < minimum )); then
    problem "Xcode builds with iOS SDK ${SDK_VERSION}, but App Store Connect needs ${minimum} or later."
  fi
}

check_build_number() {
  local contract_version contract_build receipt uploaded
  contract_version="$(jq -r '.product.marketing_version' "$CONTRACT")"
  contract_build="$(jq -r '.product.build_number' "$CONTRACT")"
  [[ "$MARKETING_VERSION" == "$contract_version" && "$BUILD_NUMBER" == "$contract_build" ]] ||
    problem "The project says ${MARKETING_VERSION} (${BUILD_NUMBER}), the release contract says ${contract_version} (${contract_build})."
  if [[ "$BUILD_NUMBER" != <1-> ]]; then
    problem "The build number is not a whole number."
    return 0
  fi
  case "$LAST_UPLOADED_BUILD" in
    none) ;;
    <0->)
      (( BUILD_NUMBER > LAST_UPLOADED_BUILD )) ||
        problem "Build ${BUILD_NUMBER} is not higher than the last uploaded build ${LAST_UPLOADED_BUILD}." ;;
    *) problem "Name the last build in App Store Connect with --last-uploaded-build, or none if there is no build yet." ;;
  esac
  # What this script uploaded from this Mac counts even if the option is wrong.
  for receipt in "$OUTPUT_ROOT"/*/upload-receipt.json(N); do
    uploaded="$(jq -r '.build_number // empty' "$receipt" 2>/dev/null)"
    if [[ "$uploaded" == <1-> ]] && (( BUILD_NUMBER <= uploaded )); then
      problem "Build ${uploaded} was already uploaded from this Mac, so build ${BUILD_NUMBER} is too low."
      break
    fi
  done
}

check_settings() {
  local settings="${WORK_DIRECTORY}/build-settings.json" log="${WORK_DIRECTORY}/build-settings.log"
  local line

  ( cd "$ROOT" && node backend/scripts/configure-research-app.js --check ) >/dev/null 2>&1 ||
    problem "The generated backend configuration differs from ResearchDeployment.json. Run node backend/scripts/configure-research-app.js and commit the result."

  if ! run_clean xcodebuild -project "${ROOT}/TrailMind.xcodeproj" -scheme "$SCHEME" \
      -configuration Release -destination 'generic/platform=iOS' \
      -derivedDataPath "${WORK_DIRECTORY}/DerivedData" -onlyUsePackageVersionsFromResolvedFile \
      -showBuildSettings -json "DEVELOPMENT_TEAM=${TEAM_IDENTIFIER}" > "$settings" 2> "$log" ||
     ! jq -e --arg target "$SCHEME" 'any(.[]; .target == $target)' "$settings" >/dev/null 2>&1; then
    problem "Xcode could not read the release settings of the project."
    return 0
  fi

  setting() {
    jq -r --arg target "$SCHEME" --arg key "$1" \
      'first(.[] | select(.target == $target)).buildSettings[$key] // ""' "$settings"
  }
  MARKETING_VERSION="$(setting MARKETING_VERSION)"
  BUILD_NUMBER="$(setting CURRENT_PROJECT_VERSION)"
  SDK_VERSION="$(setting SDK_VERSION)"

  # These never depend on a launch switch, so a rehearsal needs them too.
  while IFS= read -r line; do [[ -n "$line" ]] && problem "$line"; done < <(
    jq -r --arg target "$SCHEME" --arg team "$TEAM_IDENTIFIER" --slurpfile contract "$CONTRACT" '
      first(.[] | select(.target == $target)).buildSettings as $s | $contract[0] as $c |
      def expect($key; $want): select(($s[$key] // "") != $want) |
        "\($key) is \"\($s[$key] // "")\", a release needs \"\($want)\".";
      expect("PRODUCT_BUNDLE_IDENTIFIER"; $c.product.bundle_identifier),
      expect("DEVELOPMENT_TEAM"; $team),
      expect("CODE_SIGN_STYLE"; "Automatic"),
      expect("CODE_SIGN_ENTITLEMENTS"; "TrailMind/TrailMindRelease.entitlements"),
      expect("TRAILMIND_APP_ENVIRONMENT"; $c.environment.name),
      expect("TRAILMIND_APP_ATTEST_ENVIRONMENT"; $c.environment.app_attest_environment),
      ($s | to_entries[] | select(.key | test("^WANDERFUL_(PERSONAL_TEST|OWNER)_")) | select(.value != "") |
        "\(.key) is set. Personal test settings must not reach a release."),
      (select(("\($s.SWIFT_ACTIVE_COMPILATION_CONDITIONS // "") \($s.OTHER_SWIFT_FLAGS // "")") |
          test("\\bDEBUG\\b|WANDERFUL_(OWNER|PRIVATE)")) |
        "The Swift compiler flags switch on test code.")
    ' "$settings" 2>/dev/null || print -r -- "The release settings could not be compared with the release contract."
  )

  # Values are public, except that the Superwall key is not repeated here.
  while IFS= read -r line; do [[ -n "$line" ]] && switch_problem "$line"; done < <(
    jq -r --arg target "$SCHEME" --slurpfile contract "$CONTRACT" '
      first(.[] | select(.target == $target)).buildSettings as $s | $contract[0] as $c |
      (($c.feature_flags + $c.service_configuration + $c.public_link_configuration) | to_entries[] |
        select(($s[.key] // "") != .value) |
        if .value == "" then "\(.key) must be empty for a release."
        else "\(.key) is \"\($s[.key] // "")\", the release contract needs \"\(.value)\"." end),
      (select(($s.SUPERWALL_API_KEY // "") |
          (test("\\Apk_[A-Za-z0-9_-]{6,}\\z") and
           (ascii_downcase | test("placeholder|your_|^pk_(test|example|fixture|synthetic|dummy|sandbox)_") | not)) | not) |
        "PRODUCTION_SUPERWALL_PUBLIC_SDK_KEY is missing or is not a production key.")
    ' "$settings" 2>/dev/null || print -r -- "The release switches could not be compared with the release contract."
  )

  check_build_number
  check_sdk
}

check_everything() {
  check_tools git jq node xcodebuild xcrun plutil ditto shasum pgrep df awk
  [[ -f "$CONTRACT" && -f "$VERIFIER" ]] || die "The release contract or the verifier is missing."
  check_authentication
  check_source
  check_machine
  check_settings
  stop_on_problems
}

# Known Xcode failures in plain words. The log itself is only named, because
# it can contain account details.
explain_failure() {
  local log="$1" action="$2"
  print -u2 -r -- "${action} failed."
  if grep -q -i -E 'cloud signing permission|cloud-managed distribution' "$log"; then
    print -u2 -r -- "The sign-in may not use Apple's cloud-managed distribution certificate. Use the Account Holder in Xcode or an API key with the Admin role."
  elif grep -q -i -E 'no accounts?( with)?|failed to log in|session (has )?expired|unable to log in|authentication credentials' "$log"; then
    print -u2 -r -- "Apple did not accept the sign-in. Open Xcode > Settings > Apple Accounts and sign in again, or check the API key."
  elif grep -q -i -E 'no signing certificate|no profiles? for|requires a provisioning profile|no team found' "$log"; then
    print -u2 -r -- "Xcode could not get a certificate or profile for team ${TEAM_IDENTIFIER}."
  elif grep -q -i -E 'no space left' "$log"; then
    print -u2 -r -- "The disk is full."
  fi
  print -u2 -r -- "Full log, only on this Mac: ${log}"
  exit 1
}

write_export_options() {
  local target="$1" destination="$2"
  plutil -create xml1 "$target" &&
    plutil -insert method -string app-store-connect "$target" &&
    plutil -insert destination -string "$destination" "$target" &&
    plutil -insert teamID -string "$TEAM_IDENTIFIER" "$target" &&
    plutil -insert signingStyle -string automatic "$target" &&
    plutil -insert uploadSymbols -bool true "$target" &&
    plutil -insert manageAppVersionAndBuildNumber -bool false "$target" &&
    plutil -insert testFlightInternalTestingOnly -bool false "$target"
}

sha256() { shasum -a 256 "$1" 2>/dev/null | awk '{ print $1 }' }

# The archive is signed for development. Xcode signs for distribution while
# exporting, so the verifier has to look at the exported app. It expects an
# archive, hence this temporary one with the app from the IPA inside.
verify_export() {
  local ipa="$1" archive="$2"
  local unpacked="${WORK_DIRECTORY}/ipa" composite="${WORK_DIRECTORY}/TrailMind.xcarchive"
  local app="${unpacked}/Payload/TrailMind.app" personal

  mkdir -p -- "$unpacked" "${composite}/Products/Applications" &&
    ditto -x -k "$ipa" "$unpacked" && [[ -d "$app" ]] ||
    die "The exported IPA does not contain the app."
  cp "${archive}/Info.plist" "${composite}/Info.plist" &&
    ditto "${archive}/dSYMs" "${composite}/dSYMs" &&
    mv "$app" "${composite}/Products/Applications/TrailMind.app" ||
    die "The exported app could not be prepared for the verifier."
  app="${composite}/Products/Applications/TrailMind.app"

  # The release contract does not cover these keys.
  personal="$(plutil -convert json -o - "${app}/Info.plist" | jq -r '
    to_entries[] | select(.key | test("^WANDERFUL_(PERSONAL_TEST|OWNER)_")) | select(.value != "") | .key')" ||
    die "The Info.plist of the exported app could not be read."
  [[ -z "$personal" ]] || die "The exported app contains personal test settings. Delete this release folder."

  mkdir -p -- "${RELEASE_DIR}/privacy-manifests"
  ( cd "$app" && find . -name PrivacyInfo.xcprivacy -print ) | sed 's#^\./##' | while IFS= read -r line; do
    plutil -convert json -o - "${app}/${line}" | jq --arg path "$line" '{path: $path, manifest: .}'
  done | jq -s '.' > "${RELEASE_DIR}/privacy-manifests/summary.json" ||
    die "The privacy manifests could not be collected."

  TRAILMIND_EXPECTED_TEAM_IDENTIFIER="$TEAM_IDENTIFIER" \
    TRAILMIND_RELEASE_REPORT_PATH="${RELEASE_DIR}/verification.json" \
    zsh "$VERIFIER" distribution-signed-archive "$composite"
}

run_archive() {
  check_everything

  local head archive ipa export_directory result report export_options dsym_count
  head="$(git -C "$ROOT" rev-parse HEAD)"
  RELEASE_DIR="${OUTPUT_ROOT}/${MARKETING_VERSION}-${BUILD_NUMBER}-${head[1,12]}-$(date +%Y%m%d-%H%M%S)"
  mkdir -p -- "$RELEASE_DIR" || die "The release folder could not be created."
  archive="${RELEASE_DIR}/TrailMind.xcarchive"
  export_directory="${RELEASE_DIR}/export"
  export_options="${RELEASE_DIR}/export-options.plist"

  print -r -- "Archiving ${MARKETING_VERSION} (${BUILD_NUMBER}) at ${head[1,12]}. This takes a while."
  run_clean xcodebuild -project "${ROOT}/TrailMind.xcodeproj" -scheme "$SCHEME" \
    -configuration Release -destination 'generic/platform=iOS' \
    -derivedDataPath "${WORK_DIRECTORY}/DerivedData" -archivePath "$archive" \
    -onlyUsePackageVersionsFromResolvedFile -hideShellScriptEnvironment \
    "${PROVISIONING_ARGUMENTS[@]}" "DEVELOPMENT_TEAM=${TEAM_IDENTIFIER}" \
    archive > "${RELEASE_DIR}/archive.log" 2>&1 && [[ -d "$archive" ]] ||
    explain_failure "${RELEASE_DIR}/archive.log" "The archive"
  rm -rf -- "${WORK_DIRECTORY}/DerivedData"

  [[ "$(git -C "$ROOT" rev-parse HEAD)" == "$head" && -z "$(git -C "$ROOT" status --porcelain)" ]] ||
    die "The checkout changed while archiving. Delete ${RELEASE_DIR} and start again."

  print -r -- "Exporting for App Store Connect."
  write_export_options "$export_options" export || die "The export options could not be written."
  run_clean xcodebuild -exportArchive -archivePath "$archive" -exportPath "$export_directory" \
    -exportOptionsPlist "$export_options" "${PROVISIONING_ARGUMENTS[@]}" \
    > "${RELEASE_DIR}/export.log" 2>&1 ||
    explain_failure "${RELEASE_DIR}/export.log" "The export"
  ipa="$(print -rl -- "$export_directory"/*.ipa(N) | head -1)"
  [[ -f "$ipa" ]] || explain_failure "${RELEASE_DIR}/export.log" "The export"

  if verify_export "$ipa" "$archive"; then result=verified; else result=refused; fi
  [[ "$REHEARSAL" == true ]] && result=rehearsal
  report="${RELEASE_DIR}/verification.json"
  dsym_count="$(print -rl -- "${archive}"/dSYMs/*.dSYM(N) | grep -c .)"

  jq -n --arg status "$result" --arg commit "$head" \
    --arg version "$MARKETING_VERSION" --arg build "$BUILD_NUMBER" \
    --arg bundle "$(jq -r '.product.bundle_identifier' "$CONTRACT")" --arg team "$TEAM_IDENTIFIER" \
    --arg xcode "$(run_clean xcodebuild -version 2>/dev/null | tr '\n' ' ' | sed 's/ *$//')" \
    --arg sdk "$SDK_VERSION" --arg macos "$(sw_vers -productVersion 2>/dev/null)" \
    --arg created "$(date -u +%Y-%m-%dT%H:%M:%SZ)" --arg ipa "${ipa#${RELEASE_DIR}/}" \
    --arg ipa_sha "$(sha256 "$ipa")" \
    --arg archive_sha "$(sha256 "${archive}/Products/Applications/TrailMind.app/TrailMind")" \
    --argjson dsyms "${dsym_count:-0}" \
    --argjson failed "$(jq -c '.failed_check_ids // ["no_report"]' "$report" 2>/dev/null || print -r -- '["no_report"]')" \
    --argjson passed "$(jq -c '.passed_check_count // 0' "$report" 2>/dev/null || print -r -- 0)" '{
      status: $status, commit: $commit, marketing_version: $version, build_number: $build,
      bundle_identifier: $bundle, team_identifier: $team, xcode: $xcode, ios_sdk: $sdk, macos: $macos,
      created_at: $created, archive: "TrailMind.xcarchive", archive_binary_sha256: $archive_sha,
      dsym_count: $dsyms, ipa: $ipa, ipa_sha256: $ipa_sha,
      verifier: {passed_check_count: $passed, failed_check_ids: $failed},
      privacy_manifests: "privacy-manifests/summary.json",
      xcode_privacy_report: "create by hand in Xcode Organizer"
    }' > "${RELEASE_DIR}/receipt.json" || die "The receipt could not be written."

  print -r -- "Release folder: ${RELEASE_DIR}"
  case "$result" in
    verified)
      print -r -- "The build is signed and verified. Nothing was uploaded." ;;
    rehearsal)
      print -r -- "Rehearsal finished. Signing and export worked. This build cannot be uploaded." ;;
    *)
      die "The verifier refused this build. It cannot be uploaded. See verification.json." ;;
  esac
}

receipt_value() { jq -r --arg key "$1" '.[$key] // ""' "${RELEASE_DIR}/receipt.json" 2>/dev/null }

run_upload() {
  check_tools jq xcodebuild xcrun plutil shasum
  [[ -n "$RELEASE_DIR" && -f "${RELEASE_DIR}/receipt.json" ]] ||
    die "Name the folder of a finished release with --release-dir."

  local label ipa archive log="${RELEASE_DIR}/upload.log" export_options receipt method
  MARKETING_VERSION="$(receipt_value marketing_version)"
  BUILD_NUMBER="$(receipt_value build_number)"
  label="${MARKETING_VERSION} (${BUILD_NUMBER})"
  ipa="${RELEASE_DIR}/$(receipt_value ipa)"
  archive="${RELEASE_DIR}/TrailMind.xcarchive"

  check_authentication
  [[ "$(receipt_value status)" == verified ]] ||
    problem "This build is not verified, so it cannot be uploaded."
  [[ -f "$ipa" && "$(sha256 "$ipa")" == "$(receipt_value ipa_sha256)" ]] ||
    problem "The IPA is missing or is not the verified one."
  [[ "$(sha256 "${archive}/Products/Applications/TrailMind.app/TrailMind")" == "$(receipt_value archive_binary_sha256)" ]] ||
    problem "The archive is missing or was changed after the verification."
  # Also true after an attempt whose end is unknown.
  [[ ! -e "${RELEASE_DIR}/upload-started" && ! -e "${RELEASE_DIR}/upload-receipt.json" ]] ||
    problem "An upload of this build was already started. Check App Store Connect > TestFlight. If the build is not there, delete upload-started in the release folder."
  for receipt in "${RELEASE_DIR:h}"/*/upload-receipt.json(N); do
    if [[ "$receipt" != "${RELEASE_DIR}/upload-receipt.json" &&
          "$(jq -r '.build_number // empty' "$receipt" 2>/dev/null)" == "$BUILD_NUMBER" ]]; then
      problem "Another build with the number ${BUILD_NUMBER} was already uploaded from this Mac."
    fi
  done
  [[ "$CONFIRM_UPLOAD" == "$label" ]] ||
    problem "Uploading sends this build to Apple. Confirm it with --confirm-upload \"${label}\"."
  stop_on_problems

  : > "${RELEASE_DIR}/upload-started"
  print -r -- "Uploading ${label} to App Store Connect."
  if uses_api_key; then
    method="exact verified IPA with altool"
    run_clean xcrun altool --upload-app -f "$ipa" -t ios --api-key "$API_KEY_ID" \
      --api-issuer "$API_ISSUER_ID" --p8-file-path "$API_KEY_PATH" > "$log" 2>&1 &&
      ! grep -q -E 'UPLOAD FAILED|\*\*\* Error' "$log" ||
      explain_failure "$log" "The upload"
  else
    # altool cannot use the account from Xcode. Xcode exports the verified
    # archive once more with the same options and uploads that.
    method="verified archive, exported again and uploaded by Xcode"
    export_options="${RELEASE_DIR}/upload-options.plist"
    write_export_options "$export_options" upload || die "The upload options could not be written."
    run_clean xcodebuild -exportArchive -archivePath "$archive" -exportPath "${RELEASE_DIR}/upload" \
      -exportOptionsPlist "$export_options" "${PROVISIONING_ARGUMENTS[@]}" > "$log" 2>&1 ||
      explain_failure "$log" "The upload"
  fi

  jq -n --arg version "$MARKETING_VERSION" --arg build "$BUILD_NUMBER" --arg commit "$(receipt_value commit)" \
    --arg method "$method" --arg sha "$(receipt_value ipa_sha256)" --arg at "$(date -u +%Y-%m-%dT%H:%M:%SZ)" \
    '{marketing_version: $version, build_number: $build, commit: $commit, method: $method,
      verified_ipa_sha256: $sha, uploaded_at: $at}' > "${RELEASE_DIR}/upload-receipt.json" ||
    die "The upload finished, but its receipt could not be written. Note build ${BUILD_NUMBER} as uploaded."
  rm -f -- "${RELEASE_DIR}/upload-started"
  print -r -- "Uploaded. Apple now processes the build. Watch App Store Connect > TestFlight and the e-mail from Apple."
  print -r -- "The backend must allow build ${BUILD_NUMBER} in APP_ATTEST_ALLOWED_BUNDLE_VERSIONS."
}

main() {
  parse_arguments "$@"
  WORK_DIRECTORY="$(mktemp -d "${TMPDIR:-/tmp}/wanderful-release.XXXXXX")" || die "No temporary folder."
  trap 'rm -rf -- "$WORK_DIRECTORY"' EXIT
  trap 'exit 130' INT
  trap 'exit 143' TERM
  case "$COMMAND" in
    check)
      check_everything
      print -r -- "Ready to archive ${MARKETING_VERSION} (${BUILD_NUMBER}). Nothing was built." ;;
    archive) run_archive ;;
    upload) run_upload ;;
  esac
}

main "$@"
