#!/usr/bin/env bash
# Produce an isolated PNG from a separately built binary. No install or live panel.
set -euo pipefail
root=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
usage() {
    printf 'Usage: bash scripts/preview-local.sh /path/to/prizma-preview [pane|safe]\n' >&2
    exit 2
}
(( $# >= 1 && $# <= 2 )) || usage
[[ -f "$1" && -x "$1" ]] || usage
binary=$(realpath -- "$1")
modes=()
case "${2:-overview}" in
    safe) pane=appearance; modes+=(--safe-mode) ;;
    dock|activity|island|sessions|widgets|overview|studio|chat|tools|wallpapers|search|windows|controls|calendar|appearance|profiles|metrics|tokens)
        pane=${2:-overview} ;;
    *) usage ;;
esac
state=$(mktemp -d "${TMPDIR:-/tmp}/prizma-preview.XXXXXX")
source "$root/scripts/isolated-profile.sh"
prizma_use_isolated_profile "$state"
cd "$state"
dbus-run-session -- "$binary" "${modes[@]}" --snapshot "$state/preview.png" --snapshot-mode "$pane" >"$state/preview.log" 2>&1 || {
    cat "$state/preview.log" >&2
    exit 1
}
test -s "$state/preview.png"
printf '%s\n' "$state/preview.png"
