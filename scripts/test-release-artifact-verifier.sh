#!/usr/bin/env zsh
set -euo pipefail
unsetopt BG_NICE

# The verifier intentionally uses normal platform tools. This script presents
# deterministic stand-ins only for Mach-O, signing, provisioning, and dSYM
# inspection so its fixtures need no credentials, network, or paid account.

stub_is_archive_path() {
  local argument
  for argument in "$@"; do
    [[ "$argument" == *'.xcarchive/'* ]] && return 0
  done
  return 1
}

stub_file() {
  if [[ "${TRAILMIND_RELEASE_STUB_SCENARIO:-pass}" == "non_macho" ]]; then
    print -r -- 'ASCII text'
  else
    print -r -- 'Mach-O 64-bit executable arm64'
  fi
}

stub_lipo() {
  if [[ "${TRAILMIND_RELEASE_STUB_SCENARIO:-pass}" == "bad_architecture" ]]; then
    print -r -- 'i386'
  else
    print -r -- 'arm64'
  fi
}

stub_otool() {
  local executable_path="${@: -1}"
  print -r -- "${executable_path}:"
  print -r -- $'\t/System/Library/Frameworks/Foundation.framework/Foundation (compatibility version 300.0.0, current version 1.0.0)'
  if [[ "${TRAILMIND_RELEASE_STUB_SCENARIO:-pass}" == "test_linkage" ]]; then
    print -r -- $'\t/System/Library/Frameworks/XCTest.framework/XCTest (compatibility version 1.0.0, current version 1.0.0)'
  fi
}

stub_codesign() {
  local joined=" $* "
  local archive=false
  stub_is_archive_path "$@" && archive=true

  if [[ "$joined" == *' --verify '* ]]; then
    [[ "${TRAILMIND_RELEASE_STUB_SCENARIO:-pass}" != "invalid_signature" ]]
    return $?
  fi

  if [[ "$joined" == *' --extract-certificates '* ]]; then
    local argument_index certificate_prefix=""
    for (( argument_index = 1; argument_index <= $#; argument_index++ )); do
      if [[ "${argv[argument_index]}" == "--extract-certificates" ]]; then
        certificate_prefix="${argv[argument_index + 1]:-}"
        break
      fi
    done
    [[ -n "$certificate_prefix" ]] || return 65
    if [[ "${TRAILMIND_RELEASE_STUB_SCENARIO:-pass}" == "mismatched_certificate" ]]; then
      print -rn -- 'DIFFERENT DETERMINISTIC CERTIFICATE' > "${certificate_prefix}0"
    else
      print -rn -- 'DETERMINISTIC SIGNER CERTIFICATE' > "${certificate_prefix}0"
    fi
    return 0
  fi

  if [[ "$joined" == *' --entitlements '* ]]; then
    if [[ "$archive" == true ]]; then
      /bin/cat "${TRAILMIND_RELEASE_STUB_ARCHIVE_ENTITLEMENTS:?}"
    else
      /bin/cat "${TRAILMIND_RELEASE_STUB_SIMULATOR_ENTITLEMENTS:?}"
    fi
    return 0
  fi

  if [[ "$joined" == *' -dv '* ]]; then
    print -u2 -r -- 'Identifier=app.getwanderful.ios'
    if [[ "$archive" == true ]]; then
      if [[ "${TRAILMIND_RELEASE_STUB_SCENARIO:-pass}" == "development_identity" ]]; then
        print -u2 -r -- 'Authority=Apple Development: Deterministic Fixture'
      else
        print -u2 -r -- 'Authority=Apple Distribution: Deterministic Fixture'
      fi
        print -u2 -r -- 'TeamIdentifier=TEAMTEST12'
      print -u2 -r -- 'Signature size=4782'
    else
      print -u2 -r -- 'Signature=adhoc'
      print -u2 -r -- 'TeamIdentifier=not set'
    fi
    return 0
  fi

  return 64
}

stub_dwarfdump() {
  local input_path="${@: -1}"
  local uuid='11111111-2222-3333-4444-555555555555'
  if [[ "${TRAILMIND_RELEASE_STUB_SCENARIO:-pass}" == "uuid_mismatch" &&
        "$input_path" == *'.dSYM/'* ]]; then
    uuid='AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEEE'
  fi
  print -r -- "UUID: ${uuid} (arm64) ${input_path}"
}

stub_security() {
  [[ "${TRAILMIND_RELEASE_STUB_SCENARIO:-pass}" != "profile_decode_failure" ]] || return 1
  /bin/cat "${TRAILMIND_RELEASE_STUB_PROFILE:?}"
}

stub_plutil() {
  if [[ "${TRAILMIND_RELEASE_STUB_SCENARIO:-pass}" == "legacy_plutil" &&
        "${1:-}" == "-extract" && "${3:-}" == "json" ]] &&
     /usr/bin/plutil -convert xml1 -o - "${@: -1}" 2>/dev/null |
       /usr/bin/grep -Eq '<(date|data)>'; then
    return 1
  fi
  /usr/bin/plutil "$@"
}

stub_assetutil() {
  if [[ "${TRAILMIND_RELEASE_STUB_SCENARIO:-pass}" == "alpha_icon" ]]; then
    print -r -- '[{"AssetType":"Icon Image","Name":"AppIcon","Opaque":false}]'
  else
    print -r -- '[{"AssetType":"Icon Image","Name":"AppIcon","Opaque":true}]'
  fi
}

case "${0:t}" in
  file)
    stub_file "$@"
    exit $?
    ;;
  lipo)
    stub_lipo "$@"
    exit $?
    ;;
  otool)
    stub_otool "$@"
    exit $?
    ;;
  codesign)
    stub_codesign "$@"
    exit $?
    ;;
  dwarfdump)
    stub_dwarfdump "$@"
    exit $?
    ;;
  security)
    stub_security "$@"
    exit $?
    ;;
  plutil)
    stub_plutil "$@"
    exit $?
    ;;
  assetutil)
    stub_assetutil "$@"
    exit $?
    ;;
esac

cd "${0:A:h}/.."

readonly VERIFIER="${PWD}/scripts/verify-release-artifact.sh"
readonly CONTRACT="${PWD}/scripts/release-contract.json"
readonly REAL_PATH="${PATH}"

work_directory="$(mktemp -d /private/tmp/trailmind-release-verifier-tests.XXXXXX)"
trap 'rm -rf -- "$work_directory"' EXIT INT TERM

stub_bin="${work_directory}/stub-bin"
mkdir -p -- "$stub_bin"
for stub_name in file lipo otool codesign dwarfdump security assetutil plutil; do
  ln -s "${PWD}/scripts/test-release-artifact-verifier.sh" "${stub_bin}/${stub_name}"
done

simulator_entitlements="${work_directory}/simulator-entitlements.plist"
archive_entitlements="${work_directory}/archive-entitlements.plist"
development_entitlements="${work_directory}/development-entitlements.plist"
legacy_prefix_entitlements="${work_directory}/legacy-prefix-entitlements.plist"
decoded_profile="${work_directory}/decoded-profile.plist"
adhoc_profile="${work_directory}/adhoc-profile.plist"
enterprise_profile="${work_directory}/enterprise-profile.plist"
missing_beta_profile="${work_directory}/missing-beta-profile.plist"
legacy_prefix_profile="${work_directory}/legacy-prefix-profile.plist"

jq -n '{}' > "$simulator_entitlements"
plutil -convert xml1 "$simulator_entitlements"

jq -n '{
  "application-identifier": "TEAMTEST12.app.getwanderful.ios",
  "com.apple.developer.team-identifier": "TEAMTEST12",
  "com.apple.developer.devicecheck.appattest-environment": "production",
  "com.apple.developer.weatherkit": true,
  "com.apple.developer.applesignin": ["Default"],
  "get-task-allow": false
}' > "$archive_entitlements"
plutil -convert xml1 "$archive_entitlements"

jq -n '{
  "application-identifier": "TEAMTEST12.app.getwanderful.ios",
  "com.apple.developer.team-identifier": "TEAMTEST12",
  "com.apple.developer.devicecheck.appattest-environment": "development",
  "com.apple.developer.weatherkit": true,
  "com.apple.developer.applesignin": ["Default"],
  "get-task-allow": false
}' > "$development_entitlements"
plutil -convert xml1 "$development_entitlements"

jq -n '{
  "application-identifier": "LEGACYPREFIX.app.getwanderful.ios",
  "com.apple.developer.team-identifier": "TEAMTEST12",
  "com.apple.developer.devicecheck.appattest-environment": "production",
  "com.apple.developer.weatherkit": true,
  "com.apple.developer.applesignin": ["Default"],
  "get-task-allow": false
}' > "$legacy_prefix_entitlements"
plutil -convert xml1 "$legacy_prefix_entitlements"

jq -n '{
  TeamIdentifier: ["TEAMTEST12"],
  ApplicationIdentifierPrefix: ["TEAMTEST12"],
  ExpirationDate: "temporary-string",
  Entitlements: {
    "application-identifier": "TEAMTEST12.app.getwanderful.ios",
    "com.apple.developer.team-identifier": "TEAMTEST12",
    "com.apple.developer.devicecheck.appattest-environment": "production",
    "com.apple.developer.weatherkit": true,
    "com.apple.developer.applesignin": ["Default"],
    "get-task-allow": false,
    "beta-reports-active": true
  }
}' > "$decoded_profile"
plutil -convert xml1 "$decoded_profile"
/usr/libexec/PlistBuddy -c 'Delete :ExpirationDate' "$decoded_profile"
/usr/libexec/PlistBuddy -c 'Add :ExpirationDate date Fri Jul 17 12:00:00 GMT 2037' "$decoded_profile"
signer_certificate_data="$(print -rn -- 'DETERMINISTIC SIGNER CERTIFICATE' | base64)"
plutil -insert DeveloperCertificates -array "$decoded_profile"
plutil -insert DeveloperCertificates.0 -data "$signer_certificate_data" "$decoded_profile"

cp "$decoded_profile" "$adhoc_profile"
plutil -insert ProvisionedDevices -array "$adhoc_profile"
plutil -insert ProvisionedDevices.0 -string 'DETERMINISTIC-DEVICE-ID' "$adhoc_profile"

cp "$decoded_profile" "$enterprise_profile"
plutil -insert ProvisionsAllDevices -bool true "$enterprise_profile"

cp "$decoded_profile" "$missing_beta_profile"
plutil -remove 'Entitlements.beta-reports-active' "$missing_beta_profile"

cp "$decoded_profile" "$legacy_prefix_profile"
plutil -replace ApplicationIdentifierPrefix.0 -string 'LEGACYPREFIX' "$legacy_prefix_profile"
plutil -replace 'Entitlements.application-identifier' -string 'LEGACYPREFIX.app.getwanderful.ios' "$legacy_prefix_profile"

export TRAILMIND_RELEASE_STUB_SIMULATOR_ENTITLEMENTS="$simulator_entitlements"
export TRAILMIND_RELEASE_STUB_ARCHIVE_ENTITLEMENTS="$archive_entitlements"
export TRAILMIND_RELEASE_STUB_PROFILE="$decoded_profile"
export TRAILMIND_EXPECTED_TEAM_IDENTIFIER="TEAMTEST12"

make_info_plist() {
  local output_path="$1"
  local mode="$2"
  jq -n --slurpfile contract "$CONTRACT" --arg mode "$mode" '
    $contract[0] as $c |
    {
      CFBundleDevelopmentRegion: $c.product.development_region,
      CFBundleDisplayName: $c.product.display_name,
      CFBundleExecutable: "TrailMind",
      CFBundleIdentifier: $c.product.bundle_identifier,
      CFBundleInfoDictionaryVersion: "6.0",
      CFBundleName: $c.product.bundle_name,
      CFBundlePackageType: $c.product.package_type,
      CFBundleShortVersionString: $c.product.marketing_version,
      CFBundleVersion: $c.product.build_number,
      CFBundleSupportedPlatforms: $c.platforms[$mode].supported_platforms,
      DTPlatformName: $c.platforms[$mode].dt_platform_name,
      MinimumOSVersion: $c.product.minimum_os_version,
      UIDeviceFamily: $c.product.device_family,
      UISupportedInterfaceOrientations: $c.product.orientations,
      LSApplicationCategoryType: $c.product.app_category,
      ITSAppUsesNonExemptEncryption: $c.product.uses_non_exempt_encryption,
      UIBackgroundModes: $c.product.background_modes,
      CFBundleIcons: {
        CFBundlePrimaryIcon: {
          CFBundleIconFiles: ["AppIcon60x60"],
          CFBundleIconName: "AppIcon"
        }
      }
    }
    + $c.product.usage_descriptions
    + {
      ($c.environment.name_info_key): $c.environment.name,
      ($c.environment.app_attest_info_key): $c.environment.app_attest_environment
    }
    + $c.feature_flags
    + $c.service_configuration
    + {SUPERWALL_API_KEY: "pk_A1B2C3D4E5F6G7H8J9K0"}
    + $c.public_link_configuration
  ' > "$output_path"
  plutil -convert xml1 "$output_path"
}

make_privacy_manifest() {
  local output_path="$1"
  jq '.privacy_manifest.expected' "$CONTRACT" > "$output_path"
  plutil -convert xml1 "$output_path"
}

make_app_fixture() {
  local app_path="$1"
  local mode="$2"
  local dsym_path="$3"
  mkdir -p -- "$app_path/_CodeSignature"
  make_info_plist "$app_path/Info.plist" "$mode"
  make_privacy_manifest "$app_path/PrivacyInfo.xcprivacy"
  mkdir -p -- \
    "$app_path/SuperwallKit_SuperwallKit.bundle" \
    "$app_path/swift-crypto_Crypto.bundle"
  jq '.privacy_manifest.embedded_expected["SuperwallKit_SuperwallKit.bundle/PrivacyInfo.xcprivacy"]' \
    "$CONTRACT" > "$app_path/SuperwallKit_SuperwallKit.bundle/PrivacyInfo.xcprivacy"
  plutil -convert xml1 "$app_path/SuperwallKit_SuperwallKit.bundle/PrivacyInfo.xcprivacy"
  jq '.privacy_manifest.embedded_expected["swift-crypto_Crypto.bundle/PrivacyInfo.xcprivacy"]' \
    "$CONTRACT" > "$app_path/swift-crypto_Crypto.bundle/PrivacyInfo.xcprivacy"
  plutil -convert xml1 "$app_path/swift-crypto_Crypto.bundle/PrivacyInfo.xcprivacy"
  print -r -- 'SYNTHETIC WANDERFUL RELEASE EXECUTABLE' > "$app_path/TrailMind"
  print -r -- 'api.getwanderful.app' >> "$app_path/TrailMind"
  jq -r '.required_binary_markers[]' "$CONTRACT" >> "$app_path/TrailMind"
  jq -r '.monetization.required_binary_markers[]' "$CONTRACT" >> "$app_path/TrailMind"
  chmod +x "$app_path/TrailMind"
  print -r -- 'ASSET CATALOG' > "$app_path/Assets.car"
  print -rn -- 'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAIAAACQd1PeAAAADUlEQVR4nGP4z8AAAAMBAQDJ/pLvAAAAAElFTkSuQmCC' |
    base64 -D > "$app_path/AppIcon60x60@2x.png"
  print -r -- 'APPL????' > "$app_path/PkgInfo"
  print -r -- 'SEALED RESOURCES' > "$app_path/_CodeSignature/CodeResources"
  mkdir -p -- "$dsym_path/Contents/Resources/DWARF"
  print -r -- 'SYNTHETIC DSYM' > "$dsym_path/Contents/Resources/DWARF/TrailMind"
}

simulator_app="${work_directory}/TrailMind.app"
simulator_dsym="${simulator_app}.dSYM"
make_app_fixture "$simulator_app" "simulator-app" "$simulator_dsym"

archive_path="${work_directory}/TrailMind.xcarchive"
archive_app="${archive_path}/Products/Applications/TrailMind.app"
archive_dsym="${archive_path}/dSYMs/TrailMind.app.dSYM"
make_app_fixture "$archive_app" "distribution-signed-archive" "$archive_dsym"
print -r -- 'SYNTHETIC PROFILE' > "$archive_app/embedded.mobileprovision"
mkdir -p -- "$archive_path"
jq -n --slurpfile contract "$CONTRACT" '
  $contract[0] as $c | {
    ArchiveVersion: 2,
    Name: "TrailMind",
    SchemeName: "TrailMind",
    ApplicationProperties: {
      ApplicationPath: $c.platforms["distribution-signed-archive"].application_path,
      CFBundleIdentifier: $c.product.bundle_identifier,
      CFBundleShortVersionString: $c.product.marketing_version,
      CFBundleVersion: $c.product.build_number
    }
  }
' > "$archive_path/Info.plist"
plutil -convert xml1 "$archive_path/Info.plist"
/usr/libexec/PlistBuddy -c 'Add :CreationDate date Fri Jul 17 12:00:00 GMT 2037' "$archive_path/Info.plist"

command_counter=0
LAST_OUTPUT=""
LAST_REPORT=""

fail_test() {
  print -u2 -r -- "$1"
  exit 1
}

expect_status() {
  local expected_status="$1"
  shift
  command_counter=$((command_counter + 1))
  LAST_OUTPUT="${work_directory}/command-${command_counter}.log"
  LAST_REPORT="${work_directory}/command-${command_counter}.json"
  set +e
  env \
    PATH="${stub_bin}:${REAL_PATH}" \
    TRAILMIND_RELEASE_REPORT_PATH="$LAST_REPORT" \
    "$@" > "$LAST_OUTPUT" 2>&1
  local actual_status=$?
  set -e
  [[ "$actual_status" == "$expected_status" ]] || {
    print -u2 -r -- "Expected status ${expected_status}, got ${actual_status}."
    sed -n '1,160p' "$LAST_OUTPUT" >&2
    [[ -f "$LAST_REPORT" ]] && jq . "$LAST_REPORT" >&2 || true
    exit 1
  }
}

assert_report() {
  local expression="$1"
  jq -e "$expression" "$LAST_REPORT" >/dev/null || fail_test "Machine report assertion failed."
}

clone_simulator_fixture() {
  local name="$1"
  local cloned_app="${work_directory}/${name}.app"
  cp -R "$simulator_app" "$cloned_app"
  cp -R "$simulator_dsym" "${cloned_app}.dSYM"
  print -r -- "$cloned_app"
}

expect_status 0 "$VERIFIER" simulator-app "$simulator_app"
assert_report '
  .schema_version == 2 and
  .verifier == "wanderful-release-artifact" and
  .mode == "simulator-app" and
  .artifact_kind == "app" and
  .failed_check_count == 0 and
  .final_status == "passed" and
  .is_terminal == true and
  (.binary_sha256 | test("^[0-9a-f]{64}$"))
'

expect_status 0 "$VERIFIER" distribution-signed-archive "$archive_path"
assert_report '
  .mode == "distribution-signed-archive" and
  .artifact_kind == "xcarchive" and
  .failed_check_count == 0 and
  .final_status == "passed" and
  (.passed_check_ids | index("provisioning_profile_contract") != null)
'

expect_status 0 env \
  TRAILMIND_RELEASE_STUB_ARCHIVE_ENTITLEMENTS="$legacy_prefix_entitlements" \
  TRAILMIND_RELEASE_STUB_PROFILE="$legacy_prefix_profile" \
  "$VERIFIER" distribution-signed-archive "$archive_path"
assert_report '.final_status == "passed" and .failed_check_count == 0'

expect_status 1 env TRAILMIND_RELEASE_STUB_PROFILE="$adhoc_profile" \
  "$VERIFIER" distribution-signed-archive "$archive_path"
assert_report '.final_status == "failed" and (.failed_check_ids | index("provisioning_profile_contract") != null)'

# A profile's unrelated date/data must neither block valid arrays nor hide
# ProvisionedDevices on older plutil versions.
expect_status 0 env TRAILMIND_RELEASE_STUB_SCENARIO=legacy_plutil \
  "$VERIFIER" distribution-signed-archive "$archive_path"
assert_report '.final_status == "passed" and .failed_check_count == 0'
expect_status 1 env TRAILMIND_RELEASE_STUB_SCENARIO=legacy_plutil \
  TRAILMIND_RELEASE_STUB_PROFILE="$adhoc_profile" \
  "$VERIFIER" distribution-signed-archive "$archive_path"
assert_report '.final_status == "failed" and (.failed_check_ids | index("provisioning_profile_contract") != null)'

expect_status 1 env TRAILMIND_RELEASE_STUB_PROFILE="$enterprise_profile" \
  "$VERIFIER" distribution-signed-archive "$archive_path"
assert_report '.final_status == "failed" and (.failed_check_ids | index("provisioning_profile_contract") != null)'

expect_status 1 env TRAILMIND_RELEASE_STUB_PROFILE="$missing_beta_profile" \
  "$VERIFIER" distribution-signed-archive "$archive_path"
assert_report '.final_status == "failed" and (.failed_check_ids | index("provisioning_profile_contract") != null)'

expect_status 1 env TRAILMIND_RELEASE_STUB_SCENARIO=mismatched_certificate \
  "$VERIFIER" distribution-signed-archive "$archive_path"
assert_report '.final_status == "failed" and (.failed_check_ids | index("provisioning_profile_contract") != null)'

wrong_family_app="$(clone_simulator_fixture wrong-family)"
/usr/libexec/PlistBuddy -c 'Add :UIDeviceFamily:1 integer 2' "$wrong_family_app/Info.plist"
expect_status 1 "$VERIFIER" simulator-app "$wrong_family_app"
assert_report '.final_status == "failed" and (.failed_check_ids | index("device_family_contract") != null)'

wrong_display_name_app="$(clone_simulator_fixture wrong-display-name)"
/usr/libexec/PlistBuddy -c 'Set :CFBundleDisplayName TrailMind' "$wrong_display_name_app/Info.plist"
expect_status 1 "$VERIFIER" simulator-app "$wrong_display_name_app"
assert_report '.final_status == "failed" and (.failed_check_ids | index("bundle_identity") != null)'

wrong_bundle_identifier_app="$(clone_simulator_fixture wrong-bundle-identifier)"
/usr/libexec/PlistBuddy -c 'Set :CFBundleIdentifier com.trailmind.app.staging' "$wrong_bundle_identifier_app/Info.plist"
expect_status 1 "$VERIFIER" simulator-app "$wrong_bundle_identifier_app"
assert_report '.final_status == "failed" and (.failed_check_ids | index("bundle_identity") != null)'

retired_identifier_app="$(clone_simulator_fixture retired-identifier)"
/usr/libexec/PlistBuddy -c 'Set :CFBundleIdentifier com.trailmind.app' "$retired_identifier_app/Info.plist"
expect_status 1 "$VERIFIER" simulator-app "$retired_identifier_app"
assert_report '.final_status == "failed" and (.failed_check_ids | index("bundle_identity") != null)'

wrong_marketing_version_app="$(clone_simulator_fixture wrong-marketing-version)"
/usr/libexec/PlistBuddy -c 'Set :CFBundleShortVersionString 1.0-stale' "$wrong_marketing_version_app/Info.plist"
expect_status 1 "$VERIFIER" simulator-app "$wrong_marketing_version_app"
assert_report '.final_status == "failed" and (.failed_check_ids | index("version_contract") != null)'

wrong_build_number_app="$(clone_simulator_fixture wrong-build-number)"
/usr/libexec/PlistBuddy -c 'Set :CFBundleVersion 0' "$wrong_build_number_app/Info.plist"
expect_status 1 "$VERIFIER" simulator-app "$wrong_build_number_app"
assert_report '.final_status == "failed" and (.failed_check_ids | index("version_contract") != null)'

wrong_environment_app="$(clone_simulator_fixture wrong-environment)"
/usr/libexec/PlistBuddy -c 'Set :TRAILMIND_APP_ENVIRONMENT staging' "$wrong_environment_app/Info.plist"
expect_status 1 "$VERIFIER" simulator-app "$wrong_environment_app"
assert_report '.final_status == "failed" and (.failed_check_ids | index("environment_identity_contract") != null)'

wrong_app_attest_environment_app="$(clone_simulator_fixture wrong-app-attest-environment)"
/usr/libexec/PlistBuddy -c 'Set :TRAILMIND_APP_ATTEST_ENVIRONMENT development' "$wrong_app_attest_environment_app/Info.plist"
expect_status 1 "$VERIFIER" simulator-app "$wrong_app_attest_environment_app"
assert_report '.final_status == "failed" and (.failed_check_ids | index("environment_identity_contract") != null)'

wrong_backend_app="$(clone_simulator_fixture wrong-backend)"
/usr/libexec/PlistBuddy -c 'Set :INTENT_BACKEND_BASE_URL http://127.0.0.1:3000' "$wrong_backend_app/Info.plist"
expect_status 1 "$VERIFIER" simulator-app "$wrong_backend_app"
assert_report '.final_status == "failed" and (.failed_check_ids | index("service_configuration_contract") != null)'

# The current personal-test deployment cannot be shipped in a public build.
personal_app="$(clone_simulator_fixture personal-backend)"
plutil -replace INTENT_BACKEND_BASE_URL -string "https://backend-zeta-amber-69.vercel.app/" "$personal_app/Info.plist"
expect_status 1 "$VERIFIER" simulator-app "$personal_app"
assert_report '.failed_check_ids | index("service_configuration_contract") != null'

# Reproduce the off-by-default build even with otherwise valid distribution signing.
cp "$archive_app/Info.plist" "$work_directory/launch.plist"
for flag in REMOTE_INTENT_ENABLED RESEARCH_GUIDED_PLANNING_ENABLED SUPERWALL_ENABLED ROUTE_WEATHER_ENABLED \
            WANDERFUL_ACCOUNT_ENABLED WANDERFUL_APPLE_SIGN_IN_ENABLED; do
  plutil -replace "$flag" -string false "$archive_app/Info.plist"
done
plutil -replace INTENT_BACKEND_BASE_URL -string "" "$archive_app/Info.plist"
plutil -replace SUPERWALL_API_KEY -string "" "$archive_app/Info.plist"
expect_status 1 "$VERIFIER" distribution-signed-archive "$archive_path"
assert_report '
  (.failed_check_ids | index("feature_flag_contract") != null) and
  (.failed_check_ids | index("service_configuration_contract") != null) and
  (.failed_check_ids | index("monetization_configuration_contract") != null)
'
mv "$work_directory/launch.plist" "$archive_app/Info.plist"

# A safe, unconfigured development baseline must never pass as a launch candidate.
for flag in REMOTE_INTENT_ENABLED RESEARCH_GUIDED_PLANNING_ENABLED SUPERWALL_ENABLED ROUTE_WEATHER_ENABLED \
            WANDERFUL_ACCOUNT_ENABLED WANDERFUL_APPLE_SIGN_IN_ENABLED; do
  disabled_app="$(clone_simulator_fixture "disabled-${flag}")"
  /usr/libexec/PlistBuddy -c "Set :${flag} false" "$disabled_app/Info.plist"
  expect_status 1 "$VERIFIER" simulator-app "$disabled_app"
  assert_report '.failed_check_ids | index("feature_flag_contract") != null'
done

for value in "" "pk_your_value" "sk_invalid" "pk_bad key" "pk_test_example123" "pk_synthetic_fixture_123"; do
  invalid_sdk_app="$(clone_simulator_fixture "bad-sdk-${command_counter}")"
  plutil -replace SUPERWALL_API_KEY -string "$value" "$invalid_sdk_app/Info.plist"
  expect_status 1 "$VERIFIER" simulator-app "$invalid_sdk_app"
  assert_report '.failed_check_ids | index("monetization_configuration_contract") != null'
done

missing_host_app="$(clone_simulator_fixture missing-host)"
sed -i '' '/api[.]getwanderful[.]app/d' "$missing_host_app/TrailMind"
print -r -- 'api.getwanderful.app.invalid' >> "$missing_host_app/TrailMind"
expect_status 1 "$VERIFIER" simulator-app "$missing_host_app"
assert_report '.failed_check_ids | index("production_backend_identity") != null'

missing_weather_entitlements="${work_directory}/missing-weather.plist"
cp "$archive_entitlements" "$missing_weather_entitlements"
/usr/libexec/PlistBuddy -c 'Delete :com.apple.developer.weatherkit' "$missing_weather_entitlements"
expect_status 1 env TRAILMIND_RELEASE_STUB_ARCHIVE_ENTITLEMENTS="$missing_weather_entitlements" \
  "$VERIFIER" distribution-signed-archive "$archive_path"
assert_report '.failed_check_ids | index("entitlement_contract") != null'

missing_weather_profile="${work_directory}/missing-weather-profile.plist"
cp "$decoded_profile" "$missing_weather_profile"
plutil -remove 'Entitlements.com\.apple\.developer\.weatherkit' "$missing_weather_profile"
expect_status 1 env TRAILMIND_RELEASE_STUB_PROFILE="$missing_weather_profile" \
  "$VERIFIER" distribution-signed-archive "$archive_path"
assert_report '.failed_check_ids | index("provisioning_profile_contract") != null'

# Profiles can allow both environments, but the code signature can only select production.
attest_key='com\.apple\.developer\.devicecheck\.appattest-environment'
dual_profile="${work_directory}/dual-environment-profile.plist"
cp "$decoded_profile" "$dual_profile"
plutil -replace "Entitlements.${attest_key}" -json '["development","production"]' "$dual_profile"
expect_status 0 env TRAILMIND_RELEASE_STUB_PROFILE="$dual_profile" \
  "$VERIFIER" distribution-signed-archive "$archive_path"
assert_report '.final_status == "passed" and (.passed_check_ids | index("provisioning_profile_contract") != null)'

for environments in '["development"]' '[]' '["production",false]' '["not-production"]'; do
  plutil -replace "Entitlements.${attest_key}" -json "$environments" "$dual_profile"
  expect_status 1 env TRAILMIND_RELEASE_STUB_PROFILE="$dual_profile" \
    "$VERIFIER" distribution-signed-archive "$archive_path"
  assert_report '.failed_check_ids | index("provisioning_profile_contract") != null'
done

invalid_signature="${work_directory}/invalid-signature.plist"
cp "$archive_entitlements" "$invalid_signature"
plutil -replace "$attest_key" -json '["development","production"]' "$invalid_signature"
expect_status 1 env TRAILMIND_RELEASE_STUB_ARCHIVE_ENTITLEMENTS="$invalid_signature" \
  "$VERIFIER" distribution-signed-archive "$archive_path"
assert_report '.failed_check_ids | index("entitlement_contract") != null'

cp "$archive_entitlements" "$invalid_signature"
plutil -remove 'com\.apple\.developer\.applesignin' "$invalid_signature"
expect_status 1 env TRAILMIND_RELEASE_STUB_ARCHIVE_ENTITLEMENTS="$invalid_signature" \
  "$VERIFIER" distribution-signed-archive "$archive_path"
assert_report '.failed_check_ids | index("entitlement_contract") != null'

invalid_profile="${work_directory}/invalid-apple-profile.plist"
cp "$decoded_profile" "$invalid_profile"
plutil -replace 'Entitlements.com\.apple\.developer\.applesignin' -string Default "$invalid_profile"
expect_status 1 env TRAILMIND_RELEASE_STUB_PROFILE="$invalid_profile" \
  "$VERIFIER" distribution-signed-archive "$archive_path"
assert_report '.failed_check_ids | index("provisioning_profile_contract") != null'

enabled_superwall_app="$(clone_simulator_fixture enabled-superwall)"
/usr/libexec/PlistBuddy -c 'Set :SUPERWALL_ENABLED yes' "$enabled_superwall_app/Info.plist"
expect_status 1 "$VERIFIER" simulator-app "$enabled_superwall_app"
assert_report '.final_status == "failed" and (.failed_check_ids | index("feature_flag_contract") != null)'

enabled_monetization_without_owner_inputs_app="$(clone_simulator_fixture enabled-monetization-without-owner-inputs)"
/usr/libexec/PlistBuddy -c 'Set :MONETIZATION_ENABLED true' "$enabled_monetization_without_owner_inputs_app/Info.plist"
expect_status 1 "$VERIFIER" simulator-app "$enabled_monetization_without_owner_inputs_app"
assert_report '
  .final_status == "failed" and
  (.failed_check_ids | index("feature_flag_contract") != null) and
  (.failed_check_ids | index("monetization_configuration_contract") != null)
'

conflicting_monetization_app="$(clone_simulator_fixture conflicting-monetization)"
/usr/libexec/PlistBuddy -c 'Set :MONETIZATION_ENABLED true' "$conflicting_monetization_app/Info.plist"
/usr/libexec/PlistBuddy -c 'Set :SUPERWALL_ENABLED true' "$conflicting_monetization_app/Info.plist"
/usr/libexec/PlistBuddy -c 'Set :WANDERFUL_PREMIUM_WEEKLY_PRODUCT_ID app.wanderful.premium.weekly' "$conflicting_monetization_app/Info.plist"
/usr/libexec/PlistBuddy -c 'Set :WANDERFUL_PREMIUM_ANNUAL_PRODUCT_ID app.wanderful.premium.annual' "$conflicting_monetization_app/Info.plist"
/usr/libexec/PlistBuddy -c 'Set :WANDERFUL_PRIVACY_POLICY_URL https://wanderful.app/privacy' "$conflicting_monetization_app/Info.plist"
/usr/libexec/PlistBuddy -c 'Set :WANDERFUL_TERMS_OF_USE_URL https://wanderful.app/terms' "$conflicting_monetization_app/Info.plist"
expect_status 1 "$VERIFIER" simulator-app "$conflicting_monetization_app"
assert_report '.final_status == "failed" and (.failed_check_ids | index("monetization_configuration_contract") != null)'

missing_flag_app="$(clone_simulator_fixture missing-flag)"
/usr/libexec/PlistBuddy -c 'Delete :OUTDOOR_EVIDENCE_ENABLED' "$missing_flag_app/Info.plist"
expect_status 1 "$VERIFIER" simulator-app "$missing_flag_app"
assert_report '.final_status == "failed" and (.failed_check_ids | index("feature_flag_contract") != null)'

placeholder_url_app="$(clone_simulator_fixture placeholder-url)"
/usr/libexec/PlistBuddy -c 'Set :WANDERFUL_PRIVACY_POLICY_URL https://example.com/privacy' "$placeholder_url_app/Info.plist"
expect_status 1 "$VERIFIER" simulator-app "$placeholder_url_app"
assert_report '
  .final_status == "failed" and
  (.failed_check_ids | index("public_link_configuration_contract") != null) and
  (.failed_check_ids | index("forbidden_info_values") != null)
'

fabricated_public_url_app="$(clone_simulator_fixture fabricated-public-url)"
/usr/libexec/PlistBuddy -c 'Set :WANDERFUL_SUPPORT_URL https://support.wanderful.app/help' "$fabricated_public_url_app/Info.plist"
expect_status 1 "$VERIFIER" simulator-app "$fabricated_public_url_app"
assert_report '.final_status == "failed" and (.failed_check_ids | index("public_link_configuration_contract") != null)'

swapped_public_urls_app="$(clone_simulator_fixture swapped-public-urls)"
/usr/libexec/PlistBuddy -c 'Set :WANDERFUL_PRIVACY_POLICY_URL https://getwanderful.app/support' "$swapped_public_urls_app/Info.plist"
/usr/libexec/PlistBuddy -c 'Set :WANDERFUL_SUPPORT_URL https://getwanderful.app/datenschutz' "$swapped_public_urls_app/Info.plist"
expect_status 1 "$VERIFIER" simulator-app "$swapped_public_urls_app"
assert_report '.final_status == "failed" and (.failed_check_ids | index("public_link_configuration_contract") != null)'

swapped_contract_dir="${work_directory}/swapped-contract"
mkdir -p -- "$swapped_contract_dir"
cp "$VERIFIER" "$swapped_contract_dir/verify-release-artifact.sh"
jq '
  .public_link_configuration.WANDERFUL_PRIVACY_POLICY_URL = "https://getwanderful.app/support" |
  .public_link_configuration.WANDERFUL_SUPPORT_URL = "https://getwanderful.app/datenschutz"
' "$CONTRACT" > "$swapped_contract_dir/release-contract.json"
expect_status 1 "$swapped_contract_dir/verify-release-artifact.sh" simulator-app "$swapped_public_urls_app"
assert_report '.final_status == "infrastructure_failed" and (.failed_check_ids | index("release_contract") != null)'

empty_public_url_app="$(clone_simulator_fixture empty-public-url)"
/usr/libexec/PlistBuddy -c 'Set :WANDERFUL_SUPPORT_URL ""' "$empty_public_url_app/Info.plist"
expect_status 1 "$VERIFIER" simulator-app "$empty_public_url_app"
assert_report '.final_status == "failed" and (.failed_check_ids | index("public_link_configuration_contract") != null)'

missing_public_url_key_app="$(clone_simulator_fixture missing-public-url-key)"
/usr/libexec/PlistBuddy -c 'Delete :WANDERFUL_SUPPORT_URL' "$missing_public_url_key_app/Info.plist"
expect_status 1 "$VERIFIER" simulator-app "$missing_public_url_key_app"
assert_report '.final_status == "failed" and (.failed_check_ids | index("public_link_configuration_contract") != null)'

swapped_privacy_languages_app="$(clone_simulator_fixture swapped-privacy-languages)"
/usr/libexec/PlistBuddy -c 'Set :WANDERFUL_PRIVACY_POLICY_URL https://getwanderful.app/privacy' "$swapped_privacy_languages_app/Info.plist"
/usr/libexec/PlistBuddy -c 'Set :WANDERFUL_PRIVACY_POLICY_EN_URL https://getwanderful.app/datenschutz' "$swapped_privacy_languages_app/Info.plist"
expect_status 1 "$VERIFIER" simulator-app "$swapped_privacy_languages_app"
assert_report '.final_status == "failed" and (.failed_check_ids | index("public_link_configuration_contract") != null)'

empty_terms_url_app="$(clone_simulator_fixture empty-terms-url)"
/usr/libexec/PlistBuddy -c 'Set :WANDERFUL_TERMS_OF_USE_URL ""' "$empty_terms_url_app/Info.plist"
expect_status 1 "$VERIFIER" simulator-app "$empty_terms_url_app"
assert_report '.final_status == "failed" and (.failed_check_ids | index("public_link_configuration_contract") != null)'

extra_permission_app="$(clone_simulator_fixture extra-permission)"
/usr/libexec/PlistBuddy -c 'Add :NSLocationAlwaysUsageDescription string Unexpected' "$extra_permission_app/Info.plist"
expect_status 1 "$VERIFIER" simulator-app "$extra_permission_app"
assert_report '
  .final_status == "failed" and
  (.failed_check_ids | index("permission_contract") != null) and
  (.failed_check_ids | index("forbidden_info_keys") != null)
'

for background_case in missing extra duplicate; do
  background_mode_app="$(clone_simulator_fixture "background-$background_case")"
  case "$background_case" in
    missing) plutil -remove UIBackgroundModes "$background_mode_app/Info.plist" ;;
    extra) plutil -insert UIBackgroundModes.1 -string audio "$background_mode_app/Info.plist" ;;
    duplicate) plutil -insert UIBackgroundModes.1 -string location "$background_mode_app/Info.plist" ;;
  esac
  expect_status 1 "$VERIFIER" simulator-app "$background_mode_app"
  assert_report '.final_status == "failed" and (.failed_check_ids | index("permission_contract") != null)'
done

for encryption_case in missing true string; do
  encryption_app="$(clone_simulator_fixture "export-compliance-$encryption_case")"
  case "$encryption_case" in
    missing) plutil -remove ITSAppUsesNonExemptEncryption "$encryption_app/Info.plist" ;;
    true) plutil -replace ITSAppUsesNonExemptEncryption -bool true "$encryption_app/Info.plist" ;;
    string) plutil -replace ITSAppUsesNonExemptEncryption -string NO "$encryption_app/Info.plist" ;;
  esac
  expect_status 1 "$VERIFIER" simulator-app "$encryption_app"
  assert_report '.final_status == "failed" and (.failed_check_ids | index("export_compliance_contract") != null)'
done

incomplete_privacy_app="$(clone_simulator_fixture incomplete-privacy)"
/usr/libexec/PlistBuddy -c 'Delete :NSPrivacyCollectedDataTypes:2' \
  -c 'Delete :NSPrivacyCollectedDataTypes:1' "$incomplete_privacy_app/PrivacyInfo.xcprivacy"
expect_status 1 "$VERIFIER" simulator-app "$incomplete_privacy_app"
assert_report '.final_status == "failed" and (.failed_check_ids | index("privacy_manifest_contract") != null)'

missing_privacy_app="$(clone_simulator_fixture missing-privacy)"
rm -f -- "$missing_privacy_app/PrivacyInfo.xcprivacy"
expect_status 1 "$VERIFIER" simulator-app "$missing_privacy_app"
assert_report '.final_status == "failed" and (.failed_check_ids | index("privacy_manifest_presence") != null)'

missing_embedded_privacy_app="$(clone_simulator_fixture missing-embedded-privacy)"
rm -f -- "$missing_embedded_privacy_app/swift-crypto_Crypto.bundle/PrivacyInfo.xcprivacy"
expect_status 1 "$VERIFIER" simulator-app "$missing_embedded_privacy_app"
assert_report '.final_status == "failed" and (.failed_check_ids | index("embedded_privacy_manifests") != null)'

contradictory_embedded_privacy_app="$(clone_simulator_fixture contradictory-embedded-privacy)"
/usr/libexec/PlistBuddy -c 'Set :NSPrivacyTracking true' \
  "$contradictory_embedded_privacy_app/SuperwallKit_SuperwallKit.bundle/PrivacyInfo.xcprivacy"
expect_status 1 "$VERIFIER" simulator-app "$contradictory_embedded_privacy_app"
assert_report '.final_status == "failed" and (.failed_check_ids | index("embedded_privacy_manifests") != null)'

alpha_icon_app="$(clone_simulator_fixture alpha-icon)"
print -rn -- 'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M/wHwAF/gL+X2NDWQAAAABJRU5ErkJggg==' |
  base64 -D > "$alpha_icon_app/AppIcon60x60@2x.png"
expect_status 1 env TRAILMIND_RELEASE_STUB_SCENARIO=alpha_icon \
  "$VERIFIER" simulator-app "$alpha_icon_app"
assert_report '.final_status == "failed" and (.failed_check_ids | index("icon_opacity_contract") != null)'

superwall_certificates_app="$(clone_simulator_fixture superwall-certificates)"
mkdir -p -- "$superwall_certificates_app/SuperwallKit_SuperwallKit.bundle"
print -r -- 'PUBLIC ROOT CERTIFICATE FIXTURE' > \
  "$superwall_certificates_app/SuperwallKit_SuperwallKit.bundle/SuperwallKit_AppleIncRootCertificate.cer"
print -r -- 'PUBLIC STOREKIT CERTIFICATE FIXTURE' > \
  "$superwall_certificates_app/SuperwallKit_SuperwallKit.bundle/SuperwallKit_StoreKitTestCertificate.cer"
expect_status 0 "$VERIFIER" simulator-app "$superwall_certificates_app"
assert_report '.final_status == "passed" and .failed_check_count == 0'

unexpected_certificate_app="$(clone_simulator_fixture unexpected-certificate)"
print -r -- 'UNEXPECTED CERTIFICATE FIXTURE' > "$unexpected_certificate_app/Unexpected.cer"
expect_status 1 "$VERIFIER" simulator-app "$unexpected_certificate_app"
assert_report '.final_status == "failed" and (.failed_check_ids | index("forbidden_bundle_content") != null)'

remote_provider_app="$(clone_simulator_fixture remote-provider)"
print -r -- 'RemoteAIIntentParsingProvider parse-intent' >> "$remote_provider_app/TrailMind"
expect_status 0 "$VERIFIER" simulator-app "$remote_provider_app"
assert_report '.final_status == "passed" and .failed_check_count == 0'

fallback_provider_app="$(clone_simulator_fixture fallback-provider)"
print -r -- 'RemoteWithLocalFallbackIntentParsingProvider' >> "$fallback_provider_app/TrailMind"
expect_status 1 "$VERIFIER" simulator-app "$fallback_provider_app"
assert_report '.final_status == "failed" and (.failed_check_ids | index("release_composition_markers") != null)'

for owner_marker in OwnerResearchSessionAuthorizer WANDERFUL_PRIVATE_RESEARCH_OWNER; do
  owner_marker_app="$(clone_simulator_fixture private-research-owner)"
  print -r -- "$owner_marker" >> "$owner_marker_app/TrailMind"
  expect_status 1 "$VERIFIER" simulator-app "$owner_marker_app"
  assert_report '.final_status == "failed" and (.failed_check_ids | index("release_composition_markers") != null)'
done

debug_marker_app="$(clone_simulator_fixture debug-marker)"
print -r -- '--trailmind-ui-testing' >> "$debug_marker_app/TrailMind"
expect_status 1 "$VERIFIER" simulator-app "$debug_marker_app"
assert_report '.final_status == "failed" and (.failed_check_ids | index("release_composition_markers") != null)'

missing_monetization_path_app="$(clone_simulator_fixture missing-monetization-path)"
sed -i '' '/Restore purchases/d' "$missing_monetization_path_app/TrailMind"
expect_status 1 "$VERIFIER" simulator-app "$missing_monetization_path_app"
assert_report '.final_status == "failed" and (.failed_check_ids | index("monetization_management_paths") != null)'

large_debug_marker_app="$(clone_simulator_fixture large-debug-marker)"
print -r -- '--trailmind-ui-testing' >> "$large_debug_marker_app/TrailMind"
awk 'BEGIN { for (i = 0; i < 150000; i++) print "release-padding-" i }' >> \
  "$large_debug_marker_app/TrailMind"
expect_status 1 "$VERIFIER" simulator-app "$large_debug_marker_app"
assert_report '.final_status == "failed" and (.failed_check_ids | index("release_composition_markers") != null)'

fake_voice_app="$(clone_simulator_fixture fake-voice)"
print -r -- 'FakeVoicePlanningService' >> "$fake_voice_app/TrailMind"
expect_status 1 "$VERIFIER" simulator-app "$fake_voice_app"
assert_report '.final_status == "failed" and (.failed_check_ids | index("release_composition_markers") != null)'

unverified_claim_app="$(clone_simulator_fixture unverified-claim)"
print -r -- 'guaranteed safe' >> "$unverified_claim_app/TrailMind"
expect_status 1 "$VERIFIER" simulator-app "$unverified_claim_app"
assert_report '.final_status == "failed" and (.failed_check_ids | index("release_composition_markers") != null)'

missing_attribution_app="$(clone_simulator_fixture missing-attribution)"
sed -i '' '/GraphHopper calculates route geometry/d' "$missing_attribution_app/TrailMind"
expect_status 1 "$VERIFIER" simulator-app "$missing_attribution_app"
assert_report '.final_status == "failed" and (.failed_check_ids | index("required_attribution_markers") != null)'

expect_status 1 env TRAILMIND_RELEASE_STUB_SCENARIO=invalid_signature \
  "$VERIFIER" simulator-app "$simulator_app"
assert_report '
  .final_status == "failed" and
  (.failed_check_ids | index("code_signature_integrity") != null) and
  (.failed_check_ids | index("final_signature_recheck") != null)
'

expect_status 1 env TRAILMIND_RELEASE_STUB_SCENARIO=uuid_mismatch \
  "$VERIFIER" simulator-app "$simulator_app"
assert_report '.final_status == "failed" and (.failed_check_ids | index("dsym_contract") != null)'

missing_dsym_app="$(clone_simulator_fixture missing-dsym)"
rm -rf -- "${missing_dsym_app}.dSYM"
expect_status 1 "$VERIFIER" simulator-app "$missing_dsym_app"
assert_report '.final_status == "failed" and (.failed_check_ids | index("dsym_contract") != null)'

expect_status 1 env \
  TRAILMIND_RELEASE_STUB_ARCHIVE_ENTITLEMENTS="$development_entitlements" \
  "$VERIFIER" distribution-signed-archive "$archive_path"
assert_report '.final_status == "failed" and (.failed_check_ids | index("entitlement_contract") != null)'

expect_status 1 env \
  TRAILMIND_RELEASE_STUB_SIMULATOR_ENTITLEMENTS="$development_entitlements" \
  "$VERIFIER" simulator-app "$simulator_app"
assert_report '.final_status == "failed" and (.failed_check_ids | index("entitlement_contract") != null)'

expect_status 1 env TRAILMIND_RELEASE_STUB_SCENARIO=development_identity \
  "$VERIFIER" distribution-signed-archive "$archive_path"
assert_report '.final_status == "failed" and (.failed_check_ids | index("signing_identity_contract") != null)'

expect_status 1 env TRAILMIND_EXPECTED_TEAM_IDENTIFIER=WRONGTEAM1 \
  "$VERIFIER" distribution-signed-archive "$archive_path"
assert_report '
  .final_status == "failed" and
  (.failed_check_ids | index("signing_identity_contract") != null) and
  (.failed_check_ids | index("entitlement_contract") != null) and
  (.failed_check_ids | index("provisioning_profile_contract") != null)
'

sensitive_marker='sk''-proj-THIS_IS_A_DETERMINISTIC_REDACTION_MARKER_1234567890'
sensitive_app="$(clone_simulator_fixture sensitive-marker)"
print -r -- "$sensitive_marker" >> "$sensitive_app/TrailMind"
expect_status 1 "$VERIFIER" simulator-app "$sensitive_app"
assert_report '.final_status == "failed" and (.failed_check_ids | index("credential_pattern_scan") != null)'
if grep -Fq -- "$sensitive_marker" "$LAST_OUTPUT" || grep -Fq -- "$sensitive_marker" "$LAST_REPORT"; then
  fail_test "Sensitive match leaked into verifier output or report."
fi

stale_report="${work_directory}/stale-report.json"
print -r -- '{"final_status":"passed","stale_sensitive_value":"must_disappear"}' > "$stale_report"
LAST_REPORT="$stale_report"
LAST_OUTPUT="${work_directory}/stale-report.log"
set +e
env PATH="${stub_bin}:${REAL_PATH}" TRAILMIND_RELEASE_REPORT_PATH="$stale_report" \
  "$VERIFIER" simulator-app "${work_directory}/missing.app" > "$LAST_OUTPUT" 2>&1
stale_status=$?
set -e
[[ "$stale_status" == "1" ]] || fail_test "Missing artifact did not fail closed."
jq -e '
  .verifier == "wanderful-release-artifact" and
  .final_status == "failed" and
  (.failed_check_ids | index("artifact_path_contract") != null) and
  (has("stale_sensitive_value") | not)
' "$stale_report" >/dev/null || fail_test "Stale passed report survived a failed invocation."

expect_status 1 "$VERIFIER" distribution-signed-archive "$simulator_app"
assert_report '.final_status == "failed" and (.failed_check_ids | index("artifact_type_contract") != null)'

expect_status 1 "$VERIFIER" app-store-archive "$archive_path"
assert_report '.mode == "invalid" and .final_status == "failed" and (.failed_check_ids | index("invocation_contract") != null)'

expect_status 1 "$VERIFIER" simulator-app
assert_report '.final_status == "failed" and (.failed_check_ids | index("invocation_contract") != null)'

invalid_mode_marker='invalid-mode-must-not-be-reflected-1234567890'
expect_status 1 "$VERIFIER" "$invalid_mode_marker" "$simulator_app"
assert_report '.mode == "invalid" and .final_status == "failed" and (.failed_check_ids | index("invocation_contract") != null)'
if grep -Fq -- "$invalid_mode_marker" "$LAST_OUTPUT" || grep -Fq -- "$invalid_mode_marker" "$LAST_REPORT"; then
  fail_test "Untrusted invocation data leaked into verifier output or report."
fi

unwritable_report_parent="${work_directory}/report-parent-is-a-file"
unwritable_output="${work_directory}/unwritable-report.log"
print -r -- 'not a directory' > "$unwritable_report_parent"
set +e
env PATH="${stub_bin}:${REAL_PATH}" \
  TRAILMIND_RELEASE_REPORT_PATH="${unwritable_report_parent}/summary.json" \
  "$VERIFIER" simulator-app "$simulator_app" > "$unwritable_output" 2>&1
unwritable_status=$?
set -e
[[ "$unwritable_status" == "1" ]] || fail_test "Machine-report failure did not fail closed."
grep -Fxq -- 'Machine report: unavailable' "$unwritable_output" ||
  fail_test "Unavailable machine report was announced as written."

print -r -- "Release artifact verifier self-tests passed (${command_counter} isolated command cases plus stale-report recovery)."
