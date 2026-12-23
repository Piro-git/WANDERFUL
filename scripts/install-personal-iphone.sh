#!/bin/sh
# Builds the personal test lane, signs it with the team from PersonalTest.xcconfig
# and installs it on a paired iPhone. The entitlements need the paid team and the
# registered App ID app.getwanderful.ios (Sign in with Apple).
#
# Usage: scripts/install-personal-iphone.sh [device-identifier]
# Requires Configuration/PersonalTest.xcconfig (see the .example file).
set -eu

ROOT=$(cd "$(dirname "$0")/.." && pwd)
CONFIG="$ROOT/Configuration/PersonalTest.xcconfig"
DERIVED=${DERIVED_DATA_PATH:-/tmp/wanderful-personal-dd}

[ -f "$CONFIG" ] || { echo "Missing $CONFIG (copy PersonalTest.xcconfig.example)." >&2; exit 1; }
TEAM=$(sed -n 's/^DEVELOPMENT_TEAM *= *//p' "$CONFIG")
case "$TEAM" in ""|XXXXXXXXXX) echo "Set DEVELOPMENT_TEAM in $CONFIG." >&2; exit 1 ;; esac

DEVICE=${1:-$(xcrun devicectl list devices 2>/dev/null |
  awk '/iPhone/ && /available/ && !/unavailable/ { for (i = 1; i <= NF; i++) if ($i ~ /^[0-9A-F-]{36}$/) { print $i; exit } }')}
[ -n "$DEVICE" ] || { echo "No available iPhone. Unlock it and keep it on the same Wi-Fi or connect it by cable." >&2; exit 1; }

# The project sets DEVELOPMENT_TEAM and CODE_SIGN_ENTITLEMENTS per target, so
# they are overridden here rather than in the xcconfig.
xcodebuild -project "$ROOT/TrailMind.xcodeproj" -scheme TrailMind -configuration Debug \
  -destination "platform=iOS,id=$DEVICE" -derivedDataPath "$DERIVED" -allowProvisioningUpdates \
  DEVELOPMENT_TEAM="$TEAM" CODE_SIGN_ENTITLEMENTS=Configuration/PersonalTest.entitlements \
  build -quiet

xcrun devicectl device install app --device "$DEVICE" "$DERIVED/Build/Products/Debug-iphoneos/TrailMind.app"
echo "Installed. Open Wanderful on the iPhone."
