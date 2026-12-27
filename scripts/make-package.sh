#!/usr/bin/env bash
# Build an Arch/CachyOS package from one committed revision. No installing,
# dependency changes or signing; publish the finished file to dist/ only.
set -euo pipefail
root=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
if (( $# )); then
    printf 'Usage: bash scripts/make-package.sh (no makepkg options; build only)\n' >&2
    exit 2
fi
command -v makepkg >/dev/null || { printf 'makepkg is needed; on other systems use: cmake --install (see README.md)\n' >&2; exit 1; }
revision=$(git -C "$root" rev-parse --verify HEAD)
if [[ -n $(git -C "$root" status --porcelain) ]]; then
    printf 'Note: uncommitted changes are not part of the package.\n' >&2
fi
work=$(mktemp -d "${TMPDIR:-/tmp}/prizma-package.XXXXXX")
pending=
cleanup() {
    if [[ -n "$pending" ]]; then rm -f -- "$pending"; fi
    rm -rf -- "$work"
}
trap cleanup EXIT
version=0.1.r$(git -C "$root" rev-list --count "$revision").g$(git -C "$root" rev-parse --short "$revision")
git -C "$root" archive --format=tar.gz --prefix=prizma/ -o "$work/prizma.tar.gz" "$revision"
read -r checksum _ < <(sha256sum "$work/prizma.tar.gz")
# Use the *same commit* for the recipe, even when the worktree is dirty.
git -C "$root" show "${revision}:packaging/arch/PKGBUILD" |
    sed -e "s/^pkgver=.*/pkgver=$version/" -e "s/^sha256sums=.*/sha256sums=('$checksum')/" > "$work/PKGBUILD"
mkdir -- "$work/output"
cd "$work"
PKGDEST="$work/output" SRCDEST="$work" BUILDDIR="$work" PACKAGER="Prizma" makepkg --nodeps --nocheck --nosign
# Refuse ambiguous, empty or linked package outputs. No previously generated
# archive in dist/ can satisfy this check.
shopt -s nullglob
packages=("$work/output/prizma-$version"-*.pkg.tar.zst)
if (( ${#packages[@]} != 1 )) || [[ ! -f "${packages[0]:-}" || -L "${packages[0]:-}" || ! -s "${packages[0]:-}" ]]; then
    printf 'Expected exactly one nonempty Prizma archive from this build.\n' >&2
    exit 1
fi
dist="$root/dist"
if [[ -L "$dist" || ( -e "$dist" && ! -d "$dist" ) ]]; then
    printf 'dist must be a real directory.\n' >&2
    exit 1
fi
mkdir -p -- "$dist"
destination="$dist/${packages[0]##*/}"
# Copy to a private same-directory temporary file, then link atomically.
# Hard-link creation fails if the destination already exists, rather than
# truncating a previous build or following a destination symlink.
pending=$(mktemp "$dist/.prizma-package.XXXXXX")
cp -- "${packages[0]}" "$pending"
chmod 0644 "$pending"
if ! ln -T -- "$pending" "$destination"; then
    printf 'Archive already exists or cannot be created; no replacement made: %s\n' "$destination" >&2
    exit 1
fi
printf '\nPackage: %s\n' "$destination"
printf 'Install it separately with: sudo pacman -U <file>\n'
