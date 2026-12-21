# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

inherit cmake git-r3

DESCRIPTION="The Next Generation GoldenDict. Feature-rich dictionary lookup program"
HOMEPAGE="https://xiaoyifang.github.io/goldendict-ng/"
EGIT_REPO_URI="https://github.com/xiaoyifang/${PN}.git"
EGIT_BRANCH="staged"

LICENSE="GPL-3"
SLOT="0"
KEYWORDS=""
IUSE="ffmpeg zim epwing"
PROPERTIES="live"

RDEPEND="
	app-arch/bzip2
	app-arch/xz-utils
	app-i18n/opencc:=
	app-text/hunspell:=
	dev-cpp/tomlplusplus
	dev-libs/kdsingleapplication
	dev-libs/libfmt:=
	dev-libs/lzo
	dev-libs/xapian:=
	dev-qt/qtbase:6[X,gui,network,sql,widgets,xml]
	dev-qt/qtmultimedia:6
	dev-qt/qtspeech:6
	dev-qt/qtsvg:6
	dev-qt/qttools:6[assistant,linguist]
	dev-qt/qtwebengine:6
	media-libs/libvorbis
	media-libs/tiff:0
	virtual/zlib
	ffmpeg? ( media-video/ffmpeg:0= )
	zim? ( app-arch/libzim:= )
	epwing? ( dev-libs/eb )
"
DEPEND="${RDEPEND}"
BDEPEND="virtual/pkgconfig"

PATCHES=( "${FILESDIR}"/${PN}-26.8.0-no-auto-update.patch )

src_configure() {
	local mycmakeargs=(
		-DWITH_FFMPEG_PLAYER=$(usex ffmpeg ON OFF)
		-DWITH_ZIM=$(usex zim ON OFF)
		-DWITH_EPWING_SUPPORT=$(usex epwing ON OFF)
		-DUSE_SYSTEM_FMT=ON
		-DUSE_SYSTEM_TOML=ON
	)

	cmake_src_configure
}
