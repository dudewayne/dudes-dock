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
	 * Remembers the icon size and zoom of a dock for each monitor, and
	 * switches to them when the dock moves to another monitor, e.g. when
	 * a monitor is plugged in or out. Only active while the dock's
	 * PerMonitorSettings preference is on.
	 */
	public class MonitorSettings : GLib.Object
	{
		const string KEY = "monitor-settings";
		const string ENTRY_TYPE = "(ibi)";

		public DockPreferences prefs { get; construct; }

		/**
		 * The plug-name of the monitor the dock is on (if known yet).
		 */
		public string? CurrentMonitor { get; private set; default = null; }

		bool applying = false;

		public MonitorSettings (DockPreferences prefs)
		{
			GLib.Object (prefs: prefs);
		}

		construct
		{
			prefs.notify.connect (prefs_changed);
		}

		~MonitorSettings ()
		{
			prefs.notify.disconnect (prefs_changed);
		}

		/**
		 * Called when the dock is shown on a monitor, at start and whenever
		 * that monitor changes.
		 *
		 * @param plug_name the plug-name of the dock's monitor
		 */
		public void monitor_changed (string plug_name)
		{
			if (CurrentMonitor == plug_name)
				return;

			CurrentMonitor = plug_name;

			if (!prefs.PerMonitorSettings)
				return;

			// A monitor seen for the first time starts with the current values
			if (!apply_stored ())
				store ();
		}

		void prefs_changed (Object o, ParamSpec prop)
		{
			if (CurrentMonitor == null)
				return;

			switch (prop.name) {
			case "PerMonitorSettings":
				// From now on the current values belong to this monitor
				if (prefs.PerMonitorSettings)
					store ();
				break;
			case "IconSize":
			case "ZoomEnabled":
			case "ZoomPercent":
				if (!applying && prefs.PerMonitorSettings)
					store ();
				break;
			default:
				break;
			}
		}

		bool apply_stored ()
		{
			var entry = prefs.settings.get_value (KEY).lookup_value (CurrentMonitor, new VariantType (ENTRY_TYPE));
			if (entry == null)
				return false;

			int icon_size, zoom_percent;
			bool zoom_enabled;
			entry.get (ENTRY_TYPE, out icon_size, out zoom_enabled, out zoom_percent);

			Logger.verbose ("MonitorSettings: using icon-size %i, zoom %s at %i%% on '%s'",
				icon_size, zoom_enabled.to_string (), zoom_percent, CurrentMonitor);

			applying = true;
			prefs.IconSize = icon_size;
			prefs.ZoomEnabled = zoom_enabled;
			prefs.ZoomPercent = (uint) zoom_percent.clamp (DockPreferences.MIN_ICON_ZOOM, DockPreferences.MAX_ICON_ZOOM);
			applying = false;

			return true;
		}

		void store ()
		{
			var builder = new VariantBuilder (new VariantType ("a{s%s}".printf (ENTRY_TYPE)));

			foreach (var item in prefs.settings.get_value (KEY)) {
				string name;
				item.get_child (0, "s", out name);
				if (name != CurrentMonitor)
					builder.add_value (item);
			}

			builder.add ("{s%s}".printf (ENTRY_TYPE), CurrentMonitor, prefs.IconSize, prefs.ZoomEnabled, (int) prefs.ZoomPercent);
			prefs.settings.set_value (KEY, builder.end ());

			Logger.verbose ("MonitorSettings: remembering icon-size %i, zoom %s at %u%% for '%s'",
				prefs.IconSize, prefs.ZoomEnabled.to_string (), prefs.ZoomPercent, CurrentMonitor);
		}
	}
}
