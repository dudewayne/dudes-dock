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

#ifndef DUDES_DOCK_WAYLAND_WORKSPACES_H
#define DUDES_DOCK_WAYLAND_WORKSPACES_H

#include <gtk/gtk.h>

G_BEGIN_DECLS

typedef enum {
	/* text is the workspace's id, number its position */
	DUDES_DOCK_COMPAT_WORKSPACE_EVENT_ADDED,
	DUDES_DOCK_COMPAT_WORKSPACE_EVENT_REMOVED,
	/* text is the name */
	DUDES_DOCK_COMPAT_WORKSPACE_EVENT_NAME,
	DUDES_DOCK_COMPAT_WORKSPACE_EVENT_ACTIVATED,
	DUDES_DOCK_COMPAT_WORKSPACE_EVENT_DEACTIVATED,
	/* After a batch of changes, with a NULL handle for the list as a whole */
	DUDES_DOCK_COMPAT_WORKSPACE_EVENT_DONE,
	/* number is how many rows the workspaces are laid out in, with a NULL handle */
	DUDES_DOCK_COMPAT_WORKSPACE_EVENT_ROWS
} DudesDockCompatWorkspaceEvent;

/* The handle is no longer valid after REMOVED. */
typedef void (*DudesDockCompatWorkspaceFunc) (gpointer handle, DudesDockCompatWorkspaceEvent event,
	const gchar *text, guint number, gpointer user_data);

/* The virtual desktops of KWin, from plasma-virtual-desktop; FALSE if the compositor has none. */
gboolean dudes_dock_compat_workspaces_start (DudesDockCompatWorkspaceFunc func, gpointer user_data);
void dudes_dock_compat_workspace_activate (gpointer handle);

G_END_DECLS

#endif
