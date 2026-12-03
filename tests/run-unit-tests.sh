#!/bin/sh
# Builds and runs the unit tests with their own D-Bus session and an empty home
# folder, since files of a previous run would make some of them fail.
# Needs a display, without one use: xvfb-run -a tests/run-unit-tests.sh
set -e

# No spaces in the path, see build.sh
TOP="$(cd "$(dirname "$0")/.." && pwd)"
LINK="${XDG_CACHE_HOME:-$HOME/.cache}/dudes-dock-src"
[ "$(readlink -f "$LINK")" = "$TOP" ] && TOP="$LINK"
cd "$TOP"

make -C tests tests

TEST_HOME="$(mktemp -d)"
trap 'rm -rf "$TEST_HOME"' EXIT
mkdir -m 700 "$TEST_HOME/run"

env -u XDG_CONFIG_HOME -u XDG_DATA_HOME -u XDG_CACHE_HOME HOME="$TEST_HOME" XDG_RUNTIME_DIR="$TEST_HOME/run" \
	XAUTHORITY="${XAUTHORITY:-$HOME/.Xauthority}" GSETTINGS_BACKEND=memory GIO_USE_VFS=local NO_AT_BRIDGE=1 \
	GSETTINGS_SCHEMA_DIR="$TOP/data" DUDES_DOCK_DOCKLET_DIRS="$TOP/docklets" \
	dbus-run-session -- tests/tests
