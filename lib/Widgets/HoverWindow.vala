//
//  Copyright (C) 2011-2012 Robert Dyer, Rico Tzschichholz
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
	 * A hover window that shows labels for dock items.
	 * This window floats outside (but near) the dock.
	 */
	public class HoverWindow : Gtk.Window
	{
		const int PADDING = 10;
		
		const string POPUP_CLASS = "dudes-dock-popup";
		
		// A semi-transparent look for the dock's popups, the same with every theme; dark or
		// light following the theme. The @...@ names are filled in by load_popup_style.
		const string POPUP_CSS = """
			tooltip.dudes-dock-popup.background {
				background-color: @background@;
				background-image: none;
				border: 1px solid @edge@;
				border-radius: 10px;
				box-shadow: none;
			}
			tooltip.dudes-dock-popup,
			tooltip.dudes-dock-popup * {
				color: @text@;
				text-shadow: none;
				-gtk-icon-shadow: none;
			}
			tooltip.dudes-dock-popup button {
				background-color: transparent;
				background-image: none;
				border: none;
				border-radius: 6px;
				box-shadow: none;
			}
			tooltip.dudes-dock-popup button:hover {
				background-color: @hover@;
			}
			tooltip.dudes-dock-popup button.active {
				background-color: @active@;
			}
			tooltip.dudes-dock-popup button.active:hover {
				background-color: @active_hover@;
			}
		""";
		
		static Gtk.CssProvider? popup_provider = null;
		static bool popup_dark = false;
		static uint popup_update_id = 0U;
		
		/**
		 * Gives a popup window of the dock, like this one or the window preview,
		 * the dock's own semi-transparent look instead of the theme's tooltip colours.
		 * It is dark with a dark theme and light with a light one, and changes
		 * when the theme changes.
		 *
		 * @param window the popup window, with the css name "tooltip"
		 */
		public static void apply_popup_style (Gtk.Window window)
		{
			if (popup_provider == null) {
				unowned Gdk.Screen screen = window.get_screen ();
				popup_provider = new Gtk.CssProvider ();
				load_popup_style (screen);
				Gtk.StyleContext.add_provider_for_screen (screen, popup_provider,
					Gtk.STYLE_PROVIDER_PRIORITY_APPLICATION);
				
				unowned Gtk.Settings settings = Gtk.Settings.get_for_screen (screen);
				settings.notify["gtk-theme-name"].connect (schedule_popup_style_update);
				settings.notify["gtk-application-prefer-dark-theme"].connect (schedule_popup_style_update);
			}
			
			window.get_style_context ().add_class (POPUP_CLASS);
		}
		
		static void schedule_popup_style_update ()
		{
			// The new theme is loaded after the setting changed
			if (popup_update_id == 0U)
				popup_update_id = Gdk.threads_add_idle (() => {
					popup_update_id = 0U;
					var dark = theme_is_dark (Gdk.Screen.get_default ());
					if (dark != popup_dark)
						load_popup_style (Gdk.Screen.get_default ());
					return false;
				});
		}
		
		static void load_popup_style (Gdk.Screen screen)
		{
			popup_dark = theme_is_dark (screen);
			string[,] colors;
			if (popup_dark)
				colors = {
					{"@background@", "rgba(28, 30, 34, 0.8)"},
					{"@edge@", "rgba(255, 255, 255, 0.14)"},
					{"@text@", "#ffffff"},
					{"@hover@", "rgba(255, 255, 255, 0.12)"},
					{"@active@", "rgba(255, 255, 255, 0.07)"},
					{"@active_hover@", "rgba(255, 255, 255, 0.16)"}
				};
			else
				colors = {
					{"@background@", "rgba(250, 250, 252, 0.85)"},
					{"@edge@", "rgba(0, 0, 0, 0.14)"},
					{"@text@", "#1e1f22"},
					{"@hover@", "rgba(0, 0, 0, 0.08)"},
					{"@active@", "rgba(0, 0, 0, 0.05)"},
					{"@active_hover@", "rgba(0, 0, 0, 0.12)"}
				};
			
			var css = POPUP_CSS;
			for (var i = 0; i < colors.length[0]; i++)
				css = css.replace (colors[i,0], colors[i,1]);
			
			Logger.verbose ("HoverWindow: using the %s popup style", popup_dark ? "dark" : "light");
			try {
				popup_provider.load_from_data (css, -1);
			} catch (Error e) {
				warning ("Unable to load the popup style: %s", e.message);
			}
		}
		
		/**
		 * Whether the current theme is a dark one, judged by the background colour of its windows.
		 */
		static bool theme_is_dark (Gdk.Screen screen)
		{
			var path = new Gtk.WidgetPath ();
			path.append_type (typeof (Gtk.Window));
			var context = new Gtk.StyleContext ();
			context.set_screen (screen);
			context.set_path (path);
			
			Gdk.RGBA color;
			if (context.lookup_color ("theme_bg_color", out color))
				return 0.2126 * color.red + 0.7152 * color.green + 0.0722 * color.blue < 0.5;
			
			unowned Gtk.Settings settings = Gtk.Settings.get_for_screen (screen);
			return settings.gtk_application_prefer_dark_theme
				|| (settings.gtk_theme_name ?? "").down ().contains ("dark");
		}
		
		static construct
		{
			set_accessible_role (Atk.Role.TOOL_TIP);
			DudesDockCompat.gtk_widget_class_set_css_name ((GLib.ObjectClass) typeof (HoverWindow).class_ref (), "tooltip");
		}
		
		Gtk.Box box;
		Gtk.Label label;
		
		public HoverWindow ()
		{
			// A layer surface natively on Wayland needs a toplevel window
			GLib.Object (type: (environment_is_native_wayland () ? Gtk.WindowType.TOPLEVEL : Gtk.WindowType.POPUP),
				type_hint: Gdk.WindowTypeHint.TOOLTIP);
			LayerShell.init_popup (this);
		}
		
		construct
		{
			app_paintable = true;
			resizable = false;
			
			unowned Gdk.Screen screen = get_screen ();
			set_visual (screen.get_rgba_visual () ?? screen.get_system_visual ());
			
			get_style_context ().add_class (Gtk.STYLE_CLASS_TOOLTIP);
			apply_popup_style (this);
			
			box = new Gtk.Box (Gtk.Orientation.HORIZONTAL, 6);
			box.set_margin_left (6);
			box.set_margin_right (6);
			box.set_margin_top (6);
			box.set_margin_bottom (6);
			add (box);
			box.show ();
			
			label = new Gtk.Label (null);
			label.set_line_wrap (true);
			box.pack_start (label, false, false, 0);
		}
		
		/**
		 * Shows and centers the window according to the x/y location specified
		 * while accounting the dock's position.
		 *
		 * @param x the x location
		 * @param y the y location
		 * @param position the dock's position
		 */
		public void show_at (int x, int y, Gtk.PositionType position)
		{
			unowned Gdk.Screen screen = get_screen ();
			Gdk.Rectangle monitor;
			if (environment_is_session_desktop (XdgSessionDesktop.GNOME | XdgSessionDesktop.UBUNTU)) {
				screen.get_monitor_geometry (screen.get_monitor_at_point (x, y), out monitor);
			} else {
				monitor = screen.get_monitor_workarea (screen.get_monitor_at_point (x, y));
			}
			
			int width, height;
			if (environment_is_native_wayland ()) {
				// placed before it shows, otherwise it would show at the corner for a moment
				get_preferred_width (null, out width);
				get_preferred_height (null, out height);
			} else {
				// realize and show the window early to have current allocation-dimensions
				// this is also needed for being able to move override-redirect windows
				// on mutter-derived window-managers
				show ();
				
				width = get_allocated_width ();
				height = get_allocated_height ();
			}
			
			switch (position) {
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
			
			LayerShell.show_at (this, x, y);
		}
		
		/**
		 * Set the tooltip-text to show
		 *
		 * @param text the text to show
		 */
		public void set_text (string text)
		{
			label.set_text (text);
			if (text != null)
				label.show ();
			else
				label.hide ();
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
