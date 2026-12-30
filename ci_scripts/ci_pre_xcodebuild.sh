#!/bin/sh
set -eu

SCRIPT_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
REPOSITORY_ROOT=$(dirname "$SCRIPT_DIR")
cd "$REPOSITORY_ROOT"

echo "Xcode Cloud pre-xcodebuild checks"
echo "Action: ${CI_XCODEBUILD_ACTION:-unknown}"

# Machines that only run tests receive the built products, not the project.
if [ ! -d "iGopherBrowser.xcodeproj" ]; then
  echo "No project here, nothing to prepare"
  exit 0
fi

if [ -n "${CI_BUILD_NUMBER:-}" ]; then
  echo "Using Xcode Cloud build number ${CI_BUILD_NUMBER}"
  xcrun agvtool new-version -all "${CI_BUILD_NUMBER}"
fi

echo "Project versions"
xcodebuild \
  -project iGopherBrowser.xcodeproj \
  -scheme iGopherBrowser \
  -showBuildSettings \
  | grep -E "MARKETING_VERSION|CURRENT_PROJECT_VERSION|IPHONEOS_DEPLOYMENT_TARGET|MACOSX_DEPLOYMENT_TARGET|XROS_DEPLOYMENT_TARGET" \
  | sort -u
