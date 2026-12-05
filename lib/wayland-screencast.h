/*
 *  Copyright (C) 2026 Dudemeister
 *
 *  This file is part of Dudes Dock.
 *
 *  Dudes Dock is free software: you can redistribute it and/or modify
 *  it under the terms of the GNU General Public License as published by
 *  the Free Software Foundation, either version 3 of the License, or
 *  (at your option) any later version.
 *
 *  Dudes Dock is distributed in the hope that it will be useful,
 *  but WITHOUT ANY WARRANTY; without even the implied warranty of
 *  MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
 *  GNU General Public License for more details.
 *
 *  You should have received a copy of the GNU General Public License
 *  along with this program.  If not, see <http://www.gnu.org/licenses/>.
 */

#ifndef DUDES_DOCK_WAYLAND_SCREENCAST_H
#define DUDES_DOCK_WAYLAND_SCREENCAST_H

#include <gtk/gtk.h>
#include <cairo.h>

G_BEGIN_DECLS

/* A new picture of the window, at most as large as asked for; called on the main thread. */
typedef void (*DudesDockCompatFrameFunc) (cairo_surface_t *frame, gpointer user_data);

/* Whether the compositor streams windows: KWin's screencast protocol, with PipeWire. */
gboolean dudes_dock_compat_screencast_available (void);
/* Streams the window with the given uuid of plasma-window-management until stopped, NULL if it can't. */
gpointer dudes_dock_compat_screencast_window (const gchar *uuid, gint max_width, gint max_height,
	DudesDockCompatFrameFunc func, gpointer user_data, GDestroyNotify notify);
void dudes_dock_compat_screencast_stop (gpointer capture);

G_END_DECLS

#endif
