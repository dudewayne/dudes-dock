include $(top_srcdir)/Makefile.common

dudes_dock_VALAFLAGS = \
	$(COVERAGE_VALAFLAGS) \
	$(DUDES_DOCK_CORE_VALAFLAGS) \
	$(top_builddir)/lib/dudesdock.vapi \
	--vapidir $(top_srcdir)/vapi \
	$(top_srcdir)/vapi/config.vapi \
	-C \
	$(NULL)

BUILT_SOURCES = dudes_dock_vala.stamp

bin_PROGRAMS = dudes-dock

dudes_dock_CFLAGS = \
	$(COVERAGE_CFLAGS) \
	$(DUDES_DOCK_CORE_CFLAGS) \
	-include config.h \
	-I$(top_builddir)/lib \
	$(NULL)

dudes_dock_LDADD = \
	$(COVERAGE_LDFLAGS) \
	$(DUDES_DOCK_CORE_LIBS) \
	$(top_builddir)/lib/libdudesdock.la \
	$(NULL)

dudes_dock_LDFLAGS = \
	-L$(pkglibdir) \
	$(NULL)

dudes_dock_VALASOURCES = \
	Main.vala \
	$(NULL)

nodist_dudes_dock_SOURCES = \
	$(dudes_dock_VALASOURCES:.vala=.c) \
	$(NULL)

$(dudes_dock_VALASOURCES:.vala=.c): dudes_dock_vala.stamp

dudes_dock_vala.stamp: $(dudes_dock_VALASOURCES) $(top_builddir)/lib/dudesdock.vapi Makefile
	$(AM_V_VALA)$(VALAC) \
		$(dudes_dock_VALAFLAGS) \
		$(filter %.vala %.c,$^)
	$(AM_V_at)touch $@

CLEANFILES = \
	dudes_dock_vala.stamp \
	$(nodist_dudes_dock_SOURCES) \
	$(NULL)

EXTRA_DIST = \
	$(dudes_dock_VALASOURCES) \
	$(NULL)

