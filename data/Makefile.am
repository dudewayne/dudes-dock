NULL =

SUBDIRS = \
	icons \
	themes \
	$(NULL)

EXTRA_DIST = \
	application-default-icon.svg \
	dudes-dock.appdata.xml.in \
	io.github.dudewayne.dudesdock.gschema.xml.in \
	dudes-dock.desktop.in \
	dudesdock.gresource.xml \
	poof.svg \
	docklets/applications.svg \
	docklets/desktop.svg \
	docklets/clippy.svg \
	docklets/trash-empty.svg \
	docklets/trash-full.svg \
	docklets/clock.svg \
	docklets/cpumonitor.svg \
	docklets/battery.svg \
	docklets/mediaplayer.svg \
	docklets/volume.svg \
	docklets/drives.svg \
	docklets/keepawake.svg \
	docklets/tile-brown.svg \
	docklets/network.svg \
	docklets/tile-cyan.svg \
	docklets/timer.svg \
	docklets/tile-violet.svg \
	docklets/workspaces.svg \
	docklets/tile-gold.svg \
	docklets/power.svg \
	docklets/temperature.svg \
	docklets/tile-coral.svg \
	docklets/tile-charcoal.svg \
	docklets/tile-teal.svg \
	docklets/tile-green.svg \
	docklets/make-icons.py \
	ui/preferences.ui \
	$(NULL)

CLEANFILES = \
	dudes-dock.appdata.xml \
	dudes-dock.desktop \
	$(gsettings_SCHEMAS) \
	gschemas.compiled \
	io.github.dudewayne.dudesdock.gschema.valid \
	$(NULL)

applicationsdir = $(datadir)/applications
applications_DATA = dudes-dock.desktop

appdatadir = $(datadir)/metainfo
appdata_DATA = dudes-dock.appdata.xml

gsettings_SCHEMAS = io.github.dudewayne.dudesdock.gschema.xml

%.gschema.xml: %.gschema.xml.in Makefile
	$(AM_V_GEN) sed -e 's|@GETTEXT_PACKAGE[@]|$(GETTEXT_PACKAGE)|g' \
	$< > $@ || rm $@

@GSETTINGS_RULES@

gschemas.compiled: Makefile $(gsettings_SCHEMAS:.xml=.valid)
	$(AM_V_GEN) $(GLIB_COMPILE_SCHEMAS) --targetdir=$(builddir) $(builddir)

all-local: gschemas.compiled

%.desktop: %.desktop.in Makefile
	$(AM_V_GEN)sed -e 's|@bindir[@]|$(bindir)|g' $< > $@.tmp && \
	$(MSGFMT) --desktop --keyword= --keyword=Name \
		--keyword=GenericName --keyword=Comment --keyword=Keywords \
		--template $@.tmp -d $(top_srcdir)/po -o $@ && \
	rm -f $@.tmp

%.appdata.xml: %.appdata.xml.in
	$(AM_V_GEN)$(MSGFMT) --xml --template $< -d $(top_srcdir)/po -o $@
