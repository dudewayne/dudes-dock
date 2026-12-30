#!/usr/bin/env python3
#
#  Copyright (C) 2026 Dudemeister
#
#  This file is part of Dudes Dock and licensed under the GPL version 3 or
#  (at your option) any later version, see COPYING.
#
"""Runs the freshly built dock in a nested X server and checks that

 * it stays in place when the resolution or the scale factor changes
 * it moves to the remaining monitor when one is unplugged, and back when it returns
 * it shows running applications, even if bamfdaemon isn't available at first

Everything is isolated: own X display, D-Bus session and home folder.

    tests/display/run-tests.py [-k TEXT]     only run scenarios containing TEXT
    tests/display/run-tests.py -j 1          one scenario at a time (default: up to 3 at once)
    DUDES_DOCK=/usr/bin/dudes-dock tests/display/run-tests.py     test another binary

Needs Xephyr, muffin, xrandr, dbus-daemon, bamfdaemon, python3-gi and python3-xlib.
Without a display run it with xvfb-run. The monitor scenarios run Xorg with the dummy
driver (xserver-xorg-video-dummy) instead of Xephyr, and are skipped without it unless
DUDES_DOCK_REQUIRE_MONITORS=1 is set.
"""
import argparse, contextlib, io, multiprocessing, os, re, shutil, signal, struct, subprocess, sys, tempfile, time
import traceback

from Xlib import X, XK, Xatom, display, error
from Xlib.ext import composite, xtest
from Xlib.protocol import event

HERE = os.path.dirname(os.path.abspath(__file__))
TOP = os.path.dirname(os.path.dirname(HERE))
BAMF = next((p for p in ("/usr/lib/%s-linux-gnu/bamf/bamfdaemon" % os.uname().machine,
                         "/usr/libexec/bamf/bamfdaemon", "/usr/lib/bamf/bamfdaemon") if os.path.exists(p)), None)
XORG = "/usr/lib/xorg/Xorg"
DUMMY_DRIVER = "/usr/lib/xorg/modules/drivers/dummy_drv.so"
SETTINGS = "io.github.dudewayne.dudesdock.dock.settings:/io/github/dudewayne/dudesdock/docks/dock1/"
PANEL = 40
TIMEOUT = 20

# Modes as calculated by "cvt", named the way xrandr shows them
MODES = {
    "1920x1080": "173.00 1920 2048 2248 2576 1080 1083 1088 1120 -hsync +vsync",
    "3840x2160": "712.75 3840 4160 4576 5312 2160 2163 2168 2237 -hsync +vsync",
}

XORG_CONFIG = """Section "ServerFlags"
    Option "AutoAddDevices" "false"
    Option "AutoEnableDevices" "false"
    Option "DontVTSwitch" "true"
EndSection
Section "Device"
    Identifier "dummy"
    Driver "dummy"
    VideoRam 256000
EndSection
Section "Monitor"
    Identifier "monitor"
    HorizSync 5.0 - 1000.0
    VertRefresh 5.0 - 200.0
%s
EndSection
Section "Screen"
    Identifier "screen"
    Device "dummy"
    Monitor "monitor"
    DefaultDepth 24
    SubSection "Display"
        Depth 24
        Virtual 5760 2160
        Modes "1920x1080"
    EndSubSection
EndSection
""" % "\n".join('    Modeline "%s" %s' % mode for mode in MODES.items())

BUS_CONFIG = """<!DOCTYPE busconfig PUBLIC "-//freedesktop//DTD D-Bus Bus Configuration 1.0//EN"
 "http://www.freedesktop.org/standards/dbus/1.0/busconfig.dtd">
<busconfig><type>session</type><listen>unix:tmpdir=/tmp</listen><servicedir>%s</servicedir>
<policy context="default"><allow send_destination="*" eavesdrop="true"/><allow eavesdrop="true"/>
<allow own="*"/></policy></busconfig>"""


class Session:
    """A nested desktop session with nothing but a window manager in it."""

    def __init__(self, server="xephyr", first_display=10):
        self.server = server
        self.first_display = first_display
        self.procs = []
        self.home = tempfile.mkdtemp(prefix="dudes-dock-test-")
        self.bamf_flag = os.path.join(self.home, "bamf-allowed")
        try:
            self.start()
        except BaseException:
            self.close()
            raise

    def start(self):
        run = os.path.join(self.home, "run")
        services = os.path.join(self.home, "services")
        os.mkdir(run, 0o700)
        os.mkdir(services)
        wrapper = os.path.join(self.home, "bamf.sh")
        with open(wrapper, "w") as f:
            f.write("#!/bin/sh\n[ -e '%s' ] || exit 1\nexec %s\n" % (self.bamf_flag, BAMF))
        os.chmod(wrapper, 0o755)
        with open(os.path.join(services, "bamf.service"), "w") as f:
            f.write("[D-BUS Service]\nName=org.ayatana.bamf\nExec=%s\n" % wrapper)
        config = os.path.join(self.home, "bus.conf")
        with open(config, "w") as f:
            f.write(BUS_CONFIG % services)

        # Keep the outer display out of the session's environment
        outer = dict(os.environ)
        self.env = {k: v for k, v in os.environ.items() if k in ("PATH", "LD_LIBRARY_PATH", "USER", "LOGNAME")}
        self.env.update(HOME=self.home, XDG_RUNTIME_DIR=run, XDG_SESSION_TYPE="x11",
                        XDG_CURRENT_DESKTOP="X-Cinnamon", LANG="C.UTF-8", GSETTINGS_BACKEND="keyfile",
                        GIO_USE_VFS="local", GTK_USE_PORTAL="0", NO_AT_BRIDGE="1")
        if "DUDES_DOCK" not in os.environ:
            self.env.update(GSETTINGS_SCHEMA_DIR=TOP + "/data", DUDES_DOCK_DOCKLET_DIRS=TOP + "/docklets")

        # Not -displayfd: it picks :0, which isn't usable on GitHub's machines
        # Scenarios running at the same time each search from their own first number
        number = next(str(n) for n in range(self.first_display, 1000) if not os.path.exists("/tmp/.X%i-lock" % n)
                      and not os.path.exists("/tmp/.X11-unix/X%i" % n))
        if self.server == "xorg":
            xorg_config = os.path.join(self.home, "xorg.conf")
            with open(xorg_config, "w") as f:
                f.write(XORG_CONFIG)
            # An empty folder, Xorg reads every *.conf file in it
            config_dir = os.path.join(self.home, "xorg.conf.d")
            os.mkdir(config_dir)
            xephyr = self.spawn([XORG, ":" + number, "-config", xorg_config, "-configdir", config_dir,
                                 "-logfile", os.path.join(self.home, "xorg.log"), "-ac", "-noreset", "-nolisten",
                                 "tcp", "-novtswitch", "-sharevts", "-keeptty"], "xephyr", env=outer)
        else:
            xephyr = self.spawn(["Xephyr", ":" + number, "-screen", "3840x2160", "-ac", "-noreset",
                                 "-nolisten", "tcp"], "xephyr", env=outer)
        self.env["DISPLAY"] = ":" + number
        end = time.monotonic() + 15
        while True:
            try:
                self.display = display.Display(":" + number)
                break
            except (error.DisplayError, error.ConnectionClosedError, OSError) as e:
                if time.monotonic() > end or xephyr.poll() is not None:
                    raise RuntimeError("cannot connect to %s (%s):\n%s%s" % (self.server, e, self.log("xephyr"),
                                       self.log("xorg")))
                time.sleep(0.2)
        self.root = self.display.screen().root
        self.xsettings = XSettings(self.display)

        bus = subprocess.Popen(["dbus-daemon", "--config-file=" + config, "--print-address", "--nofork"],
                               env=self.env, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, text=True)
        self.procs.append(bus)
        self.env["DBUS_SESSION_BUS_ADDRESS"] = bus.stdout.readline().strip()

        self.spawn(["muffin", "--x11"], "muffin")
        if not wait_for(lambda: self.prop(self.root, "_NET_SUPPORTING_WM_CHECK")
                        and self.prop(self.root, "_NET_WORKAREA")):
            raise RuntimeError("muffin did not start:\n" + self.log("muffin"))

    def spawn(self, command, name, env=None, **kwargs):
        with open(os.path.join(self.home, name + ".log"), "wb") as log:
            proc = subprocess.Popen(command, env=env or self.env, stdin=subprocess.DEVNULL,
                                    stdout=log, stderr=subprocess.STDOUT, **kwargs)
        self.procs.append(proc)
        return proc

    def log(self, name, pattern=None):
        try:
            with open(os.path.join(self.home, name + ".log"), errors="replace") as f:
                lines = [re.sub(r"\x1b\[[0-9;]*m", "", l) for l in f]
                return "".join([l for l in lines if not pattern or re.search(pattern, l)][-30:])
        except OSError:
            return ""

    def close(self):
        for proc in reversed(self.procs):
            proc.terminate()
            try:
                proc.wait(5)
            except subprocess.TimeoutExpired:
                proc.kill()
                proc.wait()
        shutil.rmtree(self.home, ignore_errors=True)

    def allow_bamf(self):
        open(self.bamf_flag, "w").close()

    def set(self, key, value):
        subprocess.run(["gsettings", "set", SETTINGS, key, value], env=self.env, check=True)

    def get(self, key):
        return subprocess.run(["gsettings", "get", SETTINGS, key], env=self.env, check=True,
                              capture_output=True, text=True).stdout.strip()

    def xrandr(self, *args):
        subprocess.run(["xrandr", *args], env=self.env, check=True, stderr=subprocess.DEVNULL)

    def start_dock(self):
        self.dock = self.spawn([os.environ.get("DUDES_DOCK", TOP + "/src/dudes-dock"), "-v"], "dock")

    def start_panel(self):
        self.panel = self.spawn([sys.executable, HERE + "/panel.py", str(PANEL)], "panel")
        if not wait_for(lambda: self.workarea()[3] == self.size()[1] - PANEL):
            raise RuntimeError("the panel did not reserve its space:\n" + self.log("panel"))

    def start_app(self, name="testapp"):
        self.spawn([sys.executable, "-c", "import gi; gi.require_version('Gtk', '3.0')\n"
                    "from gi.repository import Gtk, GLib\nGLib.set_prgname('%s')\n"
                    "w = Gtk.Window(title='testapp'); w.resize(200, 100); w.show_all(); Gtk.main()" % name], name)
        if not wait_for(lambda: len(self.prop(self.root, "_NET_CLIENT_LIST") or []) > 0):
            raise RuntimeError("the test application did not start:\n" + self.log(name))

    def prop(self, window, name):
        value = window.get_full_property(self.display.intern_atom(name), X.AnyPropertyType)
        return list(value.value) if value else None

    def size(self):
        g = self.root.get_geometry()
        return g.width, g.height

    def workarea(self):
        return (self.prop(self.root, "_NET_WORKAREA") or [0] * 4)[:4]

    def dock_window(self):
        kind = self.display.intern_atom("_NET_WM_WINDOW_TYPE_DOCK")

        def search(window):
            for child in window.query_tree().children:
                try:
                    if ("dudes-dock" in (child.get_wm_class() or ())
                            and kind in (self.prop(child, "_NET_WM_WINDOW_TYPE") or [])
                            and child.get_attributes().map_state == X.IsViewable):
                        return child
                    found = search(child)
                    if found:
                        return found
                except error.XError:
                    pass
        return search(self.root)

    def dock_geometry(self):
        window = self.dock_window()
        if not window:
            return None
        g = window.get_geometry()
        p = window.translate_coords(self.root, 0, 0)
        return -p.x, -p.y, g.width, g.height

    def has_struts(self):
        window = self.dock_window()
        return bool(window) and any(self.prop(window, "_NET_WM_STRUT") or [])

    def drawn_columns(self):
        """The columns and rows of the dock's window in which something is visible."""
        window = self.dock_window()
        if not window:
            return [], []
        try:
            g = window.get_geometry()
            image = window.composite_name_window_pixmap().get_image(0, 0, g.width, g.height, X.ZPixmap, 0xffffffff)
        except error.XError:
            return [], []
        alpha = image.data[3::4]
        columns = [x for x in range(g.width) if any(alpha[x::g.width])]
        rows = [y for y in range(g.height) if any(alpha[y * g.width:(y + 1) * g.width])]
        return columns, rows

    def drawn_width(self):
        """The width of everything that is visible inside of the dock's window."""
        columns = self.drawn_columns()[0]
        return columns[-1] - columns[0] + 1 if columns else 0

    def popups(self):
        """Geometry of the dock's visible tooltip-like popups (the tooltip and the window preview)."""
        kind = self.display.intern_atom("_NET_WM_WINDOW_TYPE_TOOLTIP")
        found = []
        for child in self.root.query_tree().children:
            try:
                if ("dudes-dock" in (child.get_wm_class() or ())
                        and kind in (self.prop(child, "_NET_WM_WINDOW_TYPE") or [])
                        and child.get_attributes().map_state == X.IsViewable):
                    g = child.get_geometry()
                    found.append((g.x, g.y, g.width, g.height))
            except error.XError:
                pass
        return found

    def move_pointer(self, x, y):
        xtest.fake_input(self.display, X.MotionNotify, x=x, y=y)
        self.display.sync()


class XSettings:
    """Minimal XSETTINGS manager which provides the scale factor and the theme."""

    def __init__(self, dpy):
        self.display, self.serial = dpy, 0
        self.settings = {}
        root = dpy.screen().root
        self.window = root.create_window(0, 0, 1, 1, 0, X.CopyFromParent)
        self.set_scale(1)
        selection = dpy.intern_atom("_XSETTINGS_S0")
        self.window.set_selection_owner(selection, X.CurrentTime)
        root.send_event(event.ClientMessage(window=root, client_type=dpy.intern_atom("MANAGER"),
                        data=(32, [0, selection, self.window.id, 0, 0])), event_mask=X.StructureNotifyMask)
        dpy.sync()

    def set_scale(self, scale):
        self.settings[b"Gdk/WindowScalingFactor"] = scale
        self.publish()

    def set_theme(self, name):
        self.settings[b"Net/ThemeName"] = name.encode()
        self.publish()

    def publish(self):
        self.serial += 1
        data = b""
        for name, value in self.settings.items():
            header = lambda kind: struct.pack("<BxH", kind, len(name)) + name + b"\0" * (-len(name) % 4)
            if isinstance(value, int):
                data += header(0) + struct.pack("<Ii", self.serial, value)
            else:
                data += header(1) + struct.pack("<II", self.serial, len(value)) + value + b"\0" * (-len(value) % 4)
        prop = self.display.intern_atom("_XSETTINGS_SETTINGS")
        self.window.change_property(prop, prop, 8, struct.pack("<B3xII", 0, self.serial, len(self.settings)) + data)
        self.display.sync()


def wait_for(condition, timeout=TIMEOUT, stable=0):
    """Waits until the condition is met, and has been for the given time."""
    end = time.monotonic() + timeout
    since = None
    while time.monotonic() < end or since is not None:
        if condition():
            since = since or time.monotonic()
            if time.monotonic() - since >= stable:
                return True
        else:
            since = None
        time.sleep(0.1)
    return False




def check(session, what, condition, details):
    ok = wait_for(condition, stable=2)
    print("  %s %s%s" % ("ok  " if ok else "FAIL", what, "" if ok else ": " + details()), flush=True)
    if not ok:
        session.failures += 1


def check_position(session, what, position, monitor, struts=False):
    """The dock's window has to span the given edge of the monitor (without the panel)."""
    mx, my, mw, mh = monitor

    def placed():
        geometry = session.dock_geometry()
        if not geometry or session.has_struts() != struts:
            return False
        x, y, w, h = geometry
        if position in ("top", "bottom"):
            return x == mx and w == mw and (y == my if position == "top" else y + h == my + mh)
        return y == my and h == mh and (x == mx if position == "left" else x + w == mx + mw)

    check(session, what, placed, lambda: "dock %s on %s edge of %s, struts %s (expected %s)"
          % (session.dock_geometry(), position, monitor, session.has_struts(), struts))


def resolution(session, position, hide_mode):
    """Other resolutions and scale factors, with a panel which follows late."""
    def check_mode(mode, scale=1):
        width, height = session.size()
        check_position(session, "%s at %ix" % (mode, scale), position,
                       (0, 0, width, height - PANEL * scale), hide_mode == "none")

    session.allow_bamf()
    session.set("hide-mode", hide_mode)
    session.set("position", position)
    session.xrandr("-s", "800x600")
    session.start_panel()
    session.start_dock()
    check_mode("800x600")
    for mode in ("3840x2160", "1280x1024", "3840x2160", "800x600"):
        session.xrandr("-s", mode)
        check_mode(mode)
    session.xrandr("-s", "1600x1200")
    session.xsettings.set_scale(2)
    check_mode("1600x1200", 2)
    session.xrandr("-s", "800x600")
    session.xsettings.set_scale(1)
    check_mode("800x600")


def panel_grows(session, position):
    """A dock that reserves space follows a panel that gets higher later, without a screen change."""
    session.set("hide-mode", "none")
    session.set("position", position)
    session.start_panel()
    session.start_dock()
    width, height = session.size()
    check_position(session, "placed next to the panel", position, (0, 0, width, height - PANEL), True)
    session.panel.send_signal(signal.SIGUSR1)
    check_position(session, "follows the higher panel", position, (0, 0, width, height - 2 * PANEL), True)


def panel_mistaken(session):
    """A panel that reserves the whole screen is left out, the dock stays at the edge."""
    session.set("hide-mode", "none")
    width, height = session.size()
    session.spawn([sys.executable, HERE + "/panel.py", str(PANEL), str(height)], "panel")
    if not wait_for(lambda: len(session.prop(session.root, "_NET_CLIENT_LIST") or []) > 0):
        raise RuntimeError("the panel did not start:\n" + session.log("panel"))
    session.start_dock()
    check_position(session, "placed at the screen edge", "bottom", (0, 0, width, height), True)


def outputs(session):
    """The outputs of the X server with the modes they offer."""
    result, current = {}, None
    text = subprocess.run(["xrandr", "--query"], env=session.env, capture_output=True, text=True).stdout
    for line in text.splitlines():
        if line and not line[0].isspace() and not line.startswith("Screen"):
            current = line.split()[0]
            result[current] = []
        elif current and line.startswith("   "):
            result[current].append(line.split()[0])
    return result, text


def monitors(session, position, preferred, hide_mode, per_monitor=False):
    """Unplug an external monitor and plug it in again, the laptop's monitor stays.
    With per_monitor each monitor has its own icon size, which has to follow the dock."""
    found, text = outputs(session)
    if len(found) < 2:
        raise RuntimeError("the dummy driver offers fewer than two outputs:\n" + text)
    external, internal = list(found)[:2]
    for name, line in MODES.items():
        if not any(name in modes for modes in found.values()):
            session.xrandr("--newmode", name, *line.split())
        for output in (external, internal):
            if name not in found[output]:
                session.xrandr("--addmode", output, name)

    def active_monitors():
        text = subprocess.run(["xrandr", "--listmonitors"], env=session.env, capture_output=True, text=True).stdout
        return {m.group(5): (int(m.group(3)), int(m.group(4)), int(m.group(1)), int(m.group(2))) for m in
                (re.search(r"(\d+)/\d+x(\d+)/\d+\+(\d+)\+(\d+)\s+(\S+)$", line) for line in text.splitlines()) if m}

    def apply(*args, layout, attempts=1):
        for attempt in range(attempts):
            session.xrandr(*args)
            # The window manager could still change it, then the dock isn't to blame
            if wait_for(lambda: active_monitors() == layout, timeout=10, stable=2):
                return
        print("  FAIL test setup: the monitors are %s instead of %s" % (active_monitors(), layout))
        session.failures += 1

    def plug(attempts=1):
        apply("--output", external, "--mode", "1920x1080", "--pos", "0x0", "--primary",
              "--output", internal, "--mode", "3840x2160", "--pos", "1920x0",
              layout={external: (0, 0, 1920, 1080), internal: (1920, 0, 3840, 2160)}, attempts=attempts)

    def unplug():
        apply("--output", external, "--off", "--output", internal, "--mode", "3840x2160", "--pos", "0x0", "--primary",
              layout={internal: (0, 0, 3840, 2160)})

    preferred = {"external": external, "internal": internal}.get(preferred, "")
    session.allow_bamf()
    session.set("position", position)
    session.set("hide-mode", hide_mode)
    session.set("monitor", preferred)
    if per_monitor:
        session.set("per-monitor-settings", "true")
        session.set("icon-size", "64")
    # When muffin first sees the second monitor it switches it to its default mode
    plug(attempts=3)
    session.start_dock()
    both = (1920, 0, 3840, 2160) if preferred == internal else (0, 0, 1920, 1080)
    alone = (0, 0, 3840, 2160)
    struts = hide_mode == "none"
    check_position(session, "two monitors", position, both, struts)
    if per_monitor:
        thickness = lambda: (session.dock_geometry() or (0, 0, 0, 0))[3 if position in ("top", "bottom") else 2]
        large = thickness()
        unplug()
        check_position(session, "external monitor unplugged", position, alone, struts)
        check(session, "the internal monitor starts with the same icon size", lambda: session.get("icon-size") == "64",
              lambda: "icon-size is %s" % session.get("icon-size"))
        session.set("icon-size", "32")
        check(session, "smaller icons on the internal monitor", lambda: 0 < thickness() < large,
              lambda: "dock is %ipx thick, was %ipx" % (thickness(), large))
        small = thickness()
        for i in range(2):
            plug()
            check_position(session, "external monitor plugged in", position, both, struts)
            check(session, "icon size of the external monitor is back",
                  lambda: session.get("icon-size") == "64" and thickness() == large,
                  lambda: "icon-size is %s, dock is %ipx thick (expected 64 and %ipx)" % (session.get("icon-size"), thickness(), large))
            unplug()
            check_position(session, "external monitor unplugged", position, alone, struts)
            check(session, "icon size of the internal monitor is back",
                  lambda: session.get("icon-size") == "32" and thickness() == small,
                  lambda: "icon-size is %s, dock is %ipx thick (expected 32 and %ipx)" % (session.get("icon-size"), thickness(), small))
        return
    for i in range(2):
        unplug()
        check_position(session, "external monitor unplugged", position, alone, struts)
        plug()
        check_position(session, "external monitor plugged in", position, both, struts)
    if session.failures:
        print("--- monitors\n" + subprocess.run(["xrandr", "--listmonitors"], env=session.env,
                                                 capture_output=True, text=True).stdout.rstrip())


app_width = None


def running_app(session, bamf):
    """Show a running application, depending on when bamfdaemon can be started."""
    global app_width
    if bamf == "available":
        session.allow_bamf()
    session.start_app()
    session.start_dock()
    if bamf == "late":
        time.sleep(5)
        session.allow_bamf()
    if bamf == "available":
        # Without bamf only the pinned items are there, so this is the reference
        check(session, "dock is drawn", lambda: session.drawn_width() > 0, lambda: "nothing visible")
        app_width = session.drawn_width()
    elif bamf == "late":
        check(session, "running application is shown", lambda: session.drawn_width() == app_width,
              lambda: "dock is %ipx wide, expected %s" % (session.drawn_width(), app_width))
    else:
        check(session, "dock appears without running applications",
              lambda: session.dock_window() is not None and session.drawn_width() < app_width,
              lambda: "dock is %ipx wide, with application %s" % (session.drawn_width(), app_width))


def previews(session, enabled):
    """Hovering a running application shows its windows, or only the tooltip without previews."""
    session.allow_bamf()
    session.set("window-previews", "true" if enabled else "false")
    session.start_app()
    session.start_dock()
    check(session, "dock is drawn", lambda: session.drawn_width() > 0, lambda: "nothing visible")
    # The running application is the last item at the end of the bottom dock
    columns, rows = session.drawn_columns()
    dx, dy, _, _ = session.dock_geometry()
    size = rows[-1] - rows[0]
    icon_x, icon_y = dx + columns[-1] - size // 2, dy + rows[0] + size // 2
    session.move_pointer(icon_x - 200, icon_y)
    time.sleep(0.5)
    session.move_pointer(icon_x, icon_y)

    large = lambda: [p for p in session.popups() if p[3] > 80]
    small = lambda: [p for p in session.popups() if p[3] <= 80]
    if not enabled:
        check(session, "only the tooltip is shown", lambda: small() and not large(),
              lambda: "popups %s" % session.popups())
        return
    check(session, "window preview is shown", lambda: large() and not small(),
          lambda: "popups %s" % session.popups())
    if session.failures:
        return
    # The preview stays while the pointer moves onto it, and goes once the pointer leaves it
    x, y, w, h = large()[0]
    session.move_pointer(icon_x, y + h + 4)
    session.move_pointer(x + w // 2, y + h // 2)
    check(session, "window preview stays under the pointer", lambda: large(),
          lambda: "popups %s" % session.popups())
    session.move_pointer(x + w // 2, max(0, y - 150))
    check(session, "window preview hides when the pointer leaves", lambda: not session.popups(),
          lambda: "popups %s" % session.popups())


def preview_close(session):
    """A click on a window's thumbnail switches to the window, a click on its close button
    closes it."""
    session.allow_bamf()
    session.set("window-previews", "true")
    session.start_app()
    session.start_dock()
    check(session, "dock is drawn", lambda: session.drawn_width() > 0, lambda: "nothing visible")
    # The window manager lists the dock's window too
    windows = lambda: len(session.prop(session.root, "_NET_CLIENT_LIST") or [])
    large = lambda: [p for p in session.popups() if p[3] > 80]
    before = windows()

    def click_in_preview(where):
        """Shows the preview of the running application and clicks in it."""
        columns, rows = session.drawn_columns()
        dx, dy, _, _ = session.dock_geometry()
        size = rows[-1] - rows[0]
        icon_x, icon_y = dx + columns[-1] - size // 2, dy + rows[0] + size // 2
        session.move_pointer(icon_x - 200, icon_y)
        time.sleep(0.5)
        session.move_pointer(icon_x, icon_y)
        check(session, "window preview is shown", lambda: large(), lambda: "popups %s" % session.popups())
        if session.failures:
            return False
        x, y, w, h = large()[0]
        session.move_pointer(icon_x, y + h + 4)
        session.move_pointer(x + w // 2, y + h // 2)
        time.sleep(0.5)
        session.move_pointer(*where(x, y, w, h))
        time.sleep(0.5)
        xtest.fake_input(session.display, X.ButtonPress, 1)
        xtest.fake_input(session.display, X.ButtonRelease, 1)
        session.display.sync()
        return True

    details = lambda: "%i windows of %i, popups %s\n%s" % (windows(), before, session.popups(), session.log("testapp"))
    # The middle of the picture, then the close button in the top right corner of the only thumbnail
    if not click_in_preview(lambda x, y, w, h: (x + w // 2, y + h * 2 // 3)):
        return
    check(session, "a click on the thumbnail hides the preview", lambda: not large(), details)
    time.sleep(1)
    check(session, "and keeps the window", lambda: windows() == before, details)
    if session.failures or not click_in_preview(lambda x, y, w, h: (x + w - 28, y + 28)):
        return
    check(session, "a click on the close button closes the window", lambda: windows() == before - 1, details)


def wrong_window_class(session):
    """An application whose .desktop file names a wrong StartupWMClass is found by the class of
    its window, so it can be kept in the dock. One that only shares the program's name with a
    .desktop file is not."""
    folder = os.path.join(session.home, ".local/share/applications")
    os.makedirs(folder)
    launcher = os.path.join(folder, "wrong-class.desktop")
    for name, wm_class, program in (("wrong-class", "Wrong Class", "true"),
                                    ("some-script", "Some Script", "sh /some/script")):
        with open(os.path.join(folder, name + ".desktop"), "w") as f:
            f.write("[Desktop Entry]\nType=Application\nName=%s\nExec=%s\nStartupWMClass=%s\n"
                    % (wm_class, program, wm_class))
    uri = "file://" + launcher

    def items(method, *arguments):
        """Calls a method of the dock's item interface."""
        return subprocess.run(["gdbus", "call", "--session", "--dest", "io.github.dudewayne.dudesdock",
                               "--object-path", "/io/github/dudewayne/dudesdock/dock1", "--method",
                               "io.github.dudewayne.dudesdock.Items." + method, *arguments],
                              env=session.env, capture_output=True, text=True, timeout=10)
    transient = lambda: items("GetTransientApplications").stdout
    persistent = lambda: items("GetPersistentApplications").stdout
    details = lambda: "transient %s, pinned %s, %s" % (transient(), persistent(), items("GetCount"))

    session.allow_bamf()
    session.start_dock()
    check(session, "dock is drawn", lambda: session.drawn_width() > 0, lambda: "nothing visible")
    count = items("GetCount").stdout
    session.start_app("sh")
    check(session, "a second item is shown", lambda: items("GetCount").stdout not in ("", count), details)
    check(session, "which has no launcher", lambda: transient().startswith("(@as [],)"), details)
    session.start_app("wrong-class")
    check(session, "the launcher is found by the window class", lambda: uri in transient(), details)
    count = items("GetCount").stdout
    items("Add", uri)
    check(session, "the application can be kept in the dock",
          lambda: uri in persistent() and uri not in transient() and items("GetCount").stdout == count, details)

    session.dock.terminate()
    session.dock.wait(10)
    session.start_dock()
    check(session, "a new dock shows it running in the same item",
          lambda: uri in persistent() and uri not in transient() and items("GetCount").stdout == count, details)


def popup_brightness(session, popup):
    """The brightness (0-255) of a popup's background, next to its left edge in the middle."""
    x, y, w, h = popup
    pixel = session.root.get_image(x + 4, y + h // 2, 1, 1, X.ZPixmap, 0xffffffff).data
    return (pixel[0] + pixel[1] + pixel[2]) // 3


def popup_style(session):
    """The tooltip is dark with a dark theme and light with a light one, also after switching."""
    # A dark theme of our own: Adwaita-dark is an extra package
    theme = os.path.join(session.home, ".themes/TestDark/gtk-3.0")
    os.makedirs(theme)
    with open(os.path.join(theme, "gtk.css"), "w") as f:
        f.write('@import url("resource:///org/gtk/libgtk/theme/Adwaita/gtk-contained-dark.css");\n')
    session.xsettings.set_theme("Adwaita")
    session.start_dock()
    check(session, "dock is drawn", lambda: session.drawn_width() > 0, lambda: "nothing visible")
    columns, rows = session.drawn_columns()
    dx, dy, _, _ = session.dock_geometry()
    size = rows[-1] - rows[0]
    x, y = dx + columns[0] + size // 2, dy + rows[0] + size // 2

    def hover():
        session.move_pointer(x - 200, y)
        time.sleep(0.5)
        session.move_pointer(x, y)

    def brightness():
        return popup_brightness(session, session.popups()[0]) if session.popups() else -1

    hover()
    check(session, "tooltip is light with a light theme", lambda: brightness() > 200,
          lambda: "brightness %i, popups %s" % (brightness(), session.popups()))
    session.xsettings.set_theme("TestDark")
    time.sleep(1)
    hover()
    check(session, "tooltip is dark after switching to a dark theme", lambda: 0 <= brightness() < 120,
          lambda: "brightness %i, popups %s" % (brightness(), session.popups()))
    session.xsettings.set_theme("Adwaita")
    time.sleep(1)
    hover()
    check(session, "tooltip is light again after switching back", lambda: brightness() > 200,
          lambda: "brightness %i, popups %s" % (brightness(), session.popups()))


def old_theme_name(session):
    """The default theme's folder was "DudesStyle" up to 1.3, the setting moves to "Dudes_Style"."""
    session.set("theme", "'DudesStyle'")
    session.start_dock()
    check(session, "dock is drawn", lambda: session.drawn_width() > 0, lambda: "nothing visible")
    check(session, "theme setting moves to the new name", lambda: session.get("theme") == "'Dudes_Style'",
          lambda: "theme is %s" % session.get("theme"))


def gtk_theme_dropped(session):
    """The "Gtk+" theme was dropped in 1.5, the setting moves to "Dudes_Style"."""
    session.set("theme", "'Gtk+'")
    session.start_dock()
    check(session, "dock is drawn", lambda: session.drawn_width() > 0, lambda: "nothing visible")
    check(session, "theme setting moves to Dudes_Style", lambda: session.get("theme") == "'Dudes_Style'",
          lambda: "theme is %s" % session.get("theme"))


def default_theme_dropped(session, own):
    """The "Default" theme was dropped in 1.7, the setting moves to "Dudes_Style",
    unless the user has a theme of their own called "Default"."""
    if own:
        folder = os.path.join(session.home, ".local/share/dudes-dock/themes/Default")
        os.makedirs(folder)
        shutil.copy(TOP + "/data/themes/Matte/dock.theme", folder)
    session.set("theme", "'Default'")
    session.start_dock()
    check(session, "dock is drawn", lambda: session.drawn_width() > 0, lambda: "nothing visible")
    expected = "'Default'" if own else "'Dudes_Style'"
    check(session, "theme setting is %s" % expected, lambda: session.get("theme") == expected,
          lambda: "theme is %s" % session.get("theme"))


def media_player(session):
    """The Media Player docklet shows the album art, pauses on a click, skips on scrolling
    and shows its own icon again when the player quits."""
    launchers = os.path.join(session.home, ".config/dudes-dock/dock1/launchers")
    os.makedirs(launchers)
    with open(os.path.join(launchers, "mediaplayer.dockitem"), "w") as f:
        f.write("[DudesDockDockItemPreferences]\nLauncher=docklet://mediaplayer\n")
    player = session.spawn([sys.executable, HERE + "/mpris_player.py", session.home], "player")
    if not wait_for(lambda: "ready" in session.log("player")):
        raise RuntimeError("the test player did not start:\n" + session.log("player"))
    session.start_dock()
    check(session, "dock is drawn", lambda: session.drawn_width() > 0, lambda: "nothing visible")

    def colors():
        """The colours down the middle of the docklet, as (red, green, blue)."""
        window = session.dock_window()
        columns, rows = session.drawn_columns()
        if not window or not columns:
            return []
        x = (columns[0] + columns[-1]) // 2
        try:
            data = window.composite_name_window_pixmap().get_image(x, rows[0], 1, rows[-1] - rows[0] + 1,
                                                                   X.ZPixmap, 0xffffffff).data
        except error.XError:
            return []
        return [(data[i + 2], data[i + 1], data[i]) for i in range(0, len(data), 4)]

    def shows(test):
        return any(test(r, g, b) for r, g, b in colors())

    # Below the gloss the art is plain: green (0, 192, 0), dimmed to (0, 105, 0) while paused
    green = lambda r, g, b: g > 170 and r < 30 and b < 30
    dim_green = lambda r, g, b: 80 < g < 130 and r < 30 and b < 30
    # Still paused: blue (0, 64, 255) dimmed to (0, 35, 140)
    blue = lambda r, g, b: 110 < b < 170 and r < 30 and g < 60
    pink = lambda r, g, b: r > 180 and 60 < b < 200 and g < 100
    details = lambda: "colours %s\n%s%s" % (sorted(set(colors()), key=lambda c: c[1])[-8:], session.log("player"),
                                            session.log("dock", r"WARN|CRIT|Media"))

    check(session, "shows the album art", lambda: shows(green), details)
    columns, rows = session.drawn_columns()
    dx, dy, _, _ = session.dock_geometry()
    x, y = dx + (columns[0] + columns[-1]) // 2, dy + (rows[0] + rows[-1]) // 2
    session.move_pointer(x, y)
    time.sleep(0.5)
    for button in (1, 5):
        xtest.fake_input(session.display, X.ButtonPress, button)
        xtest.fake_input(session.display, X.ButtonRelease, button)
        session.display.sync()
        if button == 1:
            check(session, "a click pauses", lambda: "PlayPause" in session.log("player"), details)
            check(session, "paused art is dimmed", lambda: shows(dim_green) and not shows(green), details)
    check(session, "scrolling skips to the next track", lambda: "Next" in session.log("player"), details)
    check(session, "shows the art of the next track", lambda: shows(blue), details)
    session.move_pointer(x, max(0, y - 300))
    player.terminate()
    check(session, "shows its own icon when the player quits", lambda: shows(pink) and not shows(blue), details)


SOUND_SINKS = """context.objects = [
    { factory = spa-node-factory args = { factory.name = support.node.driver node.name = Dummy-Driver
      priority.driver = 20000 } }
    { factory = adapter args = { factory.name = support.null-audio-sink node.name = speakers
      node.description = "Test Speakers" media.class = Audio/Sink audio.position = [ FL FR ] } }
    { factory = adapter args = { factory.name = support.null-audio-sink node.name = headphones
      node.description = "Test Headphones" media.class = Audio/Sink audio.position = [ FL FR ] } }
"""


def start_sound(session):
    """Starts a sound server of the session's own: PipeWire with two outputs and no sound
    cards, its PulseAudio server and WirePlumber, which keeps the default output."""
    missing = [p for p in ("pipewire", "pipewire-pulse", "wireplumber", "pactl") if not shutil.which(p)]
    if missing:
        raise RuntimeError("needs %s (packages pipewire, pipewire-pulse, wireplumber, pulseaudio-utils)"
                           % ", ".join(missing))
    pipewire_conf = os.path.join(session.home, "pipewire")
    os.mkdir(pipewire_conf)
    for name in ("client.conf", "pipewire-pulse.conf"):
        shutil.copy("/usr/share/pipewire/" + name, pipewire_conf)
    with open("/usr/share/pipewire/pipewire.conf") as f:
        conf = f.read()
    with open(os.path.join(pipewire_conf, "pipewire.conf"), "w") as f:
        f.write(conf.replace("context.objects = [", SOUND_SINKS, 1))
    # WirePlumber 0.4 reads one folder; without the monitors it leaves the real devices alone
    wireplumber_conf = os.path.join(session.home, "wireplumber")
    shutil.copytree("/usr/share/wireplumber", wireplumber_conf)
    with open(os.path.join(wireplumber_conf, "main.lua.d/51-tests.lua"), "w") as f:
        f.write("alsa_monitor.enabled = false\nv4l2_monitor.enabled = false\nlibcamera_monitor.enabled = false\n")
    with open(os.path.join(wireplumber_conf, "bluetooth.lua.d/51-tests.lua"), "w") as f:
        f.write("bluez_monitor.enabled = false\n")
    env = dict(session.env, PIPEWIRE_CONFIG_DIR=pipewire_conf, WIREPLUMBER_CONFIG_DIR=wireplumber_conf)
    session.spawn(["pipewire"], "pipewire", env=env)
    session.spawn(["wireplumber"], "wireplumber", env=env)
    pulse = session.spawn(["pipewire-pulse"], "pipewire-pulse", env=env)
    if not wait_for(lambda: pactl(session, "get-default-sink") in ("speakers", "headphones")):
        raise RuntimeError("the sound server did not start:\n%s%s%s" % (
            session.log("pipewire"), session.log("wireplumber"), session.log("pipewire-pulse")))
    return pulse, env


def pactl(session, *args):
    result = subprocess.run(["pactl", *args], env=session.env, capture_output=True, text=True)
    return result.stdout.strip() if result.returncode == 0 else None


def sink_volume(session, sink):
    """The volume of an output in percent, or None."""
    match = re.search(r"(\d+)%", pactl(session, "get-sink-volume", sink) or "")
    return int(match.group(1)) if match else None


def volume_docklet(session):
    """The Volume docklet changes the volume of the default output on scrolling, mutes it on a
    click, shows changes made elsewhere, follows a new default output and comes back after
    the sound server restarts."""
    pulse, sound_env = start_sound(session)
    pactl(session, "set-default-sink", "speakers")
    pactl(session, "set-sink-volume", "speakers", "40%")
    pactl(session, "set-sink-volume", "headphones", "60%")
    launchers = os.path.join(session.home, ".config/dudes-dock/dock1/launchers")
    os.makedirs(launchers)
    with open(os.path.join(launchers, "volume.dockitem"), "w") as f:
        f.write("[DudesDockDockItemPreferences]\nLauncher=docklet://volume\n")
    session.start_dock()
    check(session, "dock is drawn", lambda: session.drawn_width() > 0, lambda: "nothing visible")

    def bar():
        """The share of the volume bar that is white, from 0 to 1, or None without a bar."""
        window = session.dock_window()
        if not window:
            return None
        try:
            g = window.get_geometry()
            data = window.composite_name_window_pixmap().get_image(0, 0, g.width, g.height, X.ZPixmap,
                                                                   0xffffffff).data
        except error.XError:
            return None
        pixel = lambda x, y: (data[(y * g.width + x) * 4 + 2], data[(y * g.width + x) * 4 + 1],
                              data[(y * g.width + x) * 4])
        # The tile is the only green on the dock; zoomed while hovered, so find it each time
        green = [(x, y) for y in range(0, g.height, 2) for x in range(0, g.width, 2)
                 if (lambda r, gr, b: gr > r + 40 and gr > b + 40)(*pixel(x, y))]
        if not green:
            return None
        left, right = min(x for x, _ in green), max(x for x, _ in green)
        top, bottom = min(y for _, y in green), max(y for _, y in green)
        # In the 128 units of the icon the tile spans 7 to 121 across and 5 to 117 down,
        # and the bar 30 to 98 across at 96 to 104 down
        unit_x, unit_y = (right - left) / 114, (bottom - top) / 112
        x0, x1 = int(left + (30 - 7 + 2) * unit_x), int(left + (98 - 7 - 2) * unit_x)
        # the row through the middle of the bar, which is only a few pixels high when small
        best = None
        for y in range(int(top + 93 * unit_y), int(top + 97 * unit_y) + 1):
            pixels = [pixel(x, y) for x in range(x0, x1)]
            white = sum(1 for r, gr, b in pixels if min(r, gr, b) > 215)
            track = sum(1 for r, gr, b in pixels if gr > r + 15 or min(r, gr, b) > 215)
            if track >= len(pixels) * 0.8 and white and (best is None or white / len(pixels) > best):
                best = white / len(pixels)
        return best

    near = lambda share: lambda: bar() is not None and abs(bar() - share) < 0.1
    details = lambda: "bar %s, speakers %s%% muted %s, headphones %s%%, default %s\n%s" % (
        bar(), sink_volume(session, "speakers"), pactl(session, "get-sink-mute", "speakers"),
        sink_volume(session, "headphones"), pactl(session, "get-default-sink"),
        session.log("dock", r"WARN|CRIT|Volume")) + "pointer %s popups %s dock %s" % (
        (lambda q: (q.root_x, q.root_y))(session.root.query_pointer()), session.popups(), session.dock_geometry())

    check(session, "shows the volume", near(0.4), details)
    columns, rows = session.drawn_columns()
    dx, dy, _, _ = session.dock_geometry()
    x, y = dx + (columns[0] + columns[-1]) // 2, dy + (rows[0] + rows[-1]) // 2
    session.move_pointer(x, y)
    time.sleep(0.5)

    def press(button, times=1):
        for _ in range(times):
            # the nested X server's pointer follows the real one over its window
            session.move_pointer(x, y)
            xtest.fake_input(session.display, X.ButtonPress, button)
            xtest.fake_input(session.display, X.ButtonRelease, button)
            session.display.sync()
            time.sleep(0.2)

    press(4)
    check(session, "scrolling up raises the volume by 5%", lambda: sink_volume(session, "speakers") == 45, details)
    press(5, 3)
    check(session, "scrolling down lowers it", lambda: sink_volume(session, "speakers") == 30, details)
    press(1)
    check(session, "a click mutes", lambda: pactl(session, "get-sink-mute", "speakers") == "Mute: yes", details)
    press(1)
    check(session, "another click unmutes", lambda: pactl(session, "get-sink-mute", "speakers") == "Mute: no",
          details)
    pactl(session, "set-sink-volume", "speakers", "80%")
    check(session, "shows a volume changed elsewhere", near(0.8), details)
    pactl(session, "set-default-sink", "headphones")
    check(session, "shows the new default output", near(0.6), details)
    press(4)
    check(session, "changes the new default output", lambda: sink_volume(session, "headphones") == 65
          and sink_volume(session, "speakers") == 80, details)

    # A restart of the sound server, e.g. after an update
    pulse.terminate()
    pulse.wait()
    check(session, "shows no volume without a sound server", lambda: bar() is None, details)
    session.spawn(["pipewire-pulse"], "pipewire-pulse-2", env=sound_env)
    check(session, "shows the volume again after the restart", near(0.65), details)
    press(5)
    check(session, "changes the volume after the restart", lambda: sink_volume(session, "headphones") == 60, details)
    session.move_pointer(x, max(0, y - 300))


def drives_docklet(session):
    """Without a removable drive the Drives docklet is dimmed, and a click shows its menu
    instead of opening anything."""
    launchers = os.path.join(session.home, ".config/dudes-dock/dock1/launchers")
    os.makedirs(launchers)
    with open(os.path.join(launchers, "drives.dockitem"), "w") as f:
        f.write("[DudesDockDockItemPreferences]\nLauncher=docklet://drives\n")
    session.start_dock()
    check(session, "dock is drawn", lambda: session.drawn_width() > 0, lambda: "nothing visible")

    def colors():
        window = session.dock_window()
        if not window:
            return []
        try:
            g = window.get_geometry()
            data = window.composite_name_window_pixmap().get_image(0, 0, g.width, g.height, X.ZPixmap,
                                                                   0xffffffff).data
        except error.XError:
            return []
        return [(data[i + 2], data[i + 1], data[i]) for i in range(0, len(data), 16)]

    # The indigo tile is (79, 90, 216) in the middle, dimmed it stays below 130 blue
    bright = lambda: any(b > 170 and r < 140 and b > r + 60 for r, g, b in colors())
    dimmed = lambda: any(b > r + 30 and b < 130 for r, g, b in colors())
    check(session, "is dimmed without drives", lambda: dimmed() and not bright(),
          lambda: "colours %s" % sorted(set(colors()), key=lambda c: c[2])[-8:])

    columns, rows = session.drawn_columns()
    dx, dy, _, _ = session.dock_geometry()
    x, y = dx + (columns[0] + columns[-1]) // 2, dy + (rows[0] + rows[-1]) // 2
    session.move_pointer(x, y)
    time.sleep(0.5)
    session.move_pointer(x, y)
    xtest.fake_input(session.display, X.ButtonPress, 1)
    xtest.fake_input(session.display, X.ButtonRelease, 1)
    session.display.sync()
    def menu_shown():
        kind = session.display.intern_atom("_NET_WM_WINDOW_TYPE_POPUP_MENU")
        for child in session.root.query_tree().children:
            try:
                if (kind in (session.prop(child, "_NET_WM_WINDOW_TYPE") or [])
                        and child.get_attributes().map_state == X.IsViewable):
                    return True
            except error.XError:
                pass
        return False

    check(session, "a click shows the menu", menu_shown, lambda: session.log("dock", r"WARN|CRIT|Drives"))
    xtest.fake_input(session.display, X.KeyPress, session.display.keysym_to_keycode(XK.XK_Escape))
    xtest.fake_input(session.display, X.KeyRelease, session.display.keysym_to_keycode(XK.XK_Escape))
    session.display.sync()


def keep_awake_docklet(session):
    """The Keep Awake docklet asks the session manager to keep the computer awake on a
    click and lets go on the next one; the menu turns it on for a while."""
    manager = session.spawn([sys.executable, HERE + "/session_manager.py"], "manager")
    if not wait_for(lambda: "ready" in session.log("manager")):
        raise RuntimeError("the test session manager did not start:\n" + session.log("manager"))
    launchers = os.path.join(session.home, ".config/dudes-dock/dock1/launchers")
    os.makedirs(launchers)
    with open(os.path.join(launchers, "keepawake.dockitem"), "w") as f:
        f.write("[DudesDockDockItemPreferences]\nLauncher=docklet://keepawake\n")
    session.start_dock()
    check(session, "dock is drawn", lambda: session.drawn_width() > 0, lambda: "nothing visible")

    def colors():
        window = session.dock_window()
        if not window:
            return []
        try:
            g = window.get_geometry()
            data = window.composite_name_window_pixmap().get_image(0, 0, g.width, g.height, X.ZPixmap,
                                                                   0xffffffff).data
        except error.XError:
            return []
        return [(data[i + 2], data[i + 1], data[i]) for i in range(0, len(data), 16)]

    # The brown tile is (160, 97, 47) in the middle, dimmed it stays below 120 red
    bright = lambda: any(r > 140 and r > b + 70 and g < r - 30 for r, g, b in colors())
    dimmed = lambda: any(60 < r < 120 and r > b + 25 for r, g, b in colors())
    details = lambda: "colours %s\n%s%s" % (sorted(set(colors()), key=lambda c: c[0])[-6:], session.log("manager"),
                                            session.log("dock", r"WARN|CRIT|Keep"))
    calls = lambda word: session.log("manager").count(word)

    check(session, "is dimmed while off", lambda: dimmed() and not bright(), details)
    columns, rows = session.drawn_columns()
    dx, dy, _, _ = session.dock_geometry()
    x, y = dx + (columns[0] + columns[-1]) // 2, dy + (rows[0] + rows[-1]) // 2

    def press(button):
        session.move_pointer(x, y)
        xtest.fake_input(session.display, X.ButtonPress, button)
        xtest.fake_input(session.display, X.ButtonRelease, button)
        session.display.sync()

    def keys(*names):
        for name in names:
            code = session.display.keysym_to_keycode(XK.string_to_keysym(name))
            xtest.fake_input(session.display, X.KeyPress, code)
            xtest.fake_input(session.display, X.KeyRelease, code)
            session.display.sync()
            time.sleep(0.3)

    session.move_pointer(x, y)
    time.sleep(0.5)
    press(1)
    # IDLE (8) and SUSPEND (4)
    check(session, "a click keeps the computer awake", lambda: "Inhibit flags=12 cookie=1" in session.log("manager"),
          details)
    check(session, "is bright while on", bright, details)
    press(1)
    check(session, "another click lets it sleep again", lambda: "Uninhibit cookie=1" in session.log("manager"),
          details)
    check(session, "is dimmed again", lambda: dimmed() and not bright(), details)

    # The menu: the check item, a separator, then "For 30 minutes"
    press(3)
    time.sleep(1)
    keys("Down", "Down", "Return")
    check(session, "the menu keeps it awake for a while", lambda: "cookie=2" in session.log("manager"), details)
    press(3)
    time.sleep(1)
    keys("Down", "Return")
    check(session, "the menu turns it off", lambda: "Uninhibit cookie=2" in session.log("manager")
          and calls("Inhibit flags") == 2, details)
    session.move_pointer(x, max(0, y - 300))


NET_ROUTE = ("Iface\tDestination\tGateway \tFlags\tRefCnt\tUse\tMetric\tMask\t\tMTU\tWindow\tIRTT\n"
             "eth9\t00000000\t0101A8C0\t0003\t0\t0\t100\t00000000\t0\t0\t0\n"
             "eth9\t0001A8C0\t00000000\t0001\t0\t0\t100\t00FFFFFF\t0\t0\t0\n")
NET_DEV = ("Inter-|   Receive                                                |  Transmit\n"
           " face |bytes    packets errs drop fifo frame compressed multicast|bytes    packets errs drop fifo colls"
           " carrier compressed\n"
           "    lo: 99999999 5 0 0 0 0 0 0 99999999 5 0 0 0 0 0 0\n"
           "  eth9: %i 100 0 0 0 0 0 0 %i 100 0 0 0 0 0 0\n")


def network_docklet(session):
    """The Network Monitor docklet draws the traffic of the interface with the default
    route, and is dimmed while there is none. It reads the test's own /proc/net files."""
    proc_net = os.path.join(session.home, "proc-net")
    os.mkdir(proc_net)

    def write(name, text):
        # replaced in one go, so the dock never reads half a file
        with open(os.path.join(proc_net, name + ".new"), "w") as f:
            f.write(text)
        os.replace(os.path.join(proc_net, name + ".new"), os.path.join(proc_net, name))

    counters = [1000000, 500000]
    write("route", NET_ROUTE)
    write("dev", NET_DEV % tuple(counters))
    launchers = os.path.join(session.home, ".config/dudes-dock/dock1/launchers")
    os.makedirs(launchers)
    with open(os.path.join(launchers, "network.dockitem"), "w") as f:
        f.write("[DudesDockDockItemPreferences]\nLauncher=docklet://network\n")
    session.env["DUDES_DOCK_TEST_PROC_NET"] = proc_net
    session.start_dock()
    check(session, "dock is drawn", lambda: session.drawn_width() > 0, lambda: "nothing visible")

    def tile():
        """The pixels of the tile, as rows of (red, green, blue), found by its cyan."""
        window = session.dock_window()
        if not window:
            return []
        try:
            g = window.get_geometry()
            data = window.composite_name_window_pixmap().get_image(0, 0, g.width, g.height, X.ZPixmap,
                                                                   0xffffffff).data
        except error.XError:
            return []
        pixel = lambda x, y: (data[(y * g.width + x) * 4 + 2], data[(y * g.width + x) * 4 + 1],
                              data[(y * g.width + x) * 4])
        cyan = [(x, y) for y in range(0, g.height, 2) for x in range(0, g.width, 2)
                if (lambda r, gr, b: b > r + 50 and gr > r + 30)(*pixel(x, y))]
        if not cyan:
            return []
        left, right = min(x for x, _ in cyan), max(x for x, _ in cyan)
        top, bottom = min(y for _, y in cyan), max(y for _, y in cyan)
        return [[pixel(x, y) for x in range(left, right + 1)] for y in range(top, bottom + 1)]

    def upper_half(test):
        """How many pixels in the upper half of the graph pass the test."""
        rows = tile()
        # the graph spans 34 to 96 of the 112 units the tile is high
        top, bottom = len(rows) * 30 // 112, len(rows) * 62 // 112
        return sum(1 for row in rows[top:bottom] for p in row if test(*p))

    def above_baseline(test):
        """How many pixels above the bottom line of the graph pass the test."""
        rows = tile()
        # the bottom line runs at 89 of the 112 units the tile is high
        return sum(1 for row in rows[:len(rows) * 80 // 112] for p in row if test(*p))

    white = lambda r, g, b: min(r, g, b) > 220
    amber = lambda r, g, b: r > 220 and 170 < g < 230 and b < 160
    bright = lambda: any(b > 180 and b > r + 80 for row in tile() for r, g, b in row)
    details = lambda: "white %i amber %i bright %s\n%s" % (upper_half(white), above_baseline(amber), bright(),
                                                          session.log("dock", r"WARN|CRIT|Network"))

    check(session, "a quiet connection draws a flat graph", lambda: bright() and upper_half(white) == 0
          and above_baseline(amber) == 0, details)

    # 300 kB/s down and 120 kB/s up, written every 0.2 s
    stop = []

    def traffic():
        while not stop:
            counters[0] += 60000
            counters[1] += 24000
            write("dev", NET_DEV % tuple(counters))
            time.sleep(0.2)

    import threading
    thread = threading.Thread(target=traffic, daemon=True)
    thread.start()
    try:
        check(session, "draws the download", lambda: upper_half(white) > 20, details)
        check(session, "draws the upload", lambda: above_baseline(amber) > 20, details)
    finally:
        stop.append(True)
        thread.join()

    write("route", NET_ROUTE.split("\n")[0] + "\n")
    check(session, "is dimmed without a connection", lambda: tile() == [] or not bright(), details)


def timer_docklet(session):
    """The Timer docklet counts down, stands still while paused, sends a notification when
    the time is up and takes it back when dismissed. A minute lasts a second here."""
    notifications = session.spawn([sys.executable, HERE + "/notifications.py"], "notifications")
    if not wait_for(lambda: "ready" in session.log("notifications")):
        raise RuntimeError("the test notification server did not start:\n" + session.log("notifications"))
    launchers = os.path.join(session.home, ".config/dudes-dock/dock1/launchers")
    os.makedirs(launchers)
    with open(os.path.join(launchers, "timer.dockitem"), "w") as f:
        f.write("[DudesDockDockItemPreferences]\nLauncher=docklet://timer\n")
    session.env["DUDES_DOCK_TEST_TIMER_SECONDS"] = "1"
    session.start_dock()
    check(session, "dock is drawn", lambda: session.drawn_width() > 0, lambda: "nothing visible")

    columns, rows = session.drawn_columns()
    dx, dy, _, _ = session.dock_geometry()
    x, y = dx + (columns[0] + columns[-1]) // 2, dy + (rows[0] + rows[-1]) // 2
    log = lambda: session.log("notifications")
    details = lambda: log() + session.log("dock", r"WARN|CRIT|Timer")

    def press(button):
        session.move_pointer(x, y)
        xtest.fake_input(session.display, X.ButtonPress, button)
        xtest.fake_input(session.display, X.ButtonRelease, button)
        session.display.sync()
        time.sleep(0.3)

    def keys(*names):
        for name in names:
            code = session.display.keysym_to_keycode(XK.string_to_keysym(name))
            xtest.fake_input(session.display, X.KeyPress, code)
            xtest.fake_input(session.display, X.KeyRelease, code)
            session.display.sync()
            time.sleep(0.3)

    session.move_pointer(x, y)
    time.sleep(0.5)
    # The menu of an idle timer: "1 Minute", then "5 Minutes"
    press(3)
    time.sleep(1)
    keys("Down", "Down", "Return")
    started = time.monotonic()
    press(1)
    time.sleep(7)
    check(session, "a paused timer doesn't run out", lambda: "Notify" not in log() and time.monotonic() - started > 8,
          details)
    press(1)
    check(session, "the resumed timer runs out", lambda: "Notify id=1 summary=Time is up" in log(), details)
    check(session, "the notification says how long it ran", lambda: "5 minutes" in log(), details)
    press(1)
    check(session, "a click dismisses it", lambda: "Close id=1" in log(), details)
    session.move_pointer(x, max(0, y - 300))


def workspaces_docklet(session):
    """The Workspaces docklet goes to the next workspace on a click, back and forth on
    scrolling without wrapping around, and to the one picked in its menu."""
    launchers = os.path.join(session.home, ".config/dudes-dock/dock1/launchers")
    os.makedirs(launchers)
    with open(os.path.join(launchers, "workspaces.dockitem"), "w") as f:
        f.write("[DudesDockDockItemPreferences]\nLauncher=docklet://workspaces\n")
    session.start_dock()
    check(session, "dock is drawn", lambda: session.drawn_width() > 0, lambda: "nothing visible")

    current = lambda: (session.prop(session.root, "_NET_CURRENT_DESKTOP") or [None])[0]
    count = (session.prop(session.root, "_NET_NUMBER_OF_DESKTOPS") or [0])[0]
    if count < 3:
        raise RuntimeError("the window manager has %i workspaces, the test needs 3 or more" % count)
    details = lambda: "on workspace %s of %i\n%s" % (current(), count, session.log("dock", r"WARN|CRIT|Workspace"))

    columns, rows = session.drawn_columns()
    dx, dy, _, _ = session.dock_geometry()
    x, y = dx + (columns[0] + columns[-1]) // 2, dy + (rows[0] + rows[-1]) // 2

    def press(button, times=1):
        for _ in range(times):
            session.move_pointer(x, y)
            xtest.fake_input(session.display, X.ButtonPress, button)
            xtest.fake_input(session.display, X.ButtonRelease, button)
            session.display.sync()
            time.sleep(0.4)

    session.move_pointer(x, y)
    time.sleep(0.5)
    check(session, "starts on the first workspace", lambda: current() == 0, details)
    press(1)
    check(session, "a click goes to the next workspace", lambda: current() == 1, details)
    press(5)
    check(session, "scrolling down goes further", lambda: current() == 2, details)
    press(4, 3)
    check(session, "scrolling up stops at the first one", lambda: current() == 0, details)

    # The menu lists the workspaces in order
    press(3)
    time.sleep(1)
    for _ in range(count):
        for kind in (X.KeyPress, X.KeyRelease):
            xtest.fake_input(session.display, kind, session.display.keysym_to_keycode(XK.XK_Down))
        session.display.sync()
        time.sleep(0.2)
    for kind in (X.KeyPress, X.KeyRelease):
        xtest.fake_input(session.display, kind, session.display.keysym_to_keycode(XK.XK_Return))
    session.display.sync()
    check(session, "the menu goes to the last workspace", lambda: current() == count - 1, details)
    press(1)
    check(session, "a click on the last one goes back to the first", lambda: current() == 0, details)
    session.move_pointer(x, max(0, y - 300))


def power_docklet(session):
    """The Power docklet's menu asks the desktop to lock the screen, log out (with its
    confirmation), suspend, restart and shut down. Everything it talks to is a fake:
    the session services on the test's bus, logind on a "system" bus of its own."""
    config = os.path.join(session.home, "bus.conf")
    system_bus = subprocess.Popen(["dbus-daemon", "--config-file=" + config, "--print-address", "--nofork"],
                                  env=session.env, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, text=True)
    session.procs.append(system_bus)
    session.env["DBUS_SYSTEM_BUS_ADDRESS"] = system_bus.stdout.readline().strip()
    services = [session.spawn([sys.executable, HERE + "/session_manager.py", "--screensaver"], "manager"),
                session.spawn([sys.executable, HERE + "/login1.py"], "login1")]
    if not wait_for(lambda: "ready" in session.log("manager") and "ready" in session.log("login1")):
        raise RuntimeError("the test services did not start:\n" + session.log("manager") + session.log("login1"))
    launchers = os.path.join(session.home, ".config/dudes-dock/dock1/launchers")
    os.makedirs(launchers)
    with open(os.path.join(launchers, "power.dockitem"), "w") as f:
        f.write("[DudesDockDockItemPreferences]\nLauncher=docklet://power\n")
    session.start_dock()
    check(session, "dock is drawn", lambda: session.drawn_width() > 0, lambda: "nothing visible")
    check(session, "asks whether suspending works", lambda: "CanSuspend" in session.log("login1"),
          lambda: session.log("login1") + session.log("dock", r"WARN|CRIT|Power"))

    columns, rows = session.drawn_columns()
    dx, dy, _, _ = session.dock_geometry()
    x, y = dx + (columns[0] + columns[-1]) // 2, dy + (rows[0] + rows[-1]) // 2
    calls = lambda: session.log("manager") + session.log("login1")
    details = lambda: calls() + session.log("dock", r"WARN|CRIT|Power")

    def choose(position):
        """Opens the menu with a left click and picks the item at the position, counted from 1."""
        session.move_pointer(x, y)
        xtest.fake_input(session.display, X.ButtonPress, 1)
        xtest.fake_input(session.display, X.ButtonRelease, 1)
        session.display.sync()
        time.sleep(1)
        for key in [XK.XK_Down] * position + [XK.XK_Return]:
            for kind in (X.KeyPress, X.KeyRelease):
                xtest.fake_input(session.display, kind, session.display.keysym_to_keycode(key))
            session.display.sync()
            time.sleep(0.2)
        time.sleep(0.5)

    session.move_pointer(x, y)
    time.sleep(0.5)
    # Lock Screen, Log Out, (separator), Suspend, Restart, Shut Down
    for position, call, what in ((1, "Lock", "locks the screen"), (2, "Logout mode=0", "logs out with a confirmation"),
                                 (3, "Suspend interactive=True", "suspends"), (4, "Reboot", "restarts"),
                                 (5, "Shutdown", "shuts down")):
        choose(position)
        check(session, "the menu " + what, lambda: call in calls(), details)
    session.move_pointer(x, max(0, y - 300))


def temperature_docklet(session):
    """The CPU Temperature docklet shows the processor's package temperature as a gauge
    from green to red and dims without a sensor. It reads the test's own sensor folder:
    a battery charger without temperatures, coretemp and a fan."""
    hwmon = os.path.join(session.home, "hwmon")
    sensors = {"hwmon0": {"name": "AC"},
               "hwmon1": {"name": "coretemp", "temp1_label": "Package id 0", "temp1_input": "45000",
                          "temp1_crit": "100000", "temp2_label": "Core 0", "temp2_input": "70000"},
               "hwmon2": {"name": "thinkpad", "fan1_input": "2400"}}
    for folder, files in sensors.items():
        os.makedirs(os.path.join(hwmon, folder))
        for name, value in files.items():
            with open(os.path.join(hwmon, folder, name), "w") as f:
                f.write(value + "\n")
    launchers = os.path.join(session.home, ".config/dudes-dock/dock1/launchers")
    os.makedirs(launchers)
    with open(os.path.join(launchers, "temperature.dockitem"), "w") as f:
        f.write("[DudesDockDockItemPreferences]\nLauncher=docklet://temperature\n")
    session.env["DUDES_DOCK_TEST_HWMON"] = hwmon
    session.start_dock()
    check(session, "dock is drawn", lambda: session.drawn_width() > 0, lambda: "nothing visible")

    def colors():
        window = session.dock_window()
        if not window:
            return []
        try:
            g = window.get_geometry()
            data = window.composite_name_window_pixmap().get_image(0, 0, g.width, g.height, X.ZPixmap,
                                                                   0xffffffff).data
        except error.XError:
            return []
        return [(data[i + 2], data[i + 1], data[i]) for i in range(0, len(data), 8)]

    count = lambda test: sum(1 for c in colors() if test(*c))
    green = lambda r, g, b: g > r + 30 and g > b + 60
    red = lambda r, g, b: r > g + 90 and r > b + 90
    details = lambda: "green %i red %i\n%s" % (count(green), count(red), session.log("dock", r"WARN|CRIT|Temperature"))

    # 45 degrees of the package, not the 70 of the core, which would be orange
    check(session, "a cool processor shows a green gauge", lambda: count(green) > 15 and count(red) == 0, details)
    with open(os.path.join(hwmon, "hwmon1", "temp1_input"), "w") as f:
        f.write("93000\n")
    check(session, "a hot one a red gauge", lambda: count(red) > 15 and count(green) == 0, details)
    shutil.rmtree(os.path.join(hwmon, "hwmon1"))
    check(session, "without a sensor it is dimmed", lambda: count(red) == 0 and count(green) == 0
          and session.drawn_width() > 0, details)


def theme_editor(session):
    """Editing a shipped theme makes a copy, the dock shows the changes while editing,
    undoing them goes back, and the shipped theme stays as it is."""
    themes = os.path.join(session.home, ".local/share/dudes-dock/themes")
    shipped = os.path.join(themes, "Dudes_Style")
    shutil.copytree(TOP + "/data/themes/Dudes_Style", shipped)
    with open(os.path.join(shipped, "dock.theme")) as f:
        original = f.read()
    # Read-only like the themes in /usr/share
    os.chmod(os.path.join(shipped, "dock.theme"), 0o444)
    os.chmod(shipped, 0o555)
    copy = os.path.join(themes, "Dudes_Style_Custom", "dock.theme")
    try:
        session.set("theme", "'Dudes_Style'")
        session.start_dock()
        check(session, "dock is drawn", lambda: session.drawn_width() > 0, lambda: "nothing visible")
        height = lambda: len(session.drawn_columns()[1])
        start_height = height()
        session.spawn([os.environ.get("DUDES_DOCK", TOP + "/src/dudes-dock"), "--preferences"], "preferences")
        time.sleep(3)

        def key(name, modifier=None):
            code = session.display.keysym_to_keycode(XK.string_to_keysym(name))
            if modifier:
                mod = session.display.keysym_to_keycode(XK.string_to_keysym(modifier))
                xtest.fake_input(session.display, X.KeyPress, mod)
            xtest.fake_input(session.display, X.KeyPress, code)
            xtest.fake_input(session.display, X.KeyRelease, code)
            if modifier:
                xtest.fake_input(session.display, X.KeyRelease, mod)
            session.display.sync()
            time.sleep(0.4)

        def read(path):
            try:
                with open(path) as f:
                    return f.read()
            except OSError:
                return ""

        key("e", "Alt_L")
        time.sleep(1)
        key("Return")
        check(session, "editing a shipped theme makes a copy", lambda: "LineWidth=0" in read(copy)
              and session.get("theme") == "'Dudes_Style_Custom'",
              lambda: "theme %s, copy:\n%s" % (session.get("theme"), read(copy)[:300]))
        if session.failures:
            return
        time.sleep(1)
        # Tab stops at each row and at its control: past the menu button, the four colours
        # and three sliders of the background and two of the spacing to "Below the icons",
        # then four steps up
        for _ in range(19):
            key("Tab")
        for _ in range(4):
            key("Right")
        check(session, "a change is saved to the copy", lambda: "BottomPadding=3\n" in read(copy),
              lambda: [l for l in read(copy).splitlines() if "Padding=" in l])
        # The icons move up by 2 tenths of the icon size
        check(session, "the dock shows the change", lambda: height() > start_height + 5,
              lambda: "dock is %i rows high, was %i" % (height(), start_height))
        key("u", "Alt_L")
        check(session, "undoing the changes restores the theme", lambda: "BottomPadding=1\n" in read(copy),
              lambda: [l for l in read(copy).splitlines() if "Padding=" in l])
        check(session, "the dock shows the theme as it was", lambda: height() == start_height,
              lambda: "dock is %i rows high, was %i" % (height(), start_height))
        check(session, "the shipped theme stays as it is", lambda: read(os.path.join(shipped, "dock.theme")) == original,
              lambda: read(os.path.join(shipped, "dock.theme"))[:400])
    finally:
        os.chmod(shipped, 0o755)


def theme_zoom(session):
    """Picking a theme takes over its zoom; starting the dock keeps the dock's own zoom."""
    themes = os.path.join(session.home, ".local/share/dudes-dock/themes")
    for name, enabled, percent in (("Zoom_On", "true", 170), ("Zoom_Off", "false", 130)):
        os.makedirs(os.path.join(themes, name))
        with open(os.path.join(themes, name, "dock.theme"), "w") as f:
            f.write("[DudesDockTheme]\nTopRoundness=4\n\n[DudesDockDockTheme]\nZoomEnabled=%s\nZoomPercent=%i\n"
                    % (enabled, percent))
    session.set("theme", "'Zoom_Off'")
    session.set("zoom-enabled", "true")
    session.set("zoom-percent", "120")
    session.start_dock()
    check(session, "dock is drawn", lambda: session.drawn_width() > 0, lambda: "nothing visible")

    def zoom():
        return session.get("zoom-enabled"), session.get("zoom-percent")

    check(session, "starting keeps the dock's zoom", lambda: zoom() == ("true", "120"), lambda: "zoom %s" % (zoom(),))
    session.set("theme", "'Zoom_On'")
    check(session, "picking a theme takes over its zoom", lambda: zoom() == ("true", "170"),
          lambda: "zoom %s" % (zoom(),))
    session.set("theme", "'Zoom_Off'")
    check(session, "picking another theme takes over its zoom", lambda: zoom() == ("false", "130"),
          lambda: "zoom %s" % (zoom(),))
    session.set("zoom-percent", "180")
    check(session, "zoom can still be changed afterwards", lambda: zoom() == ("false", "180"),
          lambda: "zoom %s" % (zoom(),))


def preferences_window(session):
    """The preferences window opens (its layout is only checked when it is built) and the dock keeps running."""
    session.start_dock()
    check(session, "dock is drawn", lambda: session.drawn_width() > 0, lambda: "nothing visible")
    session.spawn([os.environ.get("DUDES_DOCK", TOP + "/src/dudes-dock"), "--preferences"], "preferences")

    def window():
        for child in session.root.query_tree().children:
            try:
                g = child.get_geometry()
                if ("dudes-dock" in (child.get_wm_class() or ()) and g.width > 600 and g.height > 400
                        and child.get_attributes().map_state == X.IsViewable):
                    return g.width, g.height
            except error.XError:
                pass
        return None

    check(session, "preferences window is shown", lambda: window() is not None,
          lambda: "no window\n" + session.log("dock", r"WARN|CRIT|rror"))


def debug_info(session):
    """dudes-dock --debug-info prints a report from the running dock: versions, settings,
    items and the latest warnings, with the home folder written as "~". Without a running
    dock it says so."""
    dock = os.environ.get("DUDES_DOCK", TOP + "/src/dudes-dock")

    def report(name):
        proc = session.spawn([dock, "--debug-info"], name)
        proc.wait(20)
        with open(os.path.join(session.home, name + ".log"), errors="replace") as f:
            return proc.returncode, f.read()

    code, text = report("not-running")
    check(session, "without a dock it says it is not running", lambda: code == 1 and "not running" in text,
          lambda: "exit %s:\n%s" % (code, text))

    # A theme that doesn't exist makes a warning, a theme folder in the home folder a path there
    theme = os.path.join(session.home, ".local/share/dudes-dock/themes/Mine")
    os.makedirs(theme)
    shutil.copy(TOP + "/data/themes/Dudes_Style/dock.theme", theme)
    session.start_dock()
    check(session, "dock is drawn", lambda: session.drawn_width() > 0, lambda: "nothing visible")
    session.set("theme", "'Missing'")
    time.sleep(1)
    session.set("theme", "'Mine'")
    time.sleep(1)

    code, text = report("info")
    for part in ("Dudes Dock ", "System: ", "GTK ", "Monitor 1: ", 'Dock "dock1"', "  theme: 'Mine'",
                 "  icon-size: ", "theme folder: ~/.local/share/dudes-dock/themes/Mine",
                 "Recent warnings and errors:", "Missing not found, falling back to Dudes_Style"):
        check(session, "report has %r" % part, lambda: code == 0 and part in text,
              lambda: "exit %s:\n%s" % (code, text))
    check(session, "report has no home folder", lambda: session.home not in text, lambda: text)


def language(session):
    """The language setting shows the dock in another language than the desktop's, without
    passing it on in the environment to the applications the dock starts."""
    locale = os.path.join(session.home, "locale")
    os.makedirs(os.path.join(locale, "de", "LC_MESSAGES"))
    shutil.copy(TOP + "/po/de.gmo", os.path.join(locale, "de", "LC_MESSAGES", "dudes-dock.mo"))
    # An English desktop; in the C locale gettext translates nothing at all
    available = subprocess.run(["locale", "-a"], capture_output=True, text=True).stdout.split()
    if "en_US.utf8" not in available:
        check(session, "skipped: the en_US.UTF-8 locale is not installed", lambda: True, lambda: "")
        return
    session.env.update(DUDES_DOCK_TEST_LOCALE_DIR=locale, LANG="en_US.UTF-8")
    subprocess.run(["gsettings", "set", "io.github.dudewayne.dudesdock", "language", "'de'"],
                   env=session.env, check=True)
    session.start_dock()
    check(session, "dock is drawn", lambda: session.drawn_width() > 0, lambda: "nothing visible")
    session.spawn([os.environ.get("DUDES_DOCK", TOP + "/src/dudes-dock"), "--preferences"], "preferences")

    def titles(window=None, depth=0):
        """The titles of the windows, also inside of the window manager's frames."""
        names = []
        for child in (window or session.root).query_tree().children:
            try:
                name = session.prop(child, "_NET_WM_NAME")
                if name:
                    names.append(bytes(name).decode(errors="replace"))
                if depth < 2:
                    names += titles(child, depth + 1)
            except error.XError:
                pass
        return names

    check(session, "the preferences are in German", lambda: "Dudes Dock – Einstellungen" in titles(),
          lambda: "window titles: %s\n%s" % (titles(), session.log("dock", r"WARN|CRIT|anguage")))
    with open("/proc/%i/environ" % session.dock.pid, "rb") as f:
        environment = f.read().split(b"\0")
    check(session, "the environment has no LANGUAGE", lambda: not any(v.startswith(b"LANGUAGE=") for v in environment),
          lambda: "LANGUAGE is set")


# Item files and a theme as Dudes Dock 1.2 wrote them, with the group names of the Plank and Docky namespaces
OLD_ITEMS = {
    "applications.dockitem": "[PlankDockItemPreferences]\nLauncher=docklet://applications\n",
    "clock.dockitem": "[PlankDockItemPreferences]\nLauncher=docklet://clock\n\n"
                      "[DockyClockPreferences]\nShowMilitary=true\nShowDigital=true\nShowDate=false\n",
    "clippy.dockitem": "[PlankDockItemPreferences]\nLauncher=docklet://clippy\n\n"
                       "[DockyClippyPreferences]\nMaxEntries=7\nTrackMouseSelections=false\n",
    "trash.dockitem": "[PlankDockItemPreferences]\nLauncher=docklet://trash\n",
    "desktop.dockitem": "[PlankItemsDockItemPreferences]\nLauncher=docklet://desktop\n",
}
OLD_THEME = "[PlankTheme]\nTopRoundness=9\n\n[PlankDockTheme]\nItemPadding=6\nIndicatorSize=5\n"


def upgrade(session):
    """Item files and themes of Dudes Dock 1.2 still work and are saved with the new group names."""
    launchers = os.path.join(session.home, ".config/dudes-dock/dock1/launchers")
    os.makedirs(launchers)
    for name, content in OLD_ITEMS.items():
        with open(os.path.join(launchers, name), "w") as f:
            f.write(content)
    theme = os.path.join(session.home, ".local/share/dudes-dock/themes/Old")
    os.makedirs(theme)
    with open(os.path.join(theme, "dock.theme"), "w") as f:
        f.write(OLD_THEME)
    items = "[%s]" % ", ".join("'%s'" % n for n in OLD_ITEMS)
    session.set("dock-items", items)
    session.set("theme", "'Old'")

    def read(path):
        try:
            with open(path) as f:
                return f.read()
        except OSError:
            return ""

    def files_converted():
        texts = [read(os.path.join(launchers, n)) for n in OLD_ITEMS]
        return all("[DudesDockDockItemPreferences]" in t and "Plank" not in t.replace("by Plank", "") for t in texts)

    for run in ("first start", "second start"):
        session.start_dock()
        check(session, "%s: dock is drawn" % run, lambda: session.drawn_width() > 0, lambda: "nothing visible")
        width = session.drawn_width()
        check(session, "%s: item files saved with the new group names" % run, files_converted,
              lambda: "\n".join("%s: %s" % (n, read(os.path.join(launchers, n))) for n in OLD_ITEMS))
        check(session, "%s: all items are still on the dock" % run,
              lambda: session.get("dock-items") == items and all(os.path.exists(os.path.join(launchers, n))
                                                                  for n in OLD_ITEMS),
              lambda: "dock-items %s, files %s" % (session.get("dock-items"), sorted(os.listdir(launchers))))
        clock, clippy = read(os.path.join(launchers, "clock.dockitem")), read(os.path.join(launchers, "clippy.dockitem"))
        check(session, "%s: docklet settings are kept" % run,
              lambda: "[DudesDockClockPreferences]" in clock and "ShowDigital=true" in clock
              and "[DudesDockClippyPreferences]" in clippy and "MaxEntries=7" in clippy,
              lambda: clock + clippy)
        check(session, "%s: old theme is read and saved with the new group names" % run,
              lambda: "[DudesDockTheme]" in read(os.path.join(theme, "dock.theme"))
              and "TopRoundness=9" in read(os.path.join(theme, "dock.theme"))
              and "ItemPadding=6" in read(os.path.join(theme, "dock.theme")),
              lambda: read(os.path.join(theme, "dock.theme")))
        if run == "first start":
            first_width = width
            session.dock.terminate()
            session.dock.wait(5)
        else:
            check(session, "second start: dock is as wide as before", lambda: session.drawn_width() == first_width,
                  lambda: "%ipx, before %ipx" % (session.drawn_width(), first_width))


SCENARIOS = [("bamf " + b, running_app, (b,), "xephyr") for b in ("available", "late", "missing")]
SCENARIOS += [("upgrade from 1.2", upgrade, (), "xephyr")]
SCENARIOS += [("popup style follows the theme", popup_style, (), "xephyr")]
SCENARIOS += [("theme name of 1.3", old_theme_name, (), "xephyr")]
SCENARIOS += [("Gtk+ theme dropped", gtk_theme_dropped, (), "xephyr")]
SCENARIOS += [("Default theme dropped", default_theme_dropped, (False,), "xephyr")]
SCENARIOS += [("own Default theme kept", default_theme_dropped, (True,), "xephyr")]
SCENARIOS += [("theme sets the zoom", theme_zoom, (), "xephyr")]
SCENARIOS += [("theme editor", theme_editor, (), "xephyr")]
SCENARIOS += [("media player docklet", media_player, (), "xephyr")]
SCENARIOS += [("volume docklet", volume_docklet, (), "xephyr")]
SCENARIOS += [("drives docklet", drives_docklet, (), "xephyr")]
SCENARIOS += [("keep awake docklet", keep_awake_docklet, (), "xephyr")]
SCENARIOS += [("network docklet", network_docklet, (), "xephyr")]
SCENARIOS += [("timer docklet", timer_docklet, (), "xephyr")]
SCENARIOS += [("workspaces docklet", workspaces_docklet, (), "xephyr")]
SCENARIOS += [("power docklet", power_docklet, (), "xephyr")]
SCENARIOS += [("temperature docklet", temperature_docklet, (), "xephyr")]
SCENARIOS += [("preferences window", preferences_window, (), "xephyr")]
SCENARIOS += [("debug info", debug_info, (), "xephyr")]
SCENARIOS += [("language", language, (), "xephyr")]
SCENARIOS += [("previews " + ("on" if e else "off"), previews, (e,), "xephyr") for e in (True, False)]
SCENARIOS += [("preview close button", preview_close, (), "xephyr")]
SCENARIOS += [("wrong window class", wrong_window_class, (), "xephyr")]
SCENARIOS += [("resolution %s/%s" % (p, h), resolution, (p, h), "xephyr")
              for h in ("intelligent", "none") for p in ("bottom", "top", "left", "right")]
SCENARIOS += [("panel grows later, " + p, panel_grows, (p,), "xephyr") for p in ("right", "left", "bottom")]
SCENARIOS += [("mistaken panel", panel_mistaken, (), "xephyr")]
SCENARIOS += [("monitors %s/%s/%s" % (p, m, h), monitors, (p, m, h), "xorg")
              for p, m, h in (("bottom", "primary", "intelligent"), ("right", "primary", "intelligent"),
                              ("left", "primary", "intelligent"), ("bottom", "external", "intelligent"),
                              ("bottom", "internal", "intelligent"), ("bottom", "primary", "none"))]
SCENARIOS += [("monitors bottom/primary/intelligent, size per monitor", monitors,
               ("bottom", "primary", "intelligent", True), "xorg")]


def start_session(server, first_display=10, attempts=3):
    """Starts a session, retrying since the nested X server occasionally fails to start on CI."""
    for attempt in range(1, attempts + 1):
        try:
            return Session(server, first_display)
        except RuntimeError as e:
            if attempt == attempts:
                raise
            print("  note: the test session did not start, trying again (%s)" % str(e).strip(), flush=True)
            time.sleep(2)


def run_group(job):
    """Runs scenarios one after another in this process, returns their output and which failed.
    The bamf scenarios share one group since the later ones compare with the first one."""
    index, group, can_run_xorg, require_xorg = job
    output, failed, skipped = io.StringIO(), [], 0
    with contextlib.redirect_stdout(output):
        for name, function, arguments, server in group:
            print(name, flush=True)
            if server == "xorg" and not can_run_xorg:
                if require_xorg:
                    print("  FAIL %s and %s are needed" % (XORG, DUMMY_DRIVER))
                    failed.append(name)
                else:
                    print("  skipped, xserver-xorg-video-dummy is not installed")
                    skipped += 1
                continue
            session = None
            try:
                session = start_session(server, first_display=10 + 10 * index)
                session.failures = 0
                function(session, *arguments)
                if session.dock.poll() is not None:
                    print("  FAIL the dock exited with %i" % session.dock.returncode)
                    session.failures += 1
                if session.failures:
                    failed.append(name)
                    print("--- the dock's log about its position\n" + session.log("dock", r"monitor_geo|DockWindow\.(move|set_size)|WARN|CRIT"))
            except Exception:
                print("  FAIL the scenario stopped with an error:\n" + traceback.format_exc())
                failed.append(name)
            finally:
                if session:
                    session.close()
    return output.getvalue(), failed, skipped


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("-k", metavar="TEXT", default="", help="only run scenarios containing TEXT")
    parser.add_argument("-j", metavar="N", type=int, default=3, help="run up to N scenarios at the same time")
    args = parser.parse_args()
    signal.signal(signal.SIGTERM, lambda *_: sys.exit(143))

    for tool in ("Xephyr", "muffin", "xrandr", "dbus-daemon", "gsettings"):
        if not shutil.which(tool):
            sys.exit("%s is not installed" % tool)
    if not BAMF:
        sys.exit("bamfdaemon is not installed")

    selected = [s for s in SCENARIOS if args.k in s[0]]
    if not selected:
        sys.exit("no scenario contains '%s'" % args.k)
    can_run_xorg = os.path.exists(DUMMY_DRIVER) and os.access(XORG, os.X_OK)
    require_xorg = os.environ.get("DUDES_DOCK_REQUIRE_MONITORS") == "1"

    groups = [[s for s in selected if s[1] is running_app]]
    groups = [g for g in groups if g] + [[s] for s in selected if s[1] is not running_app]
    jobs = [(i, g, can_run_xorg, require_xorg) for i, g in enumerate(groups)]

    failed, skipped = [], 0
    with multiprocessing.get_context("fork").Pool(max(1, args.j)) as pool:
        # in the order of the scenarios, as soon as each is done
        for output, group_failed, group_skipped in pool.imap(run_group, jobs):
            print(output, end="", flush=True)
            failed += group_failed
            skipped += group_skipped

    print("%i of %i scenarios passed%s" % (len(selected) - len(failed) - skipped, len(selected) - skipped,
                                          ", %i skipped" % skipped if skipped else ""))
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
