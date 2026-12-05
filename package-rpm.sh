#!/bin/bash
# Builds an installable .rpm of a committed version of Dudes Dock, on Fedora or a relative.
#
#   ./package-rpm.sh [git-ref] [rpmbuild options]     default: HEAD, result in ./dist
#
# Takes the spec file from this checkout, so older releases can be packaged too.
# The build dependencies come with: sudo dnf builddep packaging/rpm/dudes-dock.spec
set -euo pipefail

cd "$(dirname "$0")"
SRC="$PWD"
REF="${1:-HEAD}"
shift || true
VERSION="$(git show "$REF:configure.ac" | sed -n 's/^m4_define(\[dudes_dock_m[a-z]*_version\], \[\([0-9]*\)\])$/\1/p' | paste -sd.)"

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
mkdir -p "$WORK/SOURCES" "$WORK/SPECS" "$SRC/dist"
git archive --format=tar.gz --prefix="dudes-dock-$VERSION/" -o "$WORK/SOURCES/dudes-dock-$VERSION.tar.gz" "$REF"
sed "s/^Version:.*/Version:        $VERSION/" packaging/rpm/dudes-dock.spec > "$WORK/SPECS/dudes-dock.spec"

rpmbuild -ba --define "_topdir $WORK" "$@" "$WORK/SPECS/dudes-dock.spec"
cp "$WORK"/RPMS/*/dudes-dock-"$VERSION"-*.rpm "$WORK"/SRPMS/dudes-dock-"$VERSION"-*.src.rpm "$SRC/dist/"
ls "$SRC"/dist/dudes-dock-"$VERSION"-*.rpm
