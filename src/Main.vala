//
//  Copyright (C) 2011-2012 Robert Dyer, Rico Tzschichholz
//
//  This file is part of Dudes Dock.
//  Modified by Dudemeister in 2026 for Dudes Dock.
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
	public static int main (string[] argv)
	{
		Intl.setlocale (LocaleCategory.ALL, "");
		Languages.bind (Build.GETTEXT_PACKAGE, Build.DATADIR + "/locale");
		Intl.textdomain (Build.GETTEXT_PACKAGE);
		
		var application = new DudesDock.Main ();
		// After the class is set up, which initializes the field
		AbstractMain.command_args = argv;
		Factory.init (application, new ItemFactory ());
		return application.run (argv);
	}
	
	public class Main : AbstractMain
	{
		public Main ()
		{
			var authors = new string[] {
					"Dudemeister",
					"",
					"Based on Plank https://launchpad.net/plank by",
					"Robert Dyer",
					"Rico Tzschichholz",
					"Michal Hruby"
				};
			
			var artists = new string[] {
					"Daniel Foré (Plank)"
				};
			
			Object (
				build_data_dir : Build.DATADIR,
				build_pkg_data_dir : Build.PKGDATADIR,
				build_release_name : Build.RELEASE_NAME,
				build_version : Build.VERSION,
				build_version_info : Build.VERSION_INFO,
			
				program_name : "Dudes Dock",
				exec_name : "dudes-dock",
			
				app_copyright : "2026 Dudemeister\nBased on Plank, Copyright © 2011-2023 Plank Developers",
				app_dbus : "io.github.dudewayne.dudesdock",
				app_icon : "dudes-dock",
				app_launcher : "dudes-dock.desktop",
			
				main_url : "https://github.com/dudewayne/dudes-dock",
				help_url : "https://github.com/dudewayne/dudes-dock/issues",
				translate_url : "https://github.com/dudewayne/dudes-dock",
			
				about_authors : authors,
				about_artists : artists,
				about_translators : _("translator-credits"),
				about_license_type : Gtk.License.GPL_3_0
			);
		}
	}
}
