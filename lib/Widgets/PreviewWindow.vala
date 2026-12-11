//
//  Copyright (C) 2026 Dudes Dock Developers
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
	 * A popup that shows a live preview of each window of an application.
	 * It floats outside (but near) the dock, like the {@link HoverWindow}.
	 */
	public class PreviewWindow : Gtk.Window
	{
		const int PADDING = 10;
		const int THUMB_WIDTH = 200;
		const int THUMB_HEIGHT = 125;
		const int MIN_THUMB_WIDTH = 64;
		const int SPACING = 6;
		const uint REFRESH_INTERVAL = 1000U;
		const uint HIDE_DELAY = 350U;

		static construct
		{
			set_accessible_role (Atk.Role.TOOL_TIP);
			DudesDockCompat.gtk_widget_class_set_css_name ((GLib.ObjectClass) typeof (PreviewWindow).class_ref (), "tooltip");
		}

		/**
		 * One window in the preview: its title, a thumbnail and a close button.
		 *
		 * The close button lies over the thumbnail's button instead of inside it:
		 * a button catches every click within it, so one inside would never get any.
		 */
		class Thumbnail : Gtk.Overlay
		{
			// One of them: an X11 window, or natively on Wayland a window of KWin
			public Bamf.Window? window { get; construct; }
			public uint32 xid { get; construct; }
			public Toplevel? toplevel { get; construct; }

			/**
			 * A new picture of the window came with another height.
			 */
			public signal void resized ();

			/**
			 * The thumbnail was clicked, outside of its close button.
			 */
			public signal void clicked ();

			int thumb_width;
			int thumb_height;
			string icon_name = "";
			Gtk.Button button;
			Gtk.Widget close_place;
			Gtk.Label title;
			Gtk.DrawingArea area;
			Cairo.ImageSurface? snapshot = null;
			// KWin's stream of the window
			void* capture = null;

			public Thumbnail (Bamf.Window window, int thumb_width, int thumb_height)
			{
				GLib.Object (window: window, xid: window.get_xid ());
				this.thumb_width = thumb_width;
				this.thumb_height = thumb_height;
				title.max_width_chars = int.max (8, thumb_width / 8);
				refresh ();
			}

			public Thumbnail.for_toplevel (Toplevel toplevel, string icon_name, int thumb_width, int thumb_height)
			{
				GLib.Object (toplevel: toplevel, xid: 0U);
				this.icon_name = icon_name;
				this.thumb_width = thumb_width;
				this.thumb_height = thumb_height;
				title.max_width_chars = int.max (8, thumb_width / 8);
				refresh ();
			}

			construct
			{
				button = new Gtk.Button ();
				button.relief = Gtk.ReliefStyle.NONE;
				button.can_focus = false;
				button.clicked.connect (() => clicked ());

				var box = new Gtk.Box (Gtk.Orientation.VERTICAL, 4);
				var header = new Gtk.Box (Gtk.Orientation.HORIZONTAL, 4);

				title = new Gtk.Label (null);
				title.ellipsize = Pango.EllipsizeMode.END;
				title.xalign = 0.0f;
				header.pack_start (title, true, true, 0);

				var close = new Gtk.Button.from_icon_name ("window-close-symbolic", Gtk.IconSize.MENU);
				close.relief = Gtk.ReliefStyle.NONE;
				close.can_focus = false;
				close.tooltip_text = _("Close");
				close.clicked.connect (() => {
					if (toplevel != null) {
						toplevel.close ();
						return;
					}
					Wnck.Screen.get_default ();
					unowned Wnck.Window? w = Wnck.Window.@get (xid);
					if (w != null)
						w.close (Gtk.get_current_event_time ());
				});
				// The thumbnail stays highlighted while the pointer is on its close button
				close.enter_notify_event.connect (() => {
					button.set_state_flags (Gtk.StateFlags.PRELIGHT, false);
					return Gdk.EVENT_PROPAGATE;
				});
				close.leave_notify_event.connect (() => {
					button.unset_state_flags (Gtk.StateFlags.PRELIGHT);
					return Gdk.EVENT_PROPAGATE;
				});

				// An empty place in the title row, which the close button covers
				close_place = new Gtk.Box (Gtk.Orientation.HORIZONTAL, 0);
				var size_group = new Gtk.SizeGroup (Gtk.SizeGroupMode.BOTH);
				size_group.add_widget (close);
				size_group.add_widget (close_place);
				header.pack_end (close_place, false, false, 0);

				area = new Gtk.DrawingArea ();
				area.draw.connect (draw_thumbnail);

				box.pack_start (header, false, false, 0);
				box.pack_start (area, false, false, 0);
				button.add (box);
				add (button);
				button.show_all ();

				// Until its place is known, in the top right corner instead of over everything
				close.halign = Gtk.Align.END;
				close.valign = Gtk.Align.START;
				add_overlay (close);
				close.show ();
				get_child_position.connect ((widget, out allocation) => {
					allocation = Gtk.Allocation ();
					int x, y;
					if (widget != close || close_place.get_allocated_width () <= 1
						|| !close_place.translate_coordinates (this, 0, 0, out x, out y))
						return false;
					allocation.x = x;
					allocation.y = y;
					allocation.width = close_place.get_allocated_width ();
					allocation.height = close_place.get_allocated_height ();
					return true;
				});

				destroy.connect (stop_capture);
			}

			/**
			 * Shows the thumbnail as the one of the active window.
			 */
			public void mark_active ()
			{
				button.get_style_context ().add_class ("active");
			}

			void stop_capture ()
			{
				if (capture == null)
					return;
				DudesDockCompat.screencast_stop (capture);
				capture = null;
			}

			// The stream sends a picture whenever the window changes
			void start_capture ()
			{
				if (capture != null || toplevel.uuid == "")
					return;

				var scale = get_scale_factor ();
				capture = DudesDockCompat.screencast_window (toplevel.uuid, thumb_width * scale, thumb_height * scale, (frame) => {
					snapshot = frame;
					if (update_size ())
						resized ();
				});
			}

			bool update_size ()
			{
				var scale = get_scale_factor ();
				var height = (snapshot != null ? int.max (1, snapshot.get_height () / scale) : thumb_height);
				int old_width, old_height;
				area.get_size_request (out old_width, out old_height);
				area.set_size_request (thumb_width, height);
				area.queue_draw ();

				return (old_height != height);
			}

			/**
			 * Updates the title and takes a new snapshot of the window.
			 *
			 * The thumbnail is as high as the snapshot, so a window wider than
			 * the thumbnail leaves no empty space below its title.
			 *
			 * @return whether the thumbnail changed its height
			 */
			public bool refresh ()
			{
				if (toplevel != null) {
					title.label = toplevel.title;
					button.tooltip_text = title.label;
					// No pictures of minimized windows
					if (toplevel.is_minimized ()) {
						stop_capture ();
						snapshot = null;
					} else {
						start_capture ();
					}
					return update_size ();
				}

				title.label = window.get_name () ?? "";
				button.tooltip_text = title.label;
				snapshot = take_snapshot ();

				var height = (snapshot != null ? snapshot.get_height () : thumb_height);
				int old_width, old_height;
				area.get_size_request (out old_width, out old_height);
				area.set_size_request (thumb_width, height);
				area.queue_draw ();

				return (old_height != height);
			}

			Cairo.ImageSurface? take_snapshot ()
			{
				Wnck.Screen.get_default ();
				unowned Wnck.Window? w = Wnck.Window.@get (xid);
				if (w == null || w.is_minimized ())
					return null;

				// Without compositing an obscured window has no contents to show,
				// and windows on other workspaces are unmapped.
				unowned Gdk.Screen screen = get_screen ();
				if (!screen.is_composited ())
					return null;
				unowned Wnck.Workspace? active = w.get_screen ().get_active_workspace ();
				if (active != null && !w.is_pinned () && !w.is_on_workspace (active))
					return null;

				unowned Gdk.X11.Display? display = (get_display () as Gdk.X11.Display);
				if (display == null)
					return null;

				Cairo.ImageSurface? surface = null;
				display.error_trap_push ();
				var foreign = new Gdk.X11.Window.foreign_for_display (display, (X.Window) xid);
				if (foreign != null) {
					var width = foreign.get_width ();
					var height = foreign.get_height ();
					if (width > 0 && height > 0) {
						var scale = double.min ((double) thumb_width / width, (double) thumb_height / height);
						scale = double.min (scale, 1.0);
						var w_scaled = int.max (1, (int) (width * scale));
						var h_scaled = int.max (1, (int) (height * scale));
						surface = new Cairo.ImageSurface (Cairo.Format.ARGB32, w_scaled, h_scaled);
						var cr = new Cairo.Context (surface);
						cr.scale (scale, scale);
						Gdk.cairo_set_source_window (cr, foreign, 0, 0);
						cr.get_source ().set_filter (Cairo.Filter.GOOD);
						cr.paint ();
						surface.flush ();
					}
				}
				if (display.error_trap_pop () != 0)
					surface = null;

				return surface;
			}

			bool draw_thumbnail (Gtk.Widget widget, Cairo.Context cr)
			{
				var width = widget.get_allocated_width ();
				var height = widget.get_allocated_height ();

				if (snapshot != null) {
					// The stream's pictures are in device pixels
					var scale = (toplevel != null ? widget.get_scale_factor () : 1);
					var x = (width - snapshot.get_width () / scale) / 2;
					var y = (height - snapshot.get_height () / scale) / 2;
					cr.save ();
					cr.translate (x, y);
					cr.scale (1.0 / scale, 1.0 / scale);
					cr.set_source_surface (snapshot, 0, 0);
					cr.paint ();
					cr.restore ();
					return Gdk.EVENT_STOP;
				}

				// No contents to show, e.g. a minimized window: draw its icon instead
				var size = int.min (int.min (width, height), 64) * widget.get_scale_factor ();
				Gdk.Pixbuf? icon = null;
				if (window != null)
					icon = WindowControl.get_window_icon (window);
				else if (icon_name != "")
					icon = DrawingService.load_icon (icon_name, size, size);
				if (icon == null)
					icon = DrawingService.load_icon ("application-default-icon;;application-x-executable", size, size);
				if (icon.width != size)
					icon = DrawingService.ar_scale (icon, size, size);

				var icon_surface = Gdk.cairo_surface_create_from_pixbuf (icon, widget.get_scale_factor (), null);
				var logical = size / widget.get_scale_factor ();
				cr.set_source_surface (icon_surface, (width - logical) / 2, (height - logical) / 2);
				cr.paint_with_alpha (0.85);

				return Gdk.EVENT_STOP;
			}
		}

		unowned DockController controller;
		Gtk.Box box;
		uint refresh_timer_id = 0U;
		uint hide_timer_id = 0U;
		Gtk.PositionType position;
		int anchor_x;
		int anchor_y;

		/**
		 * The application item whose windows are shown (if any).
		 */
		public ApplicationDockItem? Item { get; private set; default = null; }

		/**
		 * Whether the pointer is over the preview.
		 */
		public bool PointerInside { get; private set; default = false; }

		public PreviewWindow (DockController controller)
		{
			GLib.Object (type: (environment_is_native_wayland () ? Gtk.WindowType.TOPLEVEL : Gtk.WindowType.POPUP),
				type_hint: Gdk.WindowTypeHint.TOOLTIP);
			LayerShell.init_popup (this);
			this.controller = controller;
			controller.prefs.notify["WindowPreviews"].connect (handle_prefs_changed);
		}

		~PreviewWindow ()
		{
			controller.prefs.notify["WindowPreviews"].disconnect (handle_prefs_changed);
			stop_timers ();
		}

		construct
		{
			app_paintable = true;
			resizable = false;

			unowned Gdk.Screen screen = get_screen ();
			set_visual (screen.get_rgba_visual () ?? screen.get_system_visual ());

			get_style_context ().add_class (Gtk.STYLE_CLASS_TOOLTIP);
			HoverWindow.apply_popup_style (this);
			add_events (Gdk.EventMask.ENTER_NOTIFY_MASK | Gdk.EventMask.LEAVE_NOTIFY_MASK);

			box = new Gtk.Box (Gtk.Orientation.HORIZONTAL, SPACING);
			box.margin = 6;
			add (box);
			box.show ();
		}

		void handle_prefs_changed ()
		{
			if (!controller.prefs.WindowPreviews)
				hide_preview ();
		}

		/**
		 * Returns the windows of an item that a preview would show.
		 *
		 * @param item the item
		 * @return the item's normal (not transient) windows
		 */
		public static GLib.List<unowned Bamf.Window> get_preview_windows (DockItem? item)
		{
			var result = new GLib.List<unowned Bamf.Window> ();
			unowned ApplicationDockItem? app_item = (item as ApplicationDockItem);
			if (app_item == null || app_item.App == null || !app_item.App.is_running ())
				return result;

			foreach (unowned Bamf.View view in app_item.App.get_windows ()) {
				unowned Bamf.Window? window = (view as Bamf.Window);
				if (window == null || window.get_transient () != null)
					continue;
				if (window.get_window_type () != Bamf.WindowType.NORMAL)
					continue;
				result.append (window);
			}

			return result;
		}

		/**
		 * Whether a preview should be shown for the item.
		 *
		 * @param item the hovered item
		 */
		public bool wants_preview (DockItem? item)
		{
			if (!controller.prefs.WindowPreviews)
				return false;
			if (environment_is_native_wayland ())
				return (Toplevels.get_default ().can_preview && get_preview_toplevels (item).size > 0);
			return (get_preview_windows (item).length () > 0);
		}

		/**
		 * The windows of an item that a preview would show natively on Wayland.
		 */
		static Gee.ArrayList<Toplevel> get_preview_toplevels (DockItem? item)
		{
			unowned ApplicationDockItem? app_item = (item as ApplicationDockItem);
			if (app_item == null || app_item.WlApp == null)
				return new Gee.ArrayList<Toplevel> ();
			return app_item.WlApp.get_windows ();
		}

		/**
		 * Shows the windows of an application next to its dock item.
		 *
		 * @param item the application item
		 * @param x the x location of the item's hover point
		 * @param y the y location of the item's hover point
		 * @param position the dock's position
		 */
		public void show_for (ApplicationDockItem item, int x, int y, Gtk.PositionType position)
		{
			cancel_hide ();

			Item = item;
			this.position = position;
			anchor_x = x;
			anchor_y = y;

			if (!rebuild ())
				return;

			place ();

			if (refresh_timer_id == 0U)
				refresh_timer_id = Gdk.threads_add_timeout (REFRESH_INTERVAL, () => {
					if (!get_visible () || Item == null) {
						refresh_timer_id = 0U;
						return false;
					}
					refresh ();
					return true;
				});
		}

		/**
		 * Hides the preview after a short delay, unless the pointer goes
		 * over it or back over the item before that.
		 */
		public void schedule_hide ()
		{
			if (!get_visible () || hide_timer_id > 0U)
				return;

			hide_timer_id = Gdk.threads_add_timeout (HIDE_DELAY, () => {
				hide_timer_id = 0U;
				if (!PointerInside)
					hide_preview ();
				return false;
			});
		}

		/**
		 * Stops a hide scheduled with {@link schedule_hide}.
		 */
		public void cancel_hide ()
		{
			if (hide_timer_id > 0U) {
				GLib.Source.remove (hide_timer_id);
				hide_timer_id = 0U;
			}
		}

		/**
		 * Hides the preview now.
		 */
		public void hide_preview ()
		{
			stop_timers ();
			var was_visible = get_visible ();

			hide ();
			Item = null;
			PointerInside = false;
			box.foreach ((child) => child.destroy ());

			// the dock stays shown while the preview is open
			if (was_visible)
				controller.hide_manager.update_hovered ();
		}

		void stop_timers ()
		{
			cancel_hide ();
			if (refresh_timer_id > 0U) {
				GLib.Source.remove (refresh_timer_id);
				refresh_timer_id = 0U;
			}
		}

		/**
		 * Builds a thumbnail for each window, sized to fit the monitor.
		 *
		 * @return false if there was nothing to show and the preview was hidden
		 */
		bool rebuild ()
		{
			box.foreach ((child) => child.destroy ());

			var native = environment_is_native_wayland ();
			var windows = new GLib.List<unowned Bamf.Window> ();
			if (!native)
				windows = get_preview_windows (Item);
			var toplevels = (native ? get_preview_toplevels (Item) : new Gee.ArrayList<Toplevel> ());
			var count = (native ? toplevels.size : (int) windows.length ());
			if (count == 0) {
				hide_preview ();
				return false;
			}

			var vertical = (position == Gtk.PositionType.LEFT || position == Gtk.PositionType.RIGHT);
			box.orientation = (vertical ? Gtk.Orientation.VERTICAL : Gtk.Orientation.HORIZONTAL);

			// shrink the thumbnails until all of them fit on the monitor
			var monitor = get_monitor_area ();
			var thumb_width = THUMB_WIDTH;
			var thumb_height = THUMB_HEIGHT;
			// title row, button padding and spacing around each thumbnail
			const int EXTRA_W = 16 + SPACING;
			const int EXTRA_H = 44 + SPACING;
			if (vertical) {
				var available = monitor.height - 2 * PADDING - 12;
				if (count * (thumb_height + EXTRA_H) > available)
					thumb_height = int.max (MIN_THUMB_WIDTH * THUMB_HEIGHT / THUMB_WIDTH, available / count - EXTRA_H);
				thumb_width = thumb_height * THUMB_WIDTH / THUMB_HEIGHT;
			} else {
				var available = monitor.width - 2 * PADDING - 12;
				if (count * (thumb_width + EXTRA_W) > available)
					thumb_width = int.max (MIN_THUMB_WIDTH, available / count - EXTRA_W);
				thumb_height = thumb_width * THUMB_HEIGHT / THUMB_WIDTH;
			}

			foreach (unowned Bamf.Window window in windows) {
				var thumbnail = new Thumbnail (window, thumb_width, thumb_height);
				thumbnail.clicked.connect (thumbnail_clicked);
				if (window.is_active ())
					thumbnail.mark_active ();
				// thumbnails of different heights line up at the top
				thumbnail.valign = Gtk.Align.START;
				box.pack_start (thumbnail, false, false, 0);
				thumbnail.show ();
			}

			foreach (var toplevel in toplevels) {
				var thumbnail = new Thumbnail.for_toplevel (toplevel, Item.Icon, thumb_width, thumb_height);
				thumbnail.clicked.connect (thumbnail_clicked);
				thumbnail.resized.connect (place);
				if (toplevel.is_active ())
					thumbnail.mark_active ();
				thumbnail.valign = Gtk.Align.START;
				box.pack_start (thumbnail, false, false, 0);
				thumbnail.show ();
			}

			return true;
		}

		/**
		 * Refreshes the thumbnails, and rebuilds them when windows came or went.
		 */
		void refresh ()
		{
			var children = box.get_children ();
			var same = true;
			if (environment_is_native_wayland ()) {
				var toplevels = get_preview_toplevels (Item);
				same = (toplevels.size == children.length ());
				unowned GLib.List<unowned Gtk.Widget> child = children;
				foreach (var toplevel in toplevels) {
					if (!same || ((Thumbnail) child.data).toplevel != toplevel) {
						same = false;
						break;
					}
					child = child.next;
				}
			} else {
				same = refresh_windows_same (children);
			}

			if (!same) {
				if (rebuild ())
					place ();
				return;
			}

			var resized = false;
			foreach (unowned Gtk.Widget child in children)
				resized |= ((Thumbnail) child).refresh ();
			// keep the preview next to the item when it got higher or lower
			if (resized)
				place ();
		}

		bool refresh_windows_same (GLib.List<unowned Gtk.Widget> children)
		{
			var windows = get_preview_windows (Item);
			var same = (windows.length () == children.length ());
			if (same) {
				unowned GLib.List<unowned Gtk.Widget> child = children;
				foreach (unowned Bamf.Window window in windows) {
					if (((Thumbnail) child.data).xid != window.get_xid ()) {
						same = false;
						break;
					}
					child = child.next;
				}
			}
			return same;
		}

		void thumbnail_clicked (Thumbnail thumbnail)
		{
			var time = Gtk.get_current_event_time ();
			var toplevel = thumbnail.toplevel;
			Bamf.Window? window = thumbnail.window;
			hide_preview ();
			if (toplevel != null)
				toplevel.activate ();
			else if (window != null)
				WindowControl.focus_window (window, time);
		}

		Gdk.Rectangle get_monitor_area ()
		{
			unowned Gdk.Screen screen = get_screen ();
			var monitor_index = screen.get_monitor_at_point (anchor_x, anchor_y);
			if (environment_is_session_desktop (XdgSessionDesktop.GNOME | XdgSessionDesktop.UBUNTU)) {
				Gdk.Rectangle monitor;
				screen.get_monitor_geometry (monitor_index, out monitor);
				return monitor;
			}
			return screen.get_monitor_workarea (monitor_index);
		}

		/**
		 * Centers the window on the item's hover point, outside the dock.
		 */
		void place ()
		{
			var monitor = get_monitor_area ();

			// realize and show the window early to have current allocation-dimensions
			// this is also needed for being able to move override-redirect windows
			// on mutter-derived window-managers
			resize (1, 1);
			show ();

			int width, height;
			get_preferred_width (null, out width);
			get_preferred_height (null, out height);

			int x = anchor_x, y = anchor_y;
			switch (position) {
			default:
			case Gtk.PositionType.BOTTOM:
				x = x - width / 2;
				y = y - height - PADDING;
				break;
			case Gtk.PositionType.TOP:
				x = x - width / 2;
				y = y + PADDING;
				break;
			case Gtk.PositionType.LEFT:
				x = x + PADDING;
				y = y - height / 2;
				break;
			case Gtk.PositionType.RIGHT:
				x = x - width - PADDING;
				y = y - height / 2;
				break;
			}

			x = x.clamp (monitor.x, monitor.x + monitor.width - width);
			y = y.clamp (monitor.y, monitor.y + monitor.height - height);

			LayerShell.move (this, x, y);
		}

		/**
		 * {@inheritDoc}
		 */
		public override bool enter_notify_event (Gdk.EventCrossing event)
		{
			if (event.detail != Gdk.NotifyType.INFERIOR) {
				PointerInside = true;
				cancel_hide ();
			}
			return Gdk.EVENT_PROPAGATE;
		}

		/**
		 * {@inheritDoc}
		 */
		public override bool leave_notify_event (Gdk.EventCrossing event)
		{
			if (event.detail != Gdk.NotifyType.INFERIOR) {
				PointerInside = false;
				schedule_hide ();
			}
			return Gdk.EVENT_PROPAGATE;
		}

		/**
		 * {@inheritDoc}
		 */
		public override bool draw (Cairo.Context cr)
		{
			var width = get_allocated_width ();
			var height = get_allocated_height ();
			unowned Gtk.StyleContext context = get_style_context ();

			if (is_composited ()) {
				cr.save ();
				cr.set_operator (Cairo.Operator.CLEAR);
				cr.paint ();
				cr.restore ();

				shape_combine_region (null);

				context.render_background (cr, 0, 0, width, height);
				context.render_frame (cr, 0, 0, width, height);
			} else {
				var surface = get_window ().create_similar_surface (Cairo.Content.COLOR_ALPHA, width, height);
				var compat_cr = new Cairo.Context (surface);

				context.render_background (compat_cr, 0, 0, width, height);
				context.render_frame (compat_cr, 0, 0, width, height);

				var region = Gdk.cairo_region_create_from_surface (surface);
				shape_combine_region (region);
			}

			return base.draw (cr);
		}
	}
}
