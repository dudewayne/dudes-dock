//
//  Copyright (C) 2018 Faissal Bensefia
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
	public class BatteryDockItem : DockletItem
	{
		const string BAT_BASE_PATH = "/sys/class/power_supply";
		const string BAT_CAPACITY = BAT_BASE_PATH + "/%s/capacity";
		const string BAT_CAPACITY_LEVEL = BAT_BASE_PATH + "/%s/capacity_level";
		const string BAT_STATUS = BAT_BASE_PATH + "/%s/status";
		const string BAT_CHARGE_NOW = BAT_BASE_PATH + "/%s/charge_now";
		const string BAT_ALARM = BAT_BASE_PATH + "/%s/alarm";

		string current_battery = "BAT0";
		uint timer_id = 0U;
		
		// what the icon shows
		bool present = false;
		bool charging = false;
		int capacity = 0;
		string capacity_level = "";

		/**
		 * {@inheritDoc}
		 */
		public BatteryDockItem.with_dockitem_file (GLib.File file)
		{
			GLib.Object (Prefs: new DockItemPreferences.with_file (file));
		}

		construct
		{
			Icon = DudesDock.DockletIcon.get_uri ("battery");
			Text = _("No battery");
			update ();

			timer_id = Gdk.threads_add_timeout (60 * 1000, (SourceFunc) update);
		}

		~BatteryDockItem ()
		{
			if (timer_id > 0U) {
				GLib.Source.remove (timer_id);
			}
		}

		int get_capacity () throws GLib.FileError
		{
			string s;
			FileUtils.get_contents (BAT_CAPACITY.printf (current_battery), out s);
			return int.parse (s);
		}

		string get_capacity_level () throws GLib.FileError
		{
			string s;
			FileUtils.get_contents (BAT_CAPACITY_LEVEL.printf (current_battery), out s);
			return s.strip ();
		}

		string get_status () throws GLib.FileError
		{
			string s;
			FileUtils.get_contents (BAT_STATUS.printf (current_battery), out s);
			return s.strip ();
		}

		bool update ()
		{
			bool new_present = true, new_charging = false;
			int new_capacity = 0;
			string new_level = "";
			
			try {
				var status = get_status ().down ();
				new_capacity = get_capacity ().clamp (0, 100);
				new_level = get_capacity_level ().down ();
				new_charging = (status == "charging" || status == "full");
				Text = "%i%%".printf (new_capacity);
			} catch {
				new_present = false;
				Text = _("No battery");
			}
			
			if (new_present != present || new_charging != charging
				|| new_capacity != capacity || new_level != capacity_level) {
				present = new_present;
				charging = new_charging;
				capacity = new_capacity;
				capacity_level = new_level;
				reset_icon_buffer ();
			}
			
			return true;
		}
		
		/**
		 * A battery on the tile, filled to the current charge, see
		 * data/docklets/make-icons.py for the static icon.
		 */
		protected override void draw_icon (Surface surface)
		{
			unowned Cairo.Context cr = surface.Context;
			
			DudesDock.DockletIcon.paint_tile (surface, "tile-teal");
			DudesDock.DockletIcon.begin (surface);
			
			DudesDock.DockletIcon.rounded_rectangle (cr, 54, 19, 20, 10, 3);
			DudesDock.DockletIcon.rounded_rectangle (cr, 39, 27, 50, 74, 11);
			DudesDock.DockletIcon.fill_symbol (cr, "#033530");
			
			DudesDock.DockletIcon.rounded_rectangle (cr, 46, 34, 36, 60, 6);
			DudesDock.DockletIcon.set_source_hex (cr, "#054d45", 0.85);
			cr.fill ();
			
			if (!present) {
				// a line across the empty battery
				cr.set_line_cap (Cairo.LineCap.ROUND);
				cr.set_line_width (7);
				cr.move_to (50, 88);
				cr.line_to (78, 40);
				DudesDock.DockletIcon.set_source_hex (cr, "#ff7a6b");
				cr.stroke ();
				cr.restore ();
				return;
			}
			
			string color;
			if (capacity_level == "critical" || capacity < 10)
				color = "#ff7a6b";
			else if (capacity_level == "low" || capacity < 25)
				color = "#ffcf7a";
			else
				color = "#7ff0dc";
			
			var height = double.max (6.0, 60.0 * capacity / 100.0);
			DudesDock.DockletIcon.rounded_rectangle (cr, 46, 94 - height, 36, height, 6);
			DudesDock.DockletIcon.set_source_hex (cr, color);
			cr.fill ();
			
			if (charging) {
				cr.move_to (69, 40);
				cr.line_to (53, 66);
				cr.line_to (63, 66);
				cr.line_to (59, 88);
				cr.line_to (75, 60);
				cr.line_to (65, 60);
				cr.close_path ();
				DudesDock.DockletIcon.fill_symbol (cr, "#033530");
			}
			
			cr.restore ();
		}
	}
}
