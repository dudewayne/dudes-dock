include $(top_srcdir)/Makefile.common

VAPIDIR = $(top_srcdir)/vapi

libdocklet_timer_la_LTLIBRARIES = libdocklet-timer.la

libdocklet_timer_ladir = $(pkglibdir)/docklets

libdocklet_timer_la_VALASOURCES = \
	TimerDockItem.vala \
	TimerDocklet.vala \
	TimerPreferences.vala \
	$(NULL)

nodist_libdocklet_timer_la_SOURCES = \
	$(libdocklet_timer_la_VALASOURCES:.vala=.c) \
	$(NULL)

libdocklet_timer_la_VALAFLAGS = \
	$(DUDES_DOCK_CORE_VALAFLAGS) \
	$(VAPIDIR)/config.vapi \
	--vapidir $(top_srcdir)/vapi \
	--vapidir $(top_builddir)/lib \
	--pkg dudesdock \
	$(NULL)

libdocklet_timer_la_LIBADD = \
	$(DUDES_DOCK_CORE_LIBS) \
	$(NULL)

libdocklet_timer_la_LDFLAGS = \
	$(DOCKLET_LDFLAGS) \
	$(DUDES_DOCK_CORE_LDFLAGS) \
	$(top_builddir)/lib/libdudesdock.la \
	$(NULL)

libdocklet_timer_la_CFLAGS = \
	$(DUDES_DOCK_CORE_CFLAGS) \
	-include config.h \
	-I$(top_builddir)/lib \
	$(NULL)

$(libdocklet_timer_la_VALASOURCES:.vala=.c): libdocklet_timer_la_vala.stamp

libdocklet_timer_la_vala.stamp: $(libdocklet_timer_la_VALASOURCES) $(top_builddir)/lib/dudesdock.vapi Makefile
	$(AM_V_VALA)$(VALAC) \
		$(libdocklet_timer_la_VALAFLAGS) \
		-C \
		$(filter %.vala %.c,$^)
	$(AM_V_at)touch $@

CLEANFILES = \
	libdocklet_timer_la_vala.stamp \
	$(nodist_libdocklet_timer_la_SOURCES) \
	$(NULL)

EXTRA_DIST = \
	$(libdocklet_timer_la_VALASOURCES) \
	$(NULL)

