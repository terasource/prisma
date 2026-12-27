#!/usr/bin/env bash
set -euo pipefail
if (( $# )); then
    echo "This synthetic-only fixture takes no arguments." >&2
    exit 2
fi
here="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
tmp="$(mktemp -d)"
trap 'rm -rf -- "$tmp"' EXIT
pkg-config --exists libsodium
echo "libsodium pkg-config $(pkg-config --modversion libsodium)"
read -ra sodium_flags <<< "$(pkg-config --cflags --libs libsodium)"
nice -n 19 "${CXX:-c++}" -std=c++17 -Wall -Wextra -Werror -pedantic -O2 \
    "$here/fixture.cpp" "${sodium_flags[@]}" -o "$tmp/fixture"
nice -n 19 "$tmp/fixture"
