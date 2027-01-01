#!/usr/bin/env bash
# Run only the isolated simulator target. The system app and its share inbox
# are outside this target's container. No account or gateway token is needed.
set -euo pipefail
cd "$(dirname "$0")/.."

derived="${HOMER_BUILD_ROOT:-ios/.derived-data}/rehearsal"
mode="${1:-test}"
args=()
case "$mode" in
  build-for-testing)
    action=build-for-testing
    destination='generic/platform=iOS Simulator'
    ;;
  pair-list)
    exec python3 -B scripts/ios_pair.py list
    ;;
  pair)
    exec python3 -B scripts/ios_pair.py run
    ;;
  move-list)
    exec python3 -B scripts/ios_move.py list
    ;;
  test|move)
    action=test
    if [[ "$mode" == move ]]; then
      selectors="$(python3 -B scripts/ios_move.py selectors)"
      [[ -n "$selectors" ]] || exit 1
      while IFS= read -r selector; do
        args+=("-only-testing:$selector")
      done <<< "$selectors"
    fi
    simulator="${HOMER_UI_DEVICE:-}"
    if [[ -z "$simulator" ]]; then
      simulator="$(xcrun simctl list devices available -j | python3 -c '
import json, re, sys
rows = []
for runtime, devices in json.load(sys.stdin)["devices"].items():
    version = re.search(r"\.iOS-(\d+)-(\d+)", runtime)
    if not version or int(version[1]) < 26:
        continue
    for d in devices:
        if d["name"].startswith("iPhone") and d.get("isAvailable", True):
            rows.append((d["state"] == "Booted", int(version[1]), int(version[2]), d["name"], d["udid"]))
if not rows:
    sys.exit("Install an iOS 26 or later iPhone simulator in Xcode or specify HOMER_UI_DEVICE.")
print(max(rows)[-1])
')"
    fi
    if [[ ! "$simulator" =~ ^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$ ]]; then
      echo "HOMER_UI_DEVICE must be a simulator UDID." >&2
      exit 2
    fi
    destination="platform=iOS Simulator,id=$simulator"
    ;;
  *)
    echo "Usage: pnpm ios:rehearse [test|build-for-testing|move-list|move|pair-list|pair]" >&2
    exit 2
    ;;
esac

if [[ ! -e ios/Config/Secrets.xcconfig ]]; then
  cp -n ios/Config/Secrets.example.xcconfig ios/Config/Secrets.xcconfig
fi
xcodegen generate --spec ios/project.yml

if [[ "$mode" == move ]]; then
  mkdir -p "$derived"
  result="$(mktemp -d "$derived/move.XXXXXXXX")/Homer.xcresult"
  args+=(-jobs 1 -resultBundlePath "$result")
  printf 'Homer move rehearsal results will be in %s\n' "$result"
fi
args+=(-parallel-testing-enabled NO -maximum-parallel-testing-workers 1)
status=0
xcodebuild "$action" -project ios/Homer.xcodeproj -scheme HomerRehearsal \
  -configuration Debug -derivedDataPath "$derived" -destination "$destination" \
  "${args[@]}" HOMER_CLOUDKIT_FLAG= DEVELOPMENT_TEAM= CODE_SIGN_IDENTITY=- || status=$?

if [[ "$mode" == move ]]; then
  python3 -B scripts/ios_move.py check "$result" || exit 1
fi
exit "$status"
