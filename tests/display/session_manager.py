#!/usr/bin/env python3
#
#  Copyright (C) 2026 Dudemeister
#
#  This file is part of Dudes Dock and licensed under the GPL version 3 or
#  (at your option) any later version, see COPYING.
#
"""A session manager for the tests: answers the inhibit calls of GTK like the one of
Cinnamon or GNOME (org.gnome.SessionManager) and prints every call it gets, e.g.
"Inhibit flags=12 cookie=1" and "Uninhibit cookie=1"."""
from gi.repository import Gio, GLib

NAME = "org.gnome.SessionManager"
PATH = "/org/gnome/SessionManager"
XML = """<node>
  <interface name="org.gnome.SessionManager">
    <method name="Inhibit">
      <arg type="s" name="app_id" direction="in"/>
      <arg type="u" name="toplevel_xid" direction="in"/>
      <arg type="s" name="reason" direction="in"/>
      <arg type="u" name="flags" direction="in"/>
      <arg type="u" name="cookie" direction="out"/>
    </method>
    <method name="Uninhibit">
      <arg type="u" name="cookie" direction="in"/>
    </method>
    <method name="IsInhibited">
      <arg type="u" name="flags" direction="in"/>
      <arg type="b" name="inhibited" direction="out"/>
    </method>
  </interface>
</node>"""

inhibitors = {}
counter = [0]


def call(connection, sender, path, interface, method, parameters, invocation):
    if method == "Inhibit":
        app_id, xid, reason, flags = parameters.unpack()
        counter[0] += 1
        inhibitors[counter[0]] = flags
        print("Inhibit flags=%i cookie=%i reason=%s" % (flags, counter[0], reason), flush=True)
        invocation.return_value(GLib.Variant("(u)", (counter[0],)))
    elif method == "Uninhibit":
        cookie, = parameters.unpack()
        inhibitors.pop(cookie, None)
        print("Uninhibit cookie=%i" % cookie, flush=True)
        invocation.return_value(None)
    elif method == "IsInhibited":
        flags, = parameters.unpack()
        invocation.return_value(GLib.Variant("(b)", (any(f & flags for f in inhibitors.values()),)))


def acquired(connection, name):
    print("ready", flush=True)


bus = Gio.bus_get_sync(Gio.BusType.SESSION)
bus.register_object(PATH, Gio.DBusNodeInfo.new_for_xml(XML).interfaces[0], call)
Gio.bus_own_name_on_connection(bus, NAME, Gio.BusNameOwnerFlags.NONE, acquired, None)
GLib.MainLoop().run()
