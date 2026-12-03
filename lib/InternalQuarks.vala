//
//  Copyright (C) 2016 Rico Tzschichholz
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
	const string SURFACE_STATS = "dudes-dock-quark-surface-stats";
	
	public static Quark quark_surface_stats;
	
	public static void internal_quarks_initialize ()
	{
		quark_surface_stats = quark_from_static_string (SURFACE_STATS);
	}
}
