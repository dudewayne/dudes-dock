//
//  Copyright (C) 2011 Robert Dyer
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
	public class ClockDockItem : DockletItem
	{
		
		Pango.Layout layout;
		uint timer_id = 0U;
		int minute;
		
		/**
		 * {@inheritDoc}
		 */
		public ClockDockItem.with_dockitem_file (GLib.File file)
		{
			GLib.Object (Prefs: new ClockPreferences.with_file (file));
		}
		
		construct
		{
			// shared by all text
			layout = new Pango.Layout (Gdk.pango_context_get ());
			var font_description = new Gtk.Style ().font_desc;
			font_description.set_weight (Pango.Weight.BOLD);
			layout.set_font_description (font_description);
			layout.set_ellipsize (Pango.EllipsizeMode.NONE);
			
			Icon = DudesDock.DockletIcon.get_uri ("clock");
			Text = "time";
			
			unowned ClockPreferences prefs = (ClockPreferences) Prefs;
			prefs.notify["ShowMilitary"].connect (handle_prefs_changed);
			prefs.notify["ShowDate"].connect (handle_prefs_changed);
			prefs.notify["ShowDigital"].connect (handle_prefs_changed);
			
			timer_id = Gdk.threads_add_timeout (1000, (SourceFunc) update_timer);
		}
		
		~ClockDockItem ()
		{
			if (timer_id > 0U)
				GLib.Source.remove (timer_id);
			
			unowned ClockPreferences prefs = (ClockPreferences) Prefs;
			prefs.notify["ShowMilitary"].disconnect (handle_prefs_changed);
			prefs.notify["ShowDate"].disconnect (handle_prefs_changed);
			prefs.notify["ShowDigital"].disconnect (handle_prefs_changed);
		}
		
		bool update_timer ()
		{
			var now = new DateTime.now_local ();
			if (minute != now.get_minute ()) {
				reset_icon_buffer ();
				minute = now.get_minute ();
			}
			
			return true;
		}
		
		void handle_prefs_changed ()
		{
			reset_icon_buffer ();
		}
		
		protected override void draw_icon (Surface surface)
		{
			unowned ClockPreferences prefs = (ClockPreferences) Prefs;
			
			var now = new DateTime.now_local ();
			if (prefs.ShowMilitary)
				Text = now.format ("%a, %b %d %H:%M");
			else
				Text = now.format ("%a, %b %d %I:%M %p");
			
			var size = int.max (surface.Width, surface.Height);
			DudesDock.DockletIcon.paint_tile (surface, "tile-coral");
			if (prefs.ShowDigital)
				render_digital_clock (surface, now, size);
			else
				render_analog_clock (surface, now, prefs.ShowMilitary);
		}
		
		void render_digital_clock (Surface surface, DateTime now, int size)
		{
			unowned ClockPreferences prefs = (ClockPreferences) Prefs;
			unowned Cairo.Context cr = surface.Context;
			
			// useful sizes
			int timeSize = surface.Height / 4;
			int dateSize = surface.Height / 5;
			int ampmSize = surface.Height / 5;
			int spacing = timeSize / 2;
			int center = surface.Height / 2;
			
			layout.set_width ((int) (surface.Width * Pango.SCALE));
			
			// draw the time, outlined
			layout.get_font_description ().set_absolute_size ((int) (timeSize * Pango.SCALE));
			
			if (prefs.ShowMilitary)
				layout.set_text (now.format ("%H:%M"), -1);
			else
				layout.set_text (now.format ("%l:%M").chug (), -1);
			
			Pango.Rectangle ink_rect, logical_rect;
			layout.get_pixel_extents (out ink_rect, out logical_rect);
			
			int timeYOffset = prefs.ShowMilitary ? timeSize : timeSize / 2;
			int timeXOffset = (surface.Width - ink_rect.width) / 2;
			if (prefs.ShowDate)
				cr.move_to (timeXOffset, timeYOffset);
			else
				cr.move_to (timeXOffset, timeYOffset + timeSize / 2);
			
			Pango.cairo_layout_path (cr, layout);
			cr.set_line_width (3);
			cr.set_source_rgba (0, 0, 0, 0.5);
			cr.stroke_preserve ();
			cr.set_source_rgba (1, 1, 1, 0.8);
			cr.fill ();
			
			// draw the date, outlined
			if (prefs.ShowDate) {
				layout.get_font_description ().set_absolute_size ((int) (dateSize * Pango.SCALE));
				
				layout.set_text (now.format ("%b %d"), -1);
				layout.get_pixel_extents (out ink_rect, out logical_rect);
				cr.move_to ((surface.Width - ink_rect.width) / 2, surface.Height - spacing - dateSize);
				
				Pango.cairo_layout_path (cr, layout);
				cr.set_line_width (2.5);
				cr.set_source_rgba (0, 0, 0, 0.5);
				cr.stroke_preserve ();
				cr.set_source_rgba (1, 1, 1, 0.8);
				cr.fill ();
			}
			
			if (!prefs.ShowMilitary) {
				layout.get_font_description ().set_absolute_size ((int) (ampmSize * Pango.SCALE));
				
				int yOffset = (prefs.ShowDate ? center - spacing : surface.Height - spacing - ampmSize);
				
				// draw AM indicator
				layout.set_text ("am", -1);
				layout.get_pixel_extents (out ink_rect, out logical_rect);
				cr.move_to ((center - ink_rect.width) / 2, yOffset);
				Pango.cairo_layout_path (cr, layout);
				cr.set_line_width (2);
				if (now.get_hour () < 12)
					cr.set_source_rgba (0, 0, 0, 0.5);
				else
					cr.set_source_rgba (1, 1, 1, 0.4);
				cr.stroke_preserve ();
				if (now.get_hour () < 12)
					cr.set_source_rgba (1, 1, 1, 0.8);
				else
					cr.set_source_rgba (0, 0, 0, 0.5);
				cr.fill ();
				
				// draw PM indicator
				layout.set_text ("pm", -1);
				layout.get_pixel_extents (out ink_rect, out logical_rect);
				cr.move_to (center + (center - ink_rect.width) / 2, yOffset);
				Pango.cairo_layout_path (cr, layout);
				cr.set_line_width (2);
				if (now.get_hour () < 12)
					cr.set_source_rgba (1, 1, 1, 0.4);
				else
					cr.set_source_rgba (0, 0, 0, 0.5);
				cr.stroke_preserve ();
				if (now.get_hour () < 12)
					cr.set_source_rgba (0, 0, 0, 0.5);
				else
					cr.set_source_rgba (1, 1, 1, 0.8);
				cr.fill ();
			}
		}
		
		/**
		 * A white face on the tile, see data/docklets/make-icons.py for the static icon.
		 */
		void render_analog_clock (Surface surface, DateTime now, bool twenty_four_hours)
		{
			unowned Cairo.Context cr = surface.Context;
			DudesDock.DockletIcon.begin (surface);
			
			cr.arc (64, 61, 40, 0, 2 * Math.PI);
			DudesDock.DockletIcon.fill_symbol (cr, "#4f0b07");
			
			// marks, the longer ones every quarter of the face
			var marks = (twenty_four_hours ? 24 : 12);
			DudesDock.DockletIcon.set_source_hex (cr, "#7d1610");
			for (var i = 0; i < marks; i++) {
				var major = (i % (marks / 4) == 0);
				cr.save ();
				cr.translate (64, 61);
				cr.rotate (2 * Math.PI * i / marks);
				var width = (major || marks == 12 ? 4.0 : 3.0);
				DudesDock.DockletIcon.rounded_rectangle (cr, -width / 2, -37, width, (major ? 10 : (marks == 12 ? 7 : 5)), width / 2);
				cr.fill ();
				cr.restore ();
			}
			
			var minutes = now.get_minute () + now.get_second () / 60.0;
			var hours = (now.get_hour () % marks) + minutes / 60.0;
			cr.set_line_cap (Cairo.LineCap.ROUND);
			DudesDock.DockletIcon.set_source_hex (cr, "#2a0704");
			cr.set_line_width (6);
			draw_hand (cr, 2 * Math.PI * hours / marks, 19);
			cr.set_line_width (5);
			draw_hand (cr, 2 * Math.PI * minutes / 60.0, 29);
			
			cr.arc (64, 61, 5, 0, 2 * Math.PI);
			DudesDock.DockletIcon.set_source_hex (cr, "#e5483b");
			cr.fill ();
			
			cr.restore ();
		}
		
		static void draw_hand (Cairo.Context cr, double angle, double length)
		{
			cr.move_to (64, 61);
			cr.line_to (64 + length * Math.sin (angle), 61 - length * Math.cos (angle));
			cr.stroke ();
		}
		
		public override Gee.ArrayList<Gtk.MenuItem> get_menu_items ()
		{
			unowned ClockPreferences prefs = (ClockPreferences) Prefs;
			var items = new Gee.ArrayList<Gtk.MenuItem> ();
			
			var checked_item = new Gtk.CheckMenuItem.with_mnemonic (_("Di_gital Clock"));
			checked_item.active = prefs.ShowDigital;
			checked_item.activate.connect (() => {
				prefs.ShowDigital = !prefs.ShowDigital;
			});
			items.add (checked_item);
			
			checked_item = new Gtk.CheckMenuItem.with_mnemonic (_("24-Hour _Clock"));
			checked_item.active = prefs.ShowMilitary;
			checked_item.activate.connect (() => {
				prefs.ShowMilitary = !prefs.ShowMilitary;
			});
			items.add (checked_item);
			
			checked_item = new Gtk.CheckMenuItem.with_mnemonic (_("Show _Date"));
			checked_item.active = prefs.ShowDate;
			checked_item.sensitive = prefs.ShowDigital;
			checked_item.activate.connect (() => {
				prefs.ShowDate = !prefs.ShowDate;
			});
			items.add (checked_item);
			
			return items;
		}
	}
}
