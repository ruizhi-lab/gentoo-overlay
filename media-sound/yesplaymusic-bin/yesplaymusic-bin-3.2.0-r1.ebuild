# Copyright 2023-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

inherit desktop optfeature xdg

DESCRIPTION="Desktop music player with a plugin system"
HOMEPAGE="https://github.com/qier222/YesPlayMusic"
SRC_URI="https://github.com/qier222/YesPlayMusic/releases/download/v${PV}/YesPlayMusic-${PV}-linux-x64.tar.gz -> ${P}.tar.gz"

S="${WORKDIR}/YesPlayMusic-${PV}-linux-x64"

LICENSE="GPL-3"
SLOT="0"
KEYWORDS="-* ~amd64"

# Upstream ships a prebuilt Go binary (native UI built with MyGo); leave it as built
RESTRICT="mirror strip"

QA_PREBUILT="opt/YesPlayMusic/yesplaymusic"

# 3.2.0 replaced the Flutter UI with a Go/MyGo native one that links GTK 4 and
# loads libmpv at run time. gtk4-layer-shell pulls in gtk:4[wayland]; WebKitGTK
# 6.0 is only loaded for the plugin web sign-in, an optional plugin feature.
RDEPEND="
	gui-libs/gtk:4
	gui-libs/gtk4-layer-shell
	media-video/mpv[libmpv]
"

src_install() {
	insinto /opt/YesPlayMusic
	doins yesplaymusic
	fperms 0755 /opt/YesPlayMusic/yesplaymusic

	# Upgrades are merged by Portage; seed updater.json so the first start does
	# not check for a new release automatically.
	newbin "${FILESDIR}"/yesplaymusic yesplaymusic

	doicon -s 512 yesplaymusic.png
	domenu yesplaymusic.desktop
}

pkg_postinst() {
	xdg_pkg_postinst

	optfeature "plugin web sign-in" net-libs/webkit-gtk:6
}
