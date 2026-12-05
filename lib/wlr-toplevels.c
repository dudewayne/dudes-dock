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

/* The windows of a Wayland session, from the wlr-foreign-toplevel-management protocol,
 * which wlroots-based compositors offer. Each window is passed on as its protocol handle. */

#include "wlr-toplevels.h"

#ifdef HAVE_LAYER_SHELL
#include <string.h>
#include <gdk/gdkwayland.h>
#include "wlr-foreign-toplevel-management-unstable-v1-client-protocol.h"

static struct zwlr_foreign_toplevel_manager_v1 *toplevel_manager = NULL;
static DudesDockCompatToplevelFunc toplevel_func = NULL;
static gpointer toplevel_func_data = NULL;

static void
emit (struct zwlr_foreign_toplevel_handle_v1 *handle, DudesDockCompatToplevelEvent event, const char *text, guint state, gpointer parent)
{
	if (toplevel_func != NULL)
		toplevel_func (handle, event, text, state, parent, toplevel_func_data);
}

static void
handle_title (void *data, struct zwlr_foreign_toplevel_handle_v1 *handle, const char *title)
{
	emit (handle, DUDES_DOCK_COMPAT_TOPLEVEL_EVENT_TITLE, title, 0, NULL);
}

static void
handle_app_id (void *data, struct zwlr_foreign_toplevel_handle_v1 *handle, const char *app_id)
{
	emit (handle, DUDES_DOCK_COMPAT_TOPLEVEL_EVENT_APP_ID, app_id, 0, NULL);
}

static void
handle_output_enter (void *data, struct zwlr_foreign_toplevel_handle_v1 *handle, struct wl_output *output)
{
}

static void
handle_output_leave (void *data, struct zwlr_foreign_toplevel_handle_v1 *handle, struct wl_output *output)
{
}

static void
handle_state (void *data, struct zwlr_foreign_toplevel_handle_v1 *handle, struct wl_array *states)
{
	guint state = 0;
	uint32_t *entry;

	wl_array_for_each (entry, states) {
		switch (*entry) {
		case ZWLR_FOREIGN_TOPLEVEL_HANDLE_V1_STATE_MAXIMIZED:
			state |= DUDES_DOCK_COMPAT_TOPLEVEL_STATE_MAXIMIZED;
			break;
		case ZWLR_FOREIGN_TOPLEVEL_HANDLE_V1_STATE_MINIMIZED:
			state |= DUDES_DOCK_COMPAT_TOPLEVEL_STATE_MINIMIZED;
			break;
		case ZWLR_FOREIGN_TOPLEVEL_HANDLE_V1_STATE_ACTIVATED:
			state |= DUDES_DOCK_COMPAT_TOPLEVEL_STATE_ACTIVATED;
			break;
		case ZWLR_FOREIGN_TOPLEVEL_HANDLE_V1_STATE_FULLSCREEN:
			state |= DUDES_DOCK_COMPAT_TOPLEVEL_STATE_FULLSCREEN;
			break;
		}
	}

	emit (handle, DUDES_DOCK_COMPAT_TOPLEVEL_EVENT_STATE, NULL, state, NULL);
}

static void
handle_done (void *data, struct zwlr_foreign_toplevel_handle_v1 *handle)
{
	emit (handle, DUDES_DOCK_COMPAT_TOPLEVEL_EVENT_DONE, NULL, 0, NULL);
}

static void
handle_closed (void *data, struct zwlr_foreign_toplevel_handle_v1 *handle)
{
	emit (handle, DUDES_DOCK_COMPAT_TOPLEVEL_EVENT_CLOSED, NULL, 0, NULL);
	zwlr_foreign_toplevel_handle_v1_destroy (handle);
}

static void
handle_parent (void *data, struct zwlr_foreign_toplevel_handle_v1 *handle, struct zwlr_foreign_toplevel_handle_v1 *parent)
{
	emit (handle, DUDES_DOCK_COMPAT_TOPLEVEL_EVENT_PARENT, NULL, 0, parent);
}

static const struct zwlr_foreign_toplevel_handle_v1_listener handle_listener = {
	handle_title,
	handle_app_id,
	handle_output_enter,
	handle_output_leave,
	handle_state,
	handle_done,
	handle_closed,
	handle_parent,
};

static void
manager_toplevel (void *data, struct zwlr_foreign_toplevel_manager_v1 *manager, struct zwlr_foreign_toplevel_handle_v1 *handle)
{
	zwlr_foreign_toplevel_handle_v1_add_listener (handle, &handle_listener, NULL);
	emit (handle, DUDES_DOCK_COMPAT_TOPLEVEL_EVENT_NEW, NULL, 0, NULL);
}

static void
manager_finished (void *data, struct zwlr_foreign_toplevel_manager_v1 *manager)
{
	zwlr_foreign_toplevel_manager_v1_destroy (manager);
	if (toplevel_manager == manager)
		toplevel_manager = NULL;
}

static const struct zwlr_foreign_toplevel_manager_v1_listener manager_listener = {
	manager_toplevel,
	manager_finished,
};

static void
registry_global (void *data, struct wl_registry *registry, uint32_t name, const char *interface, uint32_t version)
{
	if (toplevel_manager != NULL || strcmp (interface, zwlr_foreign_toplevel_manager_v1_interface.name) != 0)
		return;

	toplevel_manager = wl_registry_bind (registry, name, &zwlr_foreign_toplevel_manager_v1_interface, MIN (version, 3));
	zwlr_foreign_toplevel_manager_v1_add_listener (toplevel_manager, &manager_listener, NULL);
}

static void
registry_global_remove (void *data, struct wl_registry *registry, uint32_t name)
{
}

static const struct wl_registry_listener registry_listener = {
	registry_global,
	registry_global_remove,
};

static struct wl_display *
get_wl_display (void)
{
	GdkDisplay *display = gdk_display_get_default ();
	if (display == NULL || !GDK_IS_WAYLAND_DISPLAY (display))
		return NULL;

	return gdk_wayland_display_get_wl_display (display);
}

static void
flush (void)
{
	struct wl_display *display = get_wl_display ();
	if (display != NULL)
		wl_display_flush (display);
}

gboolean
dudes_dock_compat_toplevels_start (DudesDockCompatToplevelFunc func, gpointer user_data)
{
	struct wl_display *display = get_wl_display ();
	if (display == NULL)
		return FALSE;

	toplevel_func = func;
	toplevel_func_data = user_data;

	if (toplevel_manager != NULL)
		return TRUE;

	struct wl_registry *registry = wl_display_get_registry (display);
	wl_registry_add_listener (registry, &registry_listener, NULL);
	wl_display_roundtrip (display);
	wl_registry_destroy (registry);

	return (toplevel_manager != NULL);
}

void
dudes_dock_compat_toplevel_activate (gpointer handle)
{
	GdkDisplay *display = gdk_display_get_default ();
	if (display == NULL || !GDK_IS_WAYLAND_DISPLAY (display))
		return;

	GdkSeat *seat = gdk_display_get_default_seat (display);
	if (seat == NULL)
		return;

	zwlr_foreign_toplevel_handle_v1_activate (handle, gdk_wayland_seat_get_wl_seat (seat));
	flush ();
}

void
dudes_dock_compat_toplevel_set_minimized (gpointer handle, gboolean minimized)
{
	if (minimized)
		zwlr_foreign_toplevel_handle_v1_set_minimized (handle);
	else
		zwlr_foreign_toplevel_handle_v1_unset_minimized (handle);
	flush ();
}

void
dudes_dock_compat_toplevel_close (gpointer handle)
{
	zwlr_foreign_toplevel_handle_v1_close (handle);
	flush ();
}

void
dudes_dock_compat_toplevel_set_rectangle (gpointer handle, GdkWindow *window, gint x, gint y, gint width, gint height)
{
	if (window == NULL || !GDK_IS_WAYLAND_WINDOW (window) || width <= 0 || height <= 0)
		return;

	struct wl_surface *surface = gdk_wayland_window_get_wl_surface (window);
	if (surface == NULL)
		return;

	zwlr_foreign_toplevel_handle_v1_set_rectangle (handle, surface, x, y, width, height);
	flush ();
}

#else

gboolean
dudes_dock_compat_toplevels_start (DudesDockCompatToplevelFunc func, gpointer user_data)
{
	return FALSE;
}

void
dudes_dock_compat_toplevel_activate (gpointer handle)
{
}

void
dudes_dock_compat_toplevel_set_minimized (gpointer handle, gboolean minimized)
{
}

void
dudes_dock_compat_toplevel_close (gpointer handle)
{
}

void
dudes_dock_compat_toplevel_set_rectangle (gpointer handle, GdkWindow *window, gint x, gint y, gint width, gint height)
{
}

#endif
