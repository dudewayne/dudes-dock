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

/* The windows of a Wayland session, from the wlr-foreign-toplevel-management protocol of
 * wlroots-based compositors or the plasma-window-management protocol of KWin. Each window
 * is passed on as its protocol object, with the same events for both protocols. */

#include "wayland-windows.h"

#ifdef HAVE_LAYER_SHELL
#include <string.h>
#include <gdk/gdkwayland.h>
#include "wlr-foreign-toplevel-management-unstable-v1-client-protocol.h"
#include "plasma-window-management-client-protocol.h"

static DudesDockCompatToplevelsProtocol protocol = DUDES_DOCK_COMPAT_TOPLEVELS_NONE;
static DudesDockCompatToplevelFunc toplevel_func = NULL;
static gpointer toplevel_func_data = NULL;

static void
emit (gpointer handle, DudesDockCompatToplevelEvent event, const char *text, guint state, gpointer parent, const GdkRectangle *rect)
{
	if (toplevel_func != NULL)
		toplevel_func (handle, event, text, state, parent, rect, toplevel_func_data);
}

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

/* wlr-foreign-toplevel-management */

static struct zwlr_foreign_toplevel_manager_v1 *wlr_manager = NULL;

static void
wlr_title (void *data, struct zwlr_foreign_toplevel_handle_v1 *handle, const char *title)
{
	emit (handle, DUDES_DOCK_COMPAT_TOPLEVEL_EVENT_TITLE, title, 0, NULL, NULL);
}

static void
wlr_app_id (void *data, struct zwlr_foreign_toplevel_handle_v1 *handle, const char *app_id)
{
	emit (handle, DUDES_DOCK_COMPAT_TOPLEVEL_EVENT_APP_ID, app_id, 0, NULL, NULL);
}

static void
wlr_output_enter (void *data, struct zwlr_foreign_toplevel_handle_v1 *handle, struct wl_output *output)
{
}

static void
wlr_output_leave (void *data, struct zwlr_foreign_toplevel_handle_v1 *handle, struct wl_output *output)
{
}

static void
wlr_state (void *data, struct zwlr_foreign_toplevel_handle_v1 *handle, struct wl_array *states)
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

	emit (handle, DUDES_DOCK_COMPAT_TOPLEVEL_EVENT_STATE, NULL, state, NULL, NULL);
}

static void
wlr_done (void *data, struct zwlr_foreign_toplevel_handle_v1 *handle)
{
	emit (handle, DUDES_DOCK_COMPAT_TOPLEVEL_EVENT_DONE, NULL, 0, NULL, NULL);
}

static void
wlr_closed (void *data, struct zwlr_foreign_toplevel_handle_v1 *handle)
{
	emit (handle, DUDES_DOCK_COMPAT_TOPLEVEL_EVENT_CLOSED, NULL, 0, NULL, NULL);
	zwlr_foreign_toplevel_handle_v1_destroy (handle);
}

static void
wlr_parent (void *data, struct zwlr_foreign_toplevel_handle_v1 *handle, struct zwlr_foreign_toplevel_handle_v1 *parent)
{
	emit (handle, DUDES_DOCK_COMPAT_TOPLEVEL_EVENT_PARENT, NULL, 0, parent, NULL);
}

static const struct zwlr_foreign_toplevel_handle_v1_listener wlr_handle_listener = {
	.title = wlr_title,
	.app_id = wlr_app_id,
	.output_enter = wlr_output_enter,
	.output_leave = wlr_output_leave,
	.state = wlr_state,
	.done = wlr_done,
	.closed = wlr_closed,
	.parent = wlr_parent,
};

static void
wlr_manager_toplevel (void *data, struct zwlr_foreign_toplevel_manager_v1 *manager, struct zwlr_foreign_toplevel_handle_v1 *handle)
{
	zwlr_foreign_toplevel_handle_v1_add_listener (handle, &wlr_handle_listener, NULL);
	emit (handle, DUDES_DOCK_COMPAT_TOPLEVEL_EVENT_NEW, NULL, 0, NULL, NULL);
}

static void
wlr_manager_finished (void *data, struct zwlr_foreign_toplevel_manager_v1 *manager)
{
	zwlr_foreign_toplevel_manager_v1_destroy (manager);
	if (wlr_manager == manager)
		wlr_manager = NULL;
}

static const struct zwlr_foreign_toplevel_manager_v1_listener wlr_manager_listener = {
	.toplevel = wlr_manager_toplevel,
	.finished = wlr_manager_finished,
};

/* plasma-window-management
 *
 * Unlike wlr-foreign-toplevel it has no done event after each change, so one is emitted after
 * each change once the initial state is known. */

static struct org_kde_plasma_window_management *plasma_manager = NULL;

typedef struct {
	gboolean initialized;
} PlasmaWindowData;

static void
plasma_changed (struct org_kde_plasma_window *window)
{
	PlasmaWindowData *window_data = wl_proxy_get_user_data ((struct wl_proxy *) window);
	if (window_data != NULL && window_data->initialized)
		emit (window, DUDES_DOCK_COMPAT_TOPLEVEL_EVENT_DONE, NULL, 0, NULL, NULL);
}

static void
plasma_title_changed (void *data, struct org_kde_plasma_window *window, const char *title)
{
	emit (window, DUDES_DOCK_COMPAT_TOPLEVEL_EVENT_TITLE, title, 0, NULL, NULL);
	plasma_changed (window);
}

static void
plasma_app_id_changed (void *data, struct org_kde_plasma_window *window, const char *app_id)
{
	emit (window, DUDES_DOCK_COMPAT_TOPLEVEL_EVENT_APP_ID, app_id, 0, NULL, NULL);
	plasma_changed (window);
}

static void
plasma_state_changed (void *data, struct org_kde_plasma_window *window, uint32_t flags)
{
	guint state = 0;

	if (flags & ORG_KDE_PLASMA_WINDOW_MANAGEMENT_STATE_ACTIVE)
		state |= DUDES_DOCK_COMPAT_TOPLEVEL_STATE_ACTIVATED;
	if (flags & ORG_KDE_PLASMA_WINDOW_MANAGEMENT_STATE_MINIMIZED)
		state |= DUDES_DOCK_COMPAT_TOPLEVEL_STATE_MINIMIZED;
	if (flags & ORG_KDE_PLASMA_WINDOW_MANAGEMENT_STATE_MAXIMIZED)
		state |= DUDES_DOCK_COMPAT_TOPLEVEL_STATE_MAXIMIZED;
	if (flags & ORG_KDE_PLASMA_WINDOW_MANAGEMENT_STATE_FULLSCREEN)
		state |= DUDES_DOCK_COMPAT_TOPLEVEL_STATE_FULLSCREEN;
	if (flags & ORG_KDE_PLASMA_WINDOW_MANAGEMENT_STATE_DEMANDS_ATTENTION)
		state |= DUDES_DOCK_COMPAT_TOPLEVEL_STATE_URGENT;
	if (flags & ORG_KDE_PLASMA_WINDOW_MANAGEMENT_STATE_ON_ALL_DESKTOPS)
		state |= DUDES_DOCK_COMPAT_TOPLEVEL_STATE_ON_ALL_DESKTOPS;
	if (flags & ORG_KDE_PLASMA_WINDOW_MANAGEMENT_STATE_SKIPTASKBAR)
		state |= DUDES_DOCK_COMPAT_TOPLEVEL_STATE_SKIP;

	emit (window, DUDES_DOCK_COMPAT_TOPLEVEL_EVENT_STATE, NULL, state, NULL, NULL);
	plasma_changed (window);
}

static void
plasma_virtual_desktop_changed (void *data, struct org_kde_plasma_window *window, int32_t number)
{
}

static void
plasma_themed_icon_name_changed (void *data, struct org_kde_plasma_window *window, const char *name)
{
	emit (window, DUDES_DOCK_COMPAT_TOPLEVEL_EVENT_ICON, name, 0, NULL, NULL);
	plasma_changed (window);
}

static void
plasma_unmapped (void *data, struct org_kde_plasma_window *window)
{
	emit (window, DUDES_DOCK_COMPAT_TOPLEVEL_EVENT_CLOSED, NULL, 0, NULL, NULL);

	g_free (wl_proxy_get_user_data ((struct wl_proxy *) window));
	if (wl_proxy_get_version ((struct wl_proxy *) window) >= ORG_KDE_PLASMA_WINDOW_DESTROY_SINCE_VERSION)
		org_kde_plasma_window_destroy (window);
	else
		wl_proxy_destroy ((struct wl_proxy *) window);
}

static void
plasma_initial_state (void *data, struct org_kde_plasma_window *window)
{
	PlasmaWindowData *window_data = wl_proxy_get_user_data ((struct wl_proxy *) window);
	if (window_data != NULL)
		window_data->initialized = TRUE;
	emit (window, DUDES_DOCK_COMPAT_TOPLEVEL_EVENT_DONE, NULL, 0, NULL, NULL);
}

static void
plasma_parent_window (void *data, struct org_kde_plasma_window *window, struct org_kde_plasma_window *parent)
{
	emit (window, DUDES_DOCK_COMPAT_TOPLEVEL_EVENT_PARENT, NULL, 0, parent, NULL);
	plasma_changed (window);
}

static void
plasma_geometry (void *data, struct org_kde_plasma_window *window, int32_t x, int32_t y, uint32_t width, uint32_t height)
{
	GdkRectangle rect = { x, y, (gint) width, (gint) height };
	emit (window, DUDES_DOCK_COMPAT_TOPLEVEL_EVENT_GEOMETRY, NULL, 0, NULL, &rect);
	plasma_changed (window);
}

static void
plasma_icon_changed (void *data, struct org_kde_plasma_window *window)
{
}

static void
plasma_pid_changed (void *data, struct org_kde_plasma_window *window, uint32_t pid)
{
}

static void
plasma_virtual_desktop_entered (void *data, struct org_kde_plasma_window *window, const char *id)
{
	emit (window, DUDES_DOCK_COMPAT_TOPLEVEL_EVENT_DESKTOP_ENTERED, id, 0, NULL, NULL);
	plasma_changed (window);
}

static void
plasma_virtual_desktop_left (void *data, struct org_kde_plasma_window *window, const char *id)
{
	emit (window, DUDES_DOCK_COMPAT_TOPLEVEL_EVENT_DESKTOP_LEFT, id, 0, NULL, NULL);
	plasma_changed (window);
}

static void
plasma_application_menu (void *data, struct org_kde_plasma_window *window, const char *service_name, const char *object_path)
{
}

static const struct org_kde_plasma_window_listener plasma_window_listener = {
	.title_changed = plasma_title_changed,
	.app_id_changed = plasma_app_id_changed,
	.state_changed = plasma_state_changed,
	.virtual_desktop_changed = plasma_virtual_desktop_changed,
	.themed_icon_name_changed = plasma_themed_icon_name_changed,
	.unmapped = plasma_unmapped,
	.initial_state = plasma_initial_state,
	.parent_window = plasma_parent_window,
	.geometry = plasma_geometry,
	.icon_changed = plasma_icon_changed,
	.pid_changed = plasma_pid_changed,
	.virtual_desktop_entered = plasma_virtual_desktop_entered,
	.virtual_desktop_left = plasma_virtual_desktop_left,
	.application_menu = plasma_application_menu,
};

static void
plasma_show_desktop_changed (void *data, struct org_kde_plasma_window_management *manager, uint32_t state)
{
	emit (NULL, DUDES_DOCK_COMPAT_TOPLEVEL_EVENT_SHOWING_DESKTOP, NULL,
		state == ORG_KDE_PLASMA_WINDOW_MANAGEMENT_SHOW_DESKTOP_ENABLED ? 1 : 0, NULL, NULL);
}

static uint32_t plasma_bound_version = 0;

// Before version 13, which tells the uuid that KWin streams windows by
static void
plasma_window (void *data, struct org_kde_plasma_window_management *manager, uint32_t id)
{
	if (plasma_bound_version >= 13)
		return;

	struct org_kde_plasma_window *window = org_kde_plasma_window_management_get_window (manager, id);
	org_kde_plasma_window_add_listener (window, &plasma_window_listener, g_new0 (PlasmaWindowData, 1));
	emit (window, DUDES_DOCK_COMPAT_TOPLEVEL_EVENT_NEW, NULL, 0, NULL, NULL);
}

static void
plasma_stacking_order_changed (void *data, struct org_kde_plasma_window_management *manager, struct wl_array *ids)
{
}

static void
plasma_stacking_order_uuid_changed (void *data, struct org_kde_plasma_window_management *manager, const char *uuids)
{
}

static void
plasma_window_with_uuid (void *data, struct org_kde_plasma_window_management *manager, uint32_t id, const char *uuid)
{
	struct org_kde_plasma_window *window = org_kde_plasma_window_management_get_window_by_uuid (manager, uuid);
	org_kde_plasma_window_add_listener (window, &plasma_window_listener, g_new0 (PlasmaWindowData, 1));
	emit (window, DUDES_DOCK_COMPAT_TOPLEVEL_EVENT_NEW, NULL, 0, NULL, NULL);
	emit (window, DUDES_DOCK_COMPAT_TOPLEVEL_EVENT_UUID, uuid, 0, NULL, NULL);
}

static const struct org_kde_plasma_window_management_listener plasma_manager_listener = {
	.show_desktop_changed = plasma_show_desktop_changed,
	.window = plasma_window,
	.stacking_order_changed = plasma_stacking_order_changed,
	.stacking_order_uuid_changed = plasma_stacking_order_uuid_changed,
	.window_with_uuid = plasma_window_with_uuid,
};

/* Starting */

static uint32_t wlr_name = 0, wlr_version = 0;
static uint32_t plasma_name = 0, plasma_version = 0;

static void
registry_global (void *data, struct wl_registry *registry, uint32_t name, const char *interface, uint32_t version)
{
	if (strcmp (interface, zwlr_foreign_toplevel_manager_v1_interface.name) == 0) {
		wlr_name = name;
		wlr_version = version;
	} else if (strcmp (interface, org_kde_plasma_window_management_interface.name) == 0) {
		plasma_name = name;
		plasma_version = version;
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

DudesDockCompatToplevelsProtocol
dudes_dock_compat_toplevels_start (DudesDockCompatToplevelFunc func, gpointer user_data)
{
	struct wl_display *display = get_wl_display ();
	if (display == NULL)
		return DUDES_DOCK_COMPAT_TOPLEVELS_NONE;
	
	toplevel_func = func;
	toplevel_func_data = user_data;
	
	if (protocol != DUDES_DOCK_COMPAT_TOPLEVELS_NONE)
		return protocol;
	
	struct wl_registry *registry = wl_display_get_registry (display);
	wl_registry_add_listener (registry, &registry_listener, NULL);
	wl_display_roundtrip (display);
	
	// Only one of them, KWin's tells more
	if (plasma_name > 0) {
		// Version 13 announces windows with their uuid, for streaming them
		plasma_bound_version = MIN (plasma_version, 13);
		plasma_manager = wl_registry_bind (registry, plasma_name, &org_kde_plasma_window_management_interface, plasma_bound_version);
		org_kde_plasma_window_management_add_listener (plasma_manager, &plasma_manager_listener, NULL);
		protocol = DUDES_DOCK_COMPAT_TOPLEVELS_PLASMA;
	} else if (wlr_name > 0) {
		wlr_manager = wl_registry_bind (registry, wlr_name, &zwlr_foreign_toplevel_manager_v1_interface, MIN (wlr_version, 3));
		zwlr_foreign_toplevel_manager_v1_add_listener (wlr_manager, &wlr_manager_listener, NULL);
		protocol = DUDES_DOCK_COMPAT_TOPLEVELS_WLR;
	}
	wl_registry_destroy (registry);
	
	// The windows that are open already, and for plasma their states
	if (protocol != DUDES_DOCK_COMPAT_TOPLEVELS_NONE) {
		wl_display_roundtrip (display);
		wl_display_roundtrip (display);
	}
	
	return protocol;
}

void
dudes_dock_compat_toplevel_activate (gpointer handle)
{
	if (protocol == DUDES_DOCK_COMPAT_TOPLEVELS_PLASMA) {
		org_kde_plasma_window_set_state (handle, ORG_KDE_PLASMA_WINDOW_MANAGEMENT_STATE_ACTIVE,
			ORG_KDE_PLASMA_WINDOW_MANAGEMENT_STATE_ACTIVE);
		flush ();
		return;
	}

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
	if (protocol == DUDES_DOCK_COMPAT_TOPLEVELS_PLASMA)
		org_kde_plasma_window_set_state (handle, ORG_KDE_PLASMA_WINDOW_MANAGEMENT_STATE_MINIMIZED,
			minimized ? ORG_KDE_PLASMA_WINDOW_MANAGEMENT_STATE_MINIMIZED : 0);
	else if (minimized)
		zwlr_foreign_toplevel_handle_v1_set_minimized (handle);
	else
		zwlr_foreign_toplevel_handle_v1_unset_minimized (handle);
	flush ();
}

void
dudes_dock_compat_toplevel_close (gpointer handle)
{
	if (protocol == DUDES_DOCK_COMPAT_TOPLEVELS_PLASMA)
		org_kde_plasma_window_close (handle);
	else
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

	if (protocol == DUDES_DOCK_COMPAT_TOPLEVELS_PLASMA)
		org_kde_plasma_window_set_minimized_geometry (handle, surface, MAX (x, 0), MAX (y, 0), width, height);
	else
		zwlr_foreign_toplevel_handle_v1_set_rectangle (handle, surface, x, y, width, height);
	flush ();
}

gboolean
dudes_dock_compat_toplevels_show_desktop (gboolean show)
{
	if (protocol != DUDES_DOCK_COMPAT_TOPLEVELS_PLASMA || plasma_manager == NULL)
		return FALSE;

	org_kde_plasma_window_management_show_desktop (plasma_manager, show
		? ORG_KDE_PLASMA_WINDOW_MANAGEMENT_SHOW_DESKTOP_ENABLED : ORG_KDE_PLASMA_WINDOW_MANAGEMENT_SHOW_DESKTOP_DISABLED);
	flush ();
	return TRUE;
}

#else

DudesDockCompatToplevelsProtocol
dudes_dock_compat_toplevels_start (DudesDockCompatToplevelFunc func, gpointer user_data)
{
	return DUDES_DOCK_COMPAT_TOPLEVELS_NONE;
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

gboolean
dudes_dock_compat_toplevels_show_desktop (gboolean show)
{
	return FALSE;
}

#endif
