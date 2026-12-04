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
	 * The user's own themes: copies of a theme that can be edited, renamed and deleted.
	 */
	public class UserThemes : GLib.Object
	{
		UserThemes ()
		{
		}

		/**
		 * Whether the theme is one of the user's own, which can be edited: a
		 * writable folder in the user's themes folder.
		 */
		public static bool is_user_theme (string name)
		{
			var folder = Paths.AppThemeFolder.get_child (name);
			try {
				var info = folder.query_info (FileAttribute.STANDARD_TYPE + "," + FileAttribute.ACCESS_CAN_WRITE,
					FileQueryInfoFlags.NONE);
				return info.get_file_type () == FileType.DIRECTORY
					&& info.get_attribute_boolean (FileAttribute.ACCESS_CAN_WRITE);
			} catch {
				return false;
			}
		}

		/**
		 * Whether a theme with this folder name exists already.
		 */
		public static bool exists (string name)
		{
			foreach (unowned string theme in Theme.get_theme_list ())
				if (theme == name)
					return true;
			return false;
		}

		/**
		 * The folder name for a name typed by the user: spaces become underscores.
		 */
		public static string folder_name (string display_name)
		{
			var name = display_name.strip ().replace ("/", "").replace (" ", "_");
			while (name.has_prefix ("."))
				name = name.substring (1);
			return name;
		}

		/**
		 * A display name for a copy of the theme that is not taken yet.
		 */
		public static string suggest_copy_name (string name)
		{
			var base_name = _("%s Custom").printf (Theme.get_display_name (name));
			var suggestion = base_name;
			for (var i = 2; exists (folder_name (suggestion)); i++)
				suggestion = "%s %i".printf (base_name, i);
			return suggestion;
		}

		/**
		 * Copies a theme into the user's themes folder.
		 *
		 * @param name the theme to copy
		 * @param new_name the folder name of the copy
		 */
		public static void copy (string name, string new_name) throws Error
		{
			var target = Paths.AppThemeFolder.get_child (new_name);
			target.make_directory_with_parents ();

			var source = Theme.get_theme_folder (name);
			if (source == null)
				return;

			var enumerator = source.enumerate_children (FileAttribute.STANDARD_NAME + "," + FileAttribute.STANDARD_TYPE,
				FileQueryInfoFlags.NONE);
			FileInfo info;
			while ((info = enumerator.next_file ()) != null) {
				if (info.get_file_type () != FileType.REGULAR)
					continue;
				var file = source.get_child (info.get_name ());
				file.copy (target.get_child (info.get_name ()), FileCopyFlags.NONE);
				// The copy of a system file must be writable
				FileUtils.chmod (target.get_child (info.get_name ()).get_path (), 0644);
			}
		}

		public static void rename (string name, string new_name) throws Error
		{
			Paths.AppThemeFolder.get_child (name).move (Paths.AppThemeFolder.get_child (new_name), FileCopyFlags.NONE);
		}

		public static void delete (string name) throws Error
		{
			var folder = Paths.AppThemeFolder.get_child (name);
			var enumerator = folder.enumerate_children (FileAttribute.STANDARD_NAME + "," + FileAttribute.STANDARD_TYPE,
				FileQueryInfoFlags.NOFOLLOW_SYMLINKS);
			FileInfo info;
			while ((info = enumerator.next_file ()) != null) {
				if (info.get_file_type () == FileType.DIRECTORY)
					throw new IOError.NOT_EMPTY ("%s contains a folder", folder.get_path ());
				folder.get_child (info.get_name ()).delete ();
			}
			folder.delete ();
		}

		/**
		 * Asks for the name of a theme.
		 *
		 * @return the folder name of a theme that doesn't exist yet, or null if cancelled
		 */
		public static string? ask_name (Gtk.Window parent, string title, string text, string button, string suggestion)
		{
			var dialog = new Gtk.Dialog.with_buttons (title, parent, Gtk.DialogFlags.MODAL | Gtk.DialogFlags.DESTROY_WITH_PARENT,
				_("_Cancel"), Gtk.ResponseType.CANCEL, button, Gtk.ResponseType.OK);
			dialog.set_default_response (Gtk.ResponseType.OK);

			var box = new Gtk.Box (Gtk.Orientation.VERTICAL, 8);
			box.margin = 12;
			var label = new Gtk.Label (text);
			label.xalign = 0;
			label.wrap = true;
			label.max_width_chars = 45;
			box.add (label);
			var entry = new Gtk.Entry ();
			entry.text = suggestion;
			entry.activates_default = true;
			box.add (entry);
			var error_label = new Gtk.Label ("");
			error_label.xalign = 0;
			error_label.get_style_context ().add_class ("dim-label");
			box.add (error_label);
			dialog.get_content_area ().add (box);

			unowned Gtk.Widget ok = dialog.get_widget_for_response (Gtk.ResponseType.OK);
			entry.changed.connect (() => {
				var name = folder_name (entry.text);
				if (name == "") {
					error_label.label = _("Please enter a name.");
					ok.sensitive = false;
				} else if (exists (name)) {
					error_label.label = _("A theme with this name exists already.");
					ok.sensitive = false;
				} else {
					error_label.label = "";
					ok.sensitive = true;
				}
			});
			entry.changed ();

			dialog.show_all ();
			string? result = null;
			if (dialog.run () == Gtk.ResponseType.OK)
				result = folder_name (entry.text);
			dialog.destroy ();
			return result;
		}

		public static void show_error (Gtk.Window parent, string text, Error e)
		{
			var dialog = new Gtk.MessageDialog (parent, Gtk.DialogFlags.MODAL | Gtk.DialogFlags.DESTROY_WITH_PARENT,
				Gtk.MessageType.ERROR, Gtk.ButtonsType.NONE, "%s", text);
			// Not GTK's button, its text follows the desktop's language, not the dock's
			dialog.add_button (_("_Close"), Gtk.ResponseType.CLOSE);
			dialog.secondary_text = e.message;
			dialog.run ();
			dialog.destroy ();
		}
	}

	/**
	 * Edits one of the user's own themes. Every change is saved right away, so the
	 * dock shows it while editing.
	 */
	public class ThemeEditor : Gtk.Window
	{
		const uint SAVE_DELAY = 150U;

		public DockPreferences prefs { get; construct; }
		public string theme_name { get; private set; }

		/**
		 * The theme was renamed or deleted.
		 */
		public signal void themes_changed ();

		DockTheme theme;
		string original_contents = "";
		uint save_timer_id = 0U;
		bool updating = false;

		Gtk.HeaderBar header;
		Gtk.Box preview_box;
		Gtk.Button undo_button;

		// Updates the controls from the theme
		Gee.ArrayList<ControlUpdate> updates = new Gee.ArrayList<ControlUpdate> ();

		delegate double GetNumber ();
		delegate void SetNumber (double value);
		delegate Color GetColor ();
		delegate void SetColor (Color color);
		delegate bool GetFlag ();
		delegate void SetFlag (bool value);
		delegate string FormatNumber (double value);

		class ControlUpdate
		{
			public ControlUpdateFunc func;
			public ControlUpdate (owned ControlUpdateFunc func)
			{
				this.func = (owned) func;
			}
		}
		delegate void ControlUpdateFunc ();

		public ThemeEditor (DockPreferences prefs, string theme_name, Gtk.Window? parent)
		{
			Object (prefs: prefs, type: Gtk.WindowType.TOPLEVEL);
			this.theme_name = theme_name;
			if (parent != null)
				transient_for = parent;

			build ();
			load_theme ();
		}

		~ThemeEditor ()
		{
			if (theme != null)
				theme.notify.disconnect (theme_notified);
		}

		public override void destroy ()
		{
			save_now ();
			base.destroy ();
		}

		void build ()
		{
			name = "dudes-dock-theme-editor";
			get_style_context ().add_class ("dudes-dock-preferences");
			set_default_size (620, 720);
			window_position = Gtk.WindowPosition.CENTER_ON_PARENT;
			icon_name = "dudes-dock";

			header = new Gtk.HeaderBar ();
			header.show_close_button = true;
			header.title = _("Theme Editor");
			set_titlebar (header);

			undo_button = new Gtk.Button.with_mnemonic (_("_Undo Changes"));
			undo_button.tooltip_text = _("Go back to the theme as it was when the editor opened");
			undo_button.sensitive = false;
			undo_button.clicked.connect (undo_changes);
			header.pack_start (undo_button);

			var menu = new Gtk.Menu ();
			var item = new Gtk.MenuItem.with_mnemonic (_("_Rename…"));
			item.activate.connect (rename_theme);
			menu.append (item);
			item = new Gtk.MenuItem.with_mnemonic (_("Open Theme _Folder"));
			item.activate.connect (() => System.get_default ().open (Paths.AppThemeFolder.get_child (theme_name)));
			menu.append (item);
			menu.append (new Gtk.SeparatorMenuItem ());
			item = new Gtk.MenuItem.with_mnemonic (_("_Delete Theme…"));
			item.activate.connect (delete_theme);
			menu.append (item);
			menu.show_all ();
			var menu_button = new Gtk.MenuButton ();
			menu_button.image = new Gtk.Image.from_icon_name ("open-menu-symbolic", Gtk.IconSize.BUTTON);
			menu_button.tooltip_text = _("More actions");
			menu_button.popup = menu;
			header.pack_end (menu_button);

			var content = new Gtk.Box (Gtk.Orientation.VERTICAL, 18);
			content.margin = 24;

			var intro = new Gtk.Label (_("Changes are saved right away; the dock shows them while you edit."));
			intro.xalign = 0;
			intro.wrap = true;
			intro.get_style_context ().add_class ("dim-label");
			content.add (intro);

			preview_box = new Gtk.Box (Gtk.Orientation.HORIZONTAL, 0);
			preview_box.halign = Gtk.Align.CENTER;
			content.add (preview_box);

			var group = add_group (content, _("Background"));
			add_color (group, _("Top colour"), _("The colour of the background at its outer edge"),
				() => theme.FillStartColor, (c) => theme.FillStartColor = c);
			add_color (group, _("Bottom colour"), _("The colour of the background at the screen edge, blended into the top colour"),
				() => theme.FillEndColor, (c) => theme.FillEndColor = c);
			add_color (group, _("Outline colour"), _("The line around the background"),
				() => theme.OuterStrokeColor, (c) => theme.OuterStrokeColor = c);
			add_color (group, _("Inner line colour"), _("A soft highlight just inside the outline"),
				() => theme.InnerStrokeColor, (c) => theme.InnerStrokeColor = c);
			add_number (group, _("Line width"), _("The width of the outline and the inner line"), 0, 6, 1, 0,
				() => theme.LineWidth, (v) => theme.LineWidth = (int) v, (v) => _("%i px").printf ((int) v));
			add_number (group, _("Corner roundness"), _("The corners away from the screen edge"), 0, 100, 1, 0,
				() => theme.TopRoundness, (v) => theme.TopRoundness = (int) v, (v) => _("%i px").printf ((int) v));
			add_number (group, _("Corner roundness at the screen edge"), _("The corners next to the screen edge"), 0, 100, 1, 0,
				() => theme.BottomRoundness, (v) => theme.BottomRoundness = (int) v, (v) => _("%i px").printf ((int) v));

			// The paddings are stored in tenths of the icon size and shown as percent of it
			group = add_group (content, _("Spacing"));
			add_number (group, _("At the ends"), _("The space between the first and last icon and the ends of the dock, in percent of the icon size"), 0, 10, 0.5, 1,
				() => theme.HorizPadding, (v) => theme.HorizPadding = v, format_tenths);
			add_number (group, _("Above the icons"), _("The space between the icons and the top of the background; below zero the icons stick out of it"), -15, 10, 0.5, 1,
				() => theme.TopPadding, (v) => theme.TopPadding = v, format_tenths);
			add_number (group, _("Below the icons"), _("The space between the icons and the screen edge"), 0, 10, 0.5, 1,
				() => theme.BottomPadding, (v) => theme.BottomPadding = v, format_tenths);
			add_number (group, _("Between the icons"), _("The space between two icons"), 0, 10, 0.5, 1,
				() => theme.ItemPadding, (v) => theme.ItemPadding = v, format_tenths);

			group = add_group (content, _("Indicators and effects"));
			add_number (group, _("Indicator size"), _("The dots under running applications, in percent of the icon size"), 0, 10, 0.5, 1,
				() => theme.IndicatorSize, (v) => theme.IndicatorSize = v, format_tenths);
			add_number (group, _("Icon shadow"), _("The shadow behind each icon, in percent of the icon size"), 0, 5, 0.25, 2,
				() => theme.IconShadowSize, (v) => theme.IconShadowSize = v, format_tenths);
			add_color (group, _("Badge colour"), _("The colour of counters on icons; fully transparent uses the desktop's colour"),
				() => theme.BadgeColor, (c) => theme.BadgeColor = c);
			add_number (group, _("Urgent colour shift"), _("How far the colour of badges and the urgent glow is turned on the colour wheel"), -180, 180, 5, 0,
				() => theme.UrgentHueShift, (v) => theme.UrgentHueShift = (int) v, (v) => "%i°".printf ((int) v));
			add_number (group, _("Urgent glow"), _("The glow of an application that needs attention while the dock is hidden, in percent of the icon size"), 0, 60, 1, 0,
				() => theme.GlowSize, (v) => theme.GlowSize = (int) v, format_tenths);

			group = add_group (content, _("Zoom"));
			add_flag (group, _("Zoom on hover"), _("Icons grow under the pointer; picking the theme applies it to the dock"),
				() => theme.ZoomEnabled, (v) => {
					theme.ZoomEnabled = v;
					prefs.ZoomEnabled = v;
				});
			add_number (group, _("Zoom level"), _("How large icons grow under the pointer"), 100, 200, 5, 0,
				() => theme.ZoomPercent, (v) => {
					theme.ZoomPercent = (int) v;
					prefs.ZoomPercent = (int) v;
				}, (v) => "%i%%".printf ((int) v));

			var advanced = new Gtk.Expander.with_mnemonic ("<b>%s</b>".printf (_("_Animations and hiding")));
			advanced.use_markup = true;
			advanced.get_style_context ().add_class ("dudes-dock-group-title");
			var advanced_box = new Gtk.Box (Gtk.Orientation.VERTICAL, 18);
			advanced_box.margin_top = 12;
			advanced.add (advanced_box);
			content.add (advanced);

			group = add_group (advanced_box, _("Bouncing"));
			add_number (group, _("Launch bounce"), _("How high an icon bounces when its application starts, in icon sizes"), 0, 3, 0.05, 2,
				() => theme.LaunchBounceHeight, (v) => theme.LaunchBounceHeight = v, format_plain);
			add_number (group, _("Launch bounce time"), null, 0, 3000, 25, 0,
				() => theme.LaunchBounceTime, (v) => theme.LaunchBounceTime = (int) v, format_ms);
			add_number (group, _("Urgent bounce"), _("How high an icon bounces when its application needs attention, in icon sizes"), 0, 5, 0.05, 2,
				() => theme.UrgentBounceHeight, (v) => theme.UrgentBounceHeight = v, format_plain);
			add_number (group, _("Urgent bounce time"), null, 0, 3000, 25, 0,
				() => theme.UrgentBounceTime, (v) => theme.UrgentBounceTime = (int) v, format_ms);

			group = add_group (advanced_box, _("Animations"));
			add_number (group, _("Click"), _("The flash of an icon when it is clicked"), 0, 1000, 25, 0,
				() => theme.ClickTime, (v) => theme.ClickTime = (int) v, format_ms);
			add_number (group, _("Active window"), _("The glow moving to the application of the active window"), 0, 1000, 25, 0,
				() => theme.ActiveTime, (v) => theme.ActiveTime = (int) v, format_ms);
			add_number (group, _("Icons sliding"), _("Icons sliding in and out of the dock"), 0, 5000, 25, 0,
				() => theme.SlideTime, (v) => theme.SlideTime = (int) v, format_ms);
			add_number (group, _("Icons moving"), _("Icons making room or moving to a new place"), 0, 2000, 25, 0,
				() => theme.ItemMoveTime, (v) => theme.ItemMoveTime = (int) v, format_ms);
			add_number (group, _("Urgent glow time"), _("How long the urgent glow is shown"), 0, 30000, 500, 0,
				() => theme.GlowTime, (v) => theme.GlowTime = (int) v, format_ms);
			add_number (group, _("Urgent glow pulse"), _("The time of one pulse of the urgent glow"), 0, 5000, 50, 0,
				() => theme.GlowPulseTime, (v) => theme.GlowPulseTime = (int) v, format_ms);

			group = add_group (advanced_box, _("Hiding"));
			// xgettext:no-c-format
			var fade_description = _("Below 100% the dock fades to this opacity instead of sliding away");
			add_number (group, _("Opacity when hidden"), fade_description, 0, 1, 0.05, 2,
				() => theme.FadeOpacity, (v) => theme.FadeOpacity = v, (v) => "%i%%".printf ((int) Math.round (v * 100)));
			add_number (group, _("Slide time"), _("How long the dock takes to slide away or back"), 0, 2000, 25, 0,
				() => theme.HideTime, (v) => theme.HideTime = (int) v, format_ms);
			add_number (group, _("Fade time"), _("How long the dock takes to fade out or in"), 0, 2000, 25, 0,
				() => theme.FadeTime, (v) => theme.FadeTime = (int) v, format_ms);
			add_flag (group, _("Background slides first"), _("The background and the icons hide at different speeds and reach the screen edge together"),
				() => theme.CascadeHide, (v) => theme.CascadeHide = v);

			var scrolled = new Gtk.ScrolledWindow (null, null);
			scrolled.hscrollbar_policy = Gtk.PolicyType.NEVER;
			scrolled.add (content);
			add (scrolled);
			scrolled.show_all ();
			header.show_all ();
		}

		static string format_tenths (double value)
		{
			return "%g%%".printf (Math.round (value * 100) / 10);
		}

		static string format_plain (double value)
		{
			return "%.2f".printf (value);
		}

		static string format_ms (double value)
		{
			return _("%i ms").printf ((int) value);
		}

		static Gtk.ListBox add_group (Gtk.Box parent, string title)
		{
			var box = new Gtk.Box (Gtk.Orientation.VERTICAL, 8);
			var label = new Gtk.Label (title);
			label.xalign = 0;
			label.get_style_context ().add_class ("dudes-dock-group-title");
			var attributes = new Pango.AttrList ();
			attributes.insert (Pango.attr_weight_new (Pango.Weight.BOLD));
			label.attributes = attributes;
			box.add (label);

			var frame = new Gtk.Frame (null);
			frame.shadow_type = Gtk.ShadowType.IN;
			var list = new Gtk.ListBox ();
			list.selection_mode = Gtk.SelectionMode.NONE;
			frame.add (list);
			box.add (frame);
			parent.add (box);
			return list;
		}

		static void add_row (Gtk.ListBox list, string title, string? description, Gtk.Widget control)
		{
			var row = new Gtk.ListBoxRow ();
			row.activatable = false;
			row.selectable = false;
			var hbox = new Gtk.Box (Gtk.Orientation.HORIZONTAL, 12);
			hbox.margin_start = 14;
			hbox.margin_end = 14;
			hbox.margin_top = 10;
			hbox.margin_bottom = 10;

			var vbox = new Gtk.Box (Gtk.Orientation.VERTICAL, 2);
			vbox.hexpand = true;
			vbox.valign = Gtk.Align.CENTER;
			var label = new Gtk.Label (title);
			label.xalign = 0;
			label.mnemonic_widget = control;
			vbox.add (label);
			if (description != null) {
				var desc = new Gtk.Label (description);
				desc.xalign = 0;
				desc.wrap = true;
				desc.max_width_chars = 40;
				desc.get_style_context ().add_class ("dim-label");
				var attributes = new Pango.AttrList ();
				attributes.insert (Pango.attr_scale_new (0.9));
				desc.attributes = attributes;
				vbox.add (desc);
			}
			hbox.add (vbox);

			control.valign = Gtk.Align.CENTER;
			hbox.add (control);
			row.add (hbox);
			list.add (row);
		}

		void add_number (Gtk.ListBox list, string title, string? description, double min, double max, double step, int digits,
			owned GetNumber get, owned SetNumber set, owned FormatNumber format)
		{
			var scale = new Gtk.Scale.with_range (Gtk.Orientation.HORIZONTAL, min, max, step);
			scale.width_request = 170;
			scale.digits = digits;
			scale.draw_value = false;
			// A label of its own, so the sliders of all rows line up
			var label = new Gtk.Label ("");
			label.width_chars = 8;
			label.xalign = 1;
			label.get_style_context ().add_class ("dim-label");
			var box = new Gtk.Box (Gtk.Orientation.HORIZONTAL, 6);
			box.add (scale);
			box.add (label);
			scale.value_changed.connect (() => {
				label.label = format (Math.round (scale.get_value () / step) * step);
				if (updating)
					return;
				// Snap to the step, as a drag doesn't
				var value = Math.round (scale.get_value () / step) * step;
				set (value);
				changed ();
			});
			updates.add (new ControlUpdate (() => {
				// Values out of the range stay as they are until the slider is moved
				var adjustment = scale.adjustment;
				var value = get ();
				adjustment.lower = double.min (min, value);
				adjustment.upper = double.max (max, value);
				adjustment.value = value;
				label.label = format (value);
			}));
			add_row (list, title, description, box);
		}

		void add_color (Gtk.ListBox list, string title, string description, owned GetColor get, owned SetColor set)
		{
			var button = new Gtk.ColorButton ();
			button.use_alpha = true;
			button.title = title;
			button.color_set.connect (() => {
				var rgba = button.rgba;
				set ({ rgba.red, rgba.green, rgba.blue, rgba.alpha });
				changed ();
			});
			updates.add (new ControlUpdate (() => {
				var color = get ();
				button.rgba = { color.red, color.green, color.blue, color.alpha };
			}));
			add_row (list, title, description, button);
		}

		void add_flag (Gtk.ListBox list, string title, string description, owned GetFlag get, owned SetFlag set)
		{
			var toggle = new Gtk.Switch ();
			toggle.notify["active"].connect (() => {
				if (updating)
					return;
				set (toggle.active);
				changed ();
			});
			updates.add (new ControlUpdate (() => toggle.active = get ()));
			add_row (list, title, description, toggle);
		}

		void load_theme ()
		{
			if (theme != null) {
				save_now ();
				theme.notify.disconnect (theme_notified);
			}

			theme = new DockTheme (theme_name);
			theme.load ("dock");
			theme.notify.connect (theme_notified);

			var file = theme.get_backing_file ();
			original_contents = "";
			if (file != null) {
				try {
					uint8[] contents;
					file.load_contents (null, out contents, null);
					original_contents = (string) contents;
				} catch (Error e) {
					warning ("Unable to read %s: %s", file.get_path (), e.message);
				}
			}
			undo_button.sensitive = false;

			header.subtitle = Theme.get_display_name (theme_name);
			foreach (unowned Gtk.Widget child in preview_box.get_children ())
				child.destroy ();
			var preview = new ThemePreview (theme_name);
			preview.set_size_request (260, 110);
			preview.show ();
			preview_box.add (preview);

			update_controls ();
		}

		void theme_notified ()
		{
			// The file changed on disk, e.g. by undoing the changes
			if (save_timer_id == 0U)
				update_controls ();
		}

		void update_controls ()
		{
			updating = true;
			foreach (var update in updates)
				update.func ();
			updating = false;
		}

		/**
		 * A control changed the theme: save it soon, so dragging a slider doesn't
		 * write the file for every step.
		 */
		void changed ()
		{
			undo_button.sensitive = true;
			theme.delay ();
			if (save_timer_id > 0U)
				GLib.Source.remove (save_timer_id);
			save_timer_id = Gdk.threads_add_timeout (SAVE_DELAY, () => {
				save_timer_id = 0U;
				theme.apply ();
				return GLib.Source.REMOVE;
			});
		}

		void save_now ()
		{
			if (save_timer_id > 0U) {
				GLib.Source.remove (save_timer_id);
				save_timer_id = 0U;
			}
			if (theme != null)
				theme.apply ();
		}

		void undo_changes ()
		{
			save_now ();
			var file = theme.get_backing_file ();
			if (file == null || original_contents == "")
				return;

			try {
				file.replace_contents (original_contents.data, null, false, FileCreateFlags.NONE, null);
			} catch (Error e) {
				UserThemes.show_error (this, _("The changes could not be undone."), e);
				return;
			}

			// Read it back right away instead of waiting for the file monitor
			load_theme_keeping_original ();

			if (theme.ZoomEnabled != prefs.ZoomEnabled)
				prefs.ZoomEnabled = theme.ZoomEnabled;
			if (theme.ZoomPercent != prefs.ZoomPercent)
				prefs.ZoomPercent = theme.ZoomPercent;
		}

		void load_theme_keeping_original ()
		{
			var contents = original_contents;
			load_theme ();
			original_contents = contents;
		}

		void rename_theme ()
		{
			var new_name = UserThemes.ask_name (this, _("Rename Theme"), _("The new name of the theme:"), _("_Rename"),
				Theme.get_display_name (theme_name));
			if (new_name == null)
				return;

			save_now ();
			try {
				UserThemes.rename (theme_name, new_name);
			} catch (Error e) {
				UserThemes.show_error (this, _("The theme could not be renamed."), e);
				return;
			}

			var was_active = (prefs.Theme == theme_name);
			theme_name = new_name;
			if (was_active)
				prefs.Theme = new_name;
			load_theme_keeping_original ();
			themes_changed ();
		}

		void delete_theme ()
		{
			var dialog = new Gtk.MessageDialog (this, Gtk.DialogFlags.MODAL | Gtk.DialogFlags.DESTROY_WITH_PARENT,
				Gtk.MessageType.QUESTION, Gtk.ButtonsType.NONE, _("Delete the theme “%s”?"), Theme.get_display_name (theme_name));
			dialog.secondary_text = _("Its folder is deleted, this can't be undone.");
			dialog.add_button (_("_Cancel"), Gtk.ResponseType.CANCEL);
			dialog.add_button (_("_Delete"), Gtk.ResponseType.ACCEPT).get_style_context ().add_class ("destructive-action");
			var response = dialog.run ();
			dialog.destroy ();
			if (response != Gtk.ResponseType.ACCEPT)
				return;

			save_now ();
			theme.notify.disconnect (theme_notified);
			// Without a theme object the file isn't written again
			theme = null;
			if (prefs.Theme == theme_name)
				prefs.Theme = Theme.PREFERRED_NAME;
			try {
				UserThemes.delete (theme_name);
			} catch (Error e) {
				UserThemes.show_error (this, _("The theme could not be deleted."), e);
			}
			themes_changed ();
			destroy ();
		}
	}
}
