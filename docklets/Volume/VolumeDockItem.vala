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
using PulseAudio;

namespace DudesDock
{
	/**
	 * Shows the volume of the default sound output and changes it: scroll to
	 * change the volume, click to mute, middle-click for the sound settings,
	 * right-click to pick the output. Works with PulseAudio and PipeWire.
	 */
	public class VolumeDockItem : DockletItem
	{
		const double STEP = 0.05;
		const int64 SCROLL_DELAY = 30000;
		const uint RECONNECT_DELAY = 3000U;
		const uint REFRESH_DELAY = 50U;

		class Output
		{
			public string name;
			public string description;
			public CVolume volume;
			public bool muted;

			public Output (string name, string description, CVolume volume, bool muted)
			{
				this.name = name;
				this.description = description;
				this.volume = volume;
				this.muted = muted;
			}
		}

		// the sound settings of the desktops, the first one found is used
		const string[] SETTINGS_COMMANDS = {
			"cinnamon-settings sound",
			"gnome-control-center sound",
			"mate-volume-control",
			"pavucontrol",
		};

		GLibMainLoop loop;
		Context? context = null;
		uint reconnect_id = 0U;
		uint refresh_id = 0U;
		bool ready = false;

		Gee.ArrayList<Output> outputs = new Gee.ArrayList<Output> ();
		Gee.ArrayList<Output> pending_outputs = new Gee.ArrayList<Output> ();
		string? server_default = null;
		string? sink_name = null;
		CVolume sink_volume;
		double volume = 0.0;
		bool muted = false;

		int64 last_scroll;

		/**
		 * {@inheritDoc}
		 */
		public VolumeDockItem.with_dockitem_file (GLib.File file)
		{
			GLib.Object (Prefs: new DockItemPreferences.with_file (file));
		}

		construct
		{
			Icon = DudesDock.DockletIcon.get_uri ("volume");
			loop = new GLibMainLoop ();
			update_text ();
			connect_server ();
		}

		~VolumeDockItem ()
		{
			if (reconnect_id > 0U)
				GLib.Source.remove (reconnect_id);
			if (refresh_id > 0U)
				GLib.Source.remove (refresh_id);
			drop_context ();
		}

		void drop_context ()
		{
			if (context == null)
				return;
			context.set_state_callback (null);
			context.set_subscribe_callback (null);
			context.disconnect ();
			context = null;
		}

		void connect_server ()
		{
			drop_context ();

			var props = new Proplist ();
			props.sets (Proplist.PROP_APPLICATION_NAME, "Dudes Dock");
			props.sets (Proplist.PROP_APPLICATION_ID, "io.github.dudewayne.dudesdock");
			props.sets (Proplist.PROP_APPLICATION_ICON_NAME, "dudes-dock");
			context = new Context (loop.get_api (), null, props);
			context.set_state_callback (context_state_changed);
			if (context.connect (null, Context.Flags.NOFAIL) < 0) {
				debug ("Volume: can't connect to the sound server");
				schedule_reconnect ();
			}
		}

		void schedule_reconnect ()
		{
			if (reconnect_id > 0U)
				return;
			reconnect_id = Gdk.threads_add_timeout (RECONNECT_DELAY, () => {
				reconnect_id = 0U;
				connect_server ();
				return false;
			});
		}

		void context_state_changed (Context c)
		{
			switch (c.get_state ()) {
			case Context.State.READY:
				ready = true;
				c.set_subscribe_callback (subscription_event);
				c.subscribe (Context.SubscriptionMask.SINK | Context.SubscriptionMask.SERVER);
				refresh ();
				break;
			case Context.State.FAILED:
			case Context.State.TERMINATED:
				// the sound server stopped or restarted
				ready = false;
				outputs.clear ();
				sink_name = null;
				update_text ();
				reset_icon_buffer ();
				schedule_reconnect ();
				break;
			default:
				break;
			}
		}

		void subscription_event (Context c, Context.SubscriptionEventType t, uint32 index)
		{
			// a volume change sends many events, read the state once they are over
			if (refresh_id > 0U)
				return;
			refresh_id = Gdk.threads_add_timeout (REFRESH_DELAY, () => {
				refresh_id = 0U;
				refresh ();
				return false;
			});
		}

		void refresh ()
		{
			if (!ready || context == null)
				return;
			context.get_server_info (server_info_received);
		}

		void server_info_received (Context c, ServerInfo? info)
		{
			server_default = (info != null ? info.default_sink_name : null);
			pending_outputs.clear ();
			c.get_sink_info_list (sink_info_received);
		}

		void sink_info_received (Context c, SinkInfo? info, int eol)
		{
			if (eol == 0 && info != null) {
				pending_outputs.add (new Output (info.name, info.description ?? info.name, info.volume, info.mute != 0));
				return;
			}
			if (eol < 0)
				return;

			outputs.clear ();
			outputs.add_all (pending_outputs);

			// the default output, or the first one if the server names none
			Output? current = (outputs.size > 0 ? outputs[0] : null);
			foreach (var output in outputs)
				if (output.name == server_default)
					current = output;

			if (current != null) {
				sink_name = current.name;
				sink_volume = current.volume;
				volume = (double) current.volume.max () / PulseAudio.Volume.NORM;
				muted = current.muted;
			} else {
				sink_name = null;
			}
			update_text ();
			reset_icon_buffer ();
		}

		int percent ()
		{
			return (int) Math.round (volume * 100.0);
		}

		void update_text ()
		{
			if (!ready)
				Text = _("No sound server");
			else if (sink_name == null)
				Text = _("No sound output");
			else if (muted)
				Text = _("Volume: muted");
			else
				Text = _("Volume: %i%%").printf (percent ());
		}

		void set_volume (double value)
		{
			if (!ready || sink_name == null || sink_volume.channels == 0)
				return;
			var cv = sink_volume;
			cv.scale ((PulseAudio.Volume) (value.clamp (0.0, 10.0) * PulseAudio.Volume.NORM));
			context.set_sink_volume_by_name (sink_name, cv);
			// show the change at once, the server confirms it a moment later
			sink_volume = cv;
			volume = (double) cv.max () / PulseAudio.Volume.NORM;
			if (muted && value > 0.0) {
				context.set_sink_mute_by_name (sink_name, false);
				muted = false;
			}
			update_text ();
			reset_icon_buffer ();
		}

		void set_muted (bool mute)
		{
			if (!ready || sink_name == null)
				return;
			context.set_sink_mute_by_name (sink_name, mute);
			muted = mute;
			update_text ();
			reset_icon_buffer ();
		}

		void set_output (string name)
		{
			if (!ready || name == sink_name)
				return;
			context.set_default_sink (name);
		}

		static string? find_settings_command ()
		{
			foreach (unowned string command in SETTINGS_COMMANDS) {
				var program = command.split (" ")[0];
				if (Environment.find_program_in_path (program) != null)
					return command;
			}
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
				warning ("Volume: can't open the sound settings: %s", e.message);
				return false;
			}
		}

		protected override AnimationType on_clicked (PopupButton button, Gdk.ModifierType mod, uint32 event_time)
		{
			if (button == PopupButton.LEFT && ready && sink_name != null) {
				set_muted (!muted);
				return AnimationType.NONE;
			}

			if (button == PopupButton.MIDDLE && open_settings ())
				return AnimationType.BOUNCE;

			return AnimationType.NONE;
		}

		protected override AnimationType on_scrolled (Gdk.ScrollDirection direction, Gdk.ModifierType mod, uint32 event_time)
		{
			base.on_scrolled (direction, mod, event_time);

			// a touchpad sends many small scrolls
			var now = GLib.get_monotonic_time ();
			if (now - last_scroll < SCROLL_DELAY)
				return AnimationType.NONE;
			last_scroll = now;

			// steps of 5%, up to 100%; a volume above that is only lowered
			var steps = Math.round (volume / STEP);
			if (direction == Gdk.ScrollDirection.UP || direction == Gdk.ScrollDirection.RIGHT) {
				if (volume < 1.0)
					set_volume (double.min (1.0, (steps + 1) * STEP));
			} else if (direction == Gdk.ScrollDirection.DOWN || direction == Gdk.ScrollDirection.LEFT) {
				set_volume (double.max (0.0, (steps - 1) * STEP));
			}

			return AnimationType.NONE;
		}

		public override Gee.ArrayList<Gtk.MenuItem> get_menu_items ()
		{
			var items = new Gee.ArrayList<Gtk.MenuItem> ();

			if (!ready || sink_name == null) {
				var item = new Gtk.MenuItem.with_label (ready ? _("No sound output") : _("No sound server is running"));
				item.sensitive = false;
				items.add (item);
			} else {
				unowned SList<Gtk.RadioMenuItem>? group = null;
				foreach (var output in outputs) {
					var item = new Gtk.RadioMenuItem.with_label (group, output.description);
					group = item.get_group ();
					item.active = (output.name == sink_name);
					var name = output.name;
					item.toggled.connect (() => {
						if (item.active)
							set_output (name);
					});
					items.add (item);
				}

				items.add (new Gtk.SeparatorMenuItem ());

				var mute = new Gtk.CheckMenuItem.with_mnemonic (_("_Mute"));
				mute.active = muted;
				mute.toggled.connect (() => set_muted (mute.active));
				items.add (mute);
			}

			var command = find_settings_command ();
			if (command != null) {
				var item = create_menu_item (_("Sound _Settings"), "preferences-desktop-sound", true);
				item.activate.connect (() => open_settings ());
				items.add (item);
			}

			return items;
		}

		/**
		 * The speaker with one to three waves for the volume and the volume as
		 * a bar; a cross instead of the waves when muted.
		 */
		protected override void draw_icon (Surface surface)
		{
			unowned Cairo.Context cr = surface.Context;
			const string SHADOW = "#063a12";

			DudesDock.DockletIcon.paint_tile (surface, "tile-green");
			DudesDock.DockletIcon.begin (surface);

			var active = (ready && sink_name != null);
			if (!active) {
				// dim the tile while there is nothing to control
				DudesDock.DockletIcon.rounded_rectangle (cr, 7, 5, 114, 112, 27);
				cr.set_source_rgba (0.15, 0.15, 0.15, 0.55);
				cr.fill ();
			}

			DudesDock.DockletIcon.rounded_rectangle (cr, 26, 44, 18, 24, 4);
			cr.move_to (40, 44);
			cr.line_to (62, 27);
			cr.curve_to (63.3, 26, 65, 26.9, 65, 28.6);
			cr.line_to (65, 83.4);
			cr.curve_to (65, 85.1, 63.3, 86, 62, 85);
			cr.line_to (40, 68);
			cr.close_path ();
			DudesDock.DockletIcon.fill_symbol (cr, SHADOW);

			cr.set_line_cap (Cairo.LineCap.ROUND);
			cr.set_line_width (8);
			if (muted || !active) {
				cr.move_to (78, 44);
				cr.line_to (100, 66);
				cr.move_to (100, 44);
				cr.line_to (78, 66);
				stroke_symbol (cr, SHADOW);
			} else {
				var waves = (volume <= 0.0 ? 0 : (volume < 0.34 ? 1 : (volume < 0.67 ? 2 : 3)));
				int[] radii = { 18, 30, 42 };
				for (var i = 0; i < waves; i++) {
					cr.new_sub_path ();
					cr.arc (58, 56, radii[i], -Math.PI_4, Math.PI_4);
				}
				if (waves > 0)
					stroke_symbol (cr, SHADOW);
			}

			if (active) {
				DudesDock.DockletIcon.rounded_rectangle (cr, 30, 96, 68, 8, 4);
				cr.set_source_rgba (1, 1, 1, 0.22);
				cr.fill ();
				var level = volume.clamp (0.0, 1.0);
				if (level > 0.0) {
					DudesDock.DockletIcon.rounded_rectangle (cr, 30, 96, double.max (8, 68 * level), 8, 4);
					cr.set_source_rgba (1, 1, 1, muted ? 0.45 : 1.0);
					cr.fill ();
				}
			}

			cr.restore ();
		}

		/**
		 * Strokes the current path white, with the same shadow as the filled
		 * shapes of the icons.
		 */
		static void stroke_symbol (Cairo.Context cr, string shadow)
		{
			var path = cr.copy_path ();
			cr.new_path ();
			cr.save ();
			cr.translate (0, 3);
			cr.append_path (path);
			DudesDock.DockletIcon.set_source_hex (cr, shadow, 0.4);
			cr.stroke ();
			cr.restore ();
			cr.append_path (path);
			cr.set_source_rgb (1, 1, 1);
			cr.stroke ();
		}
	}
}
