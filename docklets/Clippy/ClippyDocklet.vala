//
//  Copyright (C) 2011 Robert Dyer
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

public static void docklet_init (DudesDock.DockletManager manager)
{
	manager.register_docklet (typeof (DudesDock.ClippyDocklet));
}

namespace DudesDock
{
	public class ClippyDocklet : Object, DudesDock.Docklet
	{
		public unowned string get_id ()
		{
			return "clippy";
		}
		
		public unowned string get_name ()
		{
			return _("Clippy");
		}
		
		public unowned string get_description ()
		{
			return _("Keep recent clipboard entries.");
		}
		
		public unowned string get_icon ()
		{
			return "resource:///io/github/dudewayne/dudesdock/img/docklets/clippy.svg";
		}
		
		public bool is_supported ()
		{
			return true;
		}
		
		public DudesDock.DockElement make_element (string launcher, GLib.File file)
		{
			return new ClippyDockItem.with_dockitem_file (file);
		}
	}
}
