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
	 * The icons of the docklets, in the style of the Dudes Dock logo.
	 * They are bundled with the library (see data/docklets/make-icons.py).
	 *
	 * Docklets which draw a changing icon paint a tile with {@link paint_tile}
	 * and draw on top of it in a 128x128 coordinate space, see {@link begin}.
	 */
	public class DockletIcon : GLib.Object
	{
		const string BASE_URI = "resource:///io/github/dudewayne/dudesdock/img/docklets/";

		/**
		 * The size of the coordinate space the icons are designed in.
		 */
		public const double DESIGN_SIZE = 128.0;

		DockletIcon ()
		{
		}

		/**
		 * The icon name of a bundled docklet icon, usable as an item's Icon.
		 *
		 * @param name the name of the icon, e.g. "trash-full"
		 * @return the icon name
		 */
		public static string get_uri (string name)
		{
			return BASE_URI + name + ".svg";
		}

		/**
		 * Paints an empty tile, e.g. "tile-coral", over the whole surface.
		 *
		 * @param surface the surface to paint on
		 * @param name the name of the tile
		 */
		public static void paint_tile (Surface surface, string name)
		{
			var size = int.min (surface.Width, surface.Height);
			var pbuf = DrawingService.load_icon (get_uri (name), size, size);
			unowned Cairo.Context cr = surface.Context;
			Gdk.cairo_set_source_pixbuf (cr, pbuf, (surface.Width - size) / 2, (surface.Height - size) / 2);
			cr.paint ();
		}

		/**
		 * Saves the context and scales it, so drawing uses the coordinates
		 * the icons are designed in. Call {@link Cairo.Context.restore} afterwards.
		 *
		 * @param surface the surface to draw on
		 */
		public static void begin (Surface surface)
		{
			var size = int.min (surface.Width, surface.Height);
			unowned Cairo.Context cr = surface.Context;
			cr.save ();
			cr.translate ((surface.Width - size) / 2, (surface.Height - size) / 2);
			cr.scale (size / DESIGN_SIZE, size / DESIGN_SIZE);
		}

		/**
		 * Adds a rounded rectangle to the current path.
		 */
		public static void rounded_rectangle (Cairo.Context cr, double x, double y, double width, double height, double radius)
		{
			cr.new_sub_path ();
			cr.arc (x + width - radius, y + radius, radius, -Math.PI_2, 0);
			cr.arc (x + width - radius, y + height - radius, radius, 0, Math.PI_2);
			cr.arc (x + radius, y + height - radius, radius, Math.PI_2, Math.PI);
			cr.arc (x + radius, y + radius, radius, Math.PI, 3 * Math.PI_2);
			cr.close_path ();
		}

		/**
		 * Sets a colour given as "#rrggbb".
		 */
		public static void set_source_hex (Cairo.Context cr, string hex, double alpha = 1.0)
		{
			var color = Gdk.RGBA ();
			color.parse (hex);
			cr.set_source_rgba (color.red, color.green, color.blue, alpha);
		}

		/**
		 * Fills the current path white, with the soft shadow the symbols of the
		 * icons have: the same shape 3 units lower in the given dark colour.
		 *
		 * @param cr the context, with the path to fill
		 * @param shadow the dark colour of the tile, as "#rrggbb"
		 */
		public static void fill_symbol (Cairo.Context cr, string shadow)
		{
			// copy_path () gives user coordinates, append_path () reads them in the current ones
			var path = cr.copy_path ();
			cr.new_path ();
			cr.save ();
			cr.translate (0, 3);
			cr.append_path (path);
			set_source_hex (cr, shadow, 0.4);
			cr.fill ();
			cr.restore ();
			cr.append_path (path);
			cr.set_source_rgb (1, 1, 1);
			cr.fill ();
		}
	}
}
