#!/bin/sh
# Build helper for Dudes Dock.
#
# libtool cannot cope with spaces in absolute build paths, and this checkout
# lives in a folder with a space, like "Dudes Dock". This script builds through a space-free symlink.
#
#   ./build.sh            configure (first time) and build
#   ./build.sh run        run the freshly built dock without installing
#   ./build.sh install    install to /usr/local (uses sudo)
set -e

SRC="$(cd "$(dirname "$0")" && pwd)"
LINK="${XDG_CACHE_HOME:-$HOME/.cache}/dudes-dock-src"
mkdir -p "$(dirname "$LINK")"
ln -sfn "$SRC" "$LINK"
cd "$LINK"

if [ ! -f Makefile ]; then
	NOCONFIGURE=1 ./autogen.sh
	./configure --prefix=/usr/local --disable-apport
fi

make -j"$(nproc)"

case "$1" in
	run)
		shift
		GSETTINGS_SCHEMA_DIR="$LINK/data" PLANK_DOCKLET_DIRS="$LINK/docklets" \
			exec "$LINK/src/dudes-dock" "$@"
		;;
	install)
		sudo make install
		sudo gtk-update-icon-cache -q -t /usr/local/share/icons/hicolor || true
		sudo update-desktop-database -q /usr/local/share/applications || true
		sudo glib-compile-schemas /usr/local/share/glib-2.0/schemas
		sudo ldconfig
		;;
esac
