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
	 * A countdown: the icon shows the time left as a ring, and when the time is
	 * up the icon calls for attention and a notification says so. A click
	 * starts, pauses and resumes it, scrolling adds or takes away a minute, the
	 * menu starts it for a chosen time.
	 */
	public class TimerDockItem : DockletItem
	{
		const string SHADOW = "#2e0645";
		const string NOTIFICATION_ID = "dudes-dock-timer";

		enum TimerState
		{
			IDLE,
			RUNNING,
			PAUSED,
			DONE
		}

		TimerState state = TimerState.IDLE;
		// the length of the current run, and when it ends (while running)
		// or how much was left (while paused), in microseconds
		int64 total = 0;
		int64 end_time = 0;
		int64 left_when_paused = 0;
		uint tick_timer_id = 0U;
		int last_shown = -1;
		// one minute in microseconds; the tests make it a second
		int64 minute = 60 * (int64) 1000000;

		Pango.Layout layout;
		Pango.FontDescription font;

		/**
		 * {@inheritDoc}
		 */
		public TimerDockItem.with_dockitem_file (GLib.File file)
		{
			GLib.Object (Prefs: new TimerPreferences.with_file (file));
		}

		construct
		{
			Icon = DudesDock.DockletIcon.get_uri ("timer");
			if (Environment.get_variable ("DUDES_DOCK_TEST_TIMER_SECONDS") != null)
				minute = 1000000;

			layout = new Pango.Layout (Gdk.pango_context_get ());
			font = new Pango.FontDescription ();
			font.set_family ("Sans");
			font.set_weight (Pango.Weight.BOLD);
			layout.set_font_description (font);

			update_text ();
		}

		~TimerDockItem ()
		{
			stop_ticking ();
		}

		int64 left ()
		{
			switch (state) {
			case TimerState.RUNNING:
				return int64.max (0, end_time - GLib.get_monotonic_time ());
			case TimerState.PAUSED:
				return left_when_paused;
			default:
				return 0;
			}
		}

		void start (int minutes)
		{
			if (minutes < 1)
				return;
			((TimerPreferences) Prefs).Minutes = minutes;
			total = minutes * minute;
			end_time = GLib.get_monotonic_time () + total;
			state = TimerState.RUNNING;
			set_urgent (false);
			withdraw_notification ();
			start_ticking ();
			changed ();
		}

		void pause ()
		{
			if (state != TimerState.RUNNING)
				return;
			left_when_paused = left ();
			state = TimerState.PAUSED;
			stop_ticking ();
			changed ();
		}

		void resume ()
		{
			if (state != TimerState.PAUSED)
				return;
			end_time = GLib.get_monotonic_time () + left_when_paused;
			state = TimerState.RUNNING;
			start_ticking ();
			changed ();
		}

		void stop ()
		{
			state = TimerState.IDLE;
			stop_ticking ();
			set_urgent (false);
			withdraw_notification ();
			changed ();
		}

		/**
		 * Adds time to a running or paused timer, or takes it away.
		 */
		void add_minutes (int minutes)
		{
			var delta = minutes * minute;
			if (state == TimerState.RUNNING) {
				var new_left = int64.max (minute, left () + delta);
				end_time = GLib.get_monotonic_time () + new_left;
				total = int64.max (total, new_left);
			} else if (state == TimerState.PAUSED) {
				left_when_paused = int64.max (minute, left_when_paused + delta);
				total = int64.max (total, left_when_paused);
			} else {
				return;
			}
			changed ();
		}

		void finish ()
		{
			state = TimerState.DONE;
			stop_ticking ();
			set_urgent (true);
			changed ();

			unowned GLib.Application? app = GLib.Application.get_default ();
			if (app != null) {
				var notification = new GLib.Notification (_("Time is up"));
				var minutes = (int) (total / minute);
				notification.set_body (ngettext ("The timer of %i minute has run out.", "The timer of %i minutes has run out.",
					minutes).printf (minutes));
				notification.set_priority (NotificationPriority.HIGH);
				app.send_notification (NOTIFICATION_ID, notification);
			}
		}

		void withdraw_notification ()
		{
			unowned GLib.Application? app = GLib.Application.get_default ();
			if (app != null)
				app.withdraw_notification (NOTIFICATION_ID);
		}

		void set_urgent (bool urgent)
		{
			if (urgent) {
				LastUrgent = GLib.get_monotonic_time ();
				State |= ItemState.URGENT;
			} else {
				State &= ~ItemState.URGENT;
			}
		}

		void start_ticking ()
		{
			if (tick_timer_id > 0U)
				return;
			tick_timer_id = Gdk.threads_add_timeout (250U, () => {
				if (left () <= 0) {
					tick_timer_id = 0U;
					finish ();
					return false;
				}
				// the text and the ring change about once a second
				var shown = (int) (left () / 1000000);
				if (shown != last_shown)
					changed ();
				return true;
			});
		}

		void stop_ticking ()
		{
			if (tick_timer_id > 0U) {
				GLib.Source.remove (tick_timer_id);
				tick_timer_id = 0U;
			}
		}

		void changed ()
		{
			last_shown = (int) (left () / 1000000);
			update_text ();
			reset_icon_buffer ();
		}

		/**
		 * The time left as "24:31", or "1:05:00" from an hour on.
		 */
		static string format_time (int64 microseconds)
		{
			var seconds = (int) ((microseconds + 999999) / 1000000);
			if (seconds >= 3600)
				return "%i:%02i:%02i".printf (seconds / 3600, seconds / 60 % 60, seconds % 60);
			return "%i:%02i".printf (seconds / 60, seconds % 60);
		}

		void update_text ()
		{
			switch (state) {
			case TimerState.RUNNING:
				Text = _("Timer: %s left").printf (format_time (left ()));
				break;
			case TimerState.PAUSED:
				Text = _("Timer paused: %s left").printf (format_time (left ()));
				break;
			case TimerState.DONE:
				Text = _("Timer: time is up");
				break;
			default:
				var minutes = ((TimerPreferences) Prefs).Minutes;
				Text = ngettext ("Timer: click to start %i minute", "Timer: click to start %i minutes",
					minutes).printf (minutes);
				break;
			}
		}

		protected override AnimationType on_clicked (PopupButton button, Gdk.ModifierType mod, uint32 event_time)
		{
			if (button != PopupButton.LEFT)
				return AnimationType.NONE;

			switch (state) {
			case TimerState.RUNNING:
				pause ();
				break;
			case TimerState.PAUSED:
				resume ();
				break;
			case TimerState.DONE:
				stop ();
				break;
			default:
				start (((TimerPreferences) Prefs).Minutes);
				break;
			}
			return AnimationType.NONE;
		}

		protected override AnimationType on_scrolled (Gdk.ScrollDirection direction, Gdk.ModifierType mod, uint32 event_time)
		{
			base.on_scrolled (direction, mod, event_time);

			if (direction == Gdk.ScrollDirection.UP || direction == Gdk.ScrollDirection.RIGHT)
				add_minutes (1);
			else if (direction == Gdk.ScrollDirection.DOWN || direction == Gdk.ScrollDirection.LEFT)
				add_minutes (-1);
			return AnimationType.NONE;
		}

		public override Gee.ArrayList<Gtk.MenuItem> get_menu_items ()
		{
			var items = new Gee.ArrayList<Gtk.MenuItem> ();

			if (state == TimerState.RUNNING || state == TimerState.PAUSED) {
				var item = (state == TimerState.RUNNING
					? create_menu_item (_("_Pause"), "media-playback-pause", true)
					: create_menu_item (_("_Resume"), "media-playback-start", true));
				item.activate.connect (() => {
					if (state == TimerState.RUNNING)
						pause ();
					else
						resume ();
				});
				items.add (item);

				item = create_menu_item (_("_Add 5 Minutes"), "list-add", true);
				item.activate.connect (() => add_minutes (5));
				items.add (item);

				item = create_menu_item (_("_Stop"), "media-playback-stop", true);
				item.activate.connect (stop);
				items.add (item);

				items.add (new Gtk.SeparatorMenuItem ());
			} else if (state == TimerState.DONE) {
				var item = create_menu_item (_("_Dismiss"), "window-close", true);
				item.activate.connect (stop);
				items.add (item);
				items.add (new Gtk.SeparatorMenuItem ());
			}

			int[] durations = { 1, 5, 10, 15, 25, 45, 60 };
			foreach (var minutes in durations) {
				string label;
				if (minutes < 60)
					label = ngettext ("%i Minute", "%i Minutes", minutes).printf (minutes);
				else
					label = ngettext ("%i Hour", "%i Hours", minutes / 60).printf (minutes / 60);
				var item = new Gtk.MenuItem.with_label (label);
				item.activate.connect (() => start (minutes));
				items.add (item);
			}

			return items;
		}

		/**
		 * The stopwatch while idle; the time left as a ring with the minutes in
		 * the middle while running, dimmed while paused.
		 */
		protected override void draw_icon (Surface surface)
		{
			if (state == TimerState.IDLE) {
				base.draw_icon (surface);
				return;
			}

			unowned Cairo.Context cr = surface.Context;
			DudesDock.DockletIcon.paint_tile (surface, "tile-violet");
			DudesDock.DockletIcon.begin (surface);

			const double CX = 64, CY = 61, RADIUS = 37;
			var fraction = (total > 0 ? (double) left () / total : 0.0).clamp (0.0, 1.0);
			var alpha = (state == TimerState.PAUSED ? 0.55 : 1.0);

			cr.set_line_width (11);
			cr.set_line_cap (Cairo.LineCap.ROUND);
			cr.new_sub_path ();
			cr.arc (CX, CY, RADIUS, 0, 2 * Math.PI);
			cr.set_source_rgba (1, 1, 1, 0.22);
			cr.stroke ();

			if (fraction > 0.0) {
				// the time left runs clockwise from the top and shrinks towards it
				cr.new_sub_path ();
				cr.arc (CX, CY, RADIUS, -Math.PI_2, -Math.PI_2 + 2 * Math.PI * fraction);
				cr.set_source_rgba (1, 1, 1, alpha);
				cr.stroke ();
			}

			// the minutes left, the seconds in the last minute
			var seconds = (int) ((left () + 999999) / 1000000);
			string text;
			if (state == TimerState.DONE)
				text = "0";
			else if (seconds >= 60)
				text = "%i".printf ((seconds + 59) / 60);
			else
				text = "0:%02i".printf (seconds);

			font.set_absolute_size ((text.length > 2 ? 26 : 38) * Pango.SCALE);
			layout.set_font_description (font);
			layout.set_text (text, -1);
			Pango.Rectangle ink, logical;
			layout.get_pixel_extents (out ink, out logical);
			cr.move_to (CX - ink.x - ink.width / 2.0, CY - ink.y - ink.height / 2.0);
			Pango.cairo_layout_path (cr, layout);
			if (state == TimerState.PAUSED) {
				cr.set_source_rgba (1, 1, 1, alpha);
				cr.fill ();
			} else {
				DudesDock.DockletIcon.fill_symbol (cr, SHADOW);
			}

			cr.restore ();
		}
	}
}
