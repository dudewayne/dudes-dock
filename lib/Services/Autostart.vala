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
	 * Handles the user's XDG autostart entry of an application.
	 *
	 * See [[http://standards.freedesktop.org/autostart-spec/autostart-spec-latest.html]]
	 */
	public class Autostart : GLib.Object
	{
		const string ENABLED_KEY = "X-GNOME-Autostart-enabled";
		
		static string get_filename (string exec_name)
		{
			return Path.build_filename (Environment.get_user_config_dir (), "autostart", exec_name + ".desktop");
		}
		
		/**
		 * Whether the application is started when the user logs in.
		 *
		 * @param exec_name the executable name of the application
		 */
		public static bool is_enabled (string exec_name)
		{
			var file = new KeyFile ();
			
			try {
				file.load_from_file (get_filename (exec_name), KeyFileFlags.NONE);
			} catch (Error e) {
				return false;
			}
			
			return !is_key_set_to (file, KeyFileDesktop.KEY_HIDDEN, true)
				&& !is_key_set_to (file, ENABLED_KEY, false);
		}
		
		static bool is_key_set_to (KeyFile file, string key, bool value)
		{
			try {
				return file.get_boolean (KeyFileDesktop.GROUP, key) == value;
			} catch (KeyFileError e) {
				return false;
			}
		}
		
		/**
		 * Adds or removes the autostart entry of the application.
		 *
		 * @param exec_name the executable name of the application
		 * @param program_name the displayed name of the application
		 * @param icon the icon name of the application
		 * @param enabled whether the application should be started on login
		 */
		public static void set_enabled (string exec_name, string program_name, string icon, bool enabled) throws Error
		{
			var filename = get_filename (exec_name);
			
			if (!enabled) {
				if (FileUtils.test (filename, FileTest.EXISTS))
					File.new_for_path (filename).delete ();
				return;
			}
			
			var file = new KeyFile ();
			file.set_string (KeyFileDesktop.GROUP, KeyFileDesktop.KEY_TYPE, KeyFileDesktop.TYPE_APPLICATION);
			file.set_string (KeyFileDesktop.GROUP, KeyFileDesktop.KEY_NAME, program_name);
			file.set_string (KeyFileDesktop.GROUP, KeyFileDesktop.KEY_EXEC, exec_name);
			file.set_string (KeyFileDesktop.GROUP, KeyFileDesktop.KEY_ICON, icon);
			file.set_boolean (KeyFileDesktop.GROUP, KeyFileDesktop.KEY_TERMINAL, false);
			file.set_boolean (KeyFileDesktop.GROUP, ENABLED_KEY, true);
			
			DirUtils.create_with_parents (Path.get_dirname (filename), 0700);
			file.save_to_file (filename);
		}
	}
}
