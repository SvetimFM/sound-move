#!/usr/bin/env bash
# Builds the app for the iOS Simulator, unsigned. Extra arguments are passed to xcodebuild.
# DerivedData goes to $HOMER_BUILD_ROOT/derived-data when HOMER_BUILD_ROOT is set (for example on
# an external disk), otherwise to ios/.derived-data inside the checkout.
set -euo pipefail
cd "$(dirname "$0")/.."

derived="ios/.derived-data"
if [[ -n "${HOMER_BUILD_ROOT:-}" ]]; then
  derived="$HOMER_BUILD_ROOT/derived-data"
fi

xcodebuild build \
  -project ios/Homer.xcodeproj \
  -derivedDataPath "$derived" \
  -scheme Homer \
  -destination 'generic/platform=iOS Simulator' \
  CODE_SIGNING_ALLOWED=NO \
  HOMER_CLOUDKIT_FLAG= \
  "$@"
