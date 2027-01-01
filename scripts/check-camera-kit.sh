#!/bin/bash
# Run portable trials with the same three Swift modules from the checked
# project. Apple frameworks only. No launch, Xcode signing or device.
set -euo pipefail

if [[ "$#" -lt 1 || "$#" -gt 2 || ! -d "$1" || ( "$#" -eq 2 && "${2:-}" != "--apple" ) ]]; then
    echo 'Expected the extracted Homer Camera Check directory and optionally --apple.' >&2
    exit 2
fi
unset CDPATH
here="$(cd -P -- "$(dirname "$0")" && pwd -P)"
"${PRINT_PYTHON:-python3}" -B "$here/pilot/camera_kit.py" --check="$1"
project="$(cd -P -- "$1" && pwd -P)"
scratch="$(mktemp -d "${TMPDIR:-/tmp}/homer-trials.XXXXXXXX")"
trap '[[ -d "$scratch" && ! -L "$scratch" && "$scratch" == */homer-trials.???????? ]] && rm -rf -- "$scratch"' EXIT
flags=(-j 1 -whole-module-optimization -num-threads 1 -parse-as-library -swift-version 6
       -Onone -enable-testing -I "$scratch")
# Some development hosts require an explicit local compiler option for
# Apple's Observation macro. The exported project never changes these flags.
if [[ "${HOMER_LOCAL_SWIFT_MACROS:-}" == 1 ]]; then
    flags+=(-Xfrontend -disable-sandbox)
fi
for module in HomerContracts HomerDomain HomerData; do
    src=()
    while IFS= read -r -d '' path; do
        src+=("$path")
    done < <(find "$project/Modules/$module" -name '*.swift' -type f -print0)
    echo "Checking $module (${#src[@]} source files)"
    xcrun swiftc "${flags[@]}" -module-name "$module" -emit-module \
        -emit-module-path "$scratch/$module.swiftmodule" -emit-library -static \
        -o "$scratch/lib$module.a" "${src[@]}"
done
xcrun swiftc "${flags[@]}" -L "$scratch" -lHomerData -lHomerDomain -lHomerContracts \
    "$here/check-camera-modules.swift" "$here/check-camera-print.swift" -o "$scratch/Trials"
shift
"$scratch/Trials" "$project/Homer - practice scans.pdf" "$@"
