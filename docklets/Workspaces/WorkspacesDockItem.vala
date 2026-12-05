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

		// null natively on Wayland, which offers no workspaces to the dock
		unowned Wnck.Screen? screen = null;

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

			if (!environment_is_native_wayland ())
				screen = Wnck.Screen.get_default ();
			if (screen == null) {
				Text = _("Workspaces aren't available on Wayland");
				return;
			}
			
			screen.active_workspace_changed.connect (handle_changed);
			screen.workspace_created.connect (handle_changed);
			screen.workspace_destroyed.connect (handle_changed);
			screen.window_opened.connect (handle_changed);
			screen.window_closed.connect (handle_changed);
			screen.active_window_changed.connect (handle_changed);
			update_text ();
		}

		~WorkspacesDockItem ()
		{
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

		void update_text ()
		{
			if (screen == null)
				return;
			
			unowned Wnck.Workspace? active = screen.get_active_workspace ();
			Text = (active != null ? active.get_name () : _("Workspaces"));
		}

		/**
		 * Goes to the workspace with the given number, if there is one.
		 */
		void switch_to (int number, uint32 event_time)
		{
			if (screen == null)
				return;
			
			unowned Wnck.Workspace? workspace = screen.get_workspace (number);
			if (workspace != null && workspace != screen.get_active_workspace ())
				workspace.activate (event_time);
		}

		int active_number ()
		{
			if (screen == null)
				return 0;
			
			unowned Wnck.Workspace? active = screen.get_active_workspace ();
			return (active != null ? active.get_number () : 0);
		}

		protected override AnimationType on_clicked (PopupButton button, Gdk.ModifierType mod, uint32 event_time)
		{
			var count = (screen != null ? screen.get_workspace_count () : 0);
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
			if (screen == null)
				return items;

			unowned SList<Gtk.RadioMenuItem>? group = null;
			unowned Wnck.Workspace? active = screen.get_active_workspace ();
			foreach (unowned Wnck.Workspace workspace in screen.get_workspaces ()) {
				var item = new Gtk.RadioMenuItem.with_label (group, workspace.get_name ());
				group = item.get_group ();
				item.active = (workspace == active);
				var number = workspace.get_number ();
				item.toggled.connect (() => {
					if (item.active)
						switch_to (number, Gtk.get_current_event_time ());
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
		 * The workspaces as a grid as close to a square as they fit, in order
		 * from left to right and top to bottom.
		 */
		protected override void draw_icon (Surface surface)
		{
			unowned Cairo.Context cr = surface.Context;
			DudesDock.DockletIcon.paint_tile (surface, "tile-gold");
			DudesDock.DockletIcon.begin (surface);

			unowned List<Wnck.Workspace>? workspaces = (screen != null ? screen.get_workspaces () : null);
			var count = int.max (1, (int) workspaces.length ());
			var columns = (int) Math.ceil (Math.sqrt (count));
			var rows = (count + columns - 1) / columns;

			const double LEFT = 22, TOP = 24, WIDTH = 84, HEIGHT = 72, GAP = 5;
			var cell_width = (WIDTH - GAP * (columns - 1)) / columns;
			var cell_height = (HEIGHT - GAP * (rows - 1)) / rows;
			var radius = double.min (6, double.min (cell_width, cell_height) / 4);

			unowned Wnck.Workspace? active = (screen != null ? screen.get_active_workspace () : null);
			var index = 0;
			foreach (unowned Wnck.Workspace workspace in workspaces) {
				var x = LEFT + (index % columns) * (cell_width + GAP);
				var y = TOP + (index / columns) * (cell_height + GAP);
				DudesDock.DockletIcon.rounded_rectangle (cr, x, y, cell_width, cell_height, radius);
				if (workspace == active) {
					DudesDock.DockletIcon.fill_symbol (cr, SHADOW);
				} else {
					cr.set_source_rgba (1, 1, 1, has_windows (workspace) ? 0.55 : 0.3);
					cr.fill ();
				}
				index++;
			}

			cr.restore ();
		}
	}
}
