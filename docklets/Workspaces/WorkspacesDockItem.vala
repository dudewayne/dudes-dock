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
	 * Shows the workspaces as a grid with the current one filled in, the ones
	 * with windows lighter than empty ones. A click goes to the next workspace,
	 * scrolling goes back and forth, the menu lists them.
	 */
	public class WorkspacesDockItem : DockletItem
	{
		const string SHADOW = "#452e00";

		// A workspace as the icon and the menu show it
		class Entry
		{
			public string name;
			public bool active;
			public bool has_windows;
		}

		// libwnck on X11, the compositor's workspaces natively on Wayland; neither where it has none
		unowned Wnck.Screen? screen = null;
		unowned Workspaces? wl_workspaces = null;

		/**
		 * {@inheritDoc}
		 */
		public WorkspacesDockItem.with_dockitem_file (GLib.File file)
		{
			GLib.Object (Prefs: new DockItemPreferences.with_file (file));
		}

		construct
		{
			Icon = DudesDock.DockletIcon.get_uri ("workspaces");

			if (environment_is_native_wayland ()) {
				Workspaces.get_default ().start ();
				if (Workspaces.get_default ().available)
					wl_workspaces = Workspaces.get_default ();
			} else {
				screen = Wnck.Screen.get_default ();
			}

			if (wl_workspaces != null) {
				wl_workspaces.changed.connect (handle_changed);
			} else if (screen != null) {
				screen.active_workspace_changed.connect (handle_changed);
				screen.workspace_created.connect (handle_changed);
				screen.workspace_destroyed.connect (handle_changed);
				screen.window_opened.connect (handle_changed);
				screen.window_closed.connect (handle_changed);
				screen.active_window_changed.connect (handle_changed);
			} else {
				Text = _("Workspaces aren't available on Wayland");
				return;
			}
			update_text ();
		}

		~WorkspacesDockItem ()
		{
			if (wl_workspaces != null)
				wl_workspaces.changed.disconnect (handle_changed);
			if (screen == null)
				return;
			
			screen.active_workspace_changed.disconnect (handle_changed);
			screen.workspace_created.disconnect (handle_changed);
			screen.workspace_destroyed.disconnect (handle_changed);
			screen.window_opened.disconnect (handle_changed);
			screen.window_closed.disconnect (handle_changed);
			screen.active_window_changed.disconnect (handle_changed);
		}

		// windows moving to another workspace show up as a change of the active window
		void handle_changed ()
		{
			update_text ();
			reset_icon_buffer ();
		}

		Gee.ArrayList<Entry> get_entries ()
		{
			var entries = new Gee.ArrayList<Entry> ();
			if (wl_workspaces != null) {
				foreach (var workspace in wl_workspaces.get_workspaces ())
					entries.add (new Entry () {
						name = workspace.name,
						active = workspace.is_active,
						has_windows = wl_workspaces.has_windows (workspace)
					});
			} else if (screen != null) {
				unowned Wnck.Workspace? active = screen.get_active_workspace ();
				foreach (unowned Wnck.Workspace workspace in screen.get_workspaces ())
					entries.add (new Entry () {
						name = workspace.get_name (),
						active = (workspace == active),
						has_windows = has_windows (workspace)
					});
			}
			return entries;
		}

		void update_text ()
		{
			foreach (var entry in get_entries ())
				if (entry.active) {
					Text = entry.name;
					return;
				}
			if (screen != null || wl_workspaces != null)
				Text = _("Workspaces");
		}

		/**
		 * Goes to the workspace with the given number, if there is one.
		 */
		void switch_to (int number, uint32 event_time)
		{
			if (number < 0)
				return;

			if (wl_workspaces != null) {
				var workspaces = wl_workspaces.get_workspaces ();
				if (number < workspaces.size && !workspaces[number].is_active)
					wl_workspaces.activate (workspaces[number]);
				return;
			}
			if (screen == null)
				return;
			
			unowned Wnck.Workspace? workspace = screen.get_workspace (number);
			if (workspace != null && workspace != screen.get_active_workspace ())
				workspace.activate (event_time);
		}

		int active_number ()
		{
			var index = 0;
			foreach (var entry in get_entries ()) {
				if (entry.active)
					return index;
				index++;
			}
			return 0;
		}

		protected override AnimationType on_clicked (PopupButton button, Gdk.ModifierType mod, uint32 event_time)
		{
			var count = get_entries ().size;
			if (button == PopupButton.LEFT && count > 1)
				switch_to ((active_number () + 1) % count, event_time);
			return AnimationType.NONE;
		}

		protected override AnimationType on_scrolled (Gdk.ScrollDirection direction, Gdk.ModifierType mod, uint32 event_time)
		{
			base.on_scrolled (direction, mod, event_time);

			// no wrapping around, so a long scroll stops at the first or last one
			if (direction == Gdk.ScrollDirection.UP || direction == Gdk.ScrollDirection.LEFT)
				switch_to (active_number () - 1, event_time);
			else if (direction == Gdk.ScrollDirection.DOWN || direction == Gdk.ScrollDirection.RIGHT)
				switch_to (active_number () + 1, event_time);
			return AnimationType.NONE;
		}

		public override Gee.ArrayList<Gtk.MenuItem> get_menu_items ()
		{
			var items = new Gee.ArrayList<Gtk.MenuItem> ();
			unowned SList<Gtk.RadioMenuItem>? group = null;
			var number = 0;
			foreach (var entry in get_entries ()) {
				var item = new Gtk.RadioMenuItem.with_label (group, entry.name);
				group = item.get_group ();
				item.active = entry.active;
				var item_number = number++;
				item.toggled.connect (() => {
					if (item.active)
						switch_to (item_number, Gtk.get_current_event_time ());
				});
				items.add (item);
			}

			return items;
		}

		bool has_windows (Wnck.Workspace workspace)
		{
			foreach (unowned Wnck.Window window in screen.get_windows ())
				if (!window.is_skip_pager () && !window.is_skip_tasklist ()
					&& window.get_window_type () == Wnck.WindowType.NORMAL
					&& !window.is_pinned () && window.is_on_workspace (workspace))
					return true;
			return false;
		}

		/**
		 * The workspaces as a grid in the compositor's rows, or else as close to a square as
		 * they fit, in order from left to right and top to bottom.
		 */
		protected override void draw_icon (Surface surface)
		{
			unowned Cairo.Context cr = surface.Context;
			DudesDock.DockletIcon.paint_tile (surface, "tile-gold");
			DudesDock.DockletIcon.begin (surface);

			var entries = get_entries ();
			var count = int.max (1, entries.size);
			var columns = (int) Math.ceil (Math.sqrt (count));
			if (wl_workspaces != null && wl_workspaces.rows > 0)
				columns = (count + (int) wl_workspaces.rows - 1) / (int) wl_workspaces.rows;
			var rows = (count + columns - 1) / columns;

			const double LEFT = 22, TOP = 24, WIDTH = 84, HEIGHT = 72, GAP = 5;
			var cell_width = (WIDTH - GAP * (columns - 1)) / columns;
			var cell_height = (HEIGHT - GAP * (rows - 1)) / rows;
			var radius = double.min (6, double.min (cell_width, cell_height) / 4);

			var index = 0;
			foreach (var entry in entries) {
				var x = LEFT + (index % columns) * (cell_width + GAP);
				var y = TOP + (index / columns) * (cell_height + GAP);
				DudesDock.DockletIcon.rounded_rectangle (cr, x, y, cell_width, cell_height, radius);
				if (entry.active) {
					DudesDock.DockletIcon.fill_symbol (cr, SHADOW);
				} else {
					cr.set_source_rgba (1, 1, 1, entry.has_windows ? 0.55 : 0.3);
					cr.fill ();
				}
				index++;
			}

			cr.restore ();
		}
	}
}
