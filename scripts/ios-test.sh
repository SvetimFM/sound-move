#!/usr/bin/env bash
# Runs `swift test` for every package in ios/Packages.
# Set HOMER_BUILD_ROOT to keep SwiftPM build output outside the checkout (for example on an
# external disk); otherwise it stays in each package's .build folder.
set -euo pipefail
cd "$(dirname "$0")/.."

# Also check the activation predicate iOS evaluates before our share UI runs.
swift scripts/check-share-rule.swift

for pkg in ios/Packages/*/; do
  name=$(basename "$pkg")
  args=(--package-path "$pkg")
  if [[ -n "${HOMER_BUILD_ROOT:-}" ]]; then
    args+=(--scratch-path "$HOMER_BUILD_ROOT/swiftpm/$name")
  fi
  swift test "${args[@]}"
done
