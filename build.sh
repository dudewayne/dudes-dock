#!/bin/sh
# Build helper for Dudes Dock.
#
# The path of the checkout must not contain spaces: libtool cannot cope with them.
#
#   ./build.sh            configure (first time) and build
#   ./build.sh run        run the freshly built dock without installing
#   ./build.sh install    install to /usr/local (uses sudo)
set -e

SRC="$(cd "$(dirname "$0")" && pwd)"
case "$SRC" in
	*" "*)
		echo "The path '$SRC' contains a space, libtool cannot build there. Move or rename the folder." >&2
		exit 1
		;;
esac
cd "$SRC"

if [ ! -f Makefile ]; then
	NOCONFIGURE=1 ./autogen.sh
	./configure --prefix=/usr/local
fi

make -j"$(nproc)"

case "$1" in
	run)
		shift
		GSETTINGS_SCHEMA_DIR="$SRC/data" DUDES_DOCK_DOCKLET_DIRS="$SRC/docklets" \
			exec "$SRC/src/dudes-dock" "$@"
		;;
	install)
		sudo make install
		sudo gtk-update-icon-cache -q -t /usr/local/share/icons/hicolor || true
		sudo update-desktop-database -q /usr/local/share/applications || true
		sudo glib-compile-schemas /usr/local/share/glib-2.0/schemas
		sudo ldconfig
		;;
esac
