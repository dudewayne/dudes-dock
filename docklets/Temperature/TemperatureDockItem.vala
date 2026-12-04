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

using DudesDock;

namespace DudesDock
{
	/**
	 * Shows the temperature of the processor as a gauge coloured from green to
	 * red, read from the kernel's sensors, and the speed of the fan in the
	 * tooltip when the computer reports one.
	 */
	public class TemperatureDockItem : DockletItem
	{
		const uint UPDATE_INTERVAL = 2U;
		// the gauge runs from COOL to HOT degrees, unless the sensor's critical
		// temperature is lower
		const double COOL = 30.0;
		const double HOT = 95.0;

		// sensor drivers of processors, best first
		const string[] CPU_SENSORS = { "coretemp", "k10temp", "zenpower", "cpu_thermal", "acpitz" };
		// temperature labels of the whole processor, rather than of one core
		const string[] PACKAGE_LABELS = { "Package id 0", "Tctl", "Tdie", "CPU" };

		// The tests give their own folder instead of /sys/class/hwmon
		string hwmon;

		uint timer_id = 0U;
		string? temperature_file = null;
		double hot = HOT;
		double temperature = 0.0;
		bool has_temperature = false;
		int fan_rpm = -1;
		int last_drawn = int.MIN;

		Pango.Layout layout;
		Pango.FontDescription font;

		/**
		 * {@inheritDoc}
		 */
		public TemperatureDockItem.with_dockitem_file (GLib.File file)
		{
			GLib.Object (Prefs: new DockItemPreferences.with_file (file));
		}

		construct
		{
			Icon = DudesDock.DockletIcon.get_uri ("temperature");
			hwmon = Environment.get_variable ("DUDES_DOCK_TEST_HWMON") ?? "/sys/class/hwmon";

			layout = new Pango.Layout (Gdk.pango_context_get ());
			font = new Pango.FontDescription ();
			font.set_family ("Sans");
			font.set_weight (Pango.Weight.BOLD);

			update ();
			timer_id = Gdk.threads_add_timeout_seconds (UPDATE_INTERVAL, () => {
				update ();
				return true;
			});
		}

		~TemperatureDockItem ()
		{
			if (timer_id > 0U)
				GLib.Source.remove (timer_id);
		}

		static string? read_line (string path)
		{
			string contents;
			try {
				FileUtils.get_contents (path, out contents);
			} catch (FileError e) {
				return null;
			}
			return contents.strip ();
		}

		/**
		 * The folders of the sensors, e.g. /sys/class/hwmon/hwmon3.
		 */
		Gee.ArrayList<string> sensor_folders ()
		{
			var folders = new Gee.ArrayList<string> ();
			try {
				var dir = Dir.open (hwmon);
				unowned string? name;
				while ((name = dir.read_name ()) != null)
					folders.add (Path.build_filename (hwmon, name));
			} catch (FileError e) {
				debug ("CPU Temperature: no sensors in %s: %s", hwmon, e.message);
			}
			folders.sort ();
			return folders;
		}

		/**
		 * Finds the temperature of the processor: of the best known driver, its
		 * package temperature or else its first one.
		 */
		void find_sensor ()
		{
			temperature_file = null;
			var folders = sensor_folders ();
			foreach (unowned string driver in CPU_SENSORS) {
				foreach (var folder in folders) {
					if (read_line (Path.build_filename (folder, "name")) != driver)
						continue;
					string? first = null;
					for (var i = 1; i <= 32; i++) {
						var input = Path.build_filename (folder, "temp%i_input".printf (i));
						if (!FileUtils.test (input, FileTest.EXISTS))
							continue;
						if (first == null)
							first = input;
						var label = read_line (Path.build_filename (folder, "temp%i_label".printf (i)));
						if (label != null && label in PACKAGE_LABELS) {
							first = input;
							break;
						}
					}
					if (first != null) {
						temperature_file = first;
						// the critical temperature, if lower than ours, is the hot end
						var crit = read_line (first.replace ("_input", "_crit"));
						hot = HOT;
						if (crit != null && int.parse (crit) > 50000)
							hot = double.min (HOT, int.parse (crit) / 1000.0 - 5.0);
						return;
					}
				}
			}
		}

		/**
		 * The speed of the fastest fan, or -1 if no sensor reports one.
		 */
		int read_fans ()
		{
			var fastest = -1;
			foreach (var folder in sensor_folders ()) {
				for (var i = 1; i <= 8; i++) {
					var value = read_line (Path.build_filename (folder, "fan%i_input".printf (i)));
					if (value != null)
						fastest = int.max (fastest, int.parse (value));
				}
			}
			return fastest;
		}

		void update ()
		{
			if (temperature_file == null || !FileUtils.test (temperature_file, FileTest.EXISTS))
				find_sensor ();

			var value = (temperature_file != null ? read_line (temperature_file) : null);
			has_temperature = (value != null && value != "");
			temperature = (has_temperature ? int.parse (value) / 1000.0 : 0.0);
			fan_rpm = read_fans ();

			if (!has_temperature)
				Text = _("No temperature sensor found");
			else if (fan_rpm >= 0)
				Text = _("Processor: %i °C, fan: %i RPM").printf ((int) Math.round (temperature), fan_rpm);
			else
				Text = _("Processor: %i °C").printf ((int) Math.round (temperature));

			// redraw only when the shown degree changes
			var shown = (has_temperature ? (int) Math.round (temperature) : int.MIN + 1);
			if (shown != last_drawn) {
				last_drawn = shown;
				reset_icon_buffer ();
			}
		}

		protected override AnimationType on_clicked (PopupButton button, Gdk.ModifierType mod, uint32 event_time)
		{
			return AnimationType.NONE;
		}

		/**
		 * The share of the gauge for the temperature, from 0 (cool) to 1 (hot).
		 */
		double heat ()
		{
			return ((temperature - COOL) / (hot - COOL)).clamp (0.0, 1.0);
		}

		/**
		 * A gauge from the lower left round to the lower right, coloured from
		 * green to red, with the degrees in the middle; the thermometer dimmed
		 * without a sensor.
		 */
		protected override void draw_icon (Surface surface)
		{
			unowned Cairo.Context cr = surface.Context;

			if (!has_temperature) {
				base.draw_icon (surface);
				DudesDock.DockletIcon.begin (surface);
				DudesDock.DockletIcon.rounded_rectangle (cr, 7, 5, 114, 112, 27);
				cr.set_operator (Cairo.Operator.ATOP);
				cr.set_source_rgba (0.15, 0.15, 0.15, 0.55);
				cr.fill ();
				cr.restore ();
				return;
			}

			DudesDock.DockletIcon.paint_tile (surface, "tile-charcoal");
			DudesDock.DockletIcon.begin (surface);

			const double CX = 64, CY = 64, RADIUS = 38;
			const double START = 0.75 * Math.PI, SWEEP = 1.5 * Math.PI;
			cr.set_line_width (11);
			cr.set_line_cap (Cairo.LineCap.ROUND);
			cr.new_sub_path ();
			cr.arc (CX, CY, RADIUS, START, START + SWEEP);
			cr.set_source_rgba (1, 1, 1, 0.18);
			cr.stroke ();

			var share = heat ();
			DudesDock.Color color = { 0.48, 0.93, 0.44, 1.0 };
			color.set_hue (120.0 * (1.0 - share));
			cr.new_sub_path ();
			cr.arc (CX, CY, RADIUS, START, START + SWEEP * double.max (share, 0.02));
			cr.set_source_rgba (color.red, color.green, color.blue, 1.0);
			cr.stroke ();

			var text = "%i°".printf ((int) Math.round (temperature));
			font.set_absolute_size ((text.char_count () > 3 ? 26 : 32) * Pango.SCALE);
			layout.set_font_description (font);
			layout.set_text (text, -1);
			Pango.Rectangle ink, logical;
			layout.get_pixel_extents (out ink, out logical);
			cr.move_to (CX - ink.x - ink.width / 2.0, CY - ink.y - ink.height / 2.0);
			Pango.cairo_layout_path (cr, layout);
			DudesDock.DockletIcon.fill_symbol (cr, "#0a0c0e");

			cr.restore ();
		}
	}
}
