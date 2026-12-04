#!/usr/bin/env python3
#
#  Copyright (C) 2026 Dudemeister
#
#  This file is part of Dudes Dock and licensed under the GPL version 3 or
#  (at your option) any later version, see COPYING.
#
"""logind for the tests, on the bus DBUS_SYSTEM_BUS_ADDRESS names (the test's own, never
the real system bus): says suspending works and prints "Suspend interactive=True"
instead of suspending."""
import os
import sys

from gi.repository import Gio, GLib

NAME = "org.freedesktop.login1"
PATH = "/org/freedesktop/login1"
XML = """<node>
  <interface name="org.freedesktop.login1.Manager">
    <method name="CanSuspend">
      <arg type="s" direction="out"/>
    </method>
    <method name="Suspend">
      <arg type="b" direction="in"/>
    </method>
  </interface>
</node>"""


def call(connection, sender, path, interface, method, parameters, invocation):
    if method == "CanSuspend":
        print("CanSuspend", flush=True)
        invocation.return_value(GLib.Variant("(s)", ("yes",)))
    elif method == "Suspend":
        print("Suspend interactive=%s" % parameters.unpack()[0], flush=True)
        invocation.return_value(None)


def acquired(connection, name):
    print("ready", flush=True)


if "/tmp/" not in os.environ.get("DBUS_SYSTEM_BUS_ADDRESS", ""):
    sys.exit("refusing to run on the real system bus")
bus = Gio.bus_get_sync(Gio.BusType.SYSTEM)
bus.register_object(PATH, Gio.DBusNodeInfo.new_for_xml(XML).interfaces[0], call)
Gio.bus_own_name_on_connection(bus, NAME, Gio.BusNameOwnerFlags.NONE, acquired, None)
GLib.MainLoop().run()
