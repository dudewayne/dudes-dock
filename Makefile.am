include $(top_srcdir)/Makefile.common
include $(top_srcdir)/Makefile.coverage

ACLOCAL_AMFLAGS = --install -I m4 ${ACLOCAL_FLAGS}

SUBDIRS = \
	data \
	lib \
	docklets \
	po \
	vapi \
	src \
	tests \
	examples \
	docs \
	$(NULL)

DISTCHECK_CONFIGURE_FLAGS = \
	--enable-barriers \
	--enable-dbusmenu \
	--enable-docs \
	--enable-headless-tests \
	$(NULL)

EXTRA_DIST = \
	autogen.sh \
	CHANGELOG.md \
	CONTRIBUTING.md \
	COPYING.LGPL2.1 \
	COPYRIGHT \
	README.md \
	$(NULL)

run: all
	GSETTINGS_SCHEMA_DIR=$(abs_top_builddir)/data DUDES_DOCK_DOCKLET_DIRS=$(abs_top_builddir)/docklets \
		$(top_builddir)/src/dudes-dock -v

run-debug: all
	GSETTINGS_SCHEMA_DIR=$(abs_top_builddir)/data DUDES_DOCK_DOCKLET_DIRS=$(abs_top_builddir)/docklets \
		libtool --mode=execute gdb --args $(top_builddir)/src/dudes-dock -v

