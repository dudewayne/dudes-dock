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
	 * Shows the removable drives: USB sticks, memory cards, external disks and
	 * discs. A click opens the drive, or shows them all when there are several;
	 * the menu opens and ejects them.
	 */
	public class DrivesDockItem : DockletItem
	{
		VolumeMonitor monitor;
		Gee.ArrayList<GLib.Volume> drives = new Gee.ArrayList<GLib.Volume> ();

		/**
		 * {@inheritDoc}
		 */
		public DrivesDockItem.with_dockitem_file (GLib.File file)
		{
			GLib.Object (Prefs: new DockItemPreferences.with_file (file));
		}

		construct
		{
			Icon = DudesDock.DockletIcon.get_uri ("drives");

			monitor = VolumeMonitor.get ();
			monitor.volume_added.connect (update);
			monitor.volume_removed.connect (update);
			monitor.volume_changed.connect (update);
			monitor.mount_added.connect (update);
			monitor.mount_removed.connect (update);
			monitor.drive_changed.connect (update);
			update ();
		}

		~DrivesDockItem ()
		{
			monitor.volume_added.disconnect (update);
			monitor.volume_removed.disconnect (update);
			monitor.volume_changed.disconnect (update);
			monitor.mount_added.disconnect (update);
			monitor.mount_removed.disconnect (update);
			monitor.drive_changed.disconnect (update);
		}

		/**
		 * Whether a volume is on a drive that can be taken out, or is a disc.
		 */
		static bool is_removable (GLib.Volume volume)
		{
			var drive = volume.get_drive ();
			if (drive == null)
				return false;
			// USB disks can be powered off (stopped), sticks, cards and discs have removable media
			return (drive.is_media_removable () || drive.can_eject () || drive.can_stop ());
		}

		void update ()
		{
			var was_empty = drives.is_empty;

			drives.clear ();
			foreach (var volume in monitor.get_volumes ())
				if (is_removable (volume))
					drives.add (volume);

			Count = drives.size;
			CountVisible = (drives.size > 1);

			if (drives.size == 0)
				Text = _("No removable drives");
			else if (drives.size == 1)
				Text = drives[0].get_name ();
			else
				Text = ngettext ("%i removable drive", "%i removable drives", drives.size).printf (drives.size);

			// one drive opens on a click, more show the menu to choose one
			Button = (drives.size == 1 ? PopupButton.RIGHT : PopupButton.RIGHT | PopupButton.LEFT);

			if (was_empty != drives.is_empty)
				reset_icon_buffer ();
		}

		protected override AnimationType on_clicked (PopupButton button, Gdk.ModifierType mod, uint32 event_time)
		{
			if (button == PopupButton.LEFT && drives.size == 1) {
				open_drive (drives[0]);
				return AnimationType.BOUNCE;
			}

			return AnimationType.NONE;
		}

		/**
		 * Opens the drive in the file manager, mounting it first if needed.
		 */
		void open_drive (GLib.Volume volume)
		{
			var mount = volume.get_mount ();
			if (mount != null) {
				System.get_default ().open (mount.get_root ());
				return;
			}

			volume.mount.begin (MountMountFlags.NONE, new Gtk.MountOperation (null), null, (obj, res) => {
				try {
					volume.mount.end (res);
					mount = volume.get_mount ();
					if (mount != null)
						System.get_default ().open (mount.get_root ());
				} catch (GLib.Error e) {
					if (!(e is IOError.FAILED_HANDLED))
						show_error (_("Can't open %s").printf (volume.get_name ()), e.message);
				}
			});
		}

		/**
		 * Ejects the drive, or unmounts it if it can't be ejected.
		 */
		void eject_drive (GLib.Volume volume)
		{
			var name = volume.get_name ();
			var operation = new Gtk.MountOperation (null);
			var drive = volume.get_drive ();
			var mount = volume.get_mount ();

			AsyncReadyCallback done = (obj, res) => {
				try {
					if (obj is Drive)
						((Drive) obj).eject_with_operation.end (res);
					else if (obj is GLib.Volume)
						((GLib.Volume) obj).eject_with_operation.end (res);
					else
						((Mount) obj).unmount_with_operation.end (res);
				} catch (GLib.Error e) {
					if (!(e is IOError.FAILED_HANDLED))
						show_error (_("Can't eject %s").printf (name), e.message);
				}
			};

			if (drive != null && drive.can_eject ())
				drive.eject_with_operation.begin (MountUnmountFlags.NONE, operation, null, done);
			else if (volume.can_eject ())
				volume.eject_with_operation.begin (MountUnmountFlags.NONE, operation, null, done);
			else if (mount != null && mount.can_unmount ())
				mount.unmount_with_operation.begin (MountUnmountFlags.NONE, operation, null, done);
		}

		static bool can_remove (GLib.Volume volume)
		{
			var drive = volume.get_drive ();
			var mount = volume.get_mount ();
			return ((drive != null && drive.can_eject ()) || volume.can_eject ()
				|| (mount != null && mount.can_unmount ()));
		}

		static void show_error (string title, string message)
		{
			var dialog = new Gtk.MessageDialog (null, 0, Gtk.MessageType.ERROR, Gtk.ButtonsType.NONE, "%s", title);
			// Not GTK's button, its text follows the desktop's language, not the dock's
			dialog.add_button (_("_Close"), Gtk.ResponseType.CLOSE);
			dialog.secondary_text = message;
			dialog.response.connect (() => dialog.destroy ());
			dialog.show ();
		}

		static string escape_mnemonic (string text)
		{
			return text.replace ("_", "__");
		}

		static string icon_of (GLib.Volume volume)
		{
			return DrawingService.get_icon_from_gicon (volume.get_icon ()) ?? "drive-removable-media";
		}

		public override Gee.ArrayList<Gtk.MenuItem> get_menu_items ()
		{
			var items = new Gee.ArrayList<Gtk.MenuItem> ();

			if (drives.size == 0) {
				var item = new Gtk.MenuItem.with_label (_("No removable drives"));
				item.sensitive = false;
				items.add (item);
				return items;
			}

			foreach (var volume in drives) {
				var item = create_menu_item (escape_mnemonic (volume.get_name ()), icon_of (volume), true);
				item.activate.connect (() => open_drive (volume));
				items.add (item);
			}

			var removable = new Gee.ArrayList<GLib.Volume> ();
			foreach (var volume in drives)
				if (can_remove (volume))
					removable.add (volume);
			if (removable.size == 0)
				return items;

			items.add (new Gtk.SeparatorMenuItem ());
			foreach (var volume in removable) {
				var label = (drives.size == 1 ? _("_Eject") : _("Eject %s").printf (escape_mnemonic (volume.get_name ())));
				var item = create_menu_item (label, "media-eject", true);
				item.activate.connect (() => eject_drive (volume));
				items.add (item);
			}

			return items;
		}

		/**
		 * The USB stick, dimmed while no drive is plugged in.
		 */
		protected override void draw_icon (Surface surface)
		{
			base.draw_icon (surface);
			if (!drives.is_empty)
				return;

			unowned Cairo.Context cr = surface.Context;
			DudesDock.DockletIcon.begin (surface);
			DudesDock.DockletIcon.rounded_rectangle (cr, 7, 5, 114, 112, 27);
			cr.set_operator (Cairo.Operator.ATOP);
			cr.set_source_rgba (0.15, 0.15, 0.15, 0.55);
			cr.fill ();
			cr.restore ();
		}
	}
}
