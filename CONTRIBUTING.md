# Contributing to Dudes Dock

Report problems and ideas at <https://github.com/dudewayne/dudes-dock/issues>.

## Build

On Linux Mint 22 or Ubuntu 24.04, install the build dependencies:

```bash
sudo apt install autoconf automake autopoint build-essential gettext libtool libxml2-utils valac libbamf3-dev libdbusmenu-glib-dev libdbusmenu-gtk3-dev libgee-0.8-dev libgnome-menu-3-dev libjson-glib-dev libgtk-3-dev libgtk-layer-shell-dev libwayland-dev libpipewire-0.3-dev libwnck-3-dev libxfixes-dev libxi-dev libpulse-dev
```

The path of the checkout must not contain spaces; libtool breaks on them.

| Command | Does |
| --- | --- |
| `./build.sh` | builds in place |
| `./build.sh run` | builds and runs it without installing |
| `./build.sh install` | installs to `/usr/local` |
| `./package-deb.sh v1.4.0` | builds an installable `.deb` of a tagged version in `dist/` |
| `./package-rpm.sh v1.4.0` | the same as `.rpm`, on Fedora, from `packaging/rpm/dudes-dock.spec` |
| `./package-arch.sh v1.4.0` | the same as Arch Linux package, on Arch, from `packaging/arch/PKGBUILD` |

A plain autotools build works too:

```bash
./autogen.sh --prefix=/usr
make -j"$(nproc)"
./src/dudes-dock
```

## Tests

| Command | Does |
| --- | --- |
| `tests/run-unit-tests.sh` | the unit tests |
| `tests/display/run-tests.py` | runs the built dock in nested X servers and checks display changes, monitors, the start at login, window previews, themes, the preferences window and the docklets (with a fake media player, a fake session manager, screensaver, logind and notification server, fake network counters and sensors, and a sound server of their own); `-k TEXT` runs only the matching scenarios |

The display tests need `xserver-xephyr`, `python3-xlib` and `python3-gi`; the
monitor scenarios also need `xserver-xorg-video-dummy` and are skipped without
it. The Volume scenario needs `pipewire`, `pipewire-pulse`, `wireplumber` and
`pulseaudio-utils`; it starts its own sound server without sound cards. GitHub
runs both on every push, see
[.github/workflows/checks.yml](.github/workflows/checks.yml), and also builds
the `.deb` and starts the dock from it.

## Debugging

To get a stack trace from a local build:

```bash
libtool --mode=execute gdb --args src/dudes-dock -d
```

## Code layout

| Folder | Holds |
| --- | --- |
| `lib/` | the dock itself (namespace `DudesDock`, library `libdudesdock`) |
| `src/` | the `dudes-dock` program |
| `docklets/` | Applications, Battery, Clippy, Clock, CPU Monitor, Desktop, Drives, Keep Awake, Media Player, Network, Power, Temperature, Timer, Trash, Volume, Workspaces |
| `data/` | settings schema, themes, icons, the preferences window |
| `tests/` | unit tests and display tests |

Up to version 1.2 the code used the namespaces `Plank` and `Docky` of the
original project. Item files and themes written with those names are still read
and are saved with the new names (see `Preferences.find_group`).

## Coding style

The code follows the K&R "One True Brace Style" (1TBS), with a space before
every opening parenthesis. Indent with tabs only, 4 spaces wide.

```vala
int test_check ()
{
	if (x < 0) {
		message ("Negative");
		negative (x);
	} else {
		message ("Non-negative");
		nonnegative (x);
	}
	
	return 0;
}
```

The best example is the existing code.

## Commits and changes

- Keep fixes for different bugs in different commits and pull requests, so one
  can be reverted without the others.
- Write commit messages as a short summary of what changed and why.
- Add every change users will notice to the *Unreleased* section of
  [CHANGELOG.md](CHANGELOG.md), under *Added*, *Changed*, *Fixed* or *Removed*.

## Releasing

1. Move the *Unreleased* entries in [CHANGELOG.md](CHANGELOG.md) to a new
   version heading with the date, and add the version's link at the bottom.
2. Set the version in `configure.ac`, add the release to
   `data/dudes-dock.appdata.xml.in` and update `docs/dudes-dock.1`. Set it in
   `packaging/rpm/dudes-dock.spec` (with a `%changelog` entry) and
   `packaging/arch/PKGBUILD` too; the package scripts take the version from
   `configure.ac` anyway.
3. Commit, tag `vX.Y.Z`, run `./package-deb.sh vX.Y.Z` and try the `.deb`.
4. Push the commit and the tag, and create the GitHub release with the `.deb`.
   Publishing it starts the *Packages* workflow, which builds the `.rpm` in a
   Fedora container and the Arch package in an Arch container, installs both
   and attaches them to the release. For an older tag, run the workflow by hand
   with that tag.
