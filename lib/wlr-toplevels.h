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

#ifndef DUDES_DOCK_WLR_TOPLEVELS_H
#define DUDES_DOCK_WLR_TOPLEVELS_H

#include <gtk/gtk.h>

G_BEGIN_DECLS

typedef enum {
	DUDES_DOCK_COMPAT_TOPLEVEL_EVENT_NEW,
	DUDES_DOCK_COMPAT_TOPLEVEL_EVENT_TITLE,
	DUDES_DOCK_COMPAT_TOPLEVEL_EVENT_APP_ID,
	DUDES_DOCK_COMPAT_TOPLEVEL_EVENT_STATE,
	DUDES_DOCK_COMPAT_TOPLEVEL_EVENT_DONE,
	DUDES_DOCK_COMPAT_TOPLEVEL_EVENT_CLOSED,
	DUDES_DOCK_COMPAT_TOPLEVEL_EVENT_PARENT
} DudesDockCompatToplevelEvent;

typedef enum {
	DUDES_DOCK_COMPAT_TOPLEVEL_STATE_MAXIMIZED = 1 << 0,
	DUDES_DOCK_COMPAT_TOPLEVEL_STATE_MINIMIZED = 1 << 1,
	DUDES_DOCK_COMPAT_TOPLEVEL_STATE_ACTIVATED = 1 << 2,
	DUDES_DOCK_COMPAT_TOPLEVEL_STATE_FULLSCREEN = 1 << 3
} DudesDockCompatToplevelState;

/* text is set for TITLE and APP_ID, state for STATE, parent (possibly NULL) for PARENT.
 * The handle is no longer valid after CLOSED. */
typedef void (*DudesDockCompatToplevelFunc) (gpointer handle, DudesDockCompatToplevelEvent event,
	const gchar *text, guint state, gpointer parent, gpointer user_data);

gboolean dudes_dock_compat_toplevels_start (DudesDockCompatToplevelFunc func, gpointer user_data);
void dudes_dock_compat_toplevel_activate (gpointer handle);
void dudes_dock_compat_toplevel_set_minimized (gpointer handle, gboolean minimized);
void dudes_dock_compat_toplevel_close (gpointer handle);
void dudes_dock_compat_toplevel_set_rectangle (gpointer handle, GdkWindow *window, gint x, gint y, gint width, gint height);

G_END_DECLS

#endif
