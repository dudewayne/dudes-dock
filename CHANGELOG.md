# Changelog

All notable changes to Dudes Dock are listed here, newest first. The format
follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and versions
follow [Semantic Versioning](https://semver.org/). Up to 1.1.0 the project was
called Dudes Plank.

## [Unreleased]

## [1.9.2] - 2026-12-30

### Fixed

- "Keep in Dock" is there for applications whose `.desktop` file names a wrong
  window class, such as Proton Mail, also when they weren't started from the
  dock or the menu.

## [1.9.1] - 2026-12-20

### Security

- A folder in the dock runs a `.desktop` file in it only if the file is
  executable and belongs to you, as file managers do. Others show with their
  real file name and open like any other file, so a downloaded file can't pose
  as a document and run a command.
- The Clipboard docklet leaves out what password managers mark as secret, and
  shows each entry as one short line.
- The Media Player docklet loads album art only from files and web addresses,
  up to 16 MB and 6000 × 6000 pixels.

## [1.9.0] - 2026-12-11

### Added

- An `.rpm` for Fedora and a package for Arch Linux with each release.
  `package-rpm.sh` and `package-arch.sh` build them from the spec file and the
  PKGBUILD in `packaging/`.

### Fixed

- The close button of a window's preview closes the window instead of
  switching to it.
- A window that reserves more than half of the monitor, which no real panel
  does, no longer pushes the dock off the screen; it is left out.
- An unexpected answer from sway's IPC socket can no longer crash the dock.

### Removed

- The translations that covered only a small part of the dock, about 20 of
  319 texts, in 54 languages. The dock now comes in English, German, Spanish,
  French, Italian, Dutch, Polish, Brazilian Portuguese and Russian, each
  translated completely; other desktops show it in English.

## [1.8.0] - 2026-12-05

### Added

- *Preferences → General → Language*: show the dock in another language than
  the desktop, e.g. German on an English desktop. The dock restarts in the new
  language and opens the preferences again. Applications started from the dock
  keep the desktop's language. Languages that are only partly translated show
  how much, e.g. "Français (40% translated)".
- The dock runs on Wayland sessions through XWayland, e.g. *Cinnamon on
  Wayland*, instead of refusing to start. It only sees X11 applications there;
  see the README. It starts bamfdaemon as an X11 client itself, which crashes
  when D-Bus starts it in a Wayland session.
- The dock runs natively on Wayland compositors with the layer-shell protocol,
  e.g. sway, labwc, Hyprland, KDE Plasma and COSMIC: placed on any edge and
  monitor, reserving its space, with menus, tooltips and drag and drop. Without
  access to other windows there it shows launchers and docklets only; see the
  README. Building needs gtk-layer-shell for this (optional).
- Natively on Wayland the dock shows running apps on compositors with the
  wlr-foreign-toplevel protocol, e.g. sway, labwc, Wayfire, Hyprland and niri:
  running indicators, focus or minimize on click, scrolling through windows,
  the window list and "Close All" in the menu, and apps without a launcher as
  their own items. Intellihide and the dodge modes hide the dock for an active
  maximized or fullscreen window there.
- Natively on Wayland the dock's menus work with the keyboard, and the Desktop
  docklet minimizes all windows and brings them back on compositors with the
  wlr-foreign-toplevel protocol.
- On KDE Plasma on Wayland the dock shows running apps too, with KWin's own
  icons, and the hide modes that react to windows work as on X11, since KWin
  tells where windows are. The Desktop docklet uses Plasma's "Show Desktop".
  KWin allows this only to the installed dock, whose menu entry now starts
  it by its full path.
- Window previews natively on KDE Plasma: KWin streams the windows over
  PipeWire while the preview is open. Building needs libpipewire for this
  (optional).
- The Workspaces docklet natively on KDE Plasma, with the virtual desktops in
  Plasma's rows, and on sway, with sway's workspaces. Building now needs
  json-glib.

### Changed

- German and Spanish are fully translated again, including the preferences
  window, the theme editor, the newer docklets and the debug information.
- French, Italian, Brazilian Portuguese, Dutch, Polish and Russian are fully
  translated. These translations are new and not yet checked by native
  speakers; corrections are welcome.
- The preferences window has a title in the window list and window switcher.

### Fixed

- With hiding off, a dock and a panel on the same edge follow the panel when
  it changes its size later, e.g. a bottom panel made higher. The dock reads
  the space the other windows reserve instead of the workarea, which includes
  its own.
- *Preferences*, *About* and *Quit* in the menu of the dock's own item, the
  *Website* link in the About dialog and the *Close* button of error messages
  were always in the desktop's language. GTK's own texts, e.g. in the About
  dialog and the colour chooser, follow the dock's language when GTK's
  translation for it is installed (on Linux Mint and Ubuntu with the language
  pack).

## [1.7.0] - 2026-12-04

### Added

- *Preferences → General → Debug information*: *Copy* puts details for a bug
  report on the clipboard: the version, your desktop and monitors, the dock's
  settings and items and its latest warnings. Your home folder shows as `~`.
  `dudes-dock --debug-info` prints the same in a terminal.
- A bug report form on GitHub that asks for these details.

### Changed

- The log is written line by line, so `dudes-dock --debug | tee` keeps the last
  lines before a crash.
- The descriptions in the README, the menu entry and the app info no longer
  call the dock "simple". The new short description is not translated yet and
  shows in English.

### Removed

- The *Default* theme. Dudes Style is the default theme and the one Dudes Dock
  falls back to when a theme is missing. A dock set to *Default* switches to
  Dudes Style, unless you have a theme of your own called *Default*.

## [1.6.0] - 2026-12-04

### Added

- Theme editor: *Preferences → Look → Edit Theme…* changes the colours, corner
  roundness, spacing, indicators, effects, zoom, animations and hiding of a
  theme, and the dock shows every change while you edit. A theme that comes
  with Dudes Dock is copied first under a name you choose. *Undo Changes* goes
  back to the theme as it was, and your own themes can be renamed and deleted.
- The theme previews in the preferences follow changes of the theme.
- *Volume* docklet: shows the volume of your speakers or headphones. Scroll
  over it to change the volume, click to mute, middle-click for the sound
  settings. Right-click to switch to another output. Works with PipeWire and
  PulseAudio.
- *Removable Drives* docklet: shows USB sticks, memory cards, external disks
  and discs, with their number when there are several. Click to open a drive
  (it is mounted first if needed), or to choose one when there are several.
  Right-click to eject them. Without a drive the icon is dimmed.
- *Keep Awake* docklet: click it and the screen doesn't dim, lock or blank and
  the computer doesn't go to sleep on its own, until you click again. The cup
  on the icon steams while it is on. Right-click to keep the computer awake for
  30 minutes, 1 hour or 2 hours.
- *Network Monitor* docklet: a graph of the download (white) and upload
  (amber) speed of your internet connection over the last 30 seconds. Hover it
  for the connection's name and the current speeds, click it for the network
  settings. Without a connection the icon is dimmed.
- *Timer* docklet: a countdown with the time left as a ring and the minutes in
  the middle of the icon. Click to start it, to pause it and to go on;
  right-click to choose from 1 minute to 1 hour, add 5 minutes or stop it, and
  scroll to add or take away a minute. When the time is up, the icon calls for
  attention and a notification tells you. It remembers the last time you chose.
- *Workspaces* docklet: your workspaces as a grid with the current one filled
  in, and the ones with windows lighter than the empty ones. Click to go to the
  next workspace, scroll to go back and forth, right-click to pick one by name.
- *Power* docklet: a click opens a menu to lock the screen, log out, suspend,
  restart or shut down. It asks your desktop, so its own confirmation dialogs
  show up; *Suspend* is only offered when the computer can suspend.
- *CPU Temperature* docklet: the processor's temperature from the kernel's
  sensors (Intel and AMD), as a gauge from green to red with the degrees in the
  middle. Hover it for the temperature and, if the computer reports it, the fan
  speed. Without a sensor, e.g. in a virtual machine, the icon is dimmed.

### Changed

- Building Dudes Dock needs `libpulse-dev` (for the Volume docklet); the
  `.deb` depends on `libpulse0` and `libpulse-mainloop-glib0`.
- The texts of the theme editor and the new docklets are not translated yet
  and show in English.

### Fixed

- Window previews of windows wider than the preview no longer leave empty
  space between the window's title and its picture.

## [1.5.1] - 2026-12-04

### Changed

- The translations are updated to the current texts. The newer texts, such as
  the Media Player and the preferences window, are not translated yet and show
  in English.

### Fixed

- With *Hide the dock* turned off, a dock on the left or right edge now follows
  a panel that changes its height later, e.g. a panel that reacts slowly after
  a scale change. Before, the dock kept the old height until the next display
  change.

## [1.5.0] - 2026-12-04

### Added

- *Media Player* docklet: shows the album art of what is playing in any player
  that supports MPRIS (most do, e.g. Spotify, Firefox, Rhythmbox, VLC). Click to
  play or pause, middle-click or scroll down for the next track, scroll up for
  the previous one. Right-click for the controls, to pick a player when several
  are running, and to bring the player to the front. With no player running, a
  click starts your default music player.

### Changed

- The *Zoom on hover* and *Offset* sliders in the preferences show their value,
  e.g. "150%".

### Removed

- The *Gtk+* theme. It looked for a dock theme inside the desktop's GTK theme,
  which GTK themes don't ship, so it always looked the same as *Default*. A dock
  set to *Gtk+* switches to *Default*.

## [1.4.0] - 2026-12-04

### Added

- New preferences window: a sidebar with the pages *Look*, *Position*,
  *Hiding*, *Apps and windows*, *Docklets* and *General*. Each setting has a
  short explanation, and each page has a *Reset to defaults* button. *General*
  shows the version, the project page and the About dialog.
- Theme picker with a small preview of a dock in each theme.
- Themes can set the icon zoom with `ZoomEnabled` and `ZoomPercent` in
  `dock.theme`. Picking a theme applies its zoom, which you can still change
  afterwards.

### Changed

- Name tooltips and window previews have a semi-transparent background with
  rounded corners: dark with a dark theme, light with a light one. They follow
  when you switch between light and dark mode.
- The default theme is called *Dudes Style*. Theme folder names show
  underscores as spaces, so a folder `My_Theme` appears as "My Theme". A stored
  `DudesStyle` setting moves to the new name.
- Icon zoom is on by default (150%), as in Dudes Style.
- Several settings got clearer names.

## [1.3.0] - 2026-12-03

### Added

- New docklet icons in the style of the Dudes Dock logo, the same with every
  icon theme. Clock, CPU Monitor and Battery draw their live state on them.

### Changed

- Dudes Dock is an independent project: the code no longer uses Plank's names
  (namespace `DudesDock`, library symbols `dudes_dock_*`). Item files and themes
  of older versions are still read and are saved with the new names.

### Fixed

- Dock items could disappear when their file was saved.

### Removed

- The Apport crash report files of the original project.

## [1.2.0] - 2026-12-03

### Added

- Window previews: hovering an application shows its open windows; click one to
  switch to it. They can be turned off in the preferences.
- Optionally remember the icon size and zoom for each monitor and switch to them
  when a monitor is plugged in or out.

### Changed

- Renamed to Dudes Dock (command `dudes-dock`). Settings, dock items and the
  start at login of Dudes Plank are taken over on the first start.

## [1.1.0] - 2026-12-02

### Added

- Preferences for starting the dock at login, tooltips and automatic pinning.
- Trash: follows the "ask before emptying" setting of Nemo on Cinnamon.

### Changed

- New short description instead of "Stupidly simple."

### Fixed

- Running applications are shown even if bamfdaemon was not available at login.
- Trash: closing the confirmation with Escape no longer empties the trash.
- The user's terminal is found when creating the default icons.

## [1.0.0] - 2026-12-02

### Added

- First release of Dudes Plank, based on the development version of
  [Plank](https://launchpad.net/plank).
- Can be installed side by side with Plank.
- New logo and the new default theme "DudesStyle".
- The dock keeps its place on display and DPI changes.

[Unreleased]: https://github.com/dudewayne/dudes-dock/compare/v1.9.2...HEAD
[1.9.2]: https://github.com/dudewayne/dudes-dock/compare/v1.9.1...v1.9.2
[1.9.1]: https://github.com/dudewayne/dudes-dock/compare/v1.9.0...v1.9.1
[1.9.0]: https://github.com/dudewayne/dudes-dock/compare/v1.8.0...v1.9.0
[1.8.0]: https://github.com/dudewayne/dudes-dock/compare/v1.7.0...v1.8.0
[1.7.0]: https://github.com/dudewayne/dudes-dock/compare/v1.6.0...v1.7.0
[1.6.0]: https://github.com/dudewayne/dudes-dock/compare/v1.5.1...v1.6.0
[1.5.1]: https://github.com/dudewayne/dudes-dock/compare/v1.5.0...v1.5.1
[1.5.0]: https://github.com/dudewayne/dudes-dock/compare/v1.4.0...v1.5.0
[1.4.0]: https://github.com/dudewayne/dudes-dock/compare/v1.3.0...v1.4.0
[1.3.0]: https://github.com/dudewayne/dudes-dock/compare/v1.2.0...v1.3.0
[1.2.0]: https://github.com/dudewayne/dudes-dock/compare/v1.1.0...v1.2.0
[1.1.0]: https://github.com/dudewayne/dudes-dock/compare/v1.0.0...v1.1.0
[1.0.0]: https://github.com/dudewayne/dudes-dock/releases/tag/v1.0.0
