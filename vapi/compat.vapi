//
//  Copyright (C) 2013 Rico Tzschichholz
//
//  This file is part of Dudes Dock.
//
//  Dudes Dock is free software: you can redistribute it and/or modify
//  it under the terms of the GNU General Public License as published by
//  the Free Software Foundation, either version 3 of the License, or
//  (at your option) any later version.
//
//  Dudes Dock is distributed in the hope that it will be useful,
//  but WITHOUT ANY WARRANTY; without even the implied warranty of
//  MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
//  GNU General Public License for more details.
//
//  You should have received a copy of the GNU General Public License
//  along with this program.  If not, see <http://www.gnu.org/licenses/>.
//

namespace DudesDock
{
	[CCode (cheader_filename = "glib.h", cname = "g_quark_from_static_string")]
	public GLib.Quark quark_from_static_string (string str);

	[CCode (cheader_filename = "gdk/gdk.h", cname = "gdk_window_add_filter", instance_pos = 1.9)]
	public void gdk_window_add_filter (Gdk.Window? window, Gdk.FilterFunc function);
	[CCode (cheader_filename = "gdk/gdk.h", cname = "gdk_window_add_filter", instance_pos = 1.9)]
	public void gdk_window_remove_filter (Gdk.Window? window, Gdk.FilterFunc function);

#if HAVE_SYS_PRCTL_H
	[CCode (cheader_filename = "sys/prctl.h", cname = "prctl", sentinel = "")]
	public int prctl (int option, ...);
#else
	[CCode (cheader_filename = "unistd.h", cname = "setproctitle", sentinel = "")]
	public void setproctitle (string fmt, ...);
#endif

	[CCode (cheader_filename = "unistd.h", cname = "getpid")]
	public int getpid ();

	[CCode (cheader_filename = "", cname = "CLAMP")]
	public int clamp (int x, int low, int high);
	[CCode (cheader_filename = "", cname = "CLAMP")]
	public double fclamp (double x, double low, double high);

	[CCode (cheader_filename = "", cname = "GPOINTER_TO_INT")]
	public int pointer_to_int (void* p);
	[CCode (cheader_filename = "", cname = "GPOINTER_TO_UINT")]
	public uint pointer_to_uint (void* p);
}

[CCode (cheader_filename = "gtk-compat.h")]
namespace DudesDockCompat
{
	// Conditional compat-layer for Gtk+ 3.19.1+
	public void gtk_widget_class_set_css_name (GLib.ObjectClass widget_class, string name);
	public void gtk_widget_path_iter_set_object_name (Gtk.WidgetPath path, int pos, string? name);
	
	public bool wayland_has_layer_shell ();
}

// The windows of a Wayland session, from wlr-foreign-toplevel-management or plasma-window-management
[CCode (cheader_filename = "wayland-windows.h", lower_case_cprefix = "dudes_dock_compat_")]
namespace DudesDockCompat
{
	[CCode (cname = "DudesDockCompatToplevelEvent", cprefix = "DUDES_DOCK_COMPAT_TOPLEVEL_EVENT_", has_type_id = false)]
	public enum ToplevelEvent
	{
		NEW,
		TITLE,
		APP_ID,
		STATE,
		DONE,
		CLOSED,
		PARENT,
		GEOMETRY,
		ICON,
		DESKTOP_ENTERED,
		DESKTOP_LEFT,
		SHOWING_DESKTOP,
		UUID
	}
	
	[Flags]
	[CCode (cname = "DudesDockCompatToplevelState", cprefix = "DUDES_DOCK_COMPAT_TOPLEVEL_STATE_", has_type_id = false)]
	public enum ToplevelState
	{
		MAXIMIZED,
		MINIMIZED,
		ACTIVATED,
		FULLSCREEN,
		URGENT,
		ON_ALL_DESKTOPS,
		SKIP
	}
	
	[CCode (cname = "DudesDockCompatToplevelsProtocol", cprefix = "DUDES_DOCK_COMPAT_TOPLEVELS_", has_type_id = false)]
	public enum ToplevelsProtocol
	{
		NONE,
		WLR,
		PLASMA
	}
	
	[CCode (cname = "DudesDockCompatToplevelFunc")]
	public delegate void ToplevelFunc (void* handle, ToplevelEvent event, string? text, uint state, void* parent, Gdk.Rectangle? rect);
	
	public ToplevelsProtocol toplevels_start (ToplevelFunc func);
	public void toplevel_activate (void* handle);
	public void toplevel_set_minimized (void* handle, bool minimized);
	public void toplevel_close (void* handle);
	public void toplevel_set_rectangle (void* handle, Gdk.Window? window, int x, int y, int width, int height);
	public bool toplevels_show_desktop (bool show);
}

// The virtual desktops of KWin, from plasma-virtual-desktop
[CCode (cheader_filename = "wayland-workspaces.h", lower_case_cprefix = "dudes_dock_compat_")]
namespace DudesDockCompat
{
	[CCode (cname = "DudesDockCompatWorkspaceEvent", cprefix = "DUDES_DOCK_COMPAT_WORKSPACE_EVENT_", has_type_id = false)]
	public enum WorkspaceEvent
	{
		ADDED,
		REMOVED,
		NAME,
		ACTIVATED,
		DEACTIVATED,
		DONE,
		ROWS
	}
	
	[CCode (cname = "DudesDockCompatWorkspaceFunc")]
	public delegate void WorkspaceFunc (void* handle, WorkspaceEvent event, string? text, uint number);
	
	public bool workspaces_start (WorkspaceFunc func);
	public void workspace_activate (void* handle);
}

// Pictures of windows natively on KDE Plasma, streamed by KWin over PipeWire
[CCode (cheader_filename = "wayland-screencast.h", lower_case_cprefix = "dudes_dock_compat_")]
namespace DudesDockCompat
{
	[CCode (cname = "DudesDockCompatFrameFunc")]
	public delegate void FrameFunc (Cairo.ImageSurface frame);
	
	public bool screencast_available ();
	public void* screencast_window (string uuid, int max_width, int max_height, owned FrameFunc func);
	public void screencast_stop (void* capture);
}

[CCode (cheader_filename = "X11/Xlib.h")]
namespace X
{
	[CCode (cname = "XGetEventData")]
	public static bool get_event_data (X.Display display, X.GenericEventCookie* event_cookie);
	[CCode (cname = "XFreeEventData")]
	public static bool free_event_data (X.Display display, X.GenericEventCookie* event_cookie);
}	

