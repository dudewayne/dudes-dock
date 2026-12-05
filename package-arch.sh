#!/bin/bash
# Builds an installable Arch Linux package of a committed version of Dudes Dock.
#
#   ./package-arch.sh [git-ref] [makepkg options]     default: HEAD, result in ./dist
#
# Takes the PKGBUILD from this checkout, so older releases can be packaged too.
# Run it as a normal user; --syncdeps installs the build dependencies with pacman.
set -euo pipefail

cd "$(dirname "$0")"
SRC="$PWD"
REF="${1:-HEAD}"
shift || true
VERSION="$(git show "$REF:configure.ac" | sed -n 's/^m4_define(\[dudes_dock_m[a-z]*_version\], \[\([0-9]*\)\])$/\1/p' | paste -sd.)"

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
mkdir -p "$SRC/dist"
# makepkg takes a source file that is already there instead of downloading it
git archive --format=tar.gz --prefix="dudes-dock-$VERSION/" -o "$WORK/dudes-dock-$VERSION.tar.gz" "$REF"
sed -e "s/^pkgver=.*/pkgver=$VERSION/" -e "s/^pkgrel=.*/pkgrel=1/" packaging/arch/PKGBUILD > "$WORK/PKGBUILD"

cd "$WORK"
PKGDEST="$SRC/dist" makepkg --force --skipchecksums "$@"
ls "$SRC"/dist/dudes-dock-"$VERSION"-*.pkg.tar.*
