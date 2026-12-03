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

using DudesDock;

namespace DudesDock
{
	public class CPUMonitorDockItem : DockletItem
	{
		const ulong UPDATE_DELAY = 1000000UL;
		const double CPU_THRESHOLD = 0.03;
		const double MEM_THRESHOLD = 0.01;
		
		bool disposed = false;
		
		ulong last_usage;
		ulong last_idle;
		
		double cpu_utilization;
		double memory_utilization;
		double last_cpu_utilization;
		double last_memory_utilization;
		
		/**
		 * {@inheritDoc}
		 */
		public CPUMonitorDockItem.with_dockitem_file (GLib.File file)
		{
			GLib.Object (Prefs: new DockItemPreferences.with_file (file));
		}
		
		construct
		{
			new Thread<void*> (null, () => {
				while (!disposed) {
					update ();
					Thread.usleep (UPDATE_DELAY);
				}
				return null;
			});
		}
		
		~CPUMonitorDockItem ()
		{
			disposed = true;
		}
		
		protected override AnimationType on_clicked (PopupButton button, Gdk.ModifierType mod, uint32 event_time)
		{
			if (button == PopupButton.LEFT) {
				//System.get_default ().open_command ("gnome-system-monitor");
				//return AnimationType.BOUNCE;
			}
			
			return AnimationType.NONE;
		}
		
		void update ()
		{
			FileStream? stream;
			
			stream = FileStream.open ("/proc/stat", "r");
			if (stream != null) {
				ulong user, nice, system, idle, iowait, irq, softirq;
				stream.scanf ("%*s %lu %lu %lu %lu %lu %lu %lu",
					out user, out nice, out system, out idle, out iowait, out irq, out softirq);
				
				var usage_final = user + nice + system + idle + iowait + irq + softirq;
				var idle_final = idle + iowait;
				
				var usage_diff = usage_final - last_usage;
				var idle_diff = idle_final - last_idle;
				
				last_idle = idle_final;
				last_usage = usage_final;
				
				// average it for smoothing
				if (usage_diff > 0UL)
					cpu_utilization = double.max (0.01, (1.0 - (idle_diff / (double) usage_diff) + cpu_utilization) / 2.0);
			}
			
			stream = FileStream.open ("/proc/meminfo", "r");
			if (stream != null) {
				ulong mem_total, mem_free, mem_avail;
				stream.scanf ("%*s %lu %*s", out mem_total);
				stream.scanf ("%*s %lu %*s", out mem_free);
				stream.scanf ("%*s %lu %*s", out mem_avail);
				
				memory_utilization = 1.0 - (mem_avail / (double) mem_total);
			}
			
			Text = ("CPU: %.1f%% | Mem: %.1f%%").printf (cpu_utilization * 100, memory_utilization * 100);
			
			// Redrawing the icon is quite expensive so better restrict updates to significant ones
			if (Math.fabs (last_cpu_utilization - cpu_utilization) >= CPU_THRESHOLD
				|| Math.fabs (last_memory_utilization - memory_utilization) >= MEM_THRESHOLD) {
				Idle.add (() => {
					reset_icon_buffer ();
					return false;
				});
				
				last_cpu_utilization = cpu_utilization;
				last_memory_utilization = memory_utilization;
			}
		}
		
		/**
		 * Rings on the tile: the outer one shows the processor usage, coloured
		 * from green to red, the inner one the memory usage.
		 */
		protected override void draw_icon (Surface surface)
		{
			unowned Cairo.Context cr = surface.Context;
			
			DudesDock.DockletIcon.paint_tile (surface, "tile-charcoal");
			DudesDock.DockletIcon.begin (surface);
			cr.set_line_cap (Cairo.LineCap.ROUND);
			
			DudesDock.Color cpu_color = { 0.48, 0.93, 0.44, 1.0 };
			cpu_color.set_hue (120.0 * (1.0 - cpu_utilization.clamp (0.0, 1.0)));
			draw_ring (cr, 36, 12, cpu_utilization, cpu_color);
			
			DudesDock.Color memory_color = { 0.49, 0.77, 1.0, 1.0 };
			draw_ring (cr, 21, 7, memory_utilization, memory_color);
			
			cr.restore ();
		}
		
		static void draw_ring (Cairo.Context cr, double radius, double width, double value, DudesDock.Color color)
		{
			cr.set_line_width (width);
			cr.arc (64, 61, radius, 0, 2 * Math.PI);
			cr.set_source_rgba (1, 1, 1, 0.18);
			cr.stroke ();
			
			value = value.clamp (0.0, 1.0);
			if (value < 0.005)
				return;
			cr.arc (64, 61, radius, -Math.PI_2, -Math.PI_2 + 2 * Math.PI * value);
			cr.set_source_rgba (color.red, color.green, color.blue, color.alpha);
			cr.stroke ();
		}
	}
}
