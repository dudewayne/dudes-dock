#!/usr/bin/env python3
#
#  Copyright (C) 2026 Dudemeister
#
#  This file is part of Dudes Dock and licensed under the GPL version 3 or
#  (at your option) any later version, see COPYING.
#
"""A media player for the tests: announces itself on the session bus like a real
one (MPRIS) and prints every call it gets.

Track 1 has green album art, track 2 blue art; PlayPause switches between playing
and paused, Next and Previous switch tracks.

    mpris_player.py FOLDER     FOLDER gets the album art files
"""
import os
import sys

import gi
gi.require_version("GdkPixbuf", "2.0")
from gi.repository import GdkPixbuf, Gio, GLib

NAME = "org.mpris.MediaPlayer2.testplayer"
PATH = "/org/mpris/MediaPlayer2"
XML = """<node>
  <interface name="org.mpris.MediaPlayer2">
    <method name="Raise"/>
    <method name="Quit"/>
    <property name="Identity" type="s" access="read"/>
    <property name="CanRaise" type="b" access="read"/>
    <property name="CanQuit" type="b" access="read"/>
  </interface>
  <interface name="org.mpris.MediaPlayer2.Player">
    <method name="PlayPause"/>
    <method name="Play"/>
    <method name="Pause"/>
    <method name="Next"/>
    <method name="Previous"/>
    <property name="PlaybackStatus" type="s" access="read"/>
    <property name="Metadata" type="a{sv}" access="read"/>
    <property name="CanControl" type="b" access="read"/>
    <property name="CanPlay" type="b" access="read"/>
    <property name="CanPause" type="b" access="read"/>
    <property name="CanGoNext" type="b" access="read"/>
    <property name="CanGoPrevious" type="b" access="read"/>
  </interface>
</node>"""

folder = sys.argv[1]
arts = []
for number, color in ((1, 0x00c000ff), (2, 0x0040ffff)):
    path = os.path.join(folder, "art%i.png" % number)
    pixbuf = GdkPixbuf.Pixbuf.new(GdkPixbuf.Colorspace.RGB, False, 8, 64, 64)
    pixbuf.fill(color)
    pixbuf.savev(path, "png", [], [])
    arts.append(GLib.filename_to_uri(path))

state = {"track": 0, "status": "Playing"}


def metadata():
    track = state["track"]
    return {"mpris:trackid": GLib.Variant("o", "/test/track%i" % track),
            "xesam:title": GLib.Variant("s", "Track %i" % (track + 1)),
            "xesam:artist": GLib.Variant("as", ["Test Artist"]),
            "mpris:artUrl": GLib.Variant("s", arts[track])}


def properties(interface):
    if interface == "org.mpris.MediaPlayer2":
        return {"Identity": GLib.Variant("s", "Test Player"), "CanRaise": GLib.Variant("b", True),
                "CanQuit": GLib.Variant("b", False)}
    values = {"PlaybackStatus": GLib.Variant("s", state["status"]), "Metadata": GLib.Variant("a{sv}", metadata())}
    for name in ("CanControl", "CanPlay", "CanPause", "CanGoNext", "CanGoPrevious"):
        values[name] = GLib.Variant("b", True)
    return values


def changed(connection):
    connection.emit_signal(None, PATH, "org.freedesktop.DBus.Properties", "PropertiesChanged",
                           GLib.Variant("(sa{sv}as)", ("org.mpris.MediaPlayer2.Player",
                                                      properties("org.mpris.MediaPlayer2.Player"), [])))


def method_call(connection, sender, path, interface, method, parameters, invocation):
    print(method, flush=True)
    if method == "PlayPause":
        state["status"] = "Paused" if state["status"] == "Playing" else "Playing"
    elif method in ("Next", "Previous"):
        state["track"] = (state["track"] + 1) % len(arts)
    invocation.return_value(None)
    changed(connection)


def get_property(connection, sender, path, interface, name):
    return properties(interface)[name]


def bus_acquired(connection, name):
    for interface in Gio.DBusNodeInfo.new_for_xml(XML).interfaces:
        connection.register_object(PATH, interface, method_call, get_property, None)


Gio.bus_own_name(Gio.BusType.SESSION, NAME, Gio.BusNameOwnerFlags.NONE, bus_acquired,
                 lambda connection, name: print("ready", flush=True), lambda connection, name: sys.exit(1))
GLib.MainLoop().run()
