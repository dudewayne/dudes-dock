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
	 * A menu to lock the screen, log out, suspend, restart or shut down. It
	 * asks the desktop, so its own confirmation dialogs show up.
	 */
	public class PowerDockItem : DockletItem
	{
		// commands for desktops without the D-Bus services, the first one found is used
		static string[] LOCK_COMMANDS = {
			"cinnamon-screensaver-command --lock",
			"mate-screensaver-command --lock",
			"xflock4",
			"loginctl lock-session",
		};
		static string[] LOGOUT_COMMANDS = {
			"cinnamon-session-quit --logout",
			"gnome-session-quit --logout",
			"mate-session-save --logout-dialog",
			"xfce4-session-logout --logout",
		};
		static string[] RESTART_COMMANDS = {
			"cinnamon-session-quit --reboot",
			"gnome-session-quit --reboot",
			"mate-session-save --shutdown-dialog",
			"xfce4-session-logout --reboot",
		};
		static string[] SHUTDOWN_COMMANDS = {
			"cinnamon-session-quit --power-off",
			"gnome-session-quit --power-off",
			"mate-session-save --shutdown-dialog",
			"xfce4-session-logout --halt",
		};

		bool can_suspend = false;

		/**
		 * {@inheritDoc}
		 */
		public PowerDockItem.with_dockitem_file (GLib.File file)
		{
			GLib.Object (Prefs: new DockItemPreferences.with_file (file));
		}

		construct
		{
			Icon = DudesDock.DockletIcon.get_uri ("power");
			Text = _("Power");
			// a click shows the menu
			Button = PopupButton.LEFT | PopupButton.RIGHT;
			check_suspend.begin ();
		}

		async void check_suspend ()
		{
			try {
				var bus = yield Bus.get (BusType.SYSTEM);
				var reply = yield bus.call ("org.freedesktop.login1", "/org/freedesktop/login1",
					"org.freedesktop.login1.Manager", "CanSuspend", null, new VariantType ("(s)"),
					DBusCallFlags.NONE, 5000);
				string answer;
				reply.get ("(s)", out answer);
				// "challenge" means it asks for a password first
				can_suspend = (answer == "yes" || answer == "challenge");
			} catch (GLib.Error e) {
				debug ("Power: can't ask whether suspending works: %s", e.message);
			}
		}

		/**
		 * Calls a method of a session service, or runs the first command found
		 * if that fails.
		 */
		async void call_or_run (BusType bus_type, string name, string path, string iface, string method,
			Variant? parameters, string[] commands)
		{
			try {
				var bus = yield Bus.get (bus_type);
				yield bus.call (name, path, iface, method, parameters, null, DBusCallFlags.NONE, 10000);
				return;
			} catch (GLib.Error e) {
				debug ("Power: %s.%s failed: %s", iface, method, e.message);
			}

			foreach (unowned string command in commands) {
				if (Environment.find_program_in_path (command.split (" ")[0]) == null)
					continue;
				try {
					Process.spawn_command_line_async (command);
				} catch (SpawnError e) {
					warning ("Power: can't run %s: %s", command, e.message);
				}
				return;
			}
			warning ("Power: no way to %s on this desktop", method);
		}

		void lock_screen ()
		{
			call_or_run.begin (BusType.SESSION, "org.freedesktop.ScreenSaver", "/org/freedesktop/ScreenSaver",
				"org.freedesktop.ScreenSaver", "Lock", null, LOCK_COMMANDS);
		}

		void log_out ()
		{
			// mode 0 asks first
			call_or_run.begin (BusType.SESSION, "org.gnome.SessionManager", "/org/gnome/SessionManager",
				"org.gnome.SessionManager", "Logout", new Variant ("(u)", 0U), LOGOUT_COMMANDS);
		}

		void suspend ()
		{
			// true: logind may ask for a password
			call_or_run.begin (BusType.SYSTEM, "org.freedesktop.login1", "/org/freedesktop/login1",
				"org.freedesktop.login1.Manager", "Suspend", new Variant ("(b)", true), {});
		}

		void restart ()
		{
			call_or_run.begin (BusType.SESSION, "org.gnome.SessionManager", "/org/gnome/SessionManager",
				"org.gnome.SessionManager", "Reboot", null, RESTART_COMMANDS);
		}

		void shut_down ()
		{
			call_or_run.begin (BusType.SESSION, "org.gnome.SessionManager", "/org/gnome/SessionManager",
				"org.gnome.SessionManager", "Shutdown", null, SHUTDOWN_COMMANDS);
		}

		protected override AnimationType on_clicked (PopupButton button, Gdk.ModifierType mod, uint32 event_time)
		{
			return AnimationType.NONE;
		}

		public override Gee.ArrayList<Gtk.MenuItem> get_menu_items ()
		{
			var items = new Gee.ArrayList<Gtk.MenuItem> ();

			var item = create_menu_item (_("_Lock Screen"), "system-lock-screen", true);
			item.activate.connect (lock_screen);
			items.add (item);

			item = create_menu_item (_("Log _Out…"), "system-log-out", true);
			item.activate.connect (log_out);
			items.add (item);

			items.add (new Gtk.SeparatorMenuItem ());

			if (can_suspend) {
				item = create_menu_item (_("_Suspend"), "system-suspend", true);
				item.activate.connect (suspend);
				items.add (item);
			}

			item = create_menu_item (_("_Restart…"), "system-reboot", true);
			item.activate.connect (restart);
			items.add (item);

			item = create_menu_item (_("Shut _Down…"), "system-shutdown", true);
			item.activate.connect (shut_down);
			items.add (item);

			return items;
		}
	}
}
