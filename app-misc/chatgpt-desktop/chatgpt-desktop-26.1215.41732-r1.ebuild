# Copyright 2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

inherit desktop optfeature pax-utils unpacker xdg

DESCRIPTION="Desktop application for ChatGPT and Codex"
HOMEPAGE="https://chatgpt.com/download/"
SRC_URI="
	amd64? (
		https://persistent.oaistatic.com/codex-app-prod/linux/deb/pool/main/c/chatgpt/chatgpt_${PV}_amd64.deb
			-> ${P}-amd64.deb
	)
"
S=${WORKDIR}

LICENSE="ChatGPT-Desktop"
SLOT="0"
KEYWORDS="-* ~amd64"
IUSE="apparmor qt6 wayland"
RESTRICT="bindist mirror strip"

RDEPEND="
	>=app-accessibility/at-spi2-core-2.46.0:2
	app-misc/ca-certificates
	app-arch/xz-utils
	>=app-crypt/tpm2-tss-3.0.1:=
	dev-libs/expat
	dev-libs/glib:2
	dev-libs/nspr
	dev-libs/nss
	dev-libs/openssl:=
	>=media-libs/libcanberra-0.30
	media-libs/alsa-lib
	media-libs/libglvnd
	media-libs/mesa[gbm(+),vulkan]
	net-print/cups
	sys-apps/dbus
	sys-apps/xdg-desktop-portal
	sys-libs/glibc
	virtual/libudev
	virtual/libusb:1
	x11-libs/cairo
	x11-libs/gdk-pixbuf:2
	x11-libs/gtk+:3
	x11-libs/libdrm
	x11-libs/libnotify
	x11-libs/libX11
	x11-libs/libxcb
	x11-libs/libXcomposite
	x11-libs/libXdamage
	x11-libs/libXext
	x11-libs/libXfixes
	x11-libs/libxkbcommon
	x11-libs/libXrandr
	x11-libs/pango
	x11-misc/xdg-utils
	|| (
		dev-util/glib-utils
		kde-plasma/kde-cli-tools
		app-misc/trash-cli
		gnome-base/gvfs
	)
	|| (
		sys-apps/xdg-desktop-portal-gtk
		sys-apps/xdg-desktop-portal-gnome
		kde-plasma/xdg-desktop-portal-kde
	)
	apparmor? (
		>=sec-policy/apparmor-profiles-4
		>=sys-apps/apparmor-4
	)
	qt6? ( dev-qt/qtbase:6[gui,widgets] )
"
QA_PREBUILT="opt/${PN}/*"

src_prepare() {
	default

	# Upgrades are merged by Portage, so disable the in-app updater.
	cp "${FILESDIR}"/codex-launcher usr/lib/chatgpt/codex-launcher || die
	chmod 0755 usr/lib/chatgpt/codex-launcher || die

	local arch=x64

	# Upstream ships prebuilt node modules for every platform it targets.
	local candidate
	while IFS= read -r -d '' candidate; do
		[[ ${candidate} == *linux-${arch} ]] || rm -r "${candidate}" || die
	done < <(find usr/lib/chatgpt -type d -name prebuilds \
		-exec find {} -mindepth 1 -maxdepth 1 -print0 \; )

	find usr/lib/chatgpt -name '*.musl.node' -delete || die

	rm usr/lib/chatgpt/libqt5_shim.so || die
	use qt6 || rm usr/lib/chatgpt/libqt6_shim.so || die

	# The window class is Chatgpt, which no installed desktop file name matches.
	local exec="chatgpt"
	use wayland && exec+=" --ozone-platform=wayland --enable-wayland-ime"

	sed -i -e "s|^Exec=chatgpt|Exec=${exec}|" \
		-e '/^Icon=/aStartupWMClass=Chatgpt' \
		usr/share/applications/chatgpt.desktop || die

	if use apparmor; then
		# The profile names the binary by absolute path, which moves with it.
		sed -i "s|/usr/lib/chatgpt/ChatGPT|/opt/${PN}/ChatGPT|" \
			etc/apparmor.d/chatgpt || die
	fi
}

src_install() {
	dodir /opt
	mv usr/lib/chatgpt "${ED}/opt/${PN}" || die
	pax-mark m "${ED}/opt/${PN}/ChatGPT"

	dosym -r "/opt/${PN}/codex-launcher" /usr/bin/chatgpt

	domenu usr/share/applications/chatgpt.desktop
	doicon usr/share/pixmaps/chatgpt.png
	dodoc usr/share/doc/chatgpt/copyright

	if use apparmor; then
		insinto /etc/apparmor.d
		doins etc/apparmor.d/chatgpt
	fi
}

pkg_postinst() {
	xdg_pkg_postinst

	elog "~/.codex is shared with dev-util/codex, so signing in may update its login state."
	elog "Upgrades are merged by Portage; the application's own updater is disabled."

	optfeature "Git repository support" dev-vcs/git
	optfeature "secret/keyring storage" virtual/secret-service

	use wayland || return 0

	elog "The desktop pet does not work under Wayland."
	elog "Run 'chatgpt --ozone-platform=x11' to use it."
}
