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
	 * Keeps the computer awake while it is on: the screen doesn't dim, lock
	 * or blank and the computer doesn't go to sleep on its own. A click turns
	 * it on or off, the menu turns it on for a while.
	 */
	public class KeepAwakeDockItem : DockletItem
	{
		const string SHADOW = "#2f150a";

		uint cookie = 0U;
		bool failed = false;
		// when it turns itself off again, 0 to stay on until turned off
		int64 end_time = 0;
		uint end_timer_id = 0U;
		uint tick_timer_id = 0U;

		/**
		 * {@inheritDoc}
		 */
		public KeepAwakeDockItem.with_dockitem_file (GLib.File file)
		{
			GLib.Object (Prefs: new DockItemPreferences.with_file (file));
		}

		construct
		{
			Icon = DudesDock.DockletIcon.get_uri ("keepawake");
			update_text ();
		}

		~KeepAwakeDockItem ()
		{
			stop_timers ();
			unowned Gtk.Application? app = (GLib.Application.get_default () as Gtk.Application);
			if (active && app != null)
				app.uninhibit (cookie);
		}

		bool active {
			get { return cookie != 0U; }
		}

		void turn_on (int minutes = 0)
		{
			unowned Gtk.Application? app = (GLib.Application.get_default () as Gtk.Application);
			if (!active && app != null)
				cookie = app.inhibit (null, Gtk.ApplicationInhibitFlags.IDLE | Gtk.ApplicationInhibitFlags.SUSPEND,
					_("Keep Awake is turned on in the dock"));
			failed = !active;
			if (failed)
				warning ("Keep Awake: the session doesn't allow keeping the computer awake");

			stop_timers ();
			if (active && minutes > 0) {
				end_time = GLib.get_monotonic_time () + minutes * 60 * (int64) 1000000;
				end_timer_id = Gdk.threads_add_timeout_seconds (minutes * 60, () => {
					end_timer_id = 0U;
					turn_off ();
					return false;
				});
				// the minutes left in the tooltip
				tick_timer_id = Gdk.threads_add_timeout_seconds (20, () => {
					update_text ();
					return true;
				});
			}

			update_text ();
			reset_icon_buffer ();
		}

		void turn_off ()
		{
			stop_timers ();
			if (active) {
				unowned Gtk.Application? app = (GLib.Application.get_default () as Gtk.Application);
				if (app != null)
					app.uninhibit (cookie);
				cookie = 0U;
			}
			failed = false;
			update_text ();
			reset_icon_buffer ();
		}

		void stop_timers ()
		{
			end_time = 0;
			if (end_timer_id > 0U) {
				GLib.Source.remove (end_timer_id);
				end_timer_id = 0U;
			}
			if (tick_timer_id > 0U) {
				GLib.Source.remove (tick_timer_id);
				tick_timer_id = 0U;
			}
		}

		int minutes_left ()
		{
			var left = (end_time - GLib.get_monotonic_time ()) / 1000000.0 / 60.0;
			return int.max (1, (int) Math.ceil (left));
		}

		void update_text ()
		{
			if (failed)
				Text = _("Keep Awake: can't keep the computer awake in this session");
			else if (!active)
				Text = _("Keep Awake: off");
			else if (end_time == 0)
				Text = _("Keep Awake: on until you turn it off");
			else
				Text = ngettext ("Keep Awake: on for %i more minute", "Keep Awake: on for %i more minutes",
					minutes_left ()).printf (minutes_left ());
		}

		protected override AnimationType on_clicked (PopupButton button, Gdk.ModifierType mod, uint32 event_time)
		{
			if (button != PopupButton.LEFT)
				return AnimationType.NONE;

			if (active)
				turn_off ();
			else
				turn_on ();
			return AnimationType.NONE;
		}

		public override Gee.ArrayList<Gtk.MenuItem> get_menu_items ()
		{
			var items = new Gee.ArrayList<Gtk.MenuItem> ();

			var check = new Gtk.CheckMenuItem.with_mnemonic (_("_Keep the computer awake"));
			check.active = active;
			check.toggled.connect (() => {
				if (check.active)
					turn_on ();
				else
					turn_off ();
			});
			items.add (check);

			if (active && end_time > 0) {
				var left = new Gtk.MenuItem.with_label (ngettext ("Turns off in %i minute", "Turns off in %i minutes",
					minutes_left ()).printf (minutes_left ()));
				left.sensitive = false;
				items.add (left);
			}

			items.add (new Gtk.SeparatorMenuItem ());

			int[] durations = { 30, 60, 120 };
			foreach (var minutes in durations) {
				string label;
				if (minutes < 60)
					label = ngettext ("For %i _minute", "For %i _minutes", minutes).printf (minutes);
				else
					label = ngettext ("For %i _hour", "For %i _hours", minutes / 60).printf (minutes / 60);
				var item = new Gtk.MenuItem.with_mnemonic (label);
				item.activate.connect (() => turn_on (minutes));
				items.add (item);
			}

			return items;
		}

		/**
		 * A cup of coffee that steams while it is on; dimmed while off.
		 */
		protected override void draw_icon (Surface surface)
		{
			unowned Cairo.Context cr = surface.Context;

			DudesDock.DockletIcon.paint_tile (surface, "tile-brown");
			DudesDock.DockletIcon.begin (surface);

			if (!active) {
				DudesDock.DockletIcon.rounded_rectangle (cr, 7, 5, 114, 112, 27);
				cr.set_operator (Cairo.Operator.ATOP);
				cr.set_source_rgba (0.15, 0.15, 0.15, 0.55);
				cr.fill ();
				cr.set_operator (Cairo.Operator.OVER);
			}

			// the cup and the saucer
			cr.move_to (34, 54);
			cr.line_to (86, 54);
			cr.arc (62, 76, 24, 0, Math.PI_2);
			cr.arc (58, 76, 24, Math.PI_2, Math.PI);
			cr.close_path ();
			DudesDock.DockletIcon.rounded_rectangle (cr, 26, 100, 76, 7, 3.5);
			DudesDock.DockletIcon.fill_symbol (cr, SHADOW);

			cr.set_line_cap (Cairo.LineCap.ROUND);
			cr.set_line_width (7);
			cr.new_sub_path ();
			cr.arc (86, 71, 11, -Math.PI_2, Math.PI_2);
			stroke_symbol (cr);

			if (active) {
				cr.set_line_width (6);
				foreach (var x in new int[] { 48, 60, 72 }) {
					cr.move_to (x, 44);
					cr.curve_to (x - 9, 37, x + 9, 29, x, 18);
				}
				stroke_symbol (cr);
			}

			cr.restore ();
		}

		/**
		 * Strokes the current path white, with the shadow of the icons' symbols.
		 */
		static void stroke_symbol (Cairo.Context cr)
		{
			var path = cr.copy_path ();
			cr.new_path ();
			cr.save ();
			cr.translate (0, 3);
			cr.append_path (path);
			DudesDock.DockletIcon.set_source_hex (cr, SHADOW, 0.4);
			cr.stroke ();
			cr.restore ();
			cr.append_path (path);
			cr.set_source_rgb (1, 1, 1);
			cr.stroke ();
		}
	}
}
