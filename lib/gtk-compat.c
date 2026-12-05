/*
 *  Copyright (C) 2015 Rico Tzschichholz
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

#include <gtk/gtk.h>

/* Conditional compat-layer for Gtk+ 3.19.1+ */

G_GNUC_BEGIN_IGNORE_DEPRECATIONS
void
__attribute__((weak)) gtk_widget_class_set_css_name (GtkWidgetClass *widget_class, const char *name);
void
dudes_dock_compat_gtk_widget_class_set_css_name (GtkWidgetClass *widget_class, const char *name)
{
	if (gtk_widget_class_set_css_name) {
		gtk_widget_class_set_css_name (widget_class, name);
	}
}
G_GNUC_END_IGNORE_DEPRECATIONS

G_GNUC_BEGIN_IGNORE_DEPRECATIONS
void
__attribute__((weak)) gtk_widget_path_iter_set_object_name (GtkWidgetPath *path, gint pos, const char *name);
void
dudes_dock_compat_gtk_widget_path_iter_set_object_name (GtkWidgetPath *path, gint pos, const char *name)
{
	if (gtk_widget_path_iter_set_object_name) {
		gtk_widget_path_iter_set_object_name (path, pos, name);
	}
}
G_GNUC_END_IGNORE_DEPRECATIONS

/* Whether the Wayland compositor of this session offers the layer-shell protocol.
 * Asked before GTK opens a display, to choose between Wayland and XWayland. */
#ifdef HAVE_LAYER_SHELL
#include <string.h>
#include <wayland-client.h>

static void
layer_shell_probe_global (void *data, struct wl_registry *registry, uint32_t name, const char *interface, uint32_t version)
{
	if (strcmp (interface, "zwlr_layer_shell_v1") == 0)
		*((gboolean *) data) = TRUE;
}

static void
layer_shell_probe_global_remove (void *data, struct wl_registry *registry, uint32_t name)
{
}

static const struct wl_registry_listener layer_shell_probe_listener = {
	layer_shell_probe_global,
	layer_shell_probe_global_remove,
};

gboolean
dudes_dock_compat_wayland_has_layer_shell (void)
{
	gboolean found = FALSE;
	struct wl_display *display = wl_display_connect (NULL);
	if (display == NULL)
		return FALSE;
	
	struct wl_registry *registry = wl_display_get_registry (display);
	wl_registry_add_listener (registry, &layer_shell_probe_listener, &found);
	wl_display_roundtrip (display);
	wl_registry_destroy (registry);
	wl_display_disconnect (display);
	
	return found;
}
#else
gboolean
dudes_dock_compat_wayland_has_layer_shell (void)
{
	return FALSE;
}
#endif
