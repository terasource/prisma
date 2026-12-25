#!/usr/bin/env bash
# Builds an installable Arch/CachyOS package from the last commit. Changes nothing on this computer except dist/.
set -euo pipefail
root=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
command -v makepkg >/dev/null || { printf 'makepkg is needed; on other systems use: cmake --install (see README.md)\n' >&2; exit 1; }
if [[ -n $(git -C "$root" status --porcelain) ]]; then
    printf 'Note: uncommitted changes are not part of the package.\n' >&2
fi
work=$(mktemp -d "${TMPDIR:-/tmp}/prizma-package.XXXXXX")
trap 'rm -rf -- "$work"' EXIT
version=0.1.r$(git -C "$root" rev-list --count HEAD).g$(git -C "$root" rev-parse --short HEAD)
git -C "$root" archive --format=tar.gz --prefix=prizma/ -o "$work/prizma.tar.gz" HEAD
sed "s/^pkgver=.*/pkgver=$version/" "$root/packaging/arch/PKGBUILD" > "$work/PKGBUILD"
mkdir -p "$root/dist"
cd "$work"
PKGDEST="$root/dist" SRCDEST="$work" BUILDDIR="$work" PACKAGER="Prizma" makepkg --force --nodeps --nocheck "$@"
printf '\nPackage: '
ls "$root/dist/prizma-$version"-*.pkg.tar.zst
printf 'Install it with: sudo pacman -U <file>\n'
