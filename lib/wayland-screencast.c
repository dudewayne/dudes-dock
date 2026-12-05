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

/* Pictures of windows natively on KDE Plasma: KWin streams a window over PipeWire when asked
 * with its screencast protocol. The frames are scaled down on PipeWire's thread and handed to
 * the main thread, the latest one only when several come in between. */

#include "wayland-screencast.h"

#if defined(HAVE_LAYER_SHELL) && defined(HAVE_PIPEWIRE)
#include <string.h>
#include <gdk/gdkwayland.h>
#include <pipewire/pipewire.h>
#include <spa/param/video/format-utils.h>
#include "zkde-screencast-unstable-v1-client-protocol.h"

typedef struct {
	gint ref_count;
	gint stopped;
	gint max_width;
	gint max_height;
	struct zkde_screencast_stream_unstable_v1 *wl_stream;
	/* Only touched with PipeWire's thread loop locked */
	struct pw_stream *stream;
	struct spa_hook stream_listener;
	struct spa_video_info_raw format;
	/* The latest frame not handed over yet */
	GMutex lock;
	cairo_surface_t *pending;
	gboolean delivery_scheduled;
	DudesDockCompatFrameFunc func;
	gpointer user_data;
	GDestroyNotify notify;
} Capture;

static struct zkde_screencast_unstable_v1 *screencast = NULL;
static gboolean looked_up = FALSE;
static struct pw_thread_loop *pw_loop = NULL;
static struct pw_context *pw_context = NULL;
static struct pw_core *pw_core = NULL;

static Capture *
capture_ref (Capture *capture)
{
	g_atomic_int_inc (&capture->ref_count);
	return capture;
}

static void
capture_unref (Capture *capture)
{
	if (!g_atomic_int_dec_and_test (&capture->ref_count))
		return;

	if (capture->pending != NULL)
		cairo_surface_destroy (capture->pending);
	g_mutex_clear (&capture->lock);
	if (capture->notify != NULL)
		capture->notify (capture->user_data);
	g_free (capture);
}

/* PipeWire's side, on its thread */

static gboolean
deliver (gpointer data)
{
	Capture *capture = data;

	g_mutex_lock (&capture->lock);
	cairo_surface_t *frame = capture->pending;
	capture->pending = NULL;
	capture->delivery_scheduled = FALSE;
	g_mutex_unlock (&capture->lock);

	if (frame != NULL) {
		g_debug ("Window preview: a picture of %ix%i", cairo_image_surface_get_width (frame), cairo_image_surface_get_height (frame));
		if (!g_atomic_int_get (&capture->stopped) && capture->func != NULL)
			capture->func (frame, capture->user_data);
		cairo_surface_destroy (frame);
	}

	capture_unref (capture);
	return G_SOURCE_REMOVE;
}

static void
stream_param_changed (void *data, uint32_t id, const struct spa_pod *param)
{
	Capture *capture = data;
	if (param == NULL || id != SPA_PARAM_Format)
		return;
	if (spa_format_video_raw_parse (param, &capture->format) < 0)
		return;

	// Memory the dock can read, not GPU buffers
	uint8_t buffer[256];
	struct spa_pod_builder builder = SPA_POD_BUILDER_INIT (buffer, sizeof (buffer));
	const struct spa_pod *params[1];
	params[0] = spa_pod_builder_add_object (&builder, SPA_TYPE_OBJECT_ParamBuffers, SPA_PARAM_Buffers,
		SPA_PARAM_BUFFERS_dataType, SPA_POD_CHOICE_FLAGS_Int ((1 << SPA_DATA_MemPtr) | (1 << SPA_DATA_MemFd)));
	pw_stream_update_params (capture->stream, params, 1);
}

static cairo_surface_t *
scale_frame (Capture *capture, struct spa_data *data)
{
	gint width = capture->format.size.width, height = capture->format.size.height;
	gint stride = data->chunk->stride;
	if (data->data == NULL || width <= 0 || height <= 0 || stride < width * 4
		|| data->chunk->offset + (gsize) stride * height > data->maxsize)
		return NULL;

	cairo_format_t format;
	switch (capture->format.format) {
	case SPA_VIDEO_FORMAT_BGRA:
		format = CAIRO_FORMAT_ARGB32;
		break;
	case SPA_VIDEO_FORMAT_BGRx:
		format = CAIRO_FORMAT_RGB24;
		break;
	default:
		return NULL;
	}

	cairo_surface_t *source = cairo_image_surface_create_for_data ((guchar *) data->data + data->chunk->offset,
		format, width, height, stride);
	double scale = MIN (1.0, MIN ((double) capture->max_width / width, (double) capture->max_height / height));
	gint scaled_width = MAX (1, (gint) (width * scale)), scaled_height = MAX (1, (gint) (height * scale));
	cairo_surface_t *frame = cairo_image_surface_create (CAIRO_FORMAT_ARGB32, scaled_width, scaled_height);

	cairo_t *cr = cairo_create (frame);
	cairo_scale (cr, scale, scale);
	cairo_set_source_surface (cr, source, 0, 0);
	cairo_pattern_set_filter (cairo_get_source (cr), CAIRO_FILTER_GOOD);
	cairo_paint (cr);
	cairo_destroy (cr);
	cairo_surface_destroy (source);
	cairo_surface_flush (frame);
	return frame;
}

static void
stream_process (void *data)
{
	Capture *capture = data;
	struct pw_buffer *buffer = pw_stream_dequeue_buffer (capture->stream);
	if (buffer == NULL)
		return;

	cairo_surface_t *frame = NULL;
	struct spa_buffer *spa_buffer = buffer->buffer;
	if (spa_buffer->n_datas > 0 && spa_buffer->datas[0].chunk->size > 0
		&& (spa_buffer->datas[0].chunk->flags & SPA_CHUNK_FLAG_CORRUPTED) == 0)
		frame = scale_frame (capture, &spa_buffer->datas[0]);
	pw_stream_queue_buffer (capture->stream, buffer);
	if (frame == NULL)
		return;

	g_mutex_lock (&capture->lock);
	if (capture->pending != NULL)
		cairo_surface_destroy (capture->pending);
	capture->pending = frame;
	if (!capture->delivery_scheduled) {
		capture->delivery_scheduled = TRUE;
		g_idle_add (deliver, capture_ref (capture));
	}
	g_mutex_unlock (&capture->lock);
}

static const struct pw_stream_events stream_events = {
	PW_VERSION_STREAM_EVENTS,
	.param_changed = stream_param_changed,
	.process = stream_process,
};

static gboolean
ensure_pipewire (void)
{
	if (pw_core != NULL)
		return TRUE;
	if (pw_loop != NULL)
		return FALSE;

	pw_init (NULL, NULL);
	pw_loop = pw_thread_loop_new ("dudes-dock-previews", NULL);
	pw_context = pw_context_new (pw_thread_loop_get_loop (pw_loop), NULL, 0);
	if (pw_context == NULL || pw_thread_loop_start (pw_loop) < 0) {
		g_warning ("Can't start PipeWire for the window previews");
		return FALSE;
	}

	pw_thread_loop_lock (pw_loop);
	pw_core = pw_context_connect (pw_context, NULL, 0);
	pw_thread_loop_unlock (pw_loop);
	if (pw_core == NULL)
		g_warning ("Can't connect to PipeWire for the window previews");

	return (pw_core != NULL);
}

static void
connect_stream (Capture *capture, uint32_t node)
{
	if (!ensure_pipewire ())
		return;

	pw_thread_loop_lock (pw_loop);
	capture->stream = pw_stream_new (pw_core, "Dudes Dock window preview", pw_properties_new (
		PW_KEY_MEDIA_TYPE, "Video", PW_KEY_MEDIA_CATEGORY, "Capture", PW_KEY_MEDIA_ROLE, "Screen", NULL));
	pw_stream_add_listener (capture->stream, &capture->stream_listener, &stream_events, capture);

	// A few frames a second are enough for a preview
	uint8_t buffer[1024];
	struct spa_pod_builder builder = SPA_POD_BUILDER_INIT (buffer, sizeof (buffer));
	const struct spa_pod *params[1];
	params[0] = spa_pod_builder_add_object (&builder, SPA_TYPE_OBJECT_Format, SPA_PARAM_EnumFormat,
		SPA_FORMAT_mediaType, SPA_POD_Id (SPA_MEDIA_TYPE_video),
		SPA_FORMAT_mediaSubtype, SPA_POD_Id (SPA_MEDIA_SUBTYPE_raw),
		SPA_FORMAT_VIDEO_format, SPA_POD_CHOICE_ENUM_Id (3, SPA_VIDEO_FORMAT_BGRA, SPA_VIDEO_FORMAT_BGRA, SPA_VIDEO_FORMAT_BGRx),
		SPA_FORMAT_VIDEO_size, SPA_POD_CHOICE_RANGE_Rectangle (&SPA_RECTANGLE (320, 240), &SPA_RECTANGLE (1, 1), &SPA_RECTANGLE (16384, 16384)),
		SPA_FORMAT_VIDEO_framerate, SPA_POD_CHOICE_RANGE_Fraction (&SPA_FRACTION (5, 1), &SPA_FRACTION (0, 1), &SPA_FRACTION (1000, 1)),
		SPA_FORMAT_VIDEO_maxFramerate, SPA_POD_CHOICE_RANGE_Fraction (&SPA_FRACTION (5, 1), &SPA_FRACTION (1, 1), &SPA_FRACTION (5, 1)));
	if (pw_stream_connect (capture->stream, PW_DIRECTION_INPUT, node,
		PW_STREAM_FLAG_AUTOCONNECT | PW_STREAM_FLAG_MAP_BUFFERS, params, 1) < 0)
		g_warning ("Can't connect to the window's PipeWire stream");
	pw_thread_loop_unlock (pw_loop);
}

/* KWin's side, on the main thread */

static void
wl_stream_closed (void *data, struct zkde_screencast_stream_unstable_v1 *stream)
{
}

static void
wl_stream_created (void *data, struct zkde_screencast_stream_unstable_v1 *stream, uint32_t node)
{
	Capture *capture = data;
	if (!g_atomic_int_get (&capture->stopped) && capture->stream == NULL)
		connect_stream (capture, node);
}

static void
wl_stream_failed (void *data, struct zkde_screencast_stream_unstable_v1 *stream, const char *error)
{
	g_debug ("KWin can't stream the window: %s", error);
}

static const struct zkde_screencast_stream_unstable_v1_listener wl_stream_listener = {
	.closed = wl_stream_closed,
	.created = wl_stream_created,
	.failed = wl_stream_failed,
};

static uint32_t screencast_name = 0;

static void
registry_global (void *data, struct wl_registry *registry, uint32_t name, const char *interface, uint32_t version)
{
	if (strcmp (interface, zkde_screencast_unstable_v1_interface.name) == 0)
		screencast_name = name;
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

gboolean
dudes_dock_compat_screencast_available (void)
{
	if (looked_up)
		return (screencast != NULL);
	looked_up = TRUE;

	struct wl_display *display = get_wl_display ();
	if (display == NULL)
		return FALSE;

	struct wl_registry *registry = wl_display_get_registry (display);
	wl_registry_add_listener (registry, &registry_listener, NULL);
	wl_display_roundtrip (display);
	if (screencast_name > 0)
		screencast = wl_registry_bind (registry, screencast_name, &zkde_screencast_unstable_v1_interface, 1);
	wl_registry_destroy (registry);

	return (screencast != NULL);
}

gpointer
dudes_dock_compat_screencast_window (const gchar *uuid, gint max_width, gint max_height,
	DudesDockCompatFrameFunc func, gpointer user_data, GDestroyNotify notify)
{
	if (uuid == NULL || *uuid == '\0' || !dudes_dock_compat_screencast_available ()) {
		if (notify != NULL)
			notify (user_data);
		return NULL;
	}

	Capture *capture = g_new0 (Capture, 1);
	capture->ref_count = 1;
	capture->max_width = MAX (1, max_width);
	capture->max_height = MAX (1, max_height);
	capture->func = func;
	capture->user_data = user_data;
	capture->notify = notify;
	g_mutex_init (&capture->lock);

	capture->wl_stream = zkde_screencast_unstable_v1_stream_window (screencast, uuid,
		ZKDE_SCREENCAST_UNSTABLE_V1_POINTER_HIDDEN);
	zkde_screencast_stream_unstable_v1_add_listener (capture->wl_stream, &wl_stream_listener, capture);
	wl_display_flush (get_wl_display ());

	return capture;
}

void
dudes_dock_compat_screencast_stop (gpointer data)
{
	Capture *capture = data;
	if (capture == NULL)
		return;

	g_atomic_int_set (&capture->stopped, 1);
	if (capture->wl_stream != NULL) {
		zkde_screencast_stream_unstable_v1_close (capture->wl_stream);
		capture->wl_stream = NULL;
		wl_display_flush (get_wl_display ());
	}
	if (capture->stream != NULL) {
		pw_thread_loop_lock (pw_loop);
		pw_stream_destroy (capture->stream);
		capture->stream = NULL;
		pw_thread_loop_unlock (pw_loop);
	}

	capture_unref (capture);
}

#else

gboolean
dudes_dock_compat_screencast_available (void)
{
	return FALSE;
}

gpointer
dudes_dock_compat_screencast_window (const gchar *uuid, gint max_width, gint max_height,
	DudesDockCompatFrameFunc func, gpointer user_data, GDestroyNotify notify)
{
	if (notify != NULL)
		notify (user_data);
	return NULL;
}

void
dudes_dock_compat_screencast_stop (gpointer capture)
{
}

#endif
