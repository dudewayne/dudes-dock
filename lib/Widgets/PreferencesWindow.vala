//
//  Copyright (C) 2014 Rico Tzschichholz
//  Modified by Dudemeister in 2026 for Dudes Dock.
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
	 * A small picture of a dock in a theme, on a desktop backdrop, for picking themes.
	 */
	class ThemePreview : Gtk.DrawingArea
	{
		const int ICON_SIZE = 48;
		const int ITEMS = 4;
		const string[] ICON_COLORS = { "#2b7fe0", "#e5483b", "#17a897", "#f28b1d" };
		
		public string theme_name { get; construct; }
		
		DockTheme theme;
		
		public ThemePreview (string theme_name)
		{
			Object (theme_name: theme_name);
		}
		
		construct
		{
			set_size_request (104, 54);
			theme = new DockTheme (theme_name);
			theme.load ("dock");
			// Follows the changes of the theme editor
			theme.notify.connect (theme_changed);
		}
		
		~ThemePreview ()
		{
			theme.notify.disconnect (theme_changed);
		}
		
		void theme_changed ()
		{
			queue_draw ();
		}
		
		public override bool draw (Cairo.Context cr)
		{
			var width = get_allocated_width ();
			var height = get_allocated_height ();
			
			// the desktop
			DockletIcon.rounded_rectangle (cr, 0, 0, width, height, 8);
			DockletIcon.set_source_hex (cr, "#5d6d82");
			cr.fill ();
			
			// the dock as it is laid out for four icons, see PositionManager.update_caches ()
			var scaled_icon_size = ICON_SIZE / 10.0;
			var horiz_padding = (int) (theme.HorizPadding * scaled_icon_size);
			var item_padding = (int) (theme.ItemPadding * scaled_icon_size);
			var top_offset = theme.get_top_offset () + (int) (theme.TopPadding * scaled_icon_size);
			var bottom_offset = theme.get_bottom_offset () + (int) (theme.BottomPadding * scaled_icon_size);
			var line_width = theme.LineWidth;
			
			var dock_width = ITEMS * (item_padding + ICON_SIZE) + 2 * horiz_padding + 4 * line_width;
			var background_height = int.max (1, ICON_SIZE + top_offset + bottom_offset);
			var dock_height = ICON_SIZE + top_offset + bottom_offset - int.min (0, top_offset);
			
			var scale = double.min ((width - 24.0) / dock_width, (height - 8.0) / dock_height);
			cr.save ();
			cr.translate ((width - dock_width * scale) / 2.0, height - dock_height * scale - 4);
			cr.scale (scale, scale);
			
			var model = new Surface.with_cairo_surface (1, 1, cr.get_target ());
			var background = theme.create_background (dock_width, background_height, Gtk.PositionType.BOTTOM, model);
			cr.set_source_surface (background.Internal, 0, dock_height - background_height);
			cr.paint ();
			
			var items_offset = 2 * line_width + int.max (0, horiz_padding);
			var icon_top = int.max (0, top_offset);
			for (var i = 0; i < ITEMS; i++) {
				var x = items_offset + item_padding / 2.0 + i * (item_padding + ICON_SIZE);
				DockletIcon.rounded_rectangle (cr, x + 2, icon_top + 2, ICON_SIZE - 4, ICON_SIZE - 4, 11);
				DockletIcon.set_source_hex (cr, ICON_COLORS[i]);
				cr.fill ();
			}
			cr.restore ();
			
			return Gdk.EVENT_STOP;
		}
	}
	
	[GtkTemplate (ui = "/io/github/dudewayne/dudesdock/ui/preferences.ui")]
	public class PreferencesWindow : Gtk.Window
	{
		/**
		 * The controller for this dock.
		 */
		public DockController controller { get; construct set; }
		
		DockPreferences prefs;
		
		[GtkChild]
		unowned Gtk.FlowBox fb_theme;
		[GtkChild]
		unowned Gtk.Button btn_edit_theme;
		
		ThemeEditor? theme_editor;
		[GtkChild]
		unowned Gtk.ListBox lb_pages;
		[GtkChild]
		unowned Gtk.Stack dock_preferences;
		[GtkChild]
		unowned Gtk.Button btn_reset_look;
		[GtkChild]
		unowned Gtk.Button btn_reset_position;
		[GtkChild]
		unowned Gtk.Button btn_reset_hiding;
		[GtkChild]
		unowned Gtk.Button btn_reset_apps;
		[GtkChild]
		unowned Gtk.Label l_version;
		[GtkChild]
		unowned Gtk.LinkButton btn_website;
		[GtkChild]
		unowned Gtk.Button btn_about;
		[GtkChild]
		unowned Gtk.Button btn_debug_info;
		[GtkChild]
		unowned Gtk.ComboBoxText cb_language;
		uint debug_info_timer_id = 0U;
		[GtkChild]
		unowned Gtk.ComboBoxText cb_hidemode;
		[GtkChild]
		unowned Gtk.ComboBoxText cb_display_plug;
		[GtkChild]
		unowned Gtk.ComboBoxText cb_position;
		[GtkChild]
		unowned Gtk.ComboBoxText cb_alignment;
		[GtkChild]
		unowned Gtk.ComboBoxText cb_items_alignment;
		
		[GtkChild]
		unowned Gtk.SpinButton sp_hide_delay;
		[GtkChild]
		unowned Gtk.SpinButton sp_unhide_delay;
		[GtkChild]
		unowned Gtk.Scale s_offset;
		[GtkChild]
		unowned Gtk.Scale s_zoom_percent;
		
		[GtkChild]
		unowned Gtk.Adjustment adj_hide_delay;
		[GtkChild]
		unowned Gtk.Adjustment adj_unhide_delay;
		[GtkChild]
		unowned Gtk.Adjustment adj_iconsize;
		[GtkChild]
		unowned Gtk.Adjustment adj_offset;
		[GtkChild]
		unowned Gtk.Adjustment adj_zoom_percent;
		
		[GtkChild]
		unowned Gtk.Switch sw_hide;
		[GtkChild]
		unowned Gtk.Switch sw_primary_display;
		[GtkChild]
		unowned Gtk.Switch sw_workspace_only;
		[GtkChild]
		unowned Gtk.Switch sw_show_unpinned;
		[GtkChild]
		unowned Gtk.Switch sw_lock_items;
		[GtkChild]
		unowned Gtk.Switch sw_pressure_reveal;
		[GtkChild]
		unowned Gtk.Switch sw_zoom_enabled;
		[GtkChild]
		unowned Gtk.Switch sw_per_monitor;
		[GtkChild]
		unowned Gtk.Switch sw_auto_pinning;
		[GtkChild]
		unowned Gtk.Switch sw_tooltips;
		[GtkChild]
		unowned Gtk.Switch sw_window_previews;
		[GtkChild]
		unowned Gtk.Switch sw_autostart;
		
		[GtkChild]
		unowned Gtk.IconView view_docklets;
		
		// The sidebar's list blends into the sidebar, with rounded rows
		const string CSS = """
			.dudes-dock-sidebar list {
				background-color: transparent;
			}
			.dudes-dock-sidebar list row {
				border-radius: 6px;
				margin-bottom: 2px;
			}
			.dudes-dock-preferences flowboxchild {
				border-radius: 8px;
				padding: 4px;
			}
		""";
		
		static construct
		{
			var provider = new Gtk.CssProvider ();
			try {
				provider.load_from_data (CSS, -1);
				Gtk.StyleContext.add_provider_for_screen (Gdk.Screen.get_default (), provider,
					Gtk.STYLE_PROVIDER_PRIORITY_APPLICATION);
			} catch (Error e) {
				warning ("Unable to load the style of the preferences: %s", e.message);
			}
		}
		
		public PreferencesWindow (DockController controller)
		{
			Object (controller: controller);
		}
		
		construct
		{
			// For the window list and window switchers; the header bar shows the same
			title = _("Dudes Dock Preferences");
			
			prefs = controller.prefs;
			
			init_pages ();
			init_dock_tab ();
			init_docklets_tab ();
			init_general_tab ();
			connect_signals ();
			
			notify["controller"].connect (controller_changed);
			// The autostart entry can be changed by other programs while this window is closed
			show.connect (update_autostart);
		}
		
		void controller_changed ()
		{
			disconnect_signals ();
			
			prefs = controller.prefs;
			
			init_dock_tab ();
			connect_signals ();
		}
		
		public override bool key_press_event (Gdk.EventKey event)
		{
			if (event.keyval == Gdk.Key.Escape)
				hide ();
			
			return base.key_press_event (event);
		}
		
		void prefs_changed (Object o, ParamSpec prop)
		{
			switch (prop.name) {
			case "Alignment":
				cb_alignment.active_id = ((int) prefs.Alignment).to_string ();
				break;
			case "AutoPinning":
				sw_auto_pinning.set_active (prefs.AutoPinning);
				break;
			case "CurrentWorkspaceOnly":
				sw_workspace_only.set_active (prefs.CurrentWorkspaceOnly);
				break;
			case "IconSize":
				adj_iconsize.value = prefs.IconSize;
				break;
			case "ItemsAlignment":
				cb_items_alignment.active_id = ((int) prefs.ItemsAlignment).to_string ();
				break;
			case "HideMode":
				var hide_none = (prefs.HideMode != HideType.NONE);
				sw_hide.set_active (hide_none);
				if (!hide_none)
					cb_hidemode.active_id = ((int) prefs.HideMode).to_string ();
				break;
			case "LockItems":
				sw_lock_items.set_active (prefs.LockItems);
				break;
			case "Monitor":
				var pos = 0;
				foreach (unowned string plug_name in DudesDock.PositionManager.get_monitor_plug_names (get_screen ())) {
					if (plug_name == prefs.Monitor)
						cb_display_plug.set_active (pos);
					pos++;
				}
				break;
			case "Offset":
				adj_offset.value = prefs.Offset;
				break;
			case "PinnedOnly":
				sw_show_unpinned.set_active (!prefs.PinnedOnly);
				break;
			case "Position":
				cb_position.active_id = ((int) prefs.Position).to_string ();
				break;
			case "PressureReveal":
				sw_pressure_reveal.set_active (prefs.PressureReveal);
				break;
			case "Theme":
				select_theme ();
				break;
			case "TooltipsEnabled":
				sw_tooltips.set_active (prefs.TooltipsEnabled);
				break;
			case "WindowPreviews":
				sw_window_previews.set_active (prefs.WindowPreviews);
				break;
			case "HideDelay":
				adj_hide_delay.value = prefs.HideDelay;
				break;
			case "UnhideDelay":
				adj_unhide_delay.value = prefs.UnhideDelay;
				break;
			case "PerMonitorSettings":
				sw_per_monitor.set_active (prefs.PerMonitorSettings);
				break;
			case "ZoomEnabled":
				sw_zoom_enabled.set_active (prefs.ZoomEnabled);
				break;
			case "ZoomPercent":
				adj_zoom_percent.value = prefs.ZoomPercent;
				break;
			// Ignored settings
			case "DockItems":
				break;
			default:
				warning ("%s not supported", prop.name);
				break;
			}
			
		}
		
		void theme_activated (Gtk.FlowBox box, Gtk.FlowBoxChild child)
		{
			// the child's name is the name of the theme's folder
			prefs.Theme = child.name;
		}
		
		void select_theme ()
		{
			foreach (unowned Gtk.Widget widget in fb_theme.get_children ()) {
				unowned Gtk.FlowBoxChild child = (Gtk.FlowBoxChild) widget;
				if (child.name == prefs.Theme) {
					fb_theme.select_child (child);
					return;
				}
			}
			fb_theme.unselect_all ();
		}
		
		/**
		 * Shows the page of the row picked in the sidebar.
		 */
		void page_selected (Gtk.ListBoxRow? row)
		{
			if (row != null)
				dock_preferences.visible_child_name = row.name;
		}
		
		static string format_percent (Gtk.Scale scale, double value)
		{
			return "%i%%".printf ((int) Math.round (value));
		}

		void init_pages ()
		{
			lb_pages.row_selected.connect (page_selected);
			lb_pages.select_row (lb_pages.get_row_at_index (0));

			s_zoom_percent.format_value.connect (format_percent);
			s_offset.format_value.connect (format_percent);
			
			btn_reset_look.clicked.connect (() => {
				// the theme first: picking it sets the zoom, which is reset afterwards
				reset_settings ({ "theme", "icon-size", "zoom-enabled", "zoom-percent",
					"per-monitor-settings", "monitor-settings" });
			});
			btn_reset_position.clicked.connect (() => {
				reset_settings ({ "position", "monitor", "alignment", "offset", "items-alignment" });
			});
			btn_reset_hiding.clicked.connect (() => {
				reset_settings ({ "hide-mode", "hide-delay", "unhide-delay", "pressure-reveal" });
			});
			btn_reset_apps.clicked.connect (() => {
				reset_settings ({ "pinned-only", "current-workspace-only", "auto-pinning", "lock-items",
					"tooltips-enabled", "window-previews" });
			});
		}
		
		void reset_settings (string[] keys)
		{
			foreach (unowned string key in keys)
				prefs.settings.reset (key);
		}
		
		void init_general_tab ()
		{
			unowned AbstractMain? app = (Application.get_default () as AbstractMain);
			l_version.label = (app != null ? app.build_version
				: "%u.%u.%u".printf (get_major_version (), get_minor_version (), get_micro_version ()));
			btn_website.uri = (app != null ? app.main_url : "https://github.com/dudewayne/dudes-dock");
			btn_website.tooltip_text = btn_website.uri;
			btn_about.clicked.connect (() => {
				unowned GLib.Application? application = Application.get_default ();
				if (application != null)
					application.activate_action ("about", null);
			});
			btn_debug_info.clicked.connect (copy_debug_info);
			init_language ();
			destroy.connect (() => {
				if (debug_info_timer_id > 0U) {
					Source.remove (debug_info_timer_id);
					debug_info_timer_id = 0U;
				}
			});
		}
		
		void init_language ()
		{
			var settings = create_settings ("io.github.dudewayne.dudesdock");
			
			cb_language.append ("", _("Same as the desktop"));
			foreach (var language in Languages.list_available (Build.GETTEXT_PACKAGE, Build.DATADIR + "/locale")) {
				var label = (language.percent >= 100 ? language.name
					: _("%s (%i%% translated)").printf (language.name, language.percent));
				cb_language.append (language.code, label);
			}
			
			var current = settings.get_string (Languages.SETTINGS_KEY);
			if (!cb_language.set_active_id (current))
				cb_language.set_active_id ("");
			
			cb_language.changed.connect (() => {
				var code = cb_language.get_active_id () ?? "";
				if (code == settings.get_string (Languages.SETTINGS_KEY))
					return;
				settings.set_string (Languages.SETTINGS_KEY, code);
				
				// Start again in the new language, the preferences open again there
				unowned AbstractMain? app = (Application.get_default () as AbstractMain);
				if (app != null)
					Idle.add (() => {
						app.restart ();
						return Source.REMOVE;
					});
			});
		}
		
		void copy_debug_info ()
		{
			unowned AbstractMain? app = (Application.get_default () as AbstractMain);
			var report = (app != null ? app.get_debug_info () : DebugInfo.collect (l_version.label, null));
			Gtk.Clipboard.get_for_display (get_display (), Gdk.SELECTION_CLIPBOARD).set_text (report, -1);
			
			btn_debug_info.label = _("Copied");
			if (debug_info_timer_id > 0U)
				Source.remove (debug_info_timer_id);
			debug_info_timer_id = Timeout.add_seconds (2, () => {
				debug_info_timer_id = 0U;
				btn_debug_info.label = _("Copy");
				return Source.REMOVE;
			});
		}
		
		void hidemode_changed (Gtk.ComboBox widget)
		{
			prefs.HideMode = (HideType) int.parse (widget.get_active_id ());
		}
		
		void position_changed (Gtk.ComboBox widget)
		{
			prefs.Position = (Gtk.PositionType) int.parse (widget.get_active_id ());
		}
		
		void alignment_changed (Gtk.ComboBox widget)
		{
			prefs.Alignment = (Gtk.Align) int.parse (widget.get_active_id ());
			cb_items_alignment.sensitive = (prefs.Alignment == Gtk.Align.FILL);
			s_offset.sensitive = (prefs.Alignment == Gtk.Align.CENTER);
		}
		
		void items_alignment_changed (Gtk.ComboBox widget)
		{
			prefs.ItemsAlignment = (Gtk.Align) int.parse (widget.get_active_id ());
		}
		
		void hide_toggled (GLib.Object widget, ParamSpec param)
		{
			if (((Gtk.Switch) widget).get_active ()) {
				prefs.HideMode = HideType.INTELLIGENT;
				cb_hidemode.sensitive = true;
				sp_hide_delay.sensitive = true;
				sp_unhide_delay.sensitive = true;
				sw_pressure_reveal.sensitive = true;
			} else {
				prefs.HideMode = HideType.NONE;
				cb_hidemode.sensitive = false;
				sp_hide_delay.sensitive = false;
				sp_unhide_delay.sensitive = false;
				sw_pressure_reveal.sensitive = false;
			}
		}
		
		void primary_display_toggled (GLib.Object widget, ParamSpec param)
		{
			if (((Gtk.Switch) widget).get_active ()) {
				prefs.Monitor = "";
				cb_display_plug.sensitive = false;
			} else {
				prefs.Monitor = cb_display_plug.get_active_text ();
				cb_display_plug.sensitive = true;
			}
		}
		
		void workspace_only_toggled (GLib.Object widget, ParamSpec param)
		{
			prefs.CurrentWorkspaceOnly = ((Gtk.Switch) widget).get_active ();
		}
		
		void show_unpinned_toggled (GLib.Object widget, ParamSpec param)
		{
			prefs.PinnedOnly = !((Gtk.Switch) widget).get_active ();
		}
		
		void lock_items_toggled (GLib.Object widget, ParamSpec param)
		{
			prefs.LockItems = ((Gtk.Switch) widget).get_active ();
		}
		
		void auto_pinning_toggled (GLib.Object widget, ParamSpec param)
		{
			prefs.AutoPinning = ((Gtk.Switch) widget).get_active ();
		}
		
		void tooltips_toggled (GLib.Object widget, ParamSpec param)
		{
			prefs.TooltipsEnabled = ((Gtk.Switch) widget).get_active ();
		}
		
		void window_previews_toggled (GLib.Object widget, ParamSpec param)
		{
			prefs.WindowPreviews = ((Gtk.Switch) widget).get_active ();
		}
		
		void update_autostart ()
		{
			unowned AbstractMain? app = (Application.get_default () as AbstractMain);
			sw_autostart.sensitive = (app != null);
			sw_autostart.set_active (app != null && Autostart.is_enabled (app.exec_name));
		}
		
		void autostart_toggled (GLib.Object widget, ParamSpec param)
		{
			unowned AbstractMain? app = (Application.get_default () as AbstractMain);
			var enabled = sw_autostart.get_active ();
			if (app == null || enabled == Autostart.is_enabled (app.exec_name))
				return;
			
			try {
				Autostart.set_enabled (app.exec_name, app.program_name, app.app_icon, enabled);
			} catch (Error e) {
				warning ("Could not change the autostart entry (%s)", e.message);
				update_autostart ();
			}
		}
		
		void pressure_reveal_toggled (GLib.Object widget, ParamSpec param)
		{
			prefs.PressureReveal = ((Gtk.Switch) widget).get_active ();
		}
		
		void per_monitor_toggled (GLib.Object widget, ParamSpec param)
		{
			prefs.PerMonitorSettings = ((Gtk.Switch) widget).get_active ();
		}
		
		void zoom_enabled_toggled (GLib.Object widget, ParamSpec param)
		{
			if (((Gtk.Switch) widget).get_active ()) {
				prefs.ZoomEnabled = true;
				s_zoom_percent.sensitive = true;
			} else {
				prefs.ZoomEnabled = false;
				s_zoom_percent.sensitive = false;
			}
		}
		
		void iconsize_changed (Gtk.Adjustment adj)
		{
			prefs.IconSize = (int) adj.value;
		}
		
		void offset_changed (Gtk.Adjustment adj)
		{
			prefs.Offset = (int) adj.value;
		}
		
		void hide_delay_changed (Gtk.Adjustment adj)
		{
			prefs.HideDelay = (int) adj.value;
		}
		
		void unhide_delay_changed (Gtk.Adjustment adj)
		{
			prefs.UnhideDelay = (int) adj.value;
		}
		
		void zoom_percent_changed (Gtk.Adjustment adj)
		{
			prefs.ZoomPercent = (int) adj.value;
		}
		
		void monitor_changed (Gtk.ComboBox widget)
		{
			prefs.Monitor = ((Gtk.ComboBoxText) widget).get_active_text ();
		}
		
		void connect_signals ()
		{
			prefs.notify.connect (prefs_changed);
			
			fb_theme.child_activated.connect (theme_activated);
			btn_edit_theme.clicked.connect (edit_theme);
			cb_hidemode.changed.connect (hidemode_changed);
			cb_position.changed.connect (position_changed);
			adj_hide_delay.value_changed.connect (hide_delay_changed);
			adj_unhide_delay.value_changed.connect (unhide_delay_changed);
			cb_display_plug.changed.connect (monitor_changed);
			adj_iconsize.value_changed.connect (iconsize_changed);
			adj_offset.value_changed.connect (offset_changed);
			adj_zoom_percent.value_changed.connect (zoom_percent_changed);
			sw_hide.notify["active"].connect (hide_toggled);
			sw_primary_display.notify["active"].connect (primary_display_toggled);
			sw_workspace_only.notify["active"].connect (workspace_only_toggled);
			sw_show_unpinned.notify["active"].connect (show_unpinned_toggled);
			sw_lock_items.notify["active"].connect (lock_items_toggled);
			sw_pressure_reveal.notify["active"].connect (pressure_reveal_toggled);
			sw_zoom_enabled.notify["active"].connect (zoom_enabled_toggled);
			sw_per_monitor.notify["active"].connect (per_monitor_toggled);
			sw_auto_pinning.notify["active"].connect (auto_pinning_toggled);
			sw_tooltips.notify["active"].connect (tooltips_toggled);
			sw_window_previews.notify["active"].connect (window_previews_toggled);
			sw_autostart.notify["active"].connect (autostart_toggled);
			cb_alignment.changed.connect (alignment_changed);
			cb_items_alignment.changed.connect (items_alignment_changed);
		}
		
		void disconnect_signals ()
		{
			prefs.notify.disconnect (prefs_changed);
			
			fb_theme.child_activated.disconnect (theme_activated);
			btn_edit_theme.clicked.disconnect (edit_theme);
			cb_hidemode.changed.disconnect (hidemode_changed);
			cb_position.changed.disconnect (position_changed);
			adj_hide_delay.value_changed.disconnect (hide_delay_changed);
			adj_unhide_delay.value_changed.disconnect (unhide_delay_changed);
			cb_display_plug.changed.disconnect (monitor_changed);
			adj_iconsize.value_changed.disconnect (iconsize_changed);
			adj_offset.value_changed.disconnect (offset_changed);
			adj_zoom_percent.value_changed.disconnect (zoom_percent_changed);
			sw_hide.notify["active"].disconnect (hide_toggled);
			sw_primary_display.notify["active"].disconnect (primary_display_toggled);
			sw_workspace_only.notify["active"].disconnect (workspace_only_toggled);
			sw_show_unpinned.notify["active"].disconnect (show_unpinned_toggled);
			sw_lock_items.notify["active"].disconnect (lock_items_toggled);
			sw_pressure_reveal.notify["active"].disconnect (pressure_reveal_toggled);
			sw_zoom_enabled.notify["active"].disconnect (zoom_enabled_toggled);
			sw_per_monitor.notify["active"].disconnect (per_monitor_toggled);
			sw_auto_pinning.notify["active"].disconnect (auto_pinning_toggled);
			sw_tooltips.notify["active"].disconnect (tooltips_toggled);
			sw_window_previews.notify["active"].disconnect (window_previews_toggled);
			sw_autostart.notify["active"].disconnect (autostart_toggled);
			cb_alignment.changed.disconnect (alignment_changed);
			cb_items_alignment.changed.disconnect (items_alignment_changed);
		}
		
		/**
		 * Opens the theme editor for the dock's theme, after making a copy of it
		 * unless it is one of the user's own.
		 */
		void edit_theme ()
		{
			var name = prefs.Theme;
			if (!UserThemes.is_user_theme (name)) {
				var new_name = UserThemes.ask_name (this, _("Copy Theme"),
					_("“%s” comes with Dudes Dock and stays as it is. Name your own copy to edit:").printf (DudesDock.Theme.get_display_name (name)),
					_("_Copy and Edit"), UserThemes.suggest_copy_name (name));
				if (new_name == null)
					return;
				try {
					UserThemes.copy (name, new_name);
				} catch (Error e) {
					UserThemes.show_error (this, _("The theme could not be copied."), e);
					return;
				}
				name = new_name;
				prefs.Theme = name;
				fill_themes ();
			}
			
			if (theme_editor != null)
				theme_editor.destroy ();
			theme_editor = new ThemeEditor (prefs, name, this);
			theme_editor.themes_changed.connect (fill_themes);
			theme_editor.destroy.connect (() => theme_editor = null);
			theme_editor.present ();
		}
		
		void fill_themes ()
		{
			foreach (unowned Gtk.Widget widget in fb_theme.get_children ())
				widget.destroy ();
			foreach (unowned string theme in DudesDock.Theme.get_theme_list ()) {
				var preview = new Gtk.Box (Gtk.Orientation.VERTICAL, 6);
				preview.margin = 2;
				preview.add (new ThemePreview (theme));
				preview.add (new Gtk.Label (DudesDock.Theme.get_display_name (theme)));
				var child = new Gtk.FlowBoxChild ();
				child.name = theme;
				child.tooltip_text = DudesDock.Theme.get_display_name (theme);
				child.add (preview);
				child.show_all ();
				fb_theme.add (child);
			}
			select_theme ();
		}
		
		void init_dock_tab ()
		{
			fill_themes ();

			cb_hidemode.active_id = ((int) prefs.HideMode).to_string ();
			cb_hidemode.sensitive = (prefs.HideMode != HideType.NONE);
			cb_position.active_id = ((int) prefs.Position).to_string ();
			adj_hide_delay.value = prefs.HideDelay;
			adj_unhide_delay.value = prefs.UnhideDelay;

			var pos = 0;
			cb_display_plug.remove_all ();
			foreach (unowned string plug_name in DudesDock.PositionManager.get_monitor_plug_names (get_screen ())) {
				cb_display_plug.append ("%i".printf (pos), plug_name);
				if (plug_name == prefs.Monitor)
					cb_display_plug.set_active (pos);
				pos++;
			}
			if (prefs.Monitor == "")
				cb_display_plug.set_active (0);
			cb_display_plug.sensitive = (prefs.Monitor != "");
			
			sp_hide_delay.sensitive = (prefs.HideMode != HideType.NONE);
			sp_unhide_delay.sensitive = (prefs.HideMode != HideType.NONE);
			
			adj_iconsize.value = prefs.IconSize;
			adj_offset.value = prefs.Offset;
			adj_zoom_percent.value = prefs.ZoomPercent;
			s_offset.sensitive = (prefs.Alignment == Gtk.Align.CENTER);
			s_zoom_percent.sensitive = prefs.ZoomEnabled;
			sw_hide.set_active (prefs.HideMode != HideType.NONE);
			sw_primary_display.set_active (prefs.Monitor == "");
			sw_workspace_only.set_active (prefs.CurrentWorkspaceOnly);
			sw_show_unpinned.set_active (!prefs.PinnedOnly);
			sw_lock_items.set_active (prefs.LockItems);
			sw_pressure_reveal.set_active (prefs.PressureReveal);
			sw_zoom_enabled.set_active (prefs.ZoomEnabled);
			sw_per_monitor.set_active (prefs.PerMonitorSettings);
			sw_auto_pinning.set_active (prefs.AutoPinning);
			sw_tooltips.set_active (prefs.TooltipsEnabled);
			sw_window_previews.set_active (prefs.WindowPreviews);
			update_autostart ();
			cb_alignment.active_id = ((int) prefs.Alignment).to_string ();
			cb_items_alignment.active_id = ((int) prefs.ItemsAlignment).to_string ();
			cb_items_alignment.sensitive = (prefs.Alignment == Gtk.Align.FILL);
		}
		
		void init_docklets_tab ()
		{
			var model_docklets = new DockletViewModel ();
			var sorted_docklets = new Gtk.TreeModelSort.with_model (model_docklets);
			
			Gtk.TargetEntry te = { "text/dudes-dock-uri-list", Gtk.TargetFlags.SAME_APP, 0};
			view_docklets.enable_model_drag_source (Gdk.ModifierType.BUTTON1_MASK, { te }, Gdk.DragAction.PRIVATE);
			view_docklets.set_text_column (DockletViewModel.Column.NAME);
			view_docklets.set_tooltip_column (DockletViewModel.Column.DESCRIPTION);
			view_docklets.set_pixbuf_column (DockletViewModel.Column.PIXBUF);
			view_docklets.drag_begin.connect_after (view_drag_begin);
			view_docklets.item_activated.connect (view_item_activated);
			
			foreach (var docklet in DockletManager.get_default ().list_docklets ()) {
				// e.g. the workspaces natively on Wayland
				if (!docklet.is_supported ())
					continue;
				var pixbuf = DrawingService.load_icon (docklet.get_icon (), 48, 48);
				model_docklets.add (docklet.get_id (), docklet.get_name (), docklet.get_description (), docklet.get_icon (), pixbuf);
			}
			
			sorted_docklets.set_sort_column_id (DockletViewModel.Column.NAME, Gtk.SortType.ASCENDING);
			view_docklets.set_model (sorted_docklets);
		}
		
		[CCode (instance_pos = -1)]
		void view_drag_begin (Gtk.Widget widget, Gdk.DragContext context)
		{
			unowned Gtk.IconView view = (Gtk.IconView) widget;
			var selection = view.get_selected_items ();
			unowned List<Gtk.TreePath>? path_list = selection.first ();
			if (path_list == null)
				return;
			
			unowned Gtk.TreeModel model = view.get_model ();
			Gtk.TreeIter iter;
			GLib.Value val;
			var path = path_list.data;
			model.get_iter (out iter, path);
			model.get_value (iter, DockletViewModel.Column.ICON, out val);
			
			var icon_name = val.get_string ();
			var icon_size = prefs.IconSize;
			var window_scale_factor = get_window ().get_scale_factor ();
			icon_size *= window_scale_factor;
			var surface = DrawingService.load_icon_for_scale (icon_name, icon_size, icon_size, window_scale_factor);
			surface.set_device_offset (-icon_size / 2.0, -icon_size / 2.0);
			Gtk.drag_set_icon_surface (context, surface);
		}
		
		[CCode (instance_pos = -1)]
		void view_item_activated (Gtk.IconView view, Gtk.TreePath path)
		{
			unowned ApplicationDockItemProvider? provider = (controller.default_provider as ApplicationDockItemProvider);
			if (provider == null)
				return;
			
			unowned Gtk.TreeModel model = view.get_model ();
			Gtk.TreeIter iter;
			GLib.Value val;
			model.get_iter (out iter, path);
			model.get_value (iter, DockletViewModel.Column.ID, out val);
			
			var uri = "%s%s".printf (DOCKLET_URI_PREFIX, val.get_string ());
			debug ("Try to add docklet for '%s'", uri);
			provider.add_item_with_uri (uri);
		}
	}
}
