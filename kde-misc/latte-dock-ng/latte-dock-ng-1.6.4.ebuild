# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

KFMIN=6.10.0
PLASMA_MIN=6.3.0

inherit ecm xdg

DESCRIPTION="Latte Dock NG for KDE Plasma 6 on Wayland"
HOMEPAGE="https://github.com/ruizhi-lab/latte-dock-ng"
SRC_URI="https://github.com/ruizhi-lab/latte-dock-ng/archive/refs/tags/v${PV}.tar.gz -> ${P}.tar.gz"

LICENSE="GPL-2+ GPL-3+ LGPL-2+ || ( LGPL-2.1 LGPL-3 )"
SLOT="0"
KEYWORDS="~amd64"
IUSE="+glass"

COMMON_DEPEND="
	>=dev-libs/wayland-1.22
	>=dev-qt/qtbase-6.7:6[dbus,gui,widgets]
	>=dev-qt/qtdeclarative-6.7:6
	>=dev-qt/qtwayland-6.7:6
	>=kde-frameworks/karchive-${KFMIN}:6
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
	>=kde-frameworks/knewstuff-${KFMIN}:6
	>=kde-frameworks/knotifications-${KFMIN}:6
	>=kde-frameworks/kpackage-${KFMIN}:6
	>=kde-frameworks/kservice-${KFMIN}:6
	>=kde-frameworks/ksvg-${KFMIN}:6
	>=kde-frameworks/kwindowsystem-${KFMIN}:6[wayland]
	>=kde-frameworks/kxmlgui-${KFMIN}:6
	glass? ( >=kde-plasma/kwin-${PLASMA_MIN}:6 )
	>=kde-plasma/kwayland-${PLASMA_MIN}:6
	>=kde-plasma/layer-shell-qt-${PLASMA_MIN}:6
	>=kde-plasma/libplasma-${PLASMA_MIN}:6=
	>=kde-plasma/plasma-activities-${PLASMA_MIN}:6
	>=kde-plasma/plasma-activities-stats-${PLASMA_MIN}:6
	>=kde-plasma/plasma-workspace-${PLASMA_MIN}:6
"
RDEPEND="${COMMON_DEPEND}
	>=kde-frameworks/kcmutils-${KFMIN}:6
	>=kde-frameworks/kirigami-${KFMIN}:6
	>=kde-frameworks/kitemmodels-${KFMIN}:6
	>=kde-plasma/kpipewire-${PLASMA_MIN}:6
	>=kde-plasma/plasma-pa-${PLASMA_MIN}:6
"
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
		-DLATTE_BUILD_KWIN_GLASS_EFFECT=$(usex glass)
		-DBUILD_TESTING=OFF
	)

	ecm_src_configure
}
