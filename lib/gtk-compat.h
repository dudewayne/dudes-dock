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

#ifndef __DUDES_DOCK_GTK_COMPAT_H__
#define __DUDES_DOCK_GTK_COMPAT_H__

#include <gtk/gtk.h>
#include "wayland-windows.h"
#include "wayland-workspaces.h"
#include "wayland-screencast.h"

G_BEGIN_DECLS

/* Conditional compat-layer for Gtk+ 3.19.1+ */
void dudes_dock_compat_gtk_widget_class_set_css_name (GtkWidgetClass *widget_class, const char *name);
void dudes_dock_compat_gtk_widget_path_iter_set_object_name (GtkWidgetPath *path, gint pos, const char *name);

gboolean dudes_dock_compat_wayland_has_layer_shell (void);

G_END_DECLS

#endif
