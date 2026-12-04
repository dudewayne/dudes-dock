include $(top_srcdir)/Makefile.common

VAPIDIR = $(top_srcdir)/vapi

libdocklet_keepawake_la_LTLIBRARIES = libdocklet-keepawake.la

libdocklet_keepawake_ladir = $(pkglibdir)/docklets

libdocklet_keepawake_la_VALASOURCES = \
	KeepAwakeDockItem.vala \
	KeepAwakeDocklet.vala \
	$(NULL)

nodist_libdocklet_keepawake_la_SOURCES = \
	$(libdocklet_keepawake_la_VALASOURCES:.vala=.c) \
	$(NULL)

libdocklet_keepawake_la_VALAFLAGS = \
	$(DUDES_DOCK_CORE_VALAFLAGS) \
	$(VAPIDIR)/config.vapi \
	--vapidir $(top_srcdir)/vapi \
	--vapidir $(top_builddir)/lib \
	--pkg dudesdock \
	$(NULL)

libdocklet_keepawake_la_LIBADD = \
	$(DUDES_DOCK_CORE_LIBS) \
	$(NULL)

libdocklet_keepawake_la_LDFLAGS = \
	$(DOCKLET_LDFLAGS) \
	$(DUDES_DOCK_CORE_LDFLAGS) \
	$(top_builddir)/lib/libdudesdock.la \
	$(NULL)

libdocklet_keepawake_la_CFLAGS = \
	$(DUDES_DOCK_CORE_CFLAGS) \
	-include config.h \
	-I$(top_builddir)/lib \
	$(NULL)

$(libdocklet_keepawake_la_VALASOURCES:.vala=.c): libdocklet_keepawake_la_vala.stamp

libdocklet_keepawake_la_vala.stamp: $(libdocklet_keepawake_la_VALASOURCES) $(top_builddir)/lib/dudesdock.vapi Makefile
	$(AM_V_VALA)$(VALAC) \
		$(libdocklet_keepawake_la_VALAFLAGS) \
		-C \
		$(filter %.vala %.c,$^)
	$(AM_V_at)touch $@

CLEANFILES = \
	libdocklet_keepawake_la_vala.stamp \
	$(nodist_libdocklet_keepawake_la_SOURCES) \
	$(NULL)

EXTRA_DIST = \
	$(libdocklet_keepawake_la_VALASOURCES) \
	$(NULL)

