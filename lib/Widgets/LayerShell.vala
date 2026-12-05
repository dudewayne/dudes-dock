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
	 * Places the dock's windows natively on Wayland, with the layer-shell protocol.
	 *
	 * Wayland clients can't position their windows, so every window of the dock becomes a
	 * layer surface anchored to the top left corner of its monitor, and its margins put it
	 * at the coordinates the dock calculated. The space the dock reserves is a separate,
	 * invisible surface along the dock's edge, see {@link create_zone}.
	 *
	 * On X11 these methods do what the dock did before: move the window.
	 */
	public class LayerShell : GLib.Object
	{
		LayerShell ()
		{
		}

		/**
		 * Makes a window the dock itself, above normal windows.
		 * Call before the window is realized.
		 */
		public static void init_dock (Gtk.Window window)
		{
#if HAVE_LAYER_SHELL
			if (!environment_is_native_wayland ())
				return;

			init (window, GtkLayerShell.Layer.TOP, "dudes-dock");
#endif
		}

		/**
		 * Makes a window a popup of the dock, like the tooltip, above the dock.
		 * Call before the window is realized.
		 */
		public static void init_popup (Gtk.Window window)
		{
#if HAVE_LAYER_SHELL
			if (!environment_is_native_wayland ())
				return;

			init (window, GtkLayerShell.Layer.OVERLAY, "dudes-dock-popup");
#endif
		}

#if HAVE_LAYER_SHELL
		static void init (Gtk.Window window, GtkLayerShell.Layer layer, string name_space)
		{
			GtkLayerShell.init_for_window (window);
			GtkLayerShell.set_namespace (window, name_space);
			GtkLayerShell.set_layer (window, layer);
			GtkLayerShell.set_keyboard_mode (window, GtkLayerShell.KeyboardMode.NONE);
			// Placed by the full monitor, like the coordinates the dock calculates
			GtkLayerShell.set_exclusive_zone (window, -1);
			GtkLayerShell.set_anchor (window, GtkLayerShell.Edge.TOP, true);
			GtkLayerShell.set_anchor (window, GtkLayerShell.Edge.LEFT, true);
		}

		static unowned Gdk.Monitor monitor_at (Gtk.Window window, int x, int y)
		{
			return window.get_display ().get_monitor_at_point (x, y);
		}
#endif

		/**
		 * Moves a window to screen coordinates.
		 */
		public static void move (Gtk.Window window, int x, int y)
		{
#if HAVE_LAYER_SHELL
			if (environment_is_native_wayland ()) {
				place (window, monitor_at (window, x, y), x, y);
				return;
			}
#endif
			window.move (x, y);
		}

		/**
		 * Moves a window to screen coordinates on the given monitor.
		 *
		 * Coordinates slightly outside the monitor stay on it, unlike with {@link move}.
		 */
		public static void move_on_monitor (Gtk.Window window, Gdk.Monitor? monitor, int x, int y)
		{
#if HAVE_LAYER_SHELL
			if (environment_is_native_wayland ()) {
				place (window, monitor ?? monitor_at (window, x, y), x, y);
				return;
			}
#endif
			window.move (x, y);
		}

		/**
		 * Shows a window at screen coordinates.
		 *
		 * On X11 the window is shown first, so mutter-derived window-managers let it move;
		 * on Wayland it is placed first, so it doesn't show up at the corner for a moment.
		 */
		public static void show_at (Gtk.Window window, int x, int y)
		{
#if HAVE_LAYER_SHELL
			if (environment_is_native_wayland ()) {
				move (window, x, y);
				window.show ();
				return;
			}
#endif
			window.show ();
			window.move (x, y);
		}

		/**
		 * Lets a window get the keyboard when clicked, e.g. while it shows a menu,
		 * or never. Does nothing on X11.
		 */
		public static void set_keyboard (Gtk.Window window, bool keyboard)
		{
#if HAVE_LAYER_SHELL
			if (!environment_is_native_wayland ())
				return;
			
			GtkLayerShell.set_keyboard_mode (window, keyboard ? GtkLayerShell.KeyboardMode.EXCLUSIVE : GtkLayerShell.KeyboardMode.NONE);
#endif
		}
		
#if HAVE_LAYER_SHELL
		static void place (Gtk.Window window, Gdk.Monitor monitor, int x, int y)
		{
			// Changing the monitor maps the surface again, only do it when needed
			if (GtkLayerShell.get_monitor (window) != monitor)
				GtkLayerShell.set_monitor (window, monitor);

			var geo = monitor.get_geometry ();
			GtkLayerShell.set_margin (window, GtkLayerShell.Edge.LEFT, x - geo.x);
			GtkLayerShell.set_margin (window, GtkLayerShell.Edge.TOP, y - geo.y);
		}
#endif

		/**
		 * Creates the invisible window that reserves space for a dock.
		 *
		 * On X11 the dock window itself reserves the space with struts.
		 *
		 * @return the window, or null on X11
		 */
		public static Gtk.Window? create_zone ()
		{
#if HAVE_LAYER_SHELL
			if (!environment_is_native_wayland ())
				return null;

			var window = new Gtk.Window (Gtk.WindowType.TOPLEVEL);
			window.accept_focus = false;
			window.can_focus = false;
			window.app_paintable = true;
			window.set_size_request (1, 1);

			unowned Gdk.Screen screen = window.get_screen ();
			window.set_visual (screen.get_rgba_visual () ?? screen.get_system_visual ());

			GtkLayerShell.init_for_window (window);
			GtkLayerShell.set_namespace (window, "dudes-dock-zone");
			GtkLayerShell.set_layer (window, GtkLayerShell.Layer.BOTTOM);
			GtkLayerShell.set_keyboard_mode (window, GtkLayerShell.KeyboardMode.NONE);

			window.draw.connect ((cr) => {
				cr.set_operator (Cairo.Operator.CLEAR);
				cr.paint ();
				return Gdk.EVENT_STOP;
			});
			// Clicks go through it
			window.realize.connect (() => {
				window.get_window ().input_shape_combine_region (new Cairo.Region (), 0, 0);
			});

			return window;
#else
			return null;
#endif
		}

		/**
		 * Reserves space at an edge of a monitor with a window from {@link create_zone}.
		 *
		 * @param window the window
		 * @param monitor the monitor
		 * @param position the edge
		 * @param size the space to reserve, or 0 to reserve none
		 */
		public static void set_zone (Gtk.Window window, Gdk.Monitor monitor, Gtk.PositionType position, int size)
		{
#if HAVE_LAYER_SHELL
			if (size <= 0) {
				window.hide ();
				return;
			}

			if (GtkLayerShell.get_monitor (window) != monitor)
				GtkLayerShell.set_monitor (window, monitor);

			// The edge and both edges across it, which the protocol needs for an exclusive zone
			var horizontal = (position == Gtk.PositionType.TOP || position == Gtk.PositionType.BOTTOM);
			GtkLayerShell.set_anchor (window, GtkLayerShell.Edge.TOP, position == Gtk.PositionType.TOP || !horizontal);
			GtkLayerShell.set_anchor (window, GtkLayerShell.Edge.BOTTOM, position == Gtk.PositionType.BOTTOM || !horizontal);
			GtkLayerShell.set_anchor (window, GtkLayerShell.Edge.LEFT, position == Gtk.PositionType.LEFT || horizontal);
			GtkLayerShell.set_anchor (window, GtkLayerShell.Edge.RIGHT, position == Gtk.PositionType.RIGHT || horizontal);
			GtkLayerShell.set_exclusive_zone (window, size);

			window.show ();
#endif
		}
	}
}
