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

#ifndef DUDES_DOCK_WAYLAND_WINDOWS_H
#define DUDES_DOCK_WAYLAND_WINDOWS_H

#include <gtk/gtk.h>

G_BEGIN_DECLS

typedef enum {
	DUDES_DOCK_COMPAT_TOPLEVEL_EVENT_NEW,
	DUDES_DOCK_COMPAT_TOPLEVEL_EVENT_TITLE,
	DUDES_DOCK_COMPAT_TOPLEVEL_EVENT_APP_ID,
	DUDES_DOCK_COMPAT_TOPLEVEL_EVENT_STATE,
	DUDES_DOCK_COMPAT_TOPLEVEL_EVENT_DONE,
	DUDES_DOCK_COMPAT_TOPLEVEL_EVENT_CLOSED,
	DUDES_DOCK_COMPAT_TOPLEVEL_EVENT_PARENT,
	DUDES_DOCK_COMPAT_TOPLEVEL_EVENT_GEOMETRY,
	DUDES_DOCK_COMPAT_TOPLEVEL_EVENT_ICON,
	DUDES_DOCK_COMPAT_TOPLEVEL_EVENT_DESKTOP_ENTERED,
	DUDES_DOCK_COMPAT_TOPLEVEL_EVENT_DESKTOP_LEFT,
	DUDES_DOCK_COMPAT_TOPLEVEL_EVENT_SHOWING_DESKTOP,
	DUDES_DOCK_COMPAT_TOPLEVEL_EVENT_UUID
} DudesDockCompatToplevelEvent;

typedef enum {
	DUDES_DOCK_COMPAT_TOPLEVEL_STATE_MAXIMIZED = 1 << 0,
	DUDES_DOCK_COMPAT_TOPLEVEL_STATE_MINIMIZED = 1 << 1,
	DUDES_DOCK_COMPAT_TOPLEVEL_STATE_ACTIVATED = 1 << 2,
	DUDES_DOCK_COMPAT_TOPLEVEL_STATE_FULLSCREEN = 1 << 3,
	DUDES_DOCK_COMPAT_TOPLEVEL_STATE_URGENT = 1 << 4,
	DUDES_DOCK_COMPAT_TOPLEVEL_STATE_ON_ALL_DESKTOPS = 1 << 5,
	/* Not meant for task bars and docks */
	DUDES_DOCK_COMPAT_TOPLEVEL_STATE_SKIP = 1 << 6
} DudesDockCompatToplevelState;

/* Which protocol tells the dock about the windows. */
typedef enum {
	DUDES_DOCK_COMPAT_TOPLEVELS_NONE,
	/* wlr-foreign-toplevel-management, of wlroots-based compositors */
	DUDES_DOCK_COMPAT_TOPLEVELS_WLR,
	/* org_kde_plasma_window_management, of KWin; also tells where windows are */
	DUDES_DOCK_COMPAT_TOPLEVELS_PLASMA
} DudesDockCompatToplevelsProtocol;

/* text is set for TITLE, APP_ID, ICON, DESKTOP_ENTERED, DESKTOP_LEFT and UUID (plasma only), state for STATE and
 * SHOWING_DESKTOP (1 or 0, with a NULL handle), parent (possibly NULL) for PARENT, rect for GEOMETRY.
 * The handle is no longer valid after CLOSED. */
typedef void (*DudesDockCompatToplevelFunc) (gpointer handle, DudesDockCompatToplevelEvent event,
	const gchar *text, guint state, gpointer parent, const GdkRectangle *rect, gpointer user_data);

DudesDockCompatToplevelsProtocol dudes_dock_compat_toplevels_start (DudesDockCompatToplevelFunc func, gpointer user_data);
void dudes_dock_compat_toplevel_activate (gpointer handle);
void dudes_dock_compat_toplevel_set_minimized (gpointer handle, gboolean minimized);
void dudes_dock_compat_toplevel_close (gpointer handle);
void dudes_dock_compat_toplevel_set_rectangle (gpointer handle, GdkWindow *window, gint x, gint y, gint width, gint height);
/* Only with the plasma protocol, returns FALSE otherwise. */
gboolean dudes_dock_compat_toplevels_show_desktop (gboolean show);

G_END_DECLS

#endif
