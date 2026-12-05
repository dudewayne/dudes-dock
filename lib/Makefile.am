include $(top_srcdir)/Makefile.common

AM_CFLAGS = \
	$(COVERAGE_CFLAGS) \
	-DWNCK_I_KNOW_THIS_IS_UNSTABLE \
	-include config.h \
	$(DUDES_DOCK_CORE_CFLAGS) \
	$(NULL)

AM_VALAFLAGS = \
	$(COVERAGE_VALAFLAGS) \
	$(DUDES_DOCK_CORE_VALAFLAGS) \
	--vapidir $(top_srcdir)/vapi \
	$(top_srcdir)/vapi/compat.vapi \
	$(top_srcdir)/vapi/config.vapi \
	--basedir $(srcdir) \
	--directory $(builddir) \
	-C \
	$(NULL)

BUILT_SOURCES = \
	dudesdock.h \
	dudesdock-resources.c \
	$(NULL)

libdudesdockincludedir = $(includedir)/dudesdock
nodist_libdudesdockinclude_HEADERS = dudesdock.h

vapidir = $(datadir)/vala/vapi
nodist_vapi_DATA = \
	dudesdock.vapi \
	dudesdock.deps \
	$(NULL)

pkgconfigdir = $(libdir)/pkgconfig
nodist_pkgconfig_DATA = dudesdock.pc


lib_LTLIBRARIES = libdudesdock.la

libdudesdock_la_LDFLAGS = \
	$(AM_LDLAGS) \
	-no-undefined \
	-version-info "$(LT_CURRENT)":"$(LT_REVISION)":"$(LT_AGE)" \
	-export-dynamic \
	-export-symbols-regex '^dudes_dock_.*' \
	$(NULL)

libdudesdock_la_VALAFLAGS = \
	$(builddir)/dudesdock-internal.vapi \
	$(NULL)

libdudesdock_la_LIBADD = \
	$(DUDES_DOCK_CORE_LIBS) \
	$(COVERAGE_LDFLAGS) \
	$(LIBM) \
	$(builddir)/libdudesdock-internal.la \
	$(NULL)

libdudesdock_la_VALASOURCES = \
	DBusManager.vala \
	DockController.vala \
	DockPreferences.vala \
	DockRenderer.vala \
	DragManager.vala \
	HideManager.vala \
	MonitorSettings.vala \
	PositionManager.vala \
	DBus/Client.vala \
	DBus/Interfaces.vala \
	Docklets/Docklet.vala \
	Docklets/DockletItem.vala \
	Docklets/DockletManager.vala \
	Drawing/Color.vala \
	Drawing/DrawingService.vala \
	Drawing/DockletIcon.vala \
	Drawing/DockTheme.vala \
	Drawing/Easing.vala \
	Drawing/Renderer.vala \
	Drawing/Surface.vala \
	Drawing/SurfaceCache.vala \
	Drawing/Theme.vala \
	Factories/AbstractMain.vala \
	Factories/Factory.vala \
	Factories/ItemFactory.vala \
	Items/ApplicationDockItem.vala \
	Items/ApplicationDockItemProvider.vala \
	Items/DefaultApplicationDockItemProvider.vala \
	Items/DockContainer.vala \
	Items/DockItem.vala \
	Items/DockItemDrawValue.vala \
	Items/DockItemProvider.vala \
	Items/DockItemPreferences.vala \
	Items/DockElement.vala \
	Items/Enums.vala \
	Items/FileDockItem.vala \
	Items/PlaceholderDockItem.vala \
	Items/DudesDockItem.vala \
	Items/TransientDockItem.vala \
	Services/Autostart.vala \
	Services/DebugInfo.vala \
	Services/Environment.vala \
	Services/EnvironmentSettings.vala \
	Services/Languages.vala \
	Services/Logger.vala \
	Services/Migration.vala \
	Services/Paths.vala \
	Services/Preferences.vala \
	Services/Settings.vala \
	Services/System.vala \
	Services/Toplevels.vala \
	Services/Workspaces.vala \
	Services/Unity.vala \
	Services/Worker.vala \
	Widgets/CompositedWindow.vala \
	Widgets/DockWindow.vala \
	Widgets/HoverWindow.vala \
	Widgets/LayerShell.vala \
	Widgets/PoofWindow.vala \
	Widgets/PreferencesWindow.vala \
	Widgets/PreviewWindow.vala \
	Widgets/ThemeEditor.vala \
	Widgets/TitledSeparatorMenuItem.vala \
	$(NULL)

libdudesdock_la_BUILT_VALASOURCES = \
	Version.vala \
	$(NULL)

nodist_libdudesdock_la_SOURCES = \
	$(BUILT_SOURCES) \
	$(libdudesdock_la_BUILT_VALASOURCES:.vala=.c) \
	$(libdudesdock_la_VALASOURCES:.vala=.c) \
	$(NULL)

dudesdock-resources.c: $(top_srcdir)/data/dudesdock.gresource.xml Makefile $(shell $(GLIB_COMPILE_RESOURCES) --generate-dependencies --sourcedir $(top_srcdir)/data $(top_srcdir)/data/dudesdock.gresource.xml)
	$(AM_V_GEN) XMLLINT=$(XMLLINT) $(GLIB_COMPILE_RESOURCES) --target $@ --sourcedir $(top_srcdir)/data --generate --c-name dudes_dock $<

dudesdock.h dudesdock.vapi: libdudesdock_la_vala.stamp
$(libdudesdock_la_VALASOURCES:.vala=.c): libdudesdock_la_vala.stamp

libdudesdock_la_vala.stamp build-abi: libdudesdock_internal_la_vala.stamp $(libdudesdock_la_VALASOURCES) $(libdudesdock_la_BUILT_VALASOURCES) Makefile
	$(AM_V_VALA)$(VALAC) \
		$(AM_VALAFLAGS) $(libdudesdock_la_VALAFLAGS) \
		-H dudesdock.h \
		--library dudesdock \
		--symbols build-abi \
		--vapi dudesdock.vapi \
		--gresources $(top_srcdir)/data/dudesdock.gresource.xml \
		$(filter %.vala %.c,$^)
	$(AM_V_at)touch $@

symbols: build-abi
	@cat $(builddir)/build-abi | sort > $(srcdir)/libdudesdock.symbols


noinst_LTLIBRARIES = libdudesdock-internal.la

libdudesdock_internal_la_CFLAGS = \
	$(AM_CFLAGS) \
	-fPIC \
	-fvisibility=internal \
	$(NULL)

libdudesdock_internal_la_LDFLAGS = \
	-avoid-version \
	-non_shared \
	-static \
	$(NULL)

libdudesdock_internal_la_LIBADD = \
	$(DUDES_DOCK_CORE_LIBS) \
	$(NULL)

libdudesdock_internal_la_VALASOURCES = \
	InternalConsts.vala \
	InternalQuarks.vala \
	Services/Matcher.vala \
	Services/WindowControl.vala \
	Services/Utils.vala \
	Widgets/DockletViewModel.vala \
	$(NULL)

libdudesdock_internal_la_SOURCES = \
	gtk-compat.c \
	gtk-compat.h \
	wayland-windows.c \
	wayland-windows.h \
	wayland-workspaces.c \
	wayland-workspaces.h \
	wayland-screencast.c \
	wayland-screencast.h \
	$(NULL)

# The window list on Wayland compositors: wlroots-based ones and KWin, and KWin's virtual desktops
# and window streams
if HAVE_LAYER_SHELL
WAYLAND_WINDOWS_SOURCES = \
	wlr-foreign-toplevel-management-unstable-v1-client-protocol.h \
	wlr-foreign-toplevel-management-unstable-v1-protocol.c \
	plasma-window-management-client-protocol.h \
	plasma-window-management-protocol.c \
	plasma-virtual-desktop-client-protocol.h \
	plasma-virtual-desktop-protocol.c \
	zkde-screencast-unstable-v1-client-protocol.h \
	zkde-screencast-unstable-v1-protocol.c \
	$(NULL)
endif

%-client-protocol.h: $(srcdir)/protocol/%.xml
	$(AM_V_GEN) $(WAYLAND_SCANNER) client-header $< $@

%-protocol.c: $(srcdir)/protocol/%.xml
	$(AM_V_GEN) $(WAYLAND_SCANNER) private-code $< $@

$(libdudesdock_internal_la_OBJECTS): $(WAYLAND_WINDOWS_SOURCES)

nodist_libdudesdock_internal_la_SOURCES = \
	$(libdudesdock_internal_la_VALASOURCES:.vala=.c) \
	$(WAYLAND_WINDOWS_SOURCES) \
	$(NULL)

dudesdock-internal.h dudesdock-internal.vapi: libdudesdock_internal_la_vala.stamp
$(libdudesdock_internal_la_VALASOURCES:.vala=.c): libdudesdock_internal_la_vala.stamp

libdudesdock_internal_la_vala.stamp: $(libdudesdock_internal_la_VALASOURCES) Makefile
	$(AM_V_VALA)$(VALAC) \
		$(AM_VALAFLAGS) \
		-H dudesdock-internal.h \
		--library dudesdock-internal \
		--vapi dudesdock-internal.vapi \
		$(filter %.vala %.c,$^)
	$(AM_V_at)touch $@


TESTS = abicheck.sh

CLEANFILES = \
	libdudesdock_la_vala.stamp \
	libdudesdock_internal_la_vala.stamp \
	$(nodist_libdudesdock_la_SOURCES) \
	$(nodist_libdudesdock_internal_la_SOURCES) \
	wlr-foreign-toplevel-management-unstable-v1-client-protocol.h \
	wlr-foreign-toplevel-management-unstable-v1-protocol.c \
	plasma-window-management-client-protocol.h \
	plasma-window-management-protocol.c \
	plasma-virtual-desktop-client-protocol.h \
	plasma-virtual-desktop-protocol.c \
	zkde-screencast-unstable-v1-client-protocol.h \
	zkde-screencast-unstable-v1-protocol.c \
	build-abi \
	dudesdock.pc \
	dudesdock.vapi \
	dudesdock.h \
	dudesdock-internal.vapi \
	dudesdock-internal.h \
	Version.vala \
	$(NULL)

EXTRA_DIST = \
	$(libdudesdock_la_VALASOURCES) \
	$(libdudesdock_internal_la_VALASOURCES) \
	abicheck.sh \
	libdudesdock.symbols \
	protocol/wlr-foreign-toplevel-management-unstable-v1.xml \
	protocol/plasma-window-management.xml \
	protocol/plasma-virtual-desktop.xml \
	protocol/zkde-screencast-unstable-v1.xml \
	dudesdock.deps \
	dudesdock.pc.in \
	Version.vala.in \
	$(NULL)

