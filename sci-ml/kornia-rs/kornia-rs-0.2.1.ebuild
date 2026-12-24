# Copyright 2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

DISTUTILS_USE_PEP517=no
DISTUTILS_EXT=1
# Upstream publishes CPython-specific wheels and has not released Python 3.15 wheels yet.
PYTHON_COMPAT=( python3_{12..14} )

inherit distutils-r1

MY_PN="kornia_rs"
MY_BASE="https://files.pythonhosted.org/packages"
AMD64_WHL_TAIL="manylinux_2_17_x86_64.manylinux2014_x86_64.whl"

DESCRIPTION="Python bindings for Rust computer vision operations (prebuilt wheels)"
HOMEPAGE="https://github.com/kornia/kornia-rs https://pypi.org/project/kornia-rs/"
SRC_URI="
	python_targets_python3_12? ( ${MY_BASE}/2f/7f/a200b6a13d10e171fd05ac5255fab06e2e5e930a54065a64ffbea89fc780/${MY_PN}-${PV}-cp312-cp312-${AMD64_WHL_TAIL} )
	python_targets_python3_13? ( ${MY_BASE}/ba/61/cde0882b72551d016d4346f8b28c590c7aef2eb0b9d5fdc448a418db4552/${MY_PN}-${PV}-cp313-cp313-${AMD64_WHL_TAIL} )
	python_targets_python3_14? ( ${MY_BASE}/46/b0/8dd02cad17a2ca8a02a63cff67334830a2af7e511acc401da7992dc40da2/${MY_PN}-${PV}-cp314-cp314-${AMD64_WHL_TAIL} )
"
S="${WORKDIR}"

LICENSE="Apache-2.0"
SLOT="0"
KEYWORDS="~amd64"
# Upstream publishes only Rust-compiled extension wheels for supported interpreters.
RESTRICT="strip"

QA_PREBUILT="usr/lib/python3.*/site-packages/kornia_rs/*"
BDEPEND="dev-python/installer[${PYTHON_USEDEP}]"

src_unpack() {
	mkdir -p "${S}/wheel" || die
	local f
	for f in ${A}; do
		cp "${DISTDIR}/${f}" "${S}/wheel/" || die
	done
}

src_compile() { :; }

python_install() {
	local pyver=${EPYTHON#python}
	local cptag=cp${pyver//./}
	local whl="${MY_PN}-${PV}-${cptag}-${cptag}-${AMD64_WHL_TAIL}"
	[[ -f ${S}/wheel/${whl} ]] || die "expected wheel ${whl} not found"
	${EPYTHON} -m installer --destdir="${D}" "${S}/wheel/${whl}" || die
	python_optimize
}
