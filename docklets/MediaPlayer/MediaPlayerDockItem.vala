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
	 * A media player that announces itself on the session bus (MPRIS).
	 */
	public class MprisPlayer : GLib.Object
	{
		public const string PREFIX = "org.mpris.MediaPlayer2.";
		const string PATH = "/org/mpris/MediaPlayer2";

		public string bus_name { get; construct; }

		/**
		 * Whether the player is connected and shown.
		 */
		public bool ready { get; set; default = false; }

		/**
		 * When the player was last seen playing, or when it appeared.
		 */
		public int64 last_active { get; private set; }

		DBusProxy? root;
		DBusProxy? player;

		public signal void changed ();

		public MprisPlayer (string bus_name)
		{
			GLib.Object (bus_name: bus_name);
		}

		construct
		{
			last_active = GLib.get_monotonic_time ();
		}

		~MprisPlayer ()
		{
			if (player != null)
				player.g_properties_changed.disconnect (properties_changed);
			if (root != null)
				root.g_properties_changed.disconnect (properties_changed);
		}

		public async bool connect_proxies ()
		{
			try {
				root = yield new DBusProxy.for_bus (BusType.SESSION, DBusProxyFlags.GET_INVALIDATED_PROPERTIES, null,
					bus_name, PATH, "org.mpris.MediaPlayer2");
				player = yield new DBusProxy.for_bus (BusType.SESSION, DBusProxyFlags.GET_INVALIDATED_PROPERTIES, null,
					bus_name, PATH, "org.mpris.MediaPlayer2.Player");
			} catch (Error e) {
				warning ("Media Player: can't connect to %s: %s", bus_name, e.message);
				return false;
			}

			root.g_properties_changed.connect (properties_changed);
			player.g_properties_changed.connect (properties_changed);
			if (is_playing)
				last_active = GLib.get_monotonic_time ();

			return true;
		}

		void properties_changed (Variant changed_properties, string[] invalidated_properties)
		{
			if (is_playing)
				last_active = GLib.get_monotonic_time ();
			changed ();
		}

		/**
		 * The unique bus name of the process, to recognize a player that has two names.
		 */
		public string? owner {
			owned get {
				return (root != null ? root.g_name_owner : null);
			}
		}

		public string identity {
			owned get {
				return get_string (root, "Identity") ?? bus_name.substring (PREFIX.length);
			}
		}

		public string status {
			owned get {
				return get_string (player, "PlaybackStatus") ?? "Stopped";
			}
		}

		public bool is_playing {
			get {
				return status == "Playing";
			}
		}

		public bool can_raise { get { return get_bool (root, "CanRaise", false); } }
		public bool can_control { get { return get_bool (player, "CanControl", true); } }
		public bool can_go_next { get { return can_control && get_bool (player, "CanGoNext", false); } }
		public bool can_go_previous { get { return can_control && get_bool (player, "CanGoPrevious", false); } }
		public bool can_play_pause {
			get {
				return can_control && (is_playing ? get_bool (player, "CanPause", true) : get_bool (player, "CanPlay", true));
			}
		}

		public string title {
			owned get {
				var value = get_metadata ("xesam:title");
				return (value != null && value.is_of_type (VariantType.STRING) ? value.get_string ().strip () : "");
			}
		}

		public string artist {
			owned get {
				var value = get_metadata ("xesam:artist");
				if (value == null)
					return "";
				if (value.is_of_type (VariantType.STRING))
					return value.get_string ().strip ();
				if (value.is_of_type (VariantType.STRING_ARRAY))
					return string.joinv (", ", value.get_strv ()).strip ();
				return "";
			}
		}

		public string? art_url {
			owned get {
				var value = get_metadata ("mpris:artUrl");
				if (value == null || !value.is_of_type (VariantType.STRING) || value.get_string () == "")
					return null;
				return value.get_string ();
			}
		}

		Variant? get_metadata (string key)
		{
			var metadata = (player != null ? player.get_cached_property ("Metadata") : null);
			if (metadata == null || !metadata.is_of_type (VariantType.VARDICT))
				return null;

			var value = metadata.lookup_value (key, null);
			// Some players wrap the values once more
			if (value != null && value.is_of_type (VariantType.VARIANT))
				value = value.get_variant ();
			return value;
		}

		static string? get_string (DBusProxy? proxy, string name)
		{
			var value = (proxy != null ? proxy.get_cached_property (name) : null);
			return (value != null && value.is_of_type (VariantType.STRING) ? value.get_string () : null);
		}

		static bool get_bool (DBusProxy? proxy, string name, bool fallback)
		{
			var value = (proxy != null ? proxy.get_cached_property (name) : null);
			return (value != null && value.is_of_type (VariantType.BOOLEAN) ? value.get_boolean () : fallback);
		}

		/**
		 * Calls PlayPause, Next or Previous.
		 */
		public void control (string method)
		{
			call (player, method);
		}

		public void raise ()
		{
			call (root, "Raise");
		}

		void call (DBusProxy? proxy, string method)
		{
			if (proxy == null)
				return;

			proxy.call.begin (method, null, DBusCallFlags.NONE, -1, null, (obj, res) => {
				try {
					proxy.call.end (res);
				} catch (Error e) {
					warning ("Media Player: %s of %s failed: %s", method, bus_name, e.message);
				}
			});
		}
	}

	/**
	 * Shows the album art of what is playing and controls the player:
	 * click to play or pause, middle-click or scroll to skip.
	 */
	public class MediaPlayerDockItem : DockletItem
	{
		const int64 SKIP_DELAY = 400000;
		const int ART_SIZE = 256;
		// Limits for album art, which comes from whatever the player names
		const size_t MAX_ART_BYTES = 16 * 1024 * 1024;
		const int64 MAX_ART_PIXELS = 6000 * 6000;

		DBusProxy? bus;
		Gee.HashMap<string, MprisPlayer> players = new Gee.HashMap<string, MprisPlayer> ();
		MprisPlayer? current;
		string? chosen_name;

		string? art_url;
		Gdk.Pixbuf? art;
		Cancellable? art_cancellable;

		int64 last_skip;

		/**
		 * {@inheritDoc}
		 */
		public MediaPlayerDockItem.with_dockitem_file (GLib.File file)
		{
			GLib.Object (Prefs: new DockItemPreferences.with_file (file));
		}

		construct
		{
			Icon = DudesDock.DockletIcon.get_uri ("mediaplayer");
			update ();
			watch_players.begin ();
		}

		~MediaPlayerDockItem ()
		{
			if (bus != null)
				bus.g_signal.disconnect (bus_signal);
			foreach (var player in players.values)
				player.changed.disconnect (update);
			if (art_cancellable != null)
				art_cancellable.cancel ();
		}

		async void watch_players ()
		{
			try {
				bus = yield new DBusProxy.for_bus (BusType.SESSION, DBusProxyFlags.DO_NOT_LOAD_PROPERTIES, null,
					"org.freedesktop.DBus", "/org/freedesktop/DBus", "org.freedesktop.DBus");
				bus.g_signal.connect (bus_signal);

				var result = yield bus.call ("ListNames", null, DBusCallFlags.NONE, -1);
				var names = result.get_child_value (0).get_strv ();
				foreach (unowned string name in names)
					if (name.has_prefix (MprisPlayer.PREFIX))
						add_player.begin (name);
			} catch (Error e) {
				warning ("Media Player: can't watch for players: %s", e.message);
			}
		}

		void bus_signal (string? sender_name, string signal_name, Variant parameters)
		{
			if (signal_name != "NameOwnerChanged")
				return;

			string name, old_owner, new_owner;
			parameters.get ("(sss)", out name, out old_owner, out new_owner);
			if (!name.has_prefix (MprisPlayer.PREFIX))
				return;

			if (old_owner != "")
				remove_player (name);
			if (new_owner != "")
				add_player.begin (name);
		}

		async void add_player (string name)
		{
			if (players.has_key (name))
				return;

			var player = new MprisPlayer (name);
			players[name] = player;

			var connected = yield player.connect_proxies ();
			if (players[name] != player)
				return;

			// Some players have a second name, show them once
			foreach (var other in players.values) {
				if (other != player && other.ready && other.owner != null && other.owner == player.owner) {
					connected = false;
					break;
				}
			}

			if (!connected) {
				players.unset (name);
				return;
			}

			player.ready = true;
			player.changed.connect (update);
			update ();
		}

		void remove_player (string name)
		{
			MprisPlayer? player;
			if (!players.unset (name, out player))
				return;

			player.changed.disconnect (update);
			if (chosen_name == name)
				chosen_name = null;
			update ();
		}

		/**
		 * The player shown: the one picked in the menu, unless another one starts
		 * playing, otherwise the one that played last.
		 */
		MprisPlayer? pick_player ()
		{
			MprisPlayer? best = null;
			foreach (var player in players.values) {
				if (!player.ready)
					continue;
				if (best == null
					|| (player.is_playing && !best.is_playing)
					|| (player.is_playing == best.is_playing && player.last_active > best.last_active))
					best = player;
			}

			if (chosen_name != null) {
				var chosen = players[chosen_name];
				if (chosen != null && chosen.ready && (chosen.is_playing || best == null || !best.is_playing))
					return chosen;
				chosen_name = null;
			}

			return best;
		}

		void update ()
		{
			current = pick_player ();
			Text = describe (current);

			var url = (current != null ? current.art_url : null);
			if (url != art_url) {
				art_url = url;
				art = null;
				if (art_cancellable != null)
					art_cancellable.cancel ();
				if (url != null)
					load_art.begin (url);
			}

			reset_icon_buffer ();
		}

		static string describe (MprisPlayer? player)
		{
			if (player == null)
				return _("No media player is running");

			string track;
			var title = player.title;
			var artist = player.artist;
			if (title == "")
				track = player.identity;
			else if (artist == "")
				track = title;
			else
				track = "%s – %s".printf (title, artist);

			switch (player.status) {
			case "Playing":
				return track;
			case "Paused":
				return _("%s (paused)").printf (track);
			default:
				return _("%s (stopped)").printf (track);
			}
		}

		async void load_art (string url)
		{
			var cancellable = new Cancellable ();
			art_cancellable = cancellable;

			var file = File.new_for_uri (url);
			var scheme = file.get_uri_scheme ();
			if (scheme != "file" && scheme != "http" && scheme != "https") {
				debug ("Media Player: no album art from %s: not a file or web address", url);
				return;
			}

			var loader = new Gdk.PixbufLoader ();
			unowned Gdk.PixbufLoader unowned_loader = loader;
			loader.size_prepared.connect ((width, height) => {
				// A size of 0 stops the loader before it reserves memory for the picture
				if ((int64) width * height > MAX_ART_PIXELS || width <= 0 || height <= 0) {
					unowned_loader.set_size (0, 0);
					return;
				}
				var scale = double.min ((double) ART_SIZE / width, (double) ART_SIZE / height);
				unowned_loader.set_size (int.max (1, (int) (width * scale)), int.max (1, (int) (height * scale)));
			});

			try {
				var stream = yield file.read_async (Priority.DEFAULT, cancellable);
				var buffer = new uint8[64 * 1024];
				size_t total = 0;
				ssize_t read;
				while ((read = yield stream.read_async (buffer, Priority.DEFAULT, cancellable)) > 0) {
					total += read;
					if (total > MAX_ART_BYTES)
						throw new IOError.FAILED ("bigger than %s", format_size (MAX_ART_BYTES));
					loader.write (buffer[0:(int) read]);
				}
				loader.close ();
				var pixbuf = loader.get_pixbuf ();
				if (pixbuf == null)
					throw new IOError.FAILED ("no picture");
				if (cancellable.is_cancelled () || url != art_url)
					return;
				art = pixbuf;
				reset_icon_buffer ();
			} catch (Error e) {
				try {
					loader.close ();
				} catch {
				}
				if (!(e is IOError.CANCELLED))
					debug ("Media Player: no album art from %s: %s", url, e.message);
			}
		}

		protected override AnimationType on_clicked (PopupButton button, Gdk.ModifierType mod, uint32 event_time)
		{
			if (current == null) {
				if (button != PopupButton.LEFT)
					return AnimationType.NONE;
				var app = get_music_app ();
				if (app == null)
					return AnimationType.NONE;
				try {
					app.launch (null, Gdk.Display.get_default ().get_app_launch_context ());
				} catch (Error e) {
					warning ("Media Player: can't start %s: %s", app.get_name (), e.message);
					return AnimationType.NONE;
				}
				return AnimationType.BOUNCE;
			}

			if (button == PopupButton.LEFT && current.can_play_pause) {
				current.control ("PlayPause");
				return AnimationType.DARKEN;
			}

			if (button == PopupButton.MIDDLE && current.can_go_next) {
				current.control ("Next");
				return AnimationType.DARKEN;
			}

			return AnimationType.NONE;
		}

		protected override AnimationType on_scrolled (Gdk.ScrollDirection direction, Gdk.ModifierType mod, uint32 event_time)
		{
			base.on_scrolled (direction, mod, event_time);

			// One flick of the wheel skips one track
			var now = GLib.get_monotonic_time ();
			if (current == null || now - last_skip < SKIP_DELAY)
				return AnimationType.NONE;

			if ((direction == Gdk.ScrollDirection.UP || direction == Gdk.ScrollDirection.LEFT) && current.can_go_previous)
				current.control ("Previous");
			else if ((direction == Gdk.ScrollDirection.DOWN || direction == Gdk.ScrollDirection.RIGHT) && current.can_go_next)
				current.control ("Next");
			else
				return AnimationType.NONE;

			last_skip = now;
			return AnimationType.NONE;
		}

		static AppInfo? get_music_app ()
		{
			foreach (unowned string type in new string[] { "audio/mpeg", "audio/x-vorbis+ogg", "audio/flac" }) {
				var app = AppInfo.get_default_for_type (type, false);
				if (app != null)
					return app;
			}
			return null;
		}

		static string escape_mnemonic (string text)
		{
			return text.replace ("_", "__");
		}

		public override Gee.ArrayList<Gtk.MenuItem> get_menu_items ()
		{
			var items = new Gee.ArrayList<Gtk.MenuItem> ();
			Gtk.MenuItem item;

			var player = current;
			if (player == null) {
				item = new Gtk.MenuItem.with_label (_("No media player is running"));
				item.sensitive = false;
				items.add (item);

				var app = get_music_app ();
				if (app != null) {
					item = create_menu_item (_("Open %s").printf (escape_mnemonic (app.get_name ())), "media-playback-start", true);
					item.activate.connect (() => {
						try {
							app.launch (null, Gdk.Display.get_default ().get_app_launch_context ());
						} catch (Error e) {
							warning ("Media Player: can't start %s: %s", app.get_name (), e.message);
						}
					});
					items.add (item);
				}
				return items;
			}

			var title = player.title;
			var artist = player.artist;
			item = new Gtk.MenuItem.with_label (title != "" ? (artist != "" ? "%s – %s".printf (title, artist) : title) : player.identity);
			item.sensitive = false;
			items.add (item);
			items.add (new Gtk.SeparatorMenuItem ());

			item = create_menu_item (_("_Previous"), "media-skip-backward", true);
			item.sensitive = player.can_go_previous;
			item.activate.connect (() => player.control ("Previous"));
			items.add (item);

			if (player.is_playing)
				item = create_menu_item (_("P_ause"), "media-playback-pause", true);
			else
				item = create_menu_item (_("_Play"), "media-playback-start", true);
			item.sensitive = player.can_play_pause;
			item.activate.connect (() => player.control ("PlayPause"));
			items.add (item);

			item = create_menu_item (_("_Next"), "media-skip-forward", true);
			item.sensitive = player.can_go_next;
			item.activate.connect (() => player.control ("Next"));
			items.add (item);

			var ready = new Gee.ArrayList<MprisPlayer> ();
			foreach (var p in players.values)
				if (p.ready)
					ready.add (p);

			if (ready.size > 1) {
				items.add (new Gtk.SeparatorMenuItem ());
				ready.sort ((a, b) => strcmp (a.identity.casefold (), b.identity.casefold ()));
				foreach (var p in ready) {
					var check = new Gtk.CheckMenuItem.with_label (p.is_playing ? _("%s (playing)").printf (p.identity) : p.identity);
					check.draw_as_radio = true;
					check.active = (p == player);
					var name = p.bus_name;
					check.activate.connect (() => {
						chosen_name = name;
						update ();
					});
					items.add (check);
				}
			}

			if (player.can_raise) {
				items.add (new Gtk.SeparatorMenuItem ());
				item = create_menu_item (_("_Show %s").printf (escape_mnemonic (player.identity)), "view-restore", true);
				item.activate.connect (() => player.raise ());
				items.add (item);
			}

			return items;
		}

		/**
		 * The album art in the shape of the tile, dimmed with a pause symbol while
		 * paused; the music note icon without album art.
		 */
		protected override void draw_icon (Surface surface)
		{
			if (art == null) {
				base.draw_icon (surface);
				return;
			}

			unowned Cairo.Context cr = surface.Context;
			DudesDock.DockletIcon.begin (surface);

			// The shadow under the tile
			cr.save ();
			cr.translate (64, 119);
			cr.scale (1, 8.0 / 56.0);
			var shadow = new Cairo.Pattern.radial (0, 0, 0, 0, 0, 56);
			shadow.add_color_stop_rgba (0, 0, 0, 0, 0.45);
			shadow.add_color_stop_rgba (1, 0, 0, 0, 0);
			cr.arc (0, 0, 56, 0, 2 * Math.PI);
			cr.set_source (shadow);
			cr.fill ();
			cr.restore ();

			// The art, cropped to fill the tile
			cr.save ();
			DudesDock.DockletIcon.rounded_rectangle (cr, 7, 5, 114, 112, 27);
			cr.clip ();
			var scale = double.max (114.0 / art.width, 112.0 / art.height);
			cr.translate (64, 61);
			cr.scale (scale, scale);
			Gdk.cairo_set_source_pixbuf (cr, art, -art.width / 2.0, -art.height / 2.0);
			cr.paint ();
			cr.restore ();

			if (current != null && !current.is_playing) {
				DudesDock.DockletIcon.rounded_rectangle (cr, 7, 5, 114, 112, 27);
				cr.set_source_rgba (0, 0, 0, 0.45);
				cr.fill ();
				DudesDock.DockletIcon.rounded_rectangle (cr, 45, 40, 14, 42, 5);
				DudesDock.DockletIcon.rounded_rectangle (cr, 69, 40, 14, 42, 5);
				DudesDock.DockletIcon.fill_symbol (cr, "#000000");
			}

			// The gloss and the rim of the tiles, a bit lighter so the art shows
			cr.move_to (7, 32);
			cr.arc (34, 32, 27, Math.PI, 3 * Math.PI_2);
			cr.line_to (94, 5);
			cr.arc (94, 32, 27, -Math.PI_2, 0);
			cr.line_to (121, 46);
			cr.curve_to (90, 62, 45, 66, 7, 58);
			cr.close_path ();
			var gloss = new Cairo.Pattern.linear (0, 5, 0, 66);
			gloss.add_color_stop_rgba (0, 1, 1, 1, 0.28);
			gloss.add_color_stop_rgba (1, 1, 1, 1, 0.02);
			cr.set_source (gloss);
			cr.fill ();

			DudesDock.DockletIcon.rounded_rectangle (cr, 8, 6, 112, 110, 26);
			var rim = new Cairo.Pattern.linear (0, 6, 0, 116);
			rim.add_color_stop_rgba (0, 1, 1, 1, 0.55);
			rim.add_color_stop_rgba (1, 1, 1, 1, 0.15);
			cr.set_source (rim);
			cr.set_line_width (2);
			cr.stroke ();

			cr.restore ();
		}
	}
}
