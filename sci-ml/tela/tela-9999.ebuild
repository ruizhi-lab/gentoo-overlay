# Copyright 2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

inherit cmake cuda git-r3 toolchain-funcs

# Upstream's own release builds use Release; the cmake eclass defaults to RelWithDebInfo.
CMAKE_BUILD_TYPE=Release

DESCRIPTION="C++20/CUDA inference engine for MiniMax-H3, Ideogram 4.6 and upscaling"
HOMEPAGE="
	https://github.com/sfumato-ai/tela
	https://huggingface.co/sfumato-ai
"
EGIT_REPO_URI="https://github.com/sfumato-ai/tela.git"
EGIT_BRANCH="main"

# --ref-tokens codec needs the minimal patched build of FFmpeg 5.1 (LGPL-2.1+) that upstream's
# release workflow compiles from the FFmpeg tarball using the ffmpeg-5.1.patch shipped in the
# tela tree. The patch is applied to a separate copy of the FFmpeg tree, never to ${S}.
SRC_URI="https://ffmpeg.org/releases/ffmpeg-5.1.tar.bz2"
S="${WORKDIR}/${PN}-${PV}"
FFMPEG_S="${WORKDIR}/ffmpeg-5.1"
# The CMake project lives in native/; the release tree root holds the docs and helpers.
CMAKE_USE_DIR="${S}/native"

# The engine is under BUSL-1.1 (Tela, Copyright (c) 2026 ScrapeGraphAI Inc.); copies of that
# licence and of the patched FFmpeg's LGPL-2.1 text are installed with the package. Bundled
# third-party code: cpp-httplib and nlohmann/json (MIT), CUTLASS headers (BSD-3), the Qwen3-VL
# tokenizer assets (Apache-2.0).
LICENSE="Tela-BUSL-1.1 Tela-CodecOPSD-FFmpeg-2.1 MIT BSD Apache-2.0"
SLOT="0"
# Upstream supports NVIDIA RTX 20 series and newer (sm_75+); there is no HIP backend, and the
# release archives and build scripts are x86_64 only.
KEYWORDS=""
PROPERTIES="live"
PATCHES=( "${FILESDIR}/tela-0.5.25-libdir-rpath.patch" )

CUDA_DEP="dev-util/nvidia-cuda-toolkit"

# nvcc, CUTLASS, cuBLASLt and the CUDA headers and libraries all come with the toolkit. The
# engine links libcudart and libcublasLt from it at run time, so it stays in RDEPEND too.
# media-video/ffmpeg is the CLI's media helper for video encoding and reference media handling;
# it is a different build from the private codec gazer libraries below.
BDEPEND="
	${CUDA_DEP}
	>=dev-build/cmake-3.28
	dev-build/ninja
	sys-devel/binutils
"
DEPEND="
	${CUDA_DEP}
"
RDEPEND="
	${CUDA_DEP}
	x11-drivers/nvidia-drivers
	media-video/ffmpeg
"

# The CUDA architectures the engine is compiled for. A binary without code for a card stops at
# startup, so the list is the user's choice: CMAKE_CUDA_ARCHITECTURES in /etc/portage/env/tela or
# CUDAARCHS in make.conf. Without either, the compute capability of the build machine's cards is
# read from the driver; the result then only runs on this host. Name the cards to build for
# another machine.
cuda_architectures() {
	if [[ -n ${_TELA_CUDA_ARCHS} ]]; then
		echo "${_TELA_CUDA_ARCHS}"
		return
	fi

	local archs="${CMAKE_CUDA_ARCHITECTURES:-${CUDAARCHS}}"

	if [[ -z ${archs} || ${archs} == native ]]; then
		local caps
		caps=$(nvidia-smi --query-gpu=compute_cap --format=csv,noheader 2>/dev/null) \
			|| die "no CUDA architecture is configured and nvidia-smi did not answer; set \
CMAKE_CUDA_ARCHITECTURES in /etc/portage/env/${PN}, e.g. \"120-real\""

		local cap
		archs=""
		for cap in ${caps}; do
			# 12.0 -> 120; CMake takes the bare number and adds sm_/compute_ itself.
			archs+="${archs:+;}${cap/./}"
		done
		[[ -n ${archs} ]] || die "nvidia-smi reported no compute capability"
		# Message on stderr, so the value on stdout stays a clean architecture list for
		# the caller's command substitution.
		printf '%s\n' \
			"No CMAKE_CUDA_ARCHITECTURES or CUDAARCHS is set: building for the cards in this" \
			"machine (${archs}). To build for another machine, name its cards in" \
			"/etc/portage/env/${PN}, e.g. CMAKE_CUDA_ARCHITECTURES=\"86;89;120\"." >&2
	fi

	_TELA_CUDA_ARCHS=${archs}
	echo "${archs}"
}

src_unpack() {
	default_src_unpack
	git-r3_src_unpack

	# Apply upstream's codec gazer patch to the FFmpeg tree it was written for. The patch lives
	# in the tela tree, so it can only be applied once both are unpacked.
	local patch="${S}/native/third_party/ffmpeg_gazer/ffmpeg-5.1.patch"
	[[ -f ${patch} ]] || die "codec gazer patch missing: ${patch}"

	pushd "${FFMPEG_S}" >/dev/null || die
	eapply "${patch}"
	popd >/dev/null || die
}

src_prepare() {
	cmake_src_prepare
}

# Build the patched FFmpeg 5.1 codec gazer libraries the way upstream's
# scripts/build_codec_gazer.sh does on Linux: shared, PIC, minimal, installed to a private prefix
# that the engine configure is pointed at (-DTELA_CODEC_GAZER_ROOT). They keep FFmpeg 5.1's own
# sonames (libavformat.so.59 etc.) and are installed in a private directory under the libdir
# with soname links in the libdir, so the system FFmpeg (media-video/ffmpeg, newer sonames) is
# never confused with them.
build_codec_gazer() {
	local prefix="${T}/codec_gazer"

	local -x CFLAGS="${CFLAGS} -fPIC"
	local -x CXXFLAGS="${CXXFLAGS} -fPIC"

	pushd "${FFMPEG_S}" >/dev/null || die
	# FFmpeg's configure is not autoconf and rejects the --build/--host arguments econf passes.
	./configure \
		--prefix="${prefix}" \
		--enable-shared \
		--disable-static \
		--disable-asm \
		--disable-x86asm \
		--disable-autodetect \
		--disable-everything \
		--disable-programs \
		--disable-doc \
		--disable-avdevice \
		--disable-avfilter \
		--disable-swscale \
		--disable-swresample \
		--disable-network \
		--disable-stripping \
		--enable-pic \
		--enable-decoder=h264 \
		--enable-decoder=h263 \
		--enable-demuxer=mov \
		--enable-protocol=file
	# As upstream's script does, give the gazer libraries an $ORIGIN rpath so they find each
	# other wherever they are installed.
	printf '\nSHFLAGS += -Wl,-z,origin -Wl,-rpath,\x27$$$$ORIGIN\x27\n' >> ffbuild/config.mak || die
	emake
	emake install
	popd >/dev/null || die
}

src_configure() {
	local -x CUDAHOSTCXX="$(cuda_gccdir)"
	# Build every C and C++ object with the GCC that nvcc accepts too: mixing the default
	# compiler's libstdc++ with the one nvcc uses breaks the link.
	local -x CC="${CUDAHOSTCXX}/gcc"
	local -x CXX="${CUDAHOSTCXX}/g++"
	# nvcc from the CUDA toolkit; CMake reads it from CUDACXX, or from PATH as CMake's
	# FindCUDAToolkit does.
	export CUDACXX="$(tc-getPROG CUDACXX nvcc)"

	build_codec_gazer

	# Resolve the architecture list once, before the CMake call, so the same value is passed
	# to CMake and recorded in the installed package for pkg_postinst.
	local cuda_archs
	cuda_archs=$(cuda_architectures)
	printf '%s\n' "${cuda_archs}" > "${T}/cuda_archs" || die

	local mycmakeargs=(
		# the install libdir of this system (lib64 on Gentoo multilib), which the CMake
		# patch uses for the CLI's RPATH
		-DCMAKE_INSTALL_LIBDIR=$(get_libdir)
		-DCMAKE_CUDA_ARCHITECTURES="${cuda_archs}"
		-DCMAKE_CUDA_COMPILER="${CUDACXX}"
		# The engine's own shared libraries stay $ORIGIN so they can be replaced in place;
		# the CLI gets the standard ../lib and ../lib64 path when installed.
		-DCMAKE_BUILD_WITH_INSTALL_RPATH=ON
		-DCMAKE_SKIP_BUILD_RPATH=OFF
		'-DCMAKE_INSTALL_RPATH=$ORIGIN'
		-DTELA_CODEC_GAZER_ROOT="${T}/codec_gazer"
		# the engine resolves the bundled tokenizer and activation scales from here; the
		# assets are installed under /usr/share/tela, not in the source tree
		-DTELA_ASSETS_DIR=/usr/share/${PN}/assets
		-DTELA_TESTS=OFF
		-DTELA_ROOFLINE_BENCH=OFF
		-DTELA_WARNINGS_AS_ERRORS=OFF
	)

	cuda_add_sandbox
	addpredict "/dev/char/"
	cmake_src_configure
}

src_compile() {
	# Only the CLI and the two shared libraries are installed. The shared library target is
	# tela, but the CLI executable also has OUTPUT_NAME tela, so the library is named by its
	# output file (libtela.so) here. tela-bench is a benchmark tool that needs NVML and
	# tela-validate is a test utility, so neither is built.
	cmake_build tela-cli libtela.so tela_w4a4
}

src_install() {
	# native/CMakeLists.txt installs bin/tela and lib/{libtela.so,libtela_w4a4.so}; in the
	# standard prefix layout the CLI's $ORIGIN/../lib RPATH finds the libraries.
	dobin "${BUILD_DIR}/tela"
	dolib.so "${BUILD_DIR}/libtela.so"
	dolib.so "${BUILD_DIR}/libtela_w4a4.so"

	# The codec gazer libraries are a private FFmpeg 5.1 build (libav*.so.59/58/57) that must not
	# be mixed with the system media-video/ffmpeg (newer sonames, GPL build), so they go in a
	# private directory. The CLI (and libtela.so) carry $ORIGIN and look for them beside
	# themselves in the libdir, so the soname links there point at the private directory.
	local gazer_dir="/usr/$(get_libdir)/${PN}/codec_gazer"
	local soname real
	for soname in libavformat libavcodec libavutil; do
		real=$(readlink -f "${T}/codec_gazer/lib/${soname}.so" 2>/dev/null) || continue
		[[ -e ${real} ]] || continue
		insinto "${gazer_dir}"
		doins "${real}"
		fperms 0755 "${gazer_dir}/$(basename "${real}")"
		# The soname the linker recorded in the engine (libavformat.so.59 etc.), read from
		# the library itself so the link matches the FFmpeg 5.1 build.
		dosym "${PN}/codec_gazer/$(basename "${real}")" \
			"/usr/$(get_libdir)/$(LC_ALL=C readelf -d "${real}" | sed -n 's/.*(SONAME).*\[\(.*\)\]/\1/p')"
	done

	# The bundled assets (tokenizer, activation scales) and the parameter presets live under
	# /usr/share/tela, which is where TELA_ASSETS_DIR (passed to CMake) points the engine;
	# preset lookup uses that directory's ../presets too. The public C headers go with the
	# other includes. Installing at /usr/assets would match the source layout but break FHS.
	insinto "/usr/share/${PN}"
	doins -r "${CMAKE_USE_DIR}"/assets
	insinto "/usr/share/${PN}"
	doins -r "${CMAKE_USE_DIR}"/presets
	insinto /usr/include
	doins -r "${CMAKE_USE_DIR}"/include/tela

	# The release root holds the docs; the licence texts (BUSL-1.1 and the codec gazer's
	# LGPL-2.1) are installed by Portage under /usr/share/licenses/${PF}/.
	dodoc "${S}"/README.md
	newdoc "${S}"/THIRD_PARTY_NOTICES.txt THIRD_PARTY_NOTICES.txt
	docinto "${PN}"
	dodoc "${S}"/docs/cli.md "${S}"/docs/refmod.md
	dodoc "${FILESDIR}/README.gentoo"

	# The architecture list the build used, for pkg_postinst to report without re-probing the
	# machine (which may have changed since the build).
	insinto "/usr/share/${PN}"
	doins "${T}/cuda_archs"
}

pkg_postinst() {
	elog "Tela is a bare-metal CUDA inference engine for MiniMax-H3, Ideogram 4.6 and native"
	elog "2D/3D upscaling. Its model weights are not part of this package: 'tela doctor'"
	elog "reports which model files are missing, and the weights are downloaded from Hugging"
	elog "Face with 'huggingface-cli' (or pointed at with TELA_MODELS and COMFYUI_MODELS)."
	elog
	local cuda_archs
	cuda_archs=$(cat "${EROOT}/usr/share/${PN}/cuda_archs" 2>/dev/null)
	if [[ -n ${cuda_archs} ]]; then
		ewarn "The engine was compiled for: ${cuda_archs}. Code for other cards is not"
		ewarn "included; rebuild with a different CMAKE_CUDA_ARCHITECTURES in /etc/portage/env/${PN}"
		ewarn "to target another machine."
		elog
	fi
	elog "'tela serve' runs an OpenAI-compatible HTTP API and has no authentication of its own."
	elog "Bind it to 127.0.0.1 and reach it over SSH port forwarding or a VPN; do not expose"
	elog "it to the public internet."
	elog
	elog "The engine is BUSL-1.1: free for personal, academic and small-business use, but a"
	elog "commercial licence is required above the revenue and hosted-API thresholds in"
	elog "the upstream LICENSE, installed as Tela-BUSL-1.1 under /usr/share/licenses/${PF}/."
}
