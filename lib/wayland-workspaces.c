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

/* The workspaces of a Wayland session, from the plasma-virtual-desktop protocol of KWin. Each
 * workspace is passed on as its protocol object. */

#include "wayland-workspaces.h"

#ifdef HAVE_LAYER_SHELL
#include <string.h>
#include <gdk/gdkwayland.h>
#include "plasma-virtual-desktop-client-protocol.h"

static struct org_kde_plasma_virtual_desktop_management *manager = NULL;
static DudesDockCompatWorkspaceFunc workspace_func = NULL;
static gpointer workspace_func_data = NULL;

static void
emit (gpointer handle, DudesDockCompatWorkspaceEvent event, const char *text, guint number)
{
	if (workspace_func != NULL)
		workspace_func (handle, event, text, number, workspace_func_data);
}

static void
desktop_id (void *data, struct org_kde_plasma_virtual_desktop *desktop, const char *id)
{
}

static void
desktop_name (void *data, struct org_kde_plasma_virtual_desktop *desktop, const char *name)
{
	emit (desktop, DUDES_DOCK_COMPAT_WORKSPACE_EVENT_NAME, name, 0);
}

static void
desktop_activated (void *data, struct org_kde_plasma_virtual_desktop *desktop)
{
	emit (desktop, DUDES_DOCK_COMPAT_WORKSPACE_EVENT_ACTIVATED, NULL, 0);
}

static void
desktop_deactivated (void *data, struct org_kde_plasma_virtual_desktop *desktop)
{
	emit (desktop, DUDES_DOCK_COMPAT_WORKSPACE_EVENT_DEACTIVATED, NULL, 0);
}

static void
desktop_done (void *data, struct org_kde_plasma_virtual_desktop *desktop)
{
	emit (desktop, DUDES_DOCK_COMPAT_WORKSPACE_EVENT_DONE, NULL, 0);
}

static void
desktop_removed (void *data, struct org_kde_plasma_virtual_desktop *desktop)
{
	emit (desktop, DUDES_DOCK_COMPAT_WORKSPACE_EVENT_REMOVED, NULL, 0);
	org_kde_plasma_virtual_desktop_destroy (desktop);
}

static const struct org_kde_plasma_virtual_desktop_listener desktop_listener = {
	.desktop_id = desktop_id,
	.name = desktop_name,
	.activated = desktop_activated,
	.deactivated = desktop_deactivated,
	.done = desktop_done,
	.removed = desktop_removed,
};

static void
manager_desktop_created (void *data, struct org_kde_plasma_virtual_desktop_management *m, const char *id, uint32_t position)
{
	struct org_kde_plasma_virtual_desktop *desktop = org_kde_plasma_virtual_desktop_management_get_virtual_desktop (m, id);
	org_kde_plasma_virtual_desktop_add_listener (desktop, &desktop_listener, NULL);
	emit (desktop, DUDES_DOCK_COMPAT_WORKSPACE_EVENT_ADDED, id, position);
}

// Each desktop is told by its own removed event
static void
manager_desktop_removed (void *data, struct org_kde_plasma_virtual_desktop_management *m, const char *id)
{
}

static void
manager_done (void *data, struct org_kde_plasma_virtual_desktop_management *m)
{
	emit (NULL, DUDES_DOCK_COMPAT_WORKSPACE_EVENT_DONE, NULL, 0);
}

static void
manager_rows (void *data, struct org_kde_plasma_virtual_desktop_management *m, uint32_t rows)
{
	emit (NULL, DUDES_DOCK_COMPAT_WORKSPACE_EVENT_ROWS, NULL, rows);
}

static const struct org_kde_plasma_virtual_desktop_management_listener manager_listener = {
	.desktop_created = manager_desktop_created,
	.desktop_removed = manager_desktop_removed,
	.done = manager_done,
	.rows = manager_rows,
};

static uint32_t manager_name = 0, manager_version = 0;

static void
registry_global (void *data, struct wl_registry *registry, uint32_t name, const char *interface, uint32_t version)
{
	if (strcmp (interface, org_kde_plasma_virtual_desktop_management_interface.name) == 0) {
		manager_name = name;
		manager_version = version;
	}
}

static void
registry_global_remove (void *data, struct wl_registry *registry, uint32_t name)
{
}

static const struct wl_registry_listener registry_listener = {
	registry_global,
	registry_global_remove,
};

gboolean
dudes_dock_compat_workspaces_start (DudesDockCompatWorkspaceFunc func, gpointer user_data)
{
	GdkDisplay *gdk_display = gdk_display_get_default ();
	if (gdk_display == NULL || !GDK_IS_WAYLAND_DISPLAY (gdk_display))
		return FALSE;
	struct wl_display *display = gdk_wayland_display_get_wl_display (gdk_display);
	
	workspace_func = func;
	workspace_func_data = user_data;
	
	if (manager != NULL)
		return TRUE;
	
	struct wl_registry *registry = wl_display_get_registry (display);
	wl_registry_add_listener (registry, &registry_listener, NULL);
	wl_display_roundtrip (display);
	if (manager_name > 0) {
		manager = wl_registry_bind (registry, manager_name, &org_kde_plasma_virtual_desktop_management_interface, MIN (manager_version, 2));
		org_kde_plasma_virtual_desktop_management_add_listener (manager, &manager_listener, NULL);
	}
	wl_registry_destroy (registry);
	
	if (manager == NULL)
		return FALSE;
	
	// The desktops, then their names and which one is active
	wl_display_roundtrip (display);
	wl_display_roundtrip (display);
	return TRUE;
}

void
dudes_dock_compat_workspace_activate (gpointer handle)
{
	if (manager == NULL || handle == NULL)
		return;
	
	org_kde_plasma_virtual_desktop_request_activate (handle);
	wl_display_flush (gdk_wayland_display_get_wl_display (gdk_display_get_default ()));
}

#else

gboolean
dudes_dock_compat_workspaces_start (DudesDockCompatWorkspaceFunc func, gpointer user_data)
{
	return FALSE;
}

void
dudes_dock_compat_workspace_activate (gpointer handle)
{
}

#endif
