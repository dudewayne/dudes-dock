//
//  Copyright (C) 2015 Rico Tzschichholz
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
	manager.register_docklet (typeof (DudesDock.DesktopDocklet));
}

namespace DudesDock
{
	public class DesktopDocklet : Object, DudesDock.Docklet
	{
		public unowned string get_id ()
		{
			return "desktop";
		}
		
		public unowned string get_name ()
		{
			return _("Desktop");
		}
		
		public unowned string get_description ()
		{
			return _("Show your Desktop.");
		}
		
		public unowned string get_icon ()
		{
			return "resource:///io/github/dudewayne/dudesdock/img/docklets/desktop.svg";
		}
		
		public bool is_supported ()
		{
			// Natively on Wayland it needs the compositor's window list
			return (!environment_is_native_wayland () || Toplevels.get_default ().available);
		}
		
		public DudesDock.DockElement make_element (string launcher, GLib.File file)
		{
			return new DesktopDockItem.with_dockitem_file (file);
		}
	}
}
