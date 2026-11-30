#!/usr/bin/env bash
# Run the ANUM phone app in the iPhone simulator on the owner's Mac, keeping every build
# file and cache on the external drive (owner, 30 Nov 2026: "use dev space only").
#
#   bash scripts/mac/ios-simulator.sh                 # first booted or available iPhone
#   bash scripts/mac/ios-simulator.sh "iPhone 16"     # a named simulator
#
# Needs Xcode with an iOS simulator, and a Flutter SDK on the drive (DEV_ROOT/tools/flutter,
# or FLUTTER_ROOT pointing inside DEV_ROOT). The API defaults to the local one on this Mac.
# What cannot move to the drive: Xcode itself (/Applications) and the simulator devices
# (~/Library/Developer/CoreSimulator), which macOS keeps on the system disk.
set -euo pipefail

DEV_ROOT="${DEV_ROOT:-/Volumes/DevSSD}"
REPO="$(cd "$(dirname "$0")/../.." && pwd)"
case "$REPO" in
  "$DEV_ROOT"/*) ;;
  *) echo "The repository is at $REPO, outside $DEV_ROOT. Use the copy on the dev drive." >&2; exit 1 ;;
esac
[ -d "$DEV_ROOT" ] || { echo "$DEV_ROOT is not mounted." >&2; exit 1; }
command -v xcrun >/dev/null || { echo "Xcode is not installed (xcrun not found)." >&2; exit 1; }

FLUTTER_ROOT="${FLUTTER_ROOT:-$DEV_ROOT/tools/flutter}"
case "$FLUTTER_ROOT" in
  "$DEV_ROOT"/*) ;;
  *) echo "FLUTTER_ROOT ($FLUTTER_ROOT) is outside $DEV_ROOT." >&2; exit 1 ;;
esac
if [ ! -x "$FLUTTER_ROOT/bin/flutter" ]; then
  echo "No Flutter SDK at $FLUTTER_ROOT. Install the pinned version there:" >&2
  echo "  git clone --depth 1 --branch 3.47.9 https://github.com/flutter/flutter.git \"$FLUTTER_ROOT\"" >&2
  exit 1
fi

# Every cache on the drive, none in the home folder.
CACHE="$DEV_ROOT/.cache/anum"
mkdir -p "$CACHE"/{pub,derived-data,cocoapods,gradle}
export PATH="$FLUTTER_ROOT/bin:$PATH"
export PUB_CACHE="$CACHE/pub"
export CP_HOME_DIR="$CACHE/cocoapods"
export GRADLE_USER_HOME="$CACHE/gradle"
export FLUTTER_SUPPRESS_ANALYTICS=true
# Xcode keeps its index and intermediate builds in DerivedData (by default under the home folder).
# This is a global Xcode setting: it points every Xcode build on this Mac at the drive.
defaults write com.apple.dt.Xcode IDECustomDerivedDataLocation "$CACHE/derived-data"

API_URL="${ANUM_API_URL:-http://127.0.0.1:8000/}"
DEVICE="${1:-}"
if [ -z "$DEVICE" ]; then
  DEVICE="$(xcrun simctl list devices available | sed -n 's/^ *\(iPhone[^(]*\) (.*/\1/p' | head -1 | sed 's/ *$//')"
  [ -n "$DEVICE" ] || { echo "No iPhone simulator found. Add one in Xcode, Settings, Components." >&2; exit 1; }
fi
UDID="$(xcrun simctl list devices available | grep -F "    $DEVICE (" | head -1 | sed 's/.*(\([0-9A-F-]\{36\}\)).*/\1/')"
[ -n "$UDID" ] || { echo "Simulator \"$DEVICE\" not found." >&2; exit 1; }
xcrun simctl boot "$UDID" 2>/dev/null || true
open -a Simulator

cd "$REPO/apps/mobile"
flutter --version
flutter pub get
# Debug build: the release build refuses an http:// API on purpose.
exec flutter run -d "$UDID" --dart-define=ANUM_API_URL="$API_URL"
