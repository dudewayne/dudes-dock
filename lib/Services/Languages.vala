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
	 * A language Dudes Dock can be shown in.
	 */
	public class Language : GLib.Object
	{
		/**
		 * The code of the language as its translation is named, e.g. "de" or "pt_BR".
		 */
		public string code { get; construct; }
		/**
		 * The name of the language in itself, e.g. "Deutsch".
		 */
		public string name { get; construct; }
		/**
		 * How much of Dudes Dock is translated, in percent.
		 */
		public int percent { get; construct; }

		public Language (string code, string name, int percent)
		{
			Object (code : code, name : name, percent : percent);
		}
	}

	/**
	 * Lets Dudes Dock use another language than the desktop. Only the dock's own
	 * texts change: the environment stays as it is, so applications started from
	 * the dock keep the desktop's language.
	 *
	 * gettext looks for a translation in a folder per language name of the
	 * desktop (e.g. "en_US"). For another language the dock's texts are bound to
	 * a folder of its own in which those names lead to the chosen translation.
	 */
	public class Languages : GLib.Object
	{
		/**
		 * The key in the main settings, empty for the desktop's language.
		 */
		public const string SETTINGS_KEY = "language";
		/**
		 * The code that shows the texts as they are written, in English.
		 */
		public const string ENGLISH = "en";

		const string[,] NAMES = {
			{ "am", "አማርኛ" }, { "ar", "العربية" }, { "be", "Беларуская" }, { "bg", "Български" },
			{ "bs", "Bosanski" }, { "ca", "Català" }, { "ckb", "کوردی" }, { "cs", "Čeština" },
			{ "da", "Dansk" }, { "de", "Deutsch" }, { "el", "Ελληνικά" }, { "en", "English" },
			{ "en_AU", "English (Australia)" }, { "en_CA", "English (Canada)" },
			{ "en_GB", "English (United Kingdom)" }, { "eo", "Esperanto" }, { "es", "Español" },
			{ "et", "Eesti" }, { "eu", "Euskara" }, { "fi", "Suomi" }, { "fr", "Français" },
			{ "ga", "Gaeilge" }, { "gd", "Gàidhlig" }, { "gl", "Galego" }, { "he", "עברית" },
			{ "hr", "Hrvatski" }, { "hu", "Magyar" }, { "id", "Bahasa Indonesia" }, { "it", "Italiano" },
			{ "ja", "日本語" }, { "ka", "ქართული" }, { "kab", "Taqbaylit" }, { "ko", "한국어" },
			{ "lt", "Lietuvių" }, { "lv", "Latviešu" }, { "ml", "മലയാളം" }, { "ms", "Bahasa Melayu" },
			{ "nb", "Norsk bokmål" }, { "ne", "नेपाली" }, { "nl", "Nederlands" }, { "nn", "Norsk nynorsk" },
			{ "pl", "Polski" }, { "pt", "Português" }, { "pt_BR", "Português (Brasil)" },
			{ "ro", "Română" }, { "ru", "Русский" }, { "sk", "Slovenčina" }, { "sl", "Slovenščina" },
			{ "sma", "Åarjelsaemien" }, { "sq", "Shqip" }, { "sr", "Српски" },
			{ "sr@latin", "Srpski (latinica)" }, { "sv", "Svenska" }, { "szl", "Ślōnski" },
			{ "ta", "தமிழ்" }, { "te", "తెలుగు" }, { "th", "ไทย" }, { "tr", "Türkçe" },
			{ "uk", "Українська" }, { "uz", "Oʻzbekcha" }, { "vi", "Tiếng Việt" },
			{ "zh_CN", "简体中文" }, { "zh_TW", "繁體中文" }
		};

		static string? current = null;
		static string? folder = null;
		static bool bound = false;
		
		/**
		 * GTK's own texts: its dialogs, buttons and the colour chooser.
		 */
		const string TOOLKIT_DOMAIN = "gtk30";
		/**
		 * Where distributions keep GTK's translations; Ubuntu and Linux Mint
		 * install them with the language packs.
		 */
		const string[] TOOLKIT_LOCALE_DIRS = { "/usr/share/locale-langpack", "/usr/share/locale" };

		Languages ()
		{
		}

		/**
		 * Binds the dock's texts to their translations, in the language of the
		 * settings or else in the desktop's. Call it once at the start, after
		 * setlocale () and before any text is translated.
		 *
		 * @param domain the gettext domain of the dock
		 * @param installed_dir the folder with the installed translations
		 */
		public static void bind (string domain, string installed_dir)
		{
			if (bound)
				return;
			bound = true;
			
			var locale_dir = get_locale_dir (installed_dir);
			var dir = locale_dir;

			var code = read_setting ();
			if (code != "") {
				folder = prepare_folder (domain, locale_dir, code);
				if (folder != null) {
					dir = folder;
					current = code;
				}
			}

			Intl.bindtextdomain (domain, dir);
			Intl.bind_textdomain_codeset (domain, "UTF-8");
		}

		/**
		 * Lets GTK's own texts follow the language of the dock too, if GTK's
		 * translation for it is installed. Call it after GTK is initialized,
		 * which binds GTK's texts to the desktop's language.
		 */
		public static void bind_toolkit ()
		{
			if (folder == null)
				return;
			
			if (current == ENGLISH || FileUtils.test (Path.build_filename (folder, TOOLKIT_DOMAIN), FileTest.IS_DIR)) {
				Intl.bindtextdomain (TOOLKIT_DOMAIN, (current == ENGLISH ? folder : Path.build_filename (folder, TOOLKIT_DOMAIN)));
				Intl.bind_textdomain_codeset (TOOLKIT_DOMAIN, "UTF-8");
			}
		}
		
		/**
		 * The language the dock was started in, or null for the desktop's.
		 */
		public static unowned string? get_current ()
		{
			return current;
		}

		/**
		 * The folder with the installed translations; the tests use their own.
		 */
		static string get_locale_dir (string locale_dir)
		{
			return Environment.get_variable ("DUDES_DOCK_TEST_LOCALE_DIR") ?? locale_dir;
		}
		
		static string read_setting ()
		{
			var schema = SettingsSchemaSource.get_default ().lookup ("io.github.dudewayne.dudesdock", true);
			if (schema == null || !schema.has_key (SETTINGS_KEY))
				return "";

			var code = new GLib.Settings.full (schema, null, null).get_string (SETTINGS_KEY);
			// Only a plain code, it becomes part of a path
			if (code.contains ("/") || code.contains (".."))
				return "";
			return code;
		}

		static string? prepare_folder (string domain, string locale_dir, string code)
		{
			var mo_name = domain + ".mo";
			var translation = Path.build_filename (locale_dir, code, "LC_MESSAGES", mo_name);
			if (code != ENGLISH && !FileUtils.test (translation, FileTest.EXISTS)) {
				warning ("No translation for the language '%s' at '%s'", code, translation);
				return null;
			}

			var path = Path.build_filename (Environment.get_user_runtime_dir (), "dudes-dock", "locale");
			try {
				delete_folder (File.new_for_path (path));

				// For English no translation is found and the texts stay as they are written
				DirUtils.create_with_parents (path, 0700);
				if (code != ENGLISH) {
					link_translation (path, mo_name, translation);
					
					// GTK's texts in a folder of their own, they are only bound if found
					foreach (unowned string dir in TOOLKIT_LOCALE_DIRS) {
						var toolkit = Path.build_filename (dir, code, "LC_MESSAGES", TOOLKIT_DOMAIN + ".mo");
						if (FileUtils.test (toolkit, FileTest.EXISTS)) {
							link_translation (Path.build_filename (path, TOOLKIT_DOMAIN), TOOLKIT_DOMAIN + ".mo", toolkit);
							break;
						}
					}
				}
			} catch (Error e) {
				warning ("Can't prepare the language '%s': %s", code, e.message);
				return null;
			}

			return path;
		}

		/**
		 * Makes the translation the one gettext finds for each of the desktop's
		 * language names, e.g. "en_US" and "en".
		 */
		static void link_translation (string folder, string mo_name, string translation) throws Error
		{
			foreach (unowned string name in Intl.get_language_names ()) {
				if (name == "C" || name.contains ("/"))
					continue;
				var messages = Path.build_filename (folder, name, "LC_MESSAGES");
				DirUtils.create_with_parents (messages, 0700);
				var link = Path.build_filename (messages, mo_name);
				if (!FileUtils.test (link, FileTest.EXISTS))
					FileUtils.symlink (translation, link);
			}
		}
		
		static void delete_folder (File folder) throws Error
		{
			if (!folder.query_exists ())
				return;

			if (folder.query_file_type (FileQueryInfoFlags.NOFOLLOW_SYMLINKS) == FileType.DIRECTORY) {
				var children = folder.enumerate_children (FileAttribute.STANDARD_NAME, FileQueryInfoFlags.NOFOLLOW_SYMLINKS);
				FileInfo? info;
				while ((info = children.next_file ()) != null)
					delete_folder (folder.get_child (info.get_name ()));
			}

			folder.delete ();
		}

		/**
		 * The languages the dock can be shown in: English and every language with
		 * an installed translation, sorted by their names.
		 *
		 * @param domain the gettext domain of the dock
		 * @param installed_dir the folder with the installed translations
		 * @return the languages
		 */
		public static Gee.ArrayList<Language> list_available (string domain, string installed_dir)
		{
			var locale_dir = get_locale_dir (installed_dir);
			var counts = new Gee.HashMap<string, uint> ();
			uint most = 0;

			for (var i = 0; i < NAMES.length[0]; i++) {
				var code = NAMES[i, 0];
				var count = count_messages (Path.build_filename (locale_dir, code, "LC_MESSAGES", domain + ".mo"));
				if (count == 0)
					continue;
				counts[code] = count;
				most = uint.max (most, count);
			}

			var languages = new Gee.ArrayList<Language> ();
			languages.add (new Language (ENGLISH, get_name (ENGLISH), 100));
			foreach (var entry in counts.entries)
				languages.add (new Language (entry.key, get_name (entry.key), (int) (100 * entry.value / most)));

			languages.sort ((a, b) => a.name.collate (b.name));
			return languages;
		}

		/**
		 * The name of a language in itself.
		 *
		 * @param code the code of the language
		 * @return its name, or the code if it isn't known
		 */
		public static string get_name (string code)
		{
			for (var i = 0; i < NAMES.length[0]; i++)
				if (NAMES[i, 0] == code)
					return NAMES[i, 1];
			return code;
		}

		/**
		 * The number of translated texts in a compiled translation (a .mo file).
		 * The most complete translation is the measure for the others.
		 */
		static uint count_messages (string path)
		{
			uint8[] data;
			try {
				FileUtils.get_data (path, out data);
			} catch (Error e) {
				return 0;
			}

			if (data.length < 12)
				return 0;

			uint32 magic = data[0] | (data[1] << 8) | (data[2] << 16) | ((uint32) data[3] << 24);
			uint32 count;
			if (magic == 0x950412deU)
				count = data[8] | (data[9] << 8) | (data[10] << 16) | ((uint32) data[11] << 24);
			else if (magic == 0xde120495U)
				count = data[11] | (data[10] << 8) | (data[9] << 16) | ((uint32) data[8] << 24);
			else
				return 0;

			// Without the header entry
			return (count > 0 ? count - 1 : 0);
		}
	}
}
