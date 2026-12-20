//
//  Copyright (C) 2010-2011 Robert Dyer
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
	public class ClippyDockItem : DockletItem
	{
		const int MAX_CHARS = 60;
		
		Gtk.Clipboard clipboard;
		Gee.ArrayList<string> clips;
		int cur_position = 0;
		ulong handler_id = 0U;
		
		/**
		 * {@inheritDoc}
		 */
		public ClippyDockItem.with_dockitem_file (GLib.File file)
		{
			GLib.Object (Prefs: new ClippyPreferences.with_file (file));
		}
		
		construct
		{
			unowned ClippyPreferences prefs = (ClippyPreferences) Prefs;
			
			Icon = DudesDock.DockletIcon.get_uri ("clippy");
			
			if (prefs.TrackMouseSelections)
				clipboard = Gtk.Clipboard.get (Gdk.Atom.intern ("PRIMARY", true));
			else
				clipboard = Gtk.Clipboard.get (Gdk.Atom.intern ("CLIPBOARD", true));
			
			clips = new Gee.ArrayList<string> ();
			handler_id = clipboard.owner_change.connect (check_clipboard);
			
			updated ();
		}
		
		~ClippyDockItem ()
		{
			if (handler_id > 0U)
				clipboard.disconnect (handler_id);
		}
		
		[CCode (instance_pos = -1)]
		void check_clipboard (Gtk.Clipboard clipboard, Gdk.Event event)
		{
			clipboard.request_targets ((clipboard, targets) => {
				// Password managers mark what they copy as secret: leave it out
				foreach (var target in targets)
					if (target.name () == "x-kde-passwordManagerHint")
						return;
				clipboard.request_text ((Gtk.ClipboardTextReceivedFunc) clipboard_text_received);
			});
		}
		
		[CCode (instance_pos = -1)]
		void clipboard_text_received (Gtk.Clipboard clipboard, string? text)
		{
			if (text == null || text == "")
				return;
			
			unowned ClippyPreferences prefs = (ClippyPreferences) Prefs;
			
			clips.remove (text);
			clips.add (text);
			while (clips.size > prefs.MaxEntries)
				clips.remove_at (0);
			
			cur_position = clips.size;
			
			updated ();
		}
		
		void updated ()
		{
			if (clips.size == 0)
				Text = _("Clipboard is currently empty.");
			else if (cur_position == 0 || cur_position > clips.size)
				Text = get_entry_at (clips.size);
			else
				Text = get_entry_at (cur_position);
		}
		
		string get_entry_at (int pos)
		{
			return short_text (clips.get (pos - 1));
		}
		
		/**
		 * One line of at most MAX_CHARS characters, so a long entry doesn't
		 * turn into a huge label or menu item.
		 */
		static string short_text (string text)
		{
			var line = string.joinv (" ", text.strip ().split_set ("\n\r\t"));
			if (line.char_count () <= MAX_CHARS)
				return line;
			return line.substring (0, line.index_of_nth_char (MAX_CHARS - 1)) + "…";
		}
		
		void copy_entry_at (int pos)
		{
			if (pos < 1 || pos > clips.size)
				return;
			
			var str = clips.get (pos - 1);
			clipboard.set_text (str, (int) str.length);
			
			updated ();
		}
		
		void copy_entry ()
		{
			if (cur_position == 0)
				copy_entry_at (clips.size);
			else
				copy_entry_at (cur_position);
		}
		
		void clear ()
		{
			// Make sure we own the current clipboard content,
			// so we are allowed to clear it
			clipboard.set_text ("", 0);
			
			clipboard.clear ();
			clips.clear ();
			cur_position = 0;
			
			updated ();
		}
		
		protected override AnimationType on_scrolled (Gdk.ScrollDirection direction, Gdk.ModifierType mod, uint32 event_time)
		{
			if (direction == Gdk.ScrollDirection.UP)
				cur_position++;
			else
				cur_position--;
			
			if (cur_position < 1)
				cur_position = clips.size;
			else if (cur_position > clips.size)
				cur_position = 1;
			
			updated ();
			
			return AnimationType.NONE;
		}
		
		protected override AnimationType on_clicked (PopupButton button, Gdk.ModifierType mod, uint32 event_time)
		{
			if (button == PopupButton.LEFT && clips.size > 0) {
				copy_entry ();
				return AnimationType.BOUNCE;
			}
			
			return AnimationType.NONE;
		}
		
		public override Gee.ArrayList<Gtk.MenuItem> get_menu_items ()
		{
			var items = new Gee.ArrayList<Gtk.MenuItem> ();
			
			for (var i = clips.size ; i > 0; i--) {
				var item = create_literal_menu_item (get_entry_at (i), "edit-cut");
				var pos = i;
				item.activate.connect (() => {
					copy_entry_at (pos);
				});
				items.add (item);
			}
			
			if (clips.size > 0) {
				var item = create_menu_item (_("_Clear"), "edit-clear-all", true);
				item.activate.connect (clear);
				items.add (item);
			}
			
			return items;
		}
	}
}
