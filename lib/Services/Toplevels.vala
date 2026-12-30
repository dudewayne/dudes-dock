//
//  Copyright (C) 2026 Dudemeister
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
	/**
	 * A window of a Wayland session, see {@link Toplevels}.
	 */
	public class Toplevel : GLib.Object
	{
		internal void* handle;
		internal bool announced = false;

		public string title { get; internal set; default = ""; }
		public string app_id { get; internal set; default = ""; }
		// DudesDockCompat.ToplevelState, as a number since the generated header doesn't know that type
		public uint state { get; internal set; default = 0U; }
		public unowned Toplevel? parent { get; internal set; default = null; }

		/**
		 * When the window was last active, in monotonic time.
		 */
		public int64 last_active { get; internal set; default = 0; }
		
		/**
		 * The window's icon in the icon theme, if the compositor tells (KWin).
		 */
		public string icon_name { get; internal set; default = ""; }
		
		/**
		 * Where the window is, if the compositor tells (KWin), see {@link has_geometry}.
		 */
		public Gdk.Rectangle geometry;
		public bool has_geometry { get; internal set; default = false; }
		
		/**
		 * The ids of the virtual desktops the window is on, if the compositor tells (KWin).
		 */
		internal Gee.HashSet<string> desktops = new Gee.HashSet<string> ();
		// KWin's id of the window, for streaming it
		internal string uuid = "";

		internal Toplevel (void* handle)
		{
			this.handle = handle;
		}

		public bool is_active ()
		{
			return ((state & DudesDockCompat.ToplevelState.ACTIVATED) != 0);
		}

		public bool is_minimized ()
		{
			return ((state & DudesDockCompat.ToplevelState.MINIMIZED) != 0);
		}

		public bool is_urgent ()
		{
			return ((state & DudesDockCompat.ToplevelState.URGENT) != 0);
		}
		
		internal bool is_skipped ()
		{
			return ((state & DudesDockCompat.ToplevelState.SKIP) != 0);
		}
		
		/**
		 * Whether it shares a virtual desktop with the other window, as far as the compositor tells.
		 */
		internal bool shares_desktop_with (Toplevel other)
		{
			if ((state & DudesDockCompat.ToplevelState.ON_ALL_DESKTOPS) != 0
				|| (other.state & DudesDockCompat.ToplevelState.ON_ALL_DESKTOPS) != 0
				|| desktops.size == 0 || other.desktops.size == 0)
				return true;
			
			foreach (var desktop in desktops)
				if (desktop in other.desktops)
					return true;
			return false;
		}
		
		/**
		 * Whether it is on the given virtual desktop and not on all of them.
		 */
		internal bool is_on_desktop (string id)
		{
			return ((state & DudesDockCompat.ToplevelState.ON_ALL_DESKTOPS) == 0 && id in desktops);
		}
		
		public bool is_maximized ()
		{
			return ((state & (DudesDockCompat.ToplevelState.MAXIMIZED | DudesDockCompat.ToplevelState.FULLSCREEN)) != 0);
		}

		public void activate ()
		{
			if (handle == null)
				return;

			if (is_minimized ())
				DudesDockCompat.toplevel_set_minimized (handle, false);
			DudesDockCompat.toplevel_activate (handle);
		}

		public void minimize ()
		{
			if (handle != null)
				DudesDockCompat.toplevel_set_minimized (handle, true);
		}

		public void close ()
		{
			if (handle != null)
				DudesDockCompat.toplevel_close (handle);
		}

		/**
		 * Tells the compositor where the dock shows this window, e.g. for minimize animations.
		 */
		public void set_icon_geometry (Gdk.Window window, int x, int y, int width, int height)
		{
			if (handle != null)
				DudesDockCompat.toplevel_set_rectangle (handle, window, x, y, width, height);
		}
	}

	/**
	 * The windows of one application in a Wayland session, see {@link Toplevels}.
	 */
	public class ToplevelApp : GLib.Object
	{
		public signal void window_added (Toplevel window);
		public signal void window_removed (Toplevel window);
		public signal void active_changed (bool active);
		public signal void urgent_changed (bool urgent);
		public signal void name_changed (string old_name, string new_name);
		public signal void closed ();

		/**
		 * The key the windows are grouped by.
		 */
		public string key { get; construct; }

		/**
		 * The application's desktop file, or null if none matches its windows.
		 */
		public string? desktop_file { get; construct; }

		Gee.ArrayList<Toplevel> windows;
		bool active = false;
		int64 inactive_since = 0;
		bool urgent = false;
		string name = "";

		internal ToplevelApp (string key, string? desktop_file)
		{
			Object (key: key, desktop_file: desktop_file);
		}

		construct
		{
			windows = new Gee.ArrayList<Toplevel> ();
		}

		public bool is_running ()
		{
			return (windows.size > 0);
		}

		public bool is_active ()
		{
			return active;
		}

		public bool is_urgent ()
		{
			return urgent;
		}
		
		/**
		 * The icon of its windows in the icon theme, if the compositor tells.
		 */
		public string get_icon_name ()
		{
			foreach (var window in windows)
				if (window.icon_name != "")
					return window.icon_name;
			return "";
		}

		/**
		 * The name of an application without desktop file, from its windows.
		 */
		public string get_name ()
		{
			return name;
		}

		/**
		 * The application id of its windows.
		 */
		public string get_app_id ()
		{
			return (windows.size > 0 ? windows[0].app_id : "");
		}

		/**
		 * Its windows, without dialogs.
		 */
		public Gee.ArrayList<Toplevel> get_windows ()
		{
			var result = new Gee.ArrayList<Toplevel> ();
			foreach (var window in windows)
				if (window.parent == null)
					result.add (window);
			return result;
		}

		internal void add_window (Toplevel window)
		{
			windows.add (window);
			update ();
			window_added (window);
		}

		internal void remove_window (Toplevel removed_window)
		{
			Toplevel window = removed_window;
			if (!windows.remove (window))
				return;

			update ();
			window_removed (window);

			if (windows.size == 0)
				closed ();
		}

		internal void update ()
		{
			var was_active = active;
			var was_urgent = urgent;
			active = false;
			urgent = false;
			foreach (var window in windows) {
				active |= window.is_active ();
				urgent |= window.is_urgent ();
			}

			var new_name = (windows.size > 0 ? (desktop_file == null ? windows[0].title : windows[0].app_id) : name);
			if (new_name != name) {
				var old_name = name;
				name = new_name;
				name_changed (old_name, new_name);
			}

			if (was_active && !active) {
				inactive_since = GLib.get_monotonic_time ();
				Toplevels.get_default ().last_deactivated = this;
			}
			if (active != was_active)
				active_changed (active);
			if (urgent != was_urgent)
				urgent_changed (urgent);
		}

		/**
		 * Its windows, the most recently active first.
		 */
		Gee.ArrayList<Toplevel> windows_by_activity ()
		{
			var result = get_windows ();
			result.sort ((a, b) => (a.last_active < b.last_active ? 1 : (a.last_active > b.last_active ? -1 : 0)));
			return result;
		}

		/**
		 * Minimizes its windows if it is active, otherwise brings them up,
		 * the most recently active on top.
		 */
		/**
		 * Whether it is active, or was until the dock was clicked.
		 *
		 * Some compositors, like KWin, deactivate the active window when the dock is clicked,
		 * then no window is active.
		 */
		bool was_active_before_click ()
		{
			const int64 CLICK_TIME = 2000000;
			if (active)
				return true;
			
			var toplevels = Toplevels.get_default ();
			if (toplevels.last_deactivated != this || toplevels.get_active_window () != null
				|| GLib.get_monotonic_time () - inactive_since >= CLICK_TIME)
				return false;
			
			foreach (var window in windows)
				if (!window.is_minimized ())
					return true;
			return false;
		}
		
		public void smart_focus ()
		{
			var list = windows_by_activity ();
			if (list.size == 0)
				return;

			if (was_active_before_click ()) {
				foreach (var window in list)
					window.minimize ();
				return;
			}

			for (var i = list.size - 1; i >= 0; i--)
				list[i].activate ();
		}

		/**
		 * Activates the window after the active one, or before it with backwards.
		 */
		public void focus_next (bool backwards = false)
		{
			var list = get_windows ();
			if (list.size == 0)
				return;

			var index = -1;
			for (var i = 0; i < list.size && index < 0; i++)
				if (list[i].is_active ())
					index = i;
			
			// The one active last, until the dock was clicked
			if (index < 0 && was_active_before_click ())
				for (var i = 0; i < list.size; i++)
					if (index < 0 || list[i].last_active > list[index].last_active)
						index = i;

			if (index < 0)
				index = (backwards ? 0 : list.size - 1);

			index = (index + (backwards ? list.size - 1 : 1)) % list.size;
			list[index].activate ();
		}

		public void close_all ()
		{
			foreach (var window in get_windows ())
				window.close ();
		}

		public void set_icon_geometry (Gdk.Window window, int x, int y, int width, int height)
		{
			foreach (var toplevel in windows)
				toplevel.set_icon_geometry (window, x, y, width, height);
		}
	}

	/**
	 * The windows of a Wayland session, grouped by application.
	 *
	 * They come from the wlr-foreign-toplevel-management protocol, which wlroots-based
	 * compositors offer. Without it there are no windows.
	 */
	public class Toplevels : GLib.Object
	{
		public signal void application_opened (ToplevelApp app);
		public signal void active_window_changed ();

		static Toplevels? instance = null;

		public static Toplevels get_default ()
		{
			if (instance == null)
				instance = new Toplevels ();
			return instance;
		}

		/**
		 * Whether the compositor tells the dock about its windows.
		 */
		public bool available { get; private set; default = false; }
		
		/**
		 * Whether the compositor also tells where the windows are (KWin).
		 */
		public bool knows_geometry { get; private set; default = false; }
		
		/**
		 * Whether the compositor can stream windows for the previews: KWin.
		 */
		public bool can_preview {
			get {
				return (protocol == DudesDockCompat.ToplevelsProtocol.PLASMA && DudesDockCompat.screencast_available ());
			}
		}
		
		/**
		 * The protocol the windows come from, for the debug information.
		 */
		public string protocol_name { get; private set; default = "none"; }
		
		/**
		 * The application that was active last, until it lost the activation.
		 */
		internal unowned ToplevelApp? last_deactivated = null;
		
		DudesDockCompat.ToplevelsProtocol protocol = DudesDockCompat.ToplevelsProtocol.NONE;
		bool compositor_showing_desktop = false;

		HashTable<void*, Toplevel> toplevels;
		HashTable<Toplevel, ToplevelApp> window_apps;
		Gee.HashMap<string, ToplevelApp> apps;
		HashTable<string, string?> desktop_files;

		Toplevels ()
		{
		}

		construct
		{
			toplevels = new HashTable<void*, Toplevel> (direct_hash, direct_equal);
			window_apps = new HashTable<Toplevel, ToplevelApp> (direct_hash, direct_equal);
			apps = new Gee.HashMap<string, ToplevelApp> ();
			desktop_files = new HashTable<string, string?> (str_hash, str_equal);
		}

		/**
		 * Asks the compositor for its windows, which are known when this returns.
		 */
		public void start ()
		{
			if (available)
				return;

			protocol = DudesDockCompat.toplevels_start (handle_event);
			available = (protocol != DudesDockCompat.ToplevelsProtocol.NONE);
			knows_geometry = (protocol == DudesDockCompat.ToplevelsProtocol.PLASMA);
			switch (protocol) {
			case DudesDockCompat.ToplevelsProtocol.WLR:
				protocol_name = "wlr-foreign-toplevel-management";
				break;
			case DudesDockCompat.ToplevelsProtocol.PLASMA:
				protocol_name = "plasma-window-management";
				break;
			default:
				break;
			}
		}

		/**
		 * The applications with windows.
		 */
		public Gee.ArrayList<ToplevelApp> get_applications ()
		{
			var result = new Gee.ArrayList<ToplevelApp> ();
			result.add_all (apps.values);
			return result;
		}

		/**
		 * The active window, if any.
		 */
		public Toplevel? get_active_window ()
		{
			foreach (var window in toplevels.get_values ())
				if (window.announced && window.is_active ())
					return window;
			return null;
		}

		/**
		 * The windows that aren't minimized, on the virtual desktop of the active window
		 * as far as the compositor tells.
		 */
		public Gee.ArrayList<Toplevel> get_visible_windows ()
		{
			var active = get_active_window ();
			var result = new Gee.ArrayList<Toplevel> ();
			foreach (var window in toplevels.get_values ())
				if (window.announced && !window.is_minimized () && (active == null || window.shares_desktop_with (active)))
					result.add (window);
			return result;
		}
		
		/**
		 * Whether a window for the dock is on the given virtual desktop.
		 */
		internal bool has_window_on_desktop (string id)
		{
			foreach (var window in toplevels.get_values ())
				if (window.announced && window.is_on_desktop (id))
					return true;
			return false;
		}
		
		/**
		 * The application of a window, if it has one.
		 */
		public unowned ToplevelApp? get_application_for_window (Toplevel window)
		{
			return window_apps.lookup (window);
		}
		
		Gee.ArrayList<Toplevel>? desktop_windows = null;
		
		/**
		 * Minimizes all windows, or brings back the ones this minimized if they still are.
		 *
		 * KWin does this itself. Compositors that don't minimize windows, like sway, ignore it.
		 */
		public void toggle_showing_desktop ()
		{
			if (DudesDockCompat.toplevels_show_desktop (!compositor_showing_desktop))
				return;
			
			if (desktop_windows != null) {
				var windows = desktop_windows;
				desktop_windows = null;
				
				var restore = new Gee.ArrayList<Toplevel> ();
				foreach (var window in windows)
					if (window.handle != null && window.is_minimized ())
						restore.add (window);
				
				if (restore.size > 0) {
					// The most recently active on top
					restore.sort ((a, b) => (a.last_active < b.last_active ? -1 : (a.last_active > b.last_active ? 1 : 0)));
					foreach (var window in restore)
						window.activate ();
					return;
				}
			}
			
			var windows = new Gee.ArrayList<Toplevel> ();
			foreach (var window in toplevels.get_values ())
				if (window.announced && window.parent == null && !window.is_minimized ())
					windows.add (window);
			
			foreach (var window in windows)
				window.minimize ();
			
			if (windows.size > 0)
				desktop_windows = windows;
		}
		
		void handle_event (void* handle, DudesDockCompat.ToplevelEvent event, string? text, uint state, void* parent, Gdk.Rectangle? rect)
		{
			if (event == DudesDockCompat.ToplevelEvent.SHOWING_DESKTOP) {
				compositor_showing_desktop = (state != 0);
				return;
			}
			
			if (event == DudesDockCompat.ToplevelEvent.NEW) {
				toplevels.insert (handle, new Toplevel (handle));
				return;
			}

			unowned Toplevel? window = toplevels.lookup (handle);
			if (window == null)
				return;

			switch (event) {
			case DudesDockCompat.ToplevelEvent.TITLE:
				window.title = text ?? "";
				break;
			case DudesDockCompat.ToplevelEvent.APP_ID:
				window.app_id = text ?? "";
				break;
			case DudesDockCompat.ToplevelEvent.STATE:
				var was_active = window.is_active ();
				window.state = state;
				if (was_active != window.is_active ())
					window.last_active = GLib.get_monotonic_time ();
				break;
			case DudesDockCompat.ToplevelEvent.PARENT:
				window.parent = (parent != null ? toplevels.lookup (parent) : null);
				break;
			case DudesDockCompat.ToplevelEvent.GEOMETRY:
				if (rect != null) {
					window.geometry = rect;
					window.has_geometry = true;
				}
				break;
			case DudesDockCompat.ToplevelEvent.ICON:
				window.icon_name = text ?? "";
				break;
			case DudesDockCompat.ToplevelEvent.DESKTOP_ENTERED:
				if (text != null)
					window.desktops.add (text);
				break;
			case DudesDockCompat.ToplevelEvent.DESKTOP_LEFT:
				if (text != null)
					window.desktops.remove (text);
				break;
			case DudesDockCompat.ToplevelEvent.UUID:
				window.uuid = text ?? "";
				break;
			case DudesDockCompat.ToplevelEvent.DONE:
				window_done (window);
				break;
			case DudesDockCompat.ToplevelEvent.CLOSED:
				window_closed (window);
				break;
			default:
				break;
			}
		}

		void window_done (Toplevel window)
		{
			unowned ToplevelApp? app = window_apps.lookup (window);
			
			// Not meant for docks, e.g. KDE's panels
			if (window.is_skipped ()) {
				if (app != null) {
					var keep = app;
					window_apps.remove (window);
					keep.remove_window (window);
				}
				if (window.announced) {
					window.announced = false;
					active_window_changed ();
				}
				return;
			}
			
			var key = key_for_window (window);

			// The application id changed
			if (app != null && app.key != key) {
				var old_app = app;
				window_apps.remove (window);
				old_app.remove_window (window);
				app = null;
			}

			if (app == null) {
				app = add_window (window, key);
			} else {
				app.update ();
			}

			window.announced = true;
			active_window_changed ();
		}

		unowned ToplevelApp add_window (Toplevel window, string key)
		{
			var app = apps.get (key);
			var is_new = (app == null);
			if (is_new) {
				app = new ToplevelApp (key, desktop_file_for_app_id (window.app_id));
				app.closed.connect (handle_app_closed);
				apps.set (key, app);
			}

			window_apps.insert (window, app);
			app.add_window (window);

			if (is_new)
				application_opened (app);

			return window_apps.lookup (window);
		}

		void window_closed (Toplevel closed_window)
		{
			// Keep it until all are told, the tables hold the other references
			Toplevel window = closed_window;
			toplevels.remove (window.handle);
			window.handle = null;

			unowned ToplevelApp? app = window_apps.lookup (window);
			if (app != null) {
				var keep = app;
				window_apps.remove (window);
				keep.remove_window (window);
			}

			if (window.announced)
				active_window_changed ();
		}

		void handle_app_closed (ToplevelApp app)
		{
			if (last_deactivated == app)
				last_deactivated = null;
			app.closed.disconnect (handle_app_closed);
			apps.unset (app.key);
		}

		string key_for_window (Toplevel window)
		{
			var desktop_file = desktop_file_for_app_id (window.app_id);
			if (desktop_file != null)
				return desktop_file;
			if (window.app_id != "")
				return "app-id:%s".printf (window.app_id);
			return "window:%p".printf (window.handle);
		}

		/**
		 * The desktop file of an application id, if one matches.
		 */
		string? desktop_file_for_app_id (string app_id)
		{
			if (app_id == "")
				return null;

			if (desktop_files.contains (app_id))
				return desktop_files.lookup (app_id);

			var result = find_desktop_file (app_id);
			desktop_files.insert (app_id, result);
			return result;
		}

		/**
		 * Finds the desktop file for an application id or a window class.
		 *
		 * @param by_program whether the name of the program it starts is enough, which
		 * isn't safe for a window class like "python3"
		 */
		internal static string? find_desktop_file (string app_id, bool by_program = true)
		{
			var lower = app_id.down ();

			foreach (var id in new string[] { app_id, lower }) {
				var info = new DesktopAppInfo ("%s.desktop".printf (id));
				if (info != null && info.get_filename () != null)
					return info.get_filename ();
			}

			// e.g. a StartupWMClass, or "org.gnome.TextEditor" for "texteditor"
			string? fallback = null;
			foreach (var app_info in AppInfo.get_all ()) {
				unowned DesktopAppInfo? info = (app_info as DesktopAppInfo);
				if (info == null || info.get_filename () == null)
					continue;

				unowned string? wm_class = info.get_startup_wm_class ();
				if (wm_class != null && wm_class.down () == lower)
					return info.get_filename ();

				if (fallback != null)
					continue;

				var id = (info.get_id () ?? "").down ();
				if (id.has_suffix (".desktop"))
					id = id.substring (0, id.length - ".desktop".length);
				var last_dot = id.last_index_of_char ('.');
				if (last_dot >= 0 && id.substring (last_dot + 1) == lower)
					fallback = info.get_filename ();
				else if (by_program && Path.get_basename (info.get_executable () ?? "").down () == lower)
					fallback = info.get_filename ();
			}

			return fallback;
		}
	}
}
