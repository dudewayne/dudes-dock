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
	 * Puts together what helps with a bug report: the versions, the desktop, the
	 * settings and items of each dock and the latest warnings. The home folder is
	 * written as "~", so the report doesn't carry the user's name in paths.
	 */
	public class DebugInfo : GLib.Object
	{
		DebugInfo ()
		{
		}

		/**
		 * Builds the report as plain text, ready to paste into an issue.
		 *
		 * @param version the version of Dudes Dock that is running
		 * @param docks the docks that are running, or null to leave them out
		 * @return the report
		 */
		public static string collect (string version, Gee.List<DockController>? docks)
		{
			var report = new StringBuilder ();

			report.append_printf ("Dudes Dock %s\n", version);
			unowned Posix.utsname uts = Posix.utsname ();
			report.append_printf ("System: %s (kernel %s, %s)\n", get_os_name (), uts.release, uts.machine);
			report.append_printf ("Desktop: %s, session %s\n",
				Environment.get_variable ("XDG_CURRENT_DESKTOP") ?? "unknown",
				Environment.get_variable ("XDG_SESSION_TYPE") ?? "unknown");
			report.append_printf ("Language: %s (desktop: %s)\n", Languages.get_current () ?? "the desktop's",
				string.joinv (", ", Intl.get_language_names ()));
			report.append_printf ("GTK %u.%u.%u, GLib %u.%u.%u\n",
				Gtk.get_major_version (), Gtk.get_minor_version (), Gtk.get_micro_version (),
				GLib.Version.major, GLib.Version.minor, GLib.Version.micro);
			append_screen (report);

			if (docks != null)
				foreach (var dock in docks)
					append_dock (report, dock);

			report.append ("\nRecent warnings and errors:\n");
			var problems = Logger.get_recent_problems ();
			if (problems.length == 0)
				report.append ("  none\n");
			foreach (unowned string problem in problems)
				report.append_printf ("  %s\n", problem);

			return report.str.replace (Environment.get_home_dir (), "~");
		}

		static string get_os_name ()
		{
			string contents;
			try {
				FileUtils.get_contents ("/etc/os-release", out contents);
			} catch (Error e) {
				return "unknown";
			}

			foreach (unowned string line in contents.split ("\n"))
				if (line.has_prefix ("PRETTY_NAME="))
					return line.substring (12).replace ("\"", "");

			return "unknown";
		}

		static void append_screen (StringBuilder report)
		{
			unowned Gdk.Display? display = Gdk.Display.get_default ();
			if (display == null) {
				report.append ("Screen: no display\n");
				return;
			}

			unowned Gdk.Screen screen = display.get_default_screen ();
			string wm = "unknown";
			unowned Gdk.X11.Screen? x11_screen = (screen as Gdk.X11.Screen);
			if (x11_screen != null)
				wm = x11_screen.get_window_manager_name ();
			report.append_printf ("Window manager: %s, %s\n", wm,
				(screen.is_composited () ? "compositing" : "not compositing"));

			var n = display.get_n_monitors ();
			for (var i = 0; i < n; i++) {
				unowned Gdk.Monitor monitor = display.get_monitor (i);
				var geo = monitor.get_geometry ();
				report.append_printf ("Monitor %i: %s, %ix%i at %i,%i, scale %i%s\n", i + 1,
					monitor.get_model () ?? "unknown", geo.width, geo.height, geo.x, geo.y,
					monitor.get_scale_factor (), (monitor.is_primary () ? ", primary" : ""));
			}
		}

		static void append_dock (StringBuilder report, DockController dock)
		{
			report.append_printf ("\nDock \"%s\"\n", dock.name);

			unowned GLib.Settings settings = dock.prefs.settings;
			var keys = settings.settings_schema.list_keys ();
			qsort_with_data<string> (keys, sizeof (string), (a, b) => strcmp (a, b));
			foreach (unowned string key in keys)
				report.append_printf ("  %s: %s\n", key, settings.get_value (key).print (false));

			var theme_folder = Theme.get_theme_folder (dock.prefs.Theme);
			report.append_printf ("  theme folder: %s\n",
				(theme_folder != null ? theme_folder.get_path () : "none, built-in defaults"));

			report.append ("  items:\n");
			foreach (unowned DockItem item in dock.VisibleItems)
				report.append_printf ("    %s (%s)\n", item.Launcher, item.get_type ().name ());
		}
	}
}
