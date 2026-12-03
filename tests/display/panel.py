#!/usr/bin/env python3
#
#  Copyright (C) 2026 Dudemeister
#
#  This file is part of Dudes Plank and licensed under the GPL version 3 or
#  (at your option) any later version, see COPYING.
#
"""Panel at the bottom which, like a real one, reacts late to screen changes."""
import subprocess, sys

import gi
gi.require_version("Gtk", "3.0")
gi.require_version("GdkX11", "3.0")
from gi.repository import Gdk, GdkX11, GLib, Gtk

HEIGHT = int(sys.argv[1])
DELAY = 700

window = Gtk.Window(title="panel", type_hint=Gdk.WindowTypeHint.DOCK, decorated=False)
screen = window.get_screen()


def place():
    g = screen.get_display().get_monitor(0).get_geometry()
    scale = window.get_scale_factor()
    window.set_size_request(g.width, HEIGHT)
    window.resize(g.width, HEIGHT)
    window.move(g.x, g.y + g.height - HEIGHT)
    strut = [0, 0, 0, HEIGHT * scale, 0, 0, 0, 0, 0, 0, 0, g.width * scale - 1]
    subprocess.run(["xprop", "-id", str(window.get_window().get_xid()), "-f", "_NET_WM_STRUT_PARTIAL", "32c",
                    "-set", "_NET_WM_STRUT_PARTIAL", ",".join(map(str, strut))])
    return False


window.realize()
place()
window.show_all()
screen.connect("monitors-changed", lambda *_: GLib.timeout_add(DELAY, place))
window.connect("notify::scale-factor", lambda *_: GLib.timeout_add(DELAY, place))
Gtk.main()
