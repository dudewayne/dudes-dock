include $(top_srcdir)/Makefile.common

dudes_plank_VALAFLAGS = \
	$(COVERAGE_VALAFLAGS) \
	$(PLANK_CORE_VALAFLAGS) \
	$(top_builddir)/lib/dudesplank.vapi \
	--vapidir $(top_srcdir)/vapi \
	$(top_srcdir)/vapi/config.vapi \
	-C \
	$(NULL)

BUILT_SOURCES = dudes_plank_vala.stamp

bin_PROGRAMS = dudes-plank

dudes_plank_CFLAGS = \
	$(COVERAGE_CFLAGS) \
	$(PLANK_CORE_CFLAGS) \
	-include config.h \
	-I$(top_builddir)/lib \
	$(NULL)

dudes_plank_LDADD = \
	$(COVERAGE_LDFLAGS) \
	$(PLANK_CORE_LIBS) \
	$(top_builddir)/lib/libdudesplank.la \
	$(NULL)

dudes_plank_LDFLAGS = \
	-L$(pkglibdir) \
	$(NULL)

dudes_plank_VALASOURCES = \
	Main.vala \
	$(NULL)

nodist_dudes_plank_SOURCES = \
	$(dudes_plank_VALASOURCES:.vala=.c) \
	$(NULL)

$(dudes_plank_VALASOURCES:.vala=.c): dudes_plank_vala.stamp

dudes_plank_vala.stamp: $(dudes_plank_VALASOURCES) $(top_builddir)/lib/dudesplank.vapi Makefile
	$(AM_V_VALA)$(VALAC) \
		$(dudes_plank_VALAFLAGS) \
		$(filter %.vala %.c,$^)
	$(AM_V_at)touch $@

CLEANFILES = \
	dudes_plank_vala.stamp \
	$(nodist_dudes_plank_SOURCES) \
	$(NULL)

EXTRA_DIST = \
	$(dudes_plank_VALASOURCES) \
	$(NULL)

