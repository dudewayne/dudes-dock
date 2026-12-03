include $(top_srcdir)/Makefile.common

VAPIDIR = $(top_srcdir)/vapi

libdocklet_desktop_la_LTLIBRARIES = libdocklet-desktop.la

libdocklet_desktop_ladir = $(pkglibdir)/docklets

libdocklet_desktop_la_VALASOURCES = \
	DesktopDockItem.vala \
	DesktopDocklet.vala \
	$(NULL)

nodist_libdocklet_desktop_la_SOURCES = \
	$(libdocklet_desktop_la_VALASOURCES:.vala=.c) \
	$(NULL)

libdocklet_desktop_la_VALAFLAGS = \
	$(DUDES_DOCK_CORE_VALAFLAGS) \
	$(VAPIDIR)/config.vapi \
	--vapidir $(top_srcdir)/vapi \
	--vapidir $(top_builddir)/lib \
	--pkg dudesdock \
	$(NULL)

libdocklet_desktop_la_LIBADD = \
	$(DUDES_DOCK_CORE_LIBS) \
	$(NULL)

libdocklet_desktop_la_LDFLAGS = \
	$(DOCKLET_LDFLAGS) \
	$(DUDES_DOCK_CORE_LDFLAGS) \
	$(top_builddir)/lib/libdudesdock.la \
	$(NULL)

libdocklet_desktop_la_CFLAGS = \
	$(DUDES_DOCK_CORE_CFLAGS) \
	-DWNCK_I_KNOW_THIS_IS_UNSTABLE \
	-include config.h \
	-I$(top_builddir)/lib \
	$(NULL)

$(libdocklet_desktop_la_VALASOURCES:.vala=.c): libdocklet_desktop_la_vala.stamp

libdocklet_desktop_la_vala.stamp: $(libdocklet_desktop_la_VALASOURCES) $(top_builddir)/lib/dudesdock.vapi Makefile
	$(AM_V_VALA)$(VALAC) \
		$(libdocklet_desktop_la_VALAFLAGS) \
		-C \
		$(filter %.vala %.c,$^)
	$(AM_V_at)touch $@

CLEANFILES = \
	libdocklet_desktop_la_vala.stamp \
	$(nodist_libdocklet_desktop_la_SOURCES) \
	$(NULL)

EXTRA_DIST = \
	$(libdocklet_desktop_la_VALASOURCES) \
	$(NULL)

