#!/usr/bin/env bash
# Optional focused verification; never installs modules, starts a panel, or
# opens a user document. Each mode builds only the existing stash test target.
set -euo pipefail
root=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
if (( $# > 1 )) || [[ "${1:-both}" != both && "${1:-both}" != ON && "${1:-both}" != OFF ]]; then
    printf 'Usage: bash scripts/verify-stash-pdf.sh [both | ON | OFF]\n' >&2
    exit 2
fi
mode=${1:-both}
state=$(mktemp -d "${TMPDIR:-/tmp}/prizma-verify-pdf.XXXXXX")
printf 'Isolated PDF test outputs: %s\n' "$state"
source "$root/scripts/isolated-profile.sh"
prizma_use_isolated_profile "$state"
for enabled in OFF ON; do
    if [[ "$mode" != both && "$mode" != "$enabled" ]]; then continue; fi
    build="$state/build-$enabled"
    expected=0
    require=()
    if [[ "$enabled" == ON ]]; then
        expected=1
        require+=(-DCMAKE_REQUIRE_FIND_PACKAGE_Qt6Pdf=ON)
    fi
    # Keep the ordinary app fallback unchanged. Only this verification
    # explicitly requires the optional module when exercising the ON path.
    cmake -S "$root" -B "$build" -G Ninja -DBUILD_TESTING=ON \
        -DPRIZMA_STASH_PDF="$enabled" "${require[@]}"
    cmake --build "$build" --target notch-privacy-shelf-test --parallel "${CMAKE_BUILD_PARALLEL_LEVEL:-2}"
    PRIZMA_VERIFY_EXPECT_PDF="$expected" dbus-run-session -- ctest --test-dir "$build" \
        --no-tests=error --output-on-failure -R '^notch-privacy-shelf$'
done
