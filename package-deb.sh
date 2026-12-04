#!/bin/bash
# Builds an installable .deb of a committed version of Dudes Dock.
#
#   ./package-deb.sh [git-ref]     default: HEAD, result in ./dist
#
# Works on a clean export in a temporary (space-free) folder, so uncommitted
# changes are not included.
set -euo pipefail

cd "$(dirname "$0")"
SRC="$PWD"
REF="${1:-HEAD}"
ARCH="$(dpkg --print-architecture)"
MULTIARCH="$(dpkg-architecture -qDEB_HOST_MULTIARCH)"

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
mkdir -p "$WORK/src" "$WORK/root/DEBIAN" "$WORK/shlibs/debian" "$SRC/dist"
git archive "$REF" | tar -x -C "$WORK/src"

cd "$WORK/src"
NOCONFIGURE=1 ./autogen.sh
./configure --prefix=/usr --libdir="/usr/lib/$MULTIARCH"
make -j"$(nproc)"
make install DESTDIR="$WORK/root"
VERSION="$(sed -n 's/^PACKAGE_VERSION = //p' Makefile)"

cd "$WORK/root"
LIB="usr/lib/$MULTIARCH"
# Runtime package only: no headers, vapi, pkg-config and libtool files
rm -rf usr/include usr/share/vala "$LIB/pkgconfig" "$LIB/libdudesdock.so"
find . -name '*.la' -delete
rm -f usr/share/glib-2.0/schemas/gschemas.compiled usr/share/icons/hicolor/icon-theme.cache
find usr -type f \( -name '*.so*' -o -path 'usr/bin/*' \) -exec strip --strip-unneeded {} +
install -Dm644 "$WORK/src/COPYRIGHT" usr/share/doc/dudes-dock/copyright
install -m644 "$WORK/src/AUTHORS" "$WORK/src/README.md" "$WORK/src/CHANGELOG.md" usr/share/doc/dudes-dock/
printf '\nLicense: GPL-3+, some files LGPL-2.1+\nOn Debian systems see /usr/share/common-licenses/GPL-3 and LGPL-2.1\n' >> usr/share/doc/dudes-dock/copyright

cd "$WORK/shlibs"
printf 'Source: dudes-dock\n\nPackage: dudes-dock\nArchitecture: any\n' > debian/control
DEPS="$(dpkg-shlibdeps -O --ignore-missing-info -l"$WORK/root/$LIB" \
	"$WORK/root/usr/bin/dudes-dock" "$WORK/root/$LIB"/libdudesdock.so.*.*.* \
	"$WORK/root/$LIB"/dudes-dock/docklets/*.so | sed -n 's/^shlibs:Depends=//p')"

cd "$WORK/root"
cat > DEBIAN/control <<CONTROL
Package: dudes-dock
Version: $VERSION
Architecture: $ARCH
Maintainer: Dudemeister <https://github.com/dudewayne/dudes-dock>
Installed-Size: $(du -sk usr | cut -f1)
Depends: $DEPS, bamfdaemon, dconf-gsettings-backend | gsettings-backend
Replaces: dudes-plank
Breaks: dudes-plank
Section: x11
Priority: optional
Homepage: https://github.com/dudewayne/dudes-dock
Description: Dock for the Linux desktop
 Dudes Dock is a simple dock with docklets and themes. It is a fork of Plank
 by Robert Dyer, Rico Tzschichholz and others and can be installed next to it.
 It replaces Dudes Plank, its old name, and takes over its settings.
CONTROL
echo "activate-noawait ldconfig" > DEBIAN/triggers
find usr -type f -printf '%P\0' | sed -z 's|^|usr/|' | sort -z | xargs -0 md5sum > DEBIAN/md5sums
chmod -R u=rwX,go=rX .
dpkg-deb --root-owner-group --build . "$SRC/dist/dudes-dock_${VERSION}_${ARCH}.deb"
