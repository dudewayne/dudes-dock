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
	 * Shows the download and upload speed of the connection to the internet
	 * as a graph of the last 30 seconds. A click opens the network settings.
	 */
	public class NetworkDockItem : DockletItem
	{
		const uint UPDATE_INTERVAL = 1U;
		const int HISTORY = 30;
		// the graph shows at least this speed at the top, in bytes per second
		const double MIN_SCALE = 64.0 * 1024.0;
		const string SHADOW = "#033044";

		// the settings of the desktops, the first one found is used
		const string[] SETTINGS_COMMANDS = {
			"cinnamon-settings network",
			"gnome-control-center network",
			"nm-connection-editor",
		};

		// The tests give their own files instead of /proc/net
		string proc_net;

		uint timer_id = 0U;
		string? iface = null;
		uint64 last_rx = 0;
		uint64 last_tx = 0;
		int64 last_time = 0;
		double[] down = new double[HISTORY];
		double[] up = new double[HISTORY];
		bool had_traffic = false;

		DBusProxy? network_manager = null;
		string? connection_name = null;

		/**
		 * {@inheritDoc}
		 */
		public NetworkDockItem.with_dockitem_file (GLib.File file)
		{
			GLib.Object (Prefs: new DockItemPreferences.with_file (file));
		}

		construct
		{
			Icon = DudesDock.DockletIcon.get_uri ("network");
			proc_net = Environment.get_variable ("DUDES_DOCK_TEST_PROC_NET") ?? "/proc/net";

			watch_network_manager.begin ();
			update ();
			timer_id = Gdk.threads_add_timeout_seconds (UPDATE_INTERVAL, () => {
				update ();
				return true;
			});
		}

		~NetworkDockItem ()
		{
			if (timer_id > 0U)
				GLib.Source.remove (timer_id);
			if (network_manager != null)
				network_manager.g_properties_changed.disconnect (read_connection_name);
		}

		/**
		 * The interface of the default route, the one to the internet.
		 */
		string? find_default_interface ()
		{
			string contents;
			try {
				FileUtils.get_contents (Path.build_filename (proc_net, "route"), out contents);
			} catch (FileError e) {
				return null;
			}

			string? best = null;
			var best_metric = int.MAX;
			foreach (unowned string line in contents.split ("\n")) {
				var fields = Regex.split_simple ("\\s+", line.strip ());
				if (fields.length < 8 || fields[1] != "00000000")
					continue;
				// the route has to be up (RTF_UP); the flags are hexadecimal
				var flags = uint64.parse (fields[3], 16);
				if ((flags & 1) == 0)
					continue;
				var metric = int.parse (fields[6]);
				if (metric < best_metric) {
					best = fields[0];
					best_metric = metric;
				}
			}
			return best;
		}

		/**
		 * Reads the bytes received and sent by the interface so far.
		 */
		bool read_counters (string name, out uint64 rx, out uint64 tx)
		{
			rx = tx = 0;
			string contents;
			try {
				FileUtils.get_contents (Path.build_filename (proc_net, "dev"), out contents);
			} catch (FileError e) {
				return false;
			}

			foreach (unowned string line in contents.split ("\n")) {
				var colon = line.index_of (":");
				if (colon < 0 || line.substring (0, colon).strip () != name)
					continue;
				var fields = Regex.split_simple ("\\s+", line.substring (colon + 1).strip ());
				if (fields.length < 9)
					return false;
				rx = uint64.parse (fields[0]);
				tx = uint64.parse (fields[8]);
				return true;
			}
			return false;
		}

		void update ()
		{
			var now = GLib.get_monotonic_time ();
			var name = find_default_interface ();
			uint64 rx = 0, tx = 0;
			var connected = (name != null && read_counters (name, out rx, out tx));
			if (!connected)
				name = null;

			double rx_rate = 0.0, tx_rate = 0.0;
			if (connected && name == iface && last_time > 0) {
				var seconds = (now - last_time) / 1000000.0;
				// counters go back when an interface restarts
				if (seconds > 0.0 && rx >= last_rx && tx >= last_tx) {
					rx_rate = (rx - last_rx) / seconds;
					tx_rate = (tx - last_tx) / seconds;
				}
			}

			var changed = (name != iface);
			iface = name;
			last_rx = rx;
			last_tx = tx;
			last_time = now;

			for (var i = 0; i < HISTORY - 1; i++) {
				down[i] = down[i + 1];
				up[i] = up[i + 1];
			}
			down[HISTORY - 1] = rx_rate;
			up[HISTORY - 1] = tx_rate;

			update_text ();

			// Redraw while there is something to show, and once after it goes flat
			var has_traffic = false;
			for (var i = 0; i < HISTORY; i++)
				if (down[i] > 0.0 || up[i] > 0.0)
					has_traffic = true;
			if (has_traffic || had_traffic || changed)
				reset_icon_buffer ();
			had_traffic = has_traffic;
		}

		static string format_speed (double bytes_per_second)
		{
			return _("%s/s").printf (format_size ((uint64) bytes_per_second));
		}

		void update_text ()
		{
			if (iface == null) {
				Text = _("Not connected");
				return;
			}
			var speeds = _("Down %s, up %s").printf (format_speed (down[HISTORY - 1]), format_speed (up[HISTORY - 1]));
			Text = "%s – %s".printf (connection_name ?? iface, speeds);
		}

		async void watch_network_manager ()
		{
			try {
				network_manager = yield new DBusProxy.for_bus (BusType.SYSTEM, DBusProxyFlags.DO_NOT_AUTO_START, null,
					"org.freedesktop.NetworkManager", "/org/freedesktop/NetworkManager", "org.freedesktop.NetworkManager");
			} catch (GLib.Error e) {
				debug ("Network Monitor: no NetworkManager: %s", e.message);
				return;
			}
			network_manager.g_properties_changed.connect (read_connection_name);
			read_connection_name ();
		}

		/**
		 * The name of the main connection, e.g. the network name of a Wi-Fi.
		 */
		void read_connection_name ()
		{
			var path = network_manager.get_cached_property ("PrimaryConnection");
			if (path == null || !path.is_of_type (VariantType.OBJECT_PATH) || path.get_string () == "/") {
				connection_name = null;
				update_text ();
				return;
			}

			read_active_connection.begin (path.get_string ());
		}

		async void read_active_connection (string path)
		{
			try {
				var active = yield new DBusProxy.for_bus (BusType.SYSTEM, DBusProxyFlags.DO_NOT_AUTO_START, null,
					"org.freedesktop.NetworkManager", path, "org.freedesktop.NetworkManager.Connection.Active");
				var id = active.get_cached_property ("Id");
				connection_name = (id != null && id.is_of_type (VariantType.STRING) ? id.get_string () : null);
			} catch (GLib.Error e) {
				connection_name = null;
			}
			update_text ();
		}

		static string? find_settings_command ()
		{
			foreach (unowned string command in SETTINGS_COMMANDS)
				if (Environment.find_program_in_path (command.split (" ")[0]) != null)
					return command;
			return null;
		}

		bool open_settings ()
		{
			var command = find_settings_command ();
			if (command == null)
				return false;
			try {
				var app = AppInfo.create_from_commandline (command, null, AppInfoCreateFlags.NONE);
				return app.launch (null, Gdk.Display.get_default ().get_app_launch_context ());
			} catch (GLib.Error e) {
				warning ("Network Monitor: can't open the network settings: %s", e.message);
				return false;
			}
		}

		protected override AnimationType on_clicked (PopupButton button, Gdk.ModifierType mod, uint32 event_time)
		{
			if (button == PopupButton.LEFT && open_settings ())
				return AnimationType.BOUNCE;
			return AnimationType.NONE;
		}

		public override Gee.ArrayList<Gtk.MenuItem> get_menu_items ()
		{
			var items = new Gee.ArrayList<Gtk.MenuItem> ();

			var label = new Gtk.MenuItem.with_label (Text);
			label.sensitive = false;
			items.add (label);

			if (find_settings_command () != null) {
				items.add (new Gtk.SeparatorMenuItem ());
				var item = create_menu_item (_("Network _Settings"), "preferences-system-network", true);
				item.activate.connect (() => open_settings ());
				items.add (item);
			}

			return items;
		}

		/**
		 * The graph: the download as a white area, the upload as an amber line;
		 * the tile is dimmed while not connected.
		 */
		protected override void draw_icon (Surface surface)
		{
			unowned Cairo.Context cr = surface.Context;

			DudesDock.DockletIcon.paint_tile (surface, "tile-cyan");
			DudesDock.DockletIcon.begin (surface);

			if (iface == null) {
				DudesDock.DockletIcon.rounded_rectangle (cr, 7, 5, 114, 112, 27);
				cr.set_operator (Cairo.Operator.ATOP);
				cr.set_source_rgba (0.15, 0.15, 0.15, 0.55);
				cr.fill ();
				cr.set_operator (Cairo.Operator.OVER);
			}

			var scale = MIN_SCALE;
			for (var i = 0; i < HISTORY; i++)
				scale = double.max (scale, double.max (down[i], up[i]));

			const double LEFT = 22, RIGHT = 106, BOTTOM = 96, HEIGHT = 62;
			var step = (RIGHT - LEFT) / (HISTORY - 1);

			// a thin baseline, so a quiet connection still shows a graph
			cr.move_to (LEFT, BOTTOM);
			for (var i = 0; i < HISTORY; i++)
				cr.line_to (LEFT + i * step, BOTTOM - HEIGHT * down[i] / scale - 2);
			cr.line_to (RIGHT, BOTTOM);
			cr.close_path ();
			DudesDock.DockletIcon.fill_symbol (cr, SHADOW);

			cr.set_line_width (5);
			cr.set_line_join (Cairo.LineJoin.ROUND);
			cr.set_line_cap (Cairo.LineCap.ROUND);
			for (var i = 0; i < HISTORY; i++)
				cr.line_to (LEFT + i * step, BOTTOM - HEIGHT * up[i] / scale - 2);
			DudesDock.DockletIcon.set_source_hex (cr, "#ffcf7a");
			cr.stroke ();

			cr.restore ();
		}
	}
}
