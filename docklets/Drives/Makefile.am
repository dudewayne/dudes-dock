include $(top_srcdir)/Makefile.common

VAPIDIR = $(top_srcdir)/vapi

libdocklet_drives_la_LTLIBRARIES = libdocklet-drives.la

libdocklet_drives_ladir = $(pkglibdir)/docklets

libdocklet_drives_la_VALASOURCES = \
	DrivesDockItem.vala \
	DrivesDocklet.vala \
	$(NULL)

nodist_libdocklet_drives_la_SOURCES = \
	$(libdocklet_drives_la_VALASOURCES:.vala=.c) \
	$(NULL)

libdocklet_drives_la_VALAFLAGS = \
	$(DUDES_DOCK_CORE_VALAFLAGS) \
	$(VAPIDIR)/config.vapi \
	--vapidir $(top_srcdir)/vapi \
	--vapidir $(top_builddir)/lib \
	--pkg dudesdock \
	$(NULL)

libdocklet_drives_la_LIBADD = \
	$(DUDES_DOCK_CORE_LIBS) \
	$(NULL)

libdocklet_drives_la_LDFLAGS = \
	$(DOCKLET_LDFLAGS) \
	$(DUDES_DOCK_CORE_LDFLAGS) \
	$(top_builddir)/lib/libdudesdock.la \
	$(NULL)

libdocklet_drives_la_CFLAGS = \
	$(DUDES_DOCK_CORE_CFLAGS) \
	-include config.h \
	-I$(top_builddir)/lib \
	$(NULL)

$(libdocklet_drives_la_VALASOURCES:.vala=.c): libdocklet_drives_la_vala.stamp

libdocklet_drives_la_vala.stamp: $(libdocklet_drives_la_VALASOURCES) $(top_builddir)/lib/dudesdock.vapi Makefile
	$(AM_V_VALA)$(VALAC) \
		$(libdocklet_drives_la_VALAFLAGS) \
		-C \
		$(filter %.vala %.c,$^)
	$(AM_V_at)touch $@

CLEANFILES = \
	libdocklet_drives_la_vala.stamp \
	$(nodist_libdocklet_drives_la_SOURCES) \
	$(NULL)

EXTRA_DIST = \
	$(libdocklet_drives_la_VALASOURCES) \
	$(NULL)

