# Dudes Dock

A dock for the Linux desktop. It keeps your favourite applications at hand,
shows which ones are running, and lets you switch between their windows from
previews. Docklets add small helpers such as a clock, volume control, timer or
network monitor, and the preferences and the theme editor let you make the dock
look and behave the way you like.

It started out as a fork of Plank and has grown a bit since then, while trying
to stay easy to use.

![Dudes Dock at the bottom of a desktop with a mountain landscape](docs/screenshots/desktop.jpg)

## Features

![The docklets up close, with the Media Player's tooltip](docs/screenshots/docklets.png)

From the left: the Applications menu, three launchers, then the docklets Media
Player, Volume, Clock, Timer (5 minutes left), CPU Monitor, CPU Temperature,
Network Monitor, Battery, Removable Drives, Clippy, Keep Awake (on),
Workspaces, Desktop, Power and Trash.

- **Launchers and running apps:** pin applications, see which ones are running,
  drag items to reorder them.
- **Window previews:** hover an application to see its open windows, click one
  to switch to it.
- **Docklets:** Applications menu, Battery, Clipboard history (Clippy), Clock,
  CPU Monitor, CPU Temperature, Desktop, Keep Awake, Media Player, Network
  Monitor, Power, Removable Drives, Timer, Trash, Volume and Workspaces, with
  icons that show their live state.
- **Media Player:** shows the album art of what is playing (Spotify, Firefox,
  Rhythmbox, VLC and most other players); click to play or pause, scroll to
  skip tracks.
- **Volume:** scroll over it to change the volume, click to mute, right-click
  to switch between speakers and headphones. Works with PipeWire and
  PulseAudio.
- **Removable Drives:** shows your USB sticks, memory cards and discs; click to
  open one, right-click to eject it.
- **Keep Awake:** click it before a video or a presentation, and the screen
  won't dim or lock and the computer won't go to sleep until you click again.
  Right-click to keep it awake for 30 minutes, 1 or 2 hours.
- **Network Monitor:** a live graph of your download and upload speed over the
  last 30 seconds; hover it for the speeds, click for the network settings.
- **Timer:** click to start a countdown, click again to pause it; right-click
  to choose 1 minute to 1 hour, scroll to add or take away a minute. When the
  time is up the icon calls for attention and a notification tells you.
- **Workspaces:** your workspaces as a small grid with the current one lit;
  click for the next one, scroll to go back and forth, right-click to pick one.
- **Power:** click it to lock the screen, log out, suspend, restart or shut
  down, with your desktop's own confirmation.
- **CPU Temperature:** the processor's temperature as a gauge from green to
  red; hover it for the temperature and the fan speed.
- **Themes:** Dudes Style (the default), Matte and Transparent, with
  previews in the preferences. A theme editor makes your own: change colours,
  spacing, effects and animations and watch the dock follow as you edit.
- **Fits your desktop:** tooltips and previews follow light and dark mode, and
  the dock stays in place when the resolution, scale or monitors change.
- **Per-monitor sizes:** optionally remember the icon size and zoom for each
  monitor.
- **Hiding:** stay visible, hide when windows overlap the dock (any, active,
  maximized or the current app's windows), or hide unless the pointer is over it.
- **Start at login**, set from the preferences.

## Install

Dudes Dock is made and tested on Linux Mint 22 (Cinnamon) and should work on
Ubuntu 24.04 and other X11 desktops based on it.

On a Wayland session it depends on the compositor:

- **Natively** on compositors with the layer-shell protocol: wlroots-based ones
  (sway, labwc, Wayfire, Hyprland, niri), KDE Plasma and COSMIC. The dock is
  placed on any edge and monitor and reserves its space, with launchers,
  docklets, menus and tooltips. What else works depends on what the compositor
  tells the dock:
  - **wlroots-based compositors** (sway, labwc, Wayfire, Hyprland, niri): the
    dock shows running apps with their indicators, focuses and minimizes them
    on click, cycles their windows on scroll and lists them in the menu, and
    the Desktop docklet minimizes all windows and brings them back. Minimizing
    needs a compositor that minimizes windows, which sway doesn't. The hide
    modes that react to windows only know whether the active window is
    maximized or fullscreen, not where windows are. On sway the Workspaces
    docklet shows sway's workspaces.
  - **KDE Plasma:** all of that with KWin's own icons, and also window
    previews, hide modes that know where windows are, as on X11, and the
    Workspaces docklet with the virtual desktops in Plasma's rows. KWin allows
    the window list and the previews only to the program its installed
    `.desktop` file names, `/usr/bin/dudes-dock`, not to a build run from the
    source folder. The previews need PipeWire, which Plasma uses anyway.
  - **COSMIC:** no running apps, and the hide modes that react to windows keep
    the dock shown.
- **Through XWayland** on compositors without layer-shell, e.g. *Cinnamon on
  Wayland* and GNOME. The dock is placed and reserves its space as on X11, but
  it only sees X11 applications: apps that run natively on Wayland, which are
  most apps there, get no running indicator, window list or previews, and don't
  make the dock hide. Launchers work for all apps. `DUDES_DOCK_BACKEND=x11`
  chooses this way on the other compositors too.

On Wayland the pressure to reveal a hidden dock is off; pointing at the screen
edge still reveals it.

Download the package for your system from the
[latest release](https://github.com/dudewayne/dudes-dock/releases/latest) and
install it:

- **Linux Mint, Ubuntu, Debian:** the `.deb`

  ```bash
  sudo apt install ./dudes-dock_*_amd64.deb
  ```

- **Fedora:** the `.rpm`, built on the newest Fedora

  ```bash
  sudo dnf install ./dudes-dock-*.x86_64.rpm
  ```

- **Arch Linux and Manjaro:** the `.pkg.tar.zst`

  ```bash
  sudo pacman -U ./dudes-dock-*-x86_64.pkg.tar.zst
  ```

The `.rpm` and the Arch package are built and installed automatically for each
release, but tried by hand much less than the `.deb`. Then start **Dudes
Dock** from the menu, or run `dudes-dock`. To update, install the new package
the same way, then quit the dock and start it again.

## Use

- **Preferences:** right-click an empty spot of the dock (or Ctrl+right-click
  any icon) and choose *Preferences*, or run `dudes-dock --preferences`.
- **Pin or unpin an app:** right-click its icon and choose *Keep in Dock*.
- **Remove an item:** drag it off the dock.
- **Add a docklet:** open *Preferences → Docklets* and drag one onto the dock,
  or double-click it.
- **Icon size:** hold Ctrl and scroll over the dock.

### Files

| What | Where |
| --- | --- |
| Settings | GSettings schema `io.github.dudewayne.dudesdock` |
| Dock items | `~/.config/dudes-dock/dock1/launchers` |
| Your themes | `~/.local/share/dudes-dock/themes` |
| Built-in themes | `/usr/share/dudes-dock/themes` |

To make your own theme, pick a theme in *Preferences → Look* and click *Edit
Theme…*. A theme that comes with Dudes Dock is copied first under a name you
choose; your themes can also be renamed and deleted there. Every change is saved
right away and the dock shows it while you edit. Themes are plain files too:
`dock.theme` in the theme's folder, with a comment for each setting. An
underscore in the folder name is shown as a space.

Dudes Dock can be installed next to Plank: it uses its own program name,
settings, files and library (`libdudesdock`).

## Build from source

See [CONTRIBUTING.md](CONTRIBUTING.md) for the build dependencies, the tests and
how the code is laid out. In short:

```bash
./build.sh run
```

## Changes

What changed in each version is in [CHANGELOG.md](CHANGELOG.md).

## Bugs and ideas

Report them at <https://github.com/dudewayne/dudes-dock/issues>. For a bug,
please add the debug information: open *Preferences → General* and click
*Copy* next to *Debug information*, or run this while the dock is running:

```bash
dudes-dock --debug-info
```

It holds the version, your desktop, the dock's settings and its latest
warnings; your home folder shows as `~`. If the dock crashes or doesn't start,
start it from a terminal with debug output, make the problem happen, press
Ctrl+C and attach `~/dudes-dock.log`:

```bash
pkill -x dudes-dock; dudes-dock --debug 2>&1 | tee ~/dudes-dock.log
```

## Credits and license

Dudes Dock is developed by Dudemeister. It started in 2026 as a fork of
[Plank](https://launchpad.net/plank), created by Robert Dyer, Rico Tzschichholz,
Daniel Foré, Michal Hruby and others, and is now an independent project; please
don't report Dudes Dock bugs to Plank. It was called Dudes Plank up to
version 1.1.0.

Dudes Dock is free software under the GNU General Public License, version 3 or
later; some files are under the GNU Lesser General Public License, version 2.1
or later. See [COPYING](COPYING), [COPYING.LGPL2.1](COPYING.LGPL2.1),
[COPYRIGHT](COPYRIGHT) and [AUTHORS](AUTHORS).
