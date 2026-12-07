# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

KFMIN=6.10.0

inherit ecm xdg

DESCRIPTION="Wayland-first Latte Dock NG for Plasma 6.5+"
HOMEPAGE="https://github.com/ruizhi-lab/latte-dock-ng"
SRC_URI="https://github.com/ruizhi-lab/latte-dock-ng/archive/refs/tags/v${PV}.tar.gz -> ${P}.tar.gz"

LICENSE="GPL-2+ GPL-3+ LGPL-2+ || ( LGPL-2.1 LGPL-3 )"
SLOT="0"
KEYWORDS="~amd64"

COMMON_DEPEND="
	>=dev-libs/wayland-1.22
	>=dev-qt/qtbase-6.7:6[dbus,gui,widgets]
	>=dev-qt/qtdeclarative-6.7:6
	>=dev-qt/qtwayland-6.7:6
	>=kde-frameworks/karchive-${KFMIN}:6
	>=kde-frameworks/kcmutils-${KFMIN}:6
	>=kde-frameworks/kconfig-${KFMIN}:6
	>=kde-frameworks/kcoreaddons-${KFMIN}:6
	>=kde-frameworks/kcrash-${KFMIN}:6
	>=kde-frameworks/kdbusaddons-${KFMIN}:6
	>=kde-frameworks/kdeclarative-${KFMIN}:6
	>=kde-frameworks/kglobalaccel-${KFMIN}:6
	>=kde-frameworks/kguiaddons-${KFMIN}:6
	>=kde-frameworks/ki18n-${KFMIN}:6
	>=kde-frameworks/kiconthemes-${KFMIN}:6
	>=kde-frameworks/kio-${KFMIN}:6
	>=kde-frameworks/kirigami-${KFMIN}:6
	>=kde-frameworks/kitemmodels-${KFMIN}:6
	>=kde-frameworks/knewstuff-${KFMIN}:6
	>=kde-frameworks/knotifications-${KFMIN}:6
	>=kde-frameworks/kpackage-${KFMIN}:6
	>=kde-frameworks/ksvg-${KFMIN}:6
	>=kde-frameworks/kwindowsystem-${KFMIN}:6
	>=kde-frameworks/kxmlgui-${KFMIN}:6
	>=kde-plasma/kpipewire-6.5:6
	>=kde-plasma/kwayland-6.5:6
	>=kde-plasma/layer-shell-qt-6.5:6
	>=kde-plasma/libplasma-6.5:6=
	>=kde-plasma/plasma-activities-6.5:6
	>=kde-plasma/plasma-activities-stats-6.5:6
	>=kde-plasma/plasma-workspace-6.5:6
"
RDEPEND="${COMMON_DEPEND}"
# Build-only: ECM reads these XML definitions to generate Wayland client bindings.
DEPEND="${COMMON_DEPEND}
	>=dev-libs/plasma-wayland-protocols-1.10
"
BDEPEND="
	>=dev-qt/qtbase-6.7:6
	dev-util/wayland-scanner
	sys-devel/gettext
	virtual/pkgconfig
"

src_configure() {
	local mycmakeargs=(
		-DVERSION="${PV}"
		-DBUILD_TESTING=OFF
	)

	ecm_src_configure
}
