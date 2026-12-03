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
	 * Takes over what the user set up with Dudes Plank, as Dudes Dock was
	 * called up to version 1.1.0: settings, dock items, themes and the start
	 * at login. The old files and settings are left in place (except the
	 * start at login, which would run a program that no longer exists).
	 */
	public class Migration : GLib.Object
	{
		public const string OLD_EXEC_NAME = "dudes-plank";
		const string OLD_SETTINGS_PATH = "/io/github/dudewayne/dudesplank/";
		const string SETTINGS_PATH = "/io/github/dudewayne/dudesdock/";
		const string MAIN_SCHEMA = "io.github.dudewayne.dudesdock";
		const string OLD_MAIN_SCHEMA = "io.github.dudewayne.dudesdock.old-main";
		const string DOCK_SCHEMA = "io.github.dudewayne.dudesdock.dock.settings";

		Migration ()
		{
		}

		/**
		 * Takes over the setup of Dudes Plank, once: only when there is one
		 * and this dock has no configuration folder of its own yet.
		 * Call this before {@link Paths.initialize} creates that folder.
		 *
		 * @param exec_name the executable name of this dock
		 * @param program_name the displayed name of this dock
		 * @param icon the icon name of this dock
		 * @return whether anything was taken over
		 */
		public static bool take_over_dudes_plank (string exec_name, string program_name, string icon)
		{
			var config = File.new_for_path (Environment.get_user_config_dir ());
			var old_config = config.get_child (OLD_EXEC_NAME);
			var new_config = config.get_child (exec_name);

			if (exec_name == OLD_EXEC_NAME
				|| !old_config.query_exists ()
				|| new_config.query_exists ())
				return false;

			message ("Taking over the dock items and settings of Dudes Plank");

			try {
				copy_folder (old_config, new_config);
			} catch (Error e) {
				warning ("Could not copy the dock items of Dudes Plank: %s", e.message);
			}

			var old_data = File.new_for_path (Environment.get_user_data_dir ()).get_child (OLD_EXEC_NAME);
			var new_data = File.new_for_path (Environment.get_user_data_dir ()).get_child (exec_name);
			if (old_data.query_exists () && !new_data.query_exists ()) {
				try {
					copy_folder (old_data, new_data);
				} catch (Error e) {
					warning ("Could not copy the themes of Dudes Plank: %s", e.message);
				}
			}

			copy_settings (old_config);

			if (Autostart.is_enabled (OLD_EXEC_NAME)) {
				try {
					Autostart.set_enabled (exec_name, program_name, icon, true);
					Autostart.set_enabled (OLD_EXEC_NAME, "", "", false);
				} catch (Error e) {
					warning ("Could not move the start at login of Dudes Plank: %s", e.message);
				}
			}

			return true;
		}

		static void copy_settings (File old_config)
		{
			// The data in dconf is stored by path, so the new schemas can read
			// the values Dudes Plank left at its old path
			var old_main = try_create_settings (OLD_MAIN_SCHEMA, OLD_SETTINGS_PATH);
			var main = try_create_settings (MAIN_SCHEMA);
			if (old_main == null || main == null)
				return;

			var docks = new Gee.HashSet<string> ();
			foreach (unowned string name in old_main.get_strv ("enabled-docks"))
				docks.add (name);
			if (old_main.get_user_value ("enabled-docks") != null)
				main.set_strv ("enabled-docks", old_main.get_strv ("enabled-docks"));

			// docks which are turned off keep their settings too
			try {
				var children = old_config.enumerate_children (FileAttribute.STANDARD_NAME + "," + FileAttribute.STANDARD_TYPE, 0);
				FileInfo? info;
				while ((info = children.next_file ()) != null)
					if (info.get_file_type () == FileType.DIRECTORY)
						docks.add (info.get_name ());
			} catch (Error e) {
			}

			foreach (var name in docks) {
				if (!Regex.match_simple ("^[A-Za-z0-9_-]+$", name))
					continue;
				var from = create_settings (DOCK_SCHEMA, OLD_SETTINGS_PATH + "docks/%s/".printf (name));
				var to = create_settings (DOCK_SCHEMA, SETTINGS_PATH + "docks/%s/".printf (name));
				foreach (unowned string key in from.settings_schema.list_keys ()) {
					var value = from.get_user_value (key);
					if (value != null)
						to.set_value (key, value);
				}
			}

			GLib.Settings.sync ();
		}

		static void copy_folder (File source, File target) throws Error
		{
			target.make_directory_with_parents ();

			var children = source.enumerate_children (FileAttribute.STANDARD_NAME + "," + FileAttribute.STANDARD_TYPE,
				FileQueryInfoFlags.NOFOLLOW_SYMLINKS);
			FileInfo? info;
			while ((info = children.next_file ()) != null) {
				var from = source.get_child (info.get_name ());
				var to = target.get_child (info.get_name ());
				if (info.get_file_type () == FileType.DIRECTORY)
					copy_folder (from, to);
				else
					from.copy (to, FileCopyFlags.NOFOLLOW_SYMLINKS | FileCopyFlags.ALL_METADATA);
			}
		}
	}
}
