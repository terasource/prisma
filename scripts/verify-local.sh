#!/usr/bin/env bash
# Reproducible local validation. Stages install files only under a temporary
# prefix. Does not use signed-in apps or touch the running KDE session.
set -euo pipefail
root=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
if [[ ${1:-} == --source-only && $# == 1 ]]; then
    exec python3 -B "$root/tests/source_integrity_test.py"
fi
if (( $# > 1 )) || [[ ${1:-} == --source-only ]]; then
    printf 'Usage: bash scripts/verify-local.sh [build-directory | --source-only]\n' >&2
    exit 2
fi
# live-sources exercises a real finder, not the lifecycle test's mock command.
# It is optional for desktop use but a required dependency of full validation.
if ! command -v fd >/dev/null 2>&1 && ! command -v fdfind >/dev/null 2>&1; then
    printf '%s\n' 'File-search validation requires fd (fd-find / fdfind) on PATH.' >&2
    exit 2
fi
state=$(mktemp -d "${TMPDIR:-/tmp}/prizma-verify.XXXXXX")
build=${1:-"$state/build"}
mkdir -p -- "$build"
build=$(cd -- "$build" && pwd)
printf 'Isolated test outputs: %s\n' "$state"

python3 -B "$root/tests/source_integrity_test.py"

# Build with the caller's toolchain. Exercises use an empty profile and fresh buses.
cmake -S "$root" -B "$build" -G Ninja -DBUILD_TESTING=ON -DPRIZMA_STASH_PDF=OFF
cmake --build "$build" --parallel "${CMAKE_BUILD_PARALLEL_LEVEL:-6}"
source "$root/scripts/isolated-profile.sh"
prizma_use_isolated_profile "$state"
cd "$root"
PRIZMA_VERIFY_EXPECT_PDF=0 dbus-run-session -- ctest --test-dir "$build" --no-tests=error --output-on-failure
node --test tests/*.test.js
python3 tests/release_safety_test.py
python3 tests/kwin_fixture_cleanup_test.py
python3 tests/performance_report_test.py
mkdir -p "$state/panels"
PRIZMA_REQUIRE_NAMED_SCREENS=0 PRIZMA_UI_CAPTURES="$state/panels" dbus-run-session -- python3 tests/panel_ui.py
# The ordinary fixture uses one default screen and skips the named-screen test.
# Exercise it separately, requiring both synthetic outputs rather than a skip.
QT_QPA_PLATFORM="offscreen:configfile=$root/tests/fixtures/dock-output-screens.json" \
    PRIZMA_REQUIRE_NAMED_SCREENS=1 dbus-run-session -- python3 tests/panel_ui.py \
    PanelTest.test_dock_output_appearance_isolated_named_screens
PRIZMA_UI_CAPTURES="$state/panels" dbus-run-session -- python3 tests/desktop_today_pane_test.py
dbus-run-session -- python3 tests/wallpaper_weather_qml.py
dbus-run-session -- python3 tests/wallpaper_ambient_qml.py
dbus-run-session -- python3 tests/appearance_spacing_test.py
dbus-run-session -- python3 tests/project_shelf_search_test.py
dbus-run-session -- python3 tests/token_project_search_test.py
python3 tests/live_browser_bridge.py
python3 tests/prompt_hook_test.py
python3 tests/build_status_projects_test.py

for pane in appearance dock profiles overview tools studio windows tokens; do
    dbus-run-session -- "$build/prizma-preview" --snapshot "$state/$pane.png" --snapshot-mode "$pane" >"$state/$pane.log" 2>&1 || {
        cat "$state/$pane.log" >&2
        exit 1
    }
    test -s "$state/$pane.png"
done

dbus-run-session -- "$build/prizma-preview" --safe-mode --perf-log --snapshot "$state/safe.png" --snapshot-mode appearance >"$state/safe.log" 2>&1
test -s "$state/safe.png"
grep -F 'Prizma perf |' "$state/safe.log"


cmake --install "$build" --prefix "$state/stage"
python3 scripts/release_manifest.py linux "$state/stage" --manifest "$state/release-manifest.json"
# Validate the exact staged helper and shebang without opening a socket.
"$state/stage/bin/prizma-local-mcp" --check-runtime

if [[ ${PRIZMA_VERIFY_KWIN:-0} == 1 ]]; then
    export PRIZMA_SMOKE_REQUIRE_DEPS=1
    python3 tests/kwin_dock_smoke.py "$build/prizma-preview"
    PYTHONDONTWRITEBYTECODE=1 python3 tests/kwin_dock_output_profile_smoke.py "$build/prizma-preview"
    PYTHONDONTWRITEBYTECODE=1 python3 tests/kwin_fullscreen_smoke.py "$build/prizma-preview"
    PYTHONDONTWRITEBYTECODE=1 python3 tests/kwin_autohide_smoke.py "$build/prizma-preview" "$build/session-route-probe"
    PYTHONDONTWRITEBYTECODE=1 python3 tests/kwin_rules_smoke.py "$build/prizma-preview"
    PYTHONDONTWRITEBYTECODE=1 python3 tests/kwin_panel_output_smoke.py "$build/prizma-preview"
    PYTHONDONTWRITEBYTECODE=1 python3 tests/kwin_session_route_smoke.py "$build/session-route-probe"
    PYTHONDONTWRITEBYTECODE=1 python3 tests/kwin_dock_click_smoke.py "$build/prizma-preview" "$build/session-route-probe"
    PYTHONDONTWRITEBYTECODE=1 python3 tests/kwin_switcher_smoke.py "$build/session-route-probe"
    PYTHONDONTWRITEBYTECODE=1 python3 tests/kwin_notch_smoke.py "$build/prizma-preview" "$build/session-route-probe"
    PYTHONDONTWRITEBYTECODE=1 python3 tests/kwin_media_hover_smoke.py "$build/prizma-preview" "$build/session-route-probe"
    PYTHONDONTWRITEBYTECODE=1 python3 tests/kwin_activity_hover_smoke.py "$build/prizma-preview" "$build/session-route-probe"
    PYTHONDONTWRITEBYTECODE=1 python3 tests/kwin_start_search_smoke.py "$build/prizma-preview" "$build/session-route-probe"
    PYTHONDONTWRITEBYTECODE=1 python3 tests/kwin_reference_layout_smoke.py "$build/prizma-preview" "$build/session-route-probe"
    PYTHONDONTWRITEBYTECODE=1 python3 tests/kwin_reference_start_smoke.py "$build/prizma-preview" "$build/session-route-probe"
    python3 tests/kwin_recovery_smoke.py "$build/prizma-preview"
    python3 tests/kwin_layout_smoke.py "$build/kwin-layout-probe"
fi

if [[ ${PRIZMA_VERIFY_PERF:-0} == 1 ]]; then
    python3 scripts/compare-panel-performance.py "$build/prizma-preview" | tee "$state/performance.json"
fi

if [[ ${PRIZMA_VERIFY_WAYLAND_PERF:-0} == 1 ]]; then
    python3 scripts/compare-panel-performance.py "$build/prizma-preview" --backend wayland | tee "$state/performance-wayland.json"
fi
