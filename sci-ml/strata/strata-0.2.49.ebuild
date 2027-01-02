# Copyright 2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

PYTHON_COMPAT=( python3_{12..14} )
PYTHON_REQ_USE="ssl(+)"
# Upstream builds the engine with CMAKE_BUILD_TYPE=Release (-O3, no -g) and expects that: the binary is
# packaged with a SHA-256 manifest, so it is not stripped after src_install, and a RelWithDebInfo build
# would double the installed size of something Portage cannot shrink.
CMAKE_BUILD_TYPE=Release
# Strata's HIP backend needs the ROCm 7 wave32 compiler stack (gfx1103, gfx115x and gfx120x targets).
ROCM_VERSION="7.0"

inherit cmake cuda multiprocessing python-single-r1 rocm toolchain-funcs

# Up to 0.2.15 the engine built ggml from a llama.cpp checkout pinned in third_party/ggml/VERSION.txt,
# which this ebuild carried as a second distfile. 0.2.16 vendors the very same llama.cpp commit
# (3cf03257f219afbe7334045ff7c6a06ac68c627d) as engine/third_party/strata-ggml, and the picture reader
# became Strata's own tower with no llama.cpp or ggml inside, so the tarball builds offline on its own.

DESCRIPTION="Inference engine and terminal for Qwen3.8-Flash-Next and Qwen3.6-35B-A3B"
HOMEPAGE="https://github.com/Niko1221/Strata"
SRC_URI="https://github.com/Niko1221/Strata/archive/refs/tags/v${PV}.tar.gz -> ${P}.tar.gz"
S="${WORKDIR}/Strata-${PV}"
# Upstream moved the engine, the terminal and its build helpers into their own top-level folders.
ENGINE_S="${S}/engine"
TERMINAL_S="${S}/terminal"
# cmake.eclass looks for CMakeLists.txt in ${S}; since 0.2.16 the top-level project is engine/CMakeLists.txt,
# so point both the configure and the patch hook at it. Without this, src_prepare dies on "Unable to find
# CMakeLists.txt" before anything is built.
CMAKE_USE_DIR="${ENGINE_S}"

LICENSE="MIT"
SLOT="0"
# ~arm64 (the DGX Spark builds) is left out until someone has merged this there: the engine, the
# reader and the component platform key are all in place, but nothing has run it on that hardware.
KEYWORDS="~amd64"
# hy4, inkling, ling32, qwen4, nemochonk, glimmer and dsv41 build the shape engines of the model
# families the terminal's catalogue offers beside the two Qwen families (components strata-hy4,
# strata-inkling, strata-ling32, strata-q4-lite, strata-nemochonk, strata-glimmer and
# strata-dsv41 under <components>/shapes/).
IUSE="+cuda hip +terminal +vision +hy4 +inkling +ling32 +qwen4 +nemochonk +glimmer +dsv41"
REQUIRED_USE="
	?? ( cuda hip )
	hip? ( ${ROCM_REQUIRED_USE} )
	terminal? ( ${PYTHON_REQUIRED_USE} )
"
# The engine component records the SHA-256 of every file and the terminal verifies it at every start;
# stripping (or splitdebug) after src_install would break that check.
RESTRICT="strip"

# The engine links its GPU libraries at run time, so the toolkit and the ROCm stack stay in RDEPEND;
# only their headers are a build-time need.
CUDA_DEP="dev-util/nvidia-cuda-toolkit"
# hy4 pulls in app-arch/zstd because strata-hy4 links the system zstd; the other component
# programs (ling32, q4lite, inkling2) link the vendored decoder instead.
CDEPEND="
	cuda? (
		${CUDA_DEP}:=
		x11-drivers/nvidia-drivers
	)
	hip? (
		dev-util/hip:=
		dev-util/rocminfo
		dev-util/rocm-smi
		sci-libs/hipBLAS[${ROCM_USEDEP}]
		sci-libs/hipBLASLt[${ROCM_USEDEP}]
		sci-libs/rocBLAS[${ROCM_USEDEP}]
	)
	hy4? ( app-arch/zstd )
	terminal? (
		$(python_gen_cond_dep '
			dev-python/jinja2[${PYTHON_USEDEP}]
			dev-python/numpy[${PYTHON_USEDEP}]
			>=dev-python/pillow-12[${PYTHON_USEDEP}]
			dev-python/psutil[${PYTHON_USEDEP}]
			>=dev-python/pyyaml-6.0.3[${PYTHON_USEDEP}]
			dev-python/regex[${PYTHON_USEDEP}]
			>=dev-python/requests-2.34[${PYTHON_USEDEP}]
			>=dev-python/rich-14[${PYTHON_USEDEP}]
			dev-python/textual[${PYTHON_USEDEP}]
			dev-python/tqdm[${PYTHON_USEDEP}]
			>=dev-python/truststore-0.10[${PYTHON_USEDEP}]
			dev-python/zstandard[${PYTHON_USEDEP}]
		')
	)
"
DEPEND="
	${CDEPEND}
	cuda? ( ${CUDA_DEP}:= )
"
RDEPEND="
	${CDEPEND}
	${PYTHON_DEPS}
"
# hipcc is the only compiler that accepts the engine's .cu sources; the terminal is plain Python.
BDEPEND="
	hip? (
		dev-util/hip
		dev-build/rocm-cmake
	)
	terminal? ( ${PYTHON_DEPS} )
"

PATCHES=(
	"${FILESDIR}/redact-portage-managed.patch"
	"${FILESDIR}/package_engine-system-rocblas.patch"
)

src_prepare() {
	# cmake_src_prepare applies PATCHES and then eapply_user, which Portage requires of every
	# src_prepare(). The guard patch makes component-writing commands refuse under Portage; the
	# packaging patch lets system rocBLAS (sci-libs/rocBLAS, --allow-lib) satisfy the RDNA2 Inkling
	# HIP check without bundling a second copy of librocblas.so.
	cmake_src_prepare
}

pkg_setup() {
	use terminal && python-single-r1_pkg_setup
}

# The CUDA architectures the engine is compiled for. A binary without code for the user's card stops
# at startup, so this is the user's choice: CMAKE_CUDA_ARCHITECTURES in /etc/portage/env/strata, or
# CUDAARCHS in make.conf (what CUDA's own tooling reads). Both are honoured; the more specific one wins.
#
# Without either, the engine is built for the NVIDIA cards in the build host, read from the driver.
# That is the only default that is right on an arbitrary machine: any fixed list would suit one host
# and produce a binary that stops on the next one. It ties the result to this host, which is what
# someone building for themselves wants; name the cards to build for another machine.
#
# The value is always a concrete list, never CMake's "native", because the same string also describes
# the package in BUILD.json and a manifest cannot say "native".
cuda_architectures() {
	# Called from src_configure, the reader build and src_install; the fallback notice belongs once,
	# in src_configure, and the three calls must return the same value.
	if [[ -n ${_STRATA_CUDA_ARCHS} ]]; then
		echo "${_STRATA_CUDA_ARCHS}"
		return
	fi

	local archs="${CMAKE_CUDA_ARCHITECTURES:-${CUDAARCHS}}"

	if [[ ${archs} == native || -z ${archs} ]]; then
		local caps
		caps=$(nvidia-smi --query-gpu=compute_cap --format=csv,noheader 2>/dev/null) \
			|| die "no CUDA architecture is configured and nvidia-smi did not answer; set \
CMAKE_CUDA_ARCHITECTURES in /etc/portage/env/${PN}, e.g. \"120-real\""

		# 12.0 -> sm_120; a card whose capability has no matching -real code (an arch newer than the
		# toolkit knows) keeps the PTX as well, which the driver can compile at load time
		local cap
		archs=""
		for cap in ${caps}; do
			archs+="${archs:+;}${cap/./}-real"
		done
		[[ -n ${archs} ]] || die "nvidia-smi reported no compute capability"

		ewarn "No CMAKE_CUDA_ARCHITECTURES or CUDAARCHS is set: building for the cards in this"
		ewarn "machine (${archs}). To build for another machine, name its cards in"
		ewarn "/etc/portage/env/${PN}, e.g. CMAKE_CUDA_ARCHITECTURES=\"86-real\" or"
		ewarn "\"89-real;120-real\"."
	fi

	_STRATA_CUDA_ARCHS=${archs}
	echo "${archs}"
}

# Whether a CUDA architecture list names a target older than sm_75. Upstream's Pascal and Volta
# paths (sm_60, sm_61, sm_70) are an opt-in build behind -DSTRATA_EXPERIMENTAL_SM60=ON and need a
# CUDA 12.x toolkit; CUDA 13 dropped those targets.
cuda_archs_below_75() {
	local arch norm
	for arch in ${1//;/ }; do
		norm=${arch%%-*}
		norm=${norm#sm_}
		norm=${norm#compute_}
		norm=${norm%%[!0-9]*}
		[[ -n ${norm} ]] || continue
		(( 10#${norm} < 75 )) && return 0
	done
	return 1
}

# The component's platform key, as strata_control.targets.host_platform() spells it: the terminal
# only starts a package whose platform matches this machine.
engine_platform() {
	case $(tc-arch) in
		amd64)  echo "linux-x86_64" ;;
		arm64)  echo "linux-aarch64" ;;
		*)      die "${CATEGORY}/${PN} has no engine platform for $(tc-arch)" ;;
	esac
}

engine_version() {
	local ver
	# Upstream's project() line in engine/CMakeLists.txt names the engine build number, not PV: it lags
	# the tag and moves on its own schedule. Read it from the
	# tarball instead of hardcoding it. A second project() line does not exist, but take the first anyway.
	ver=$(sed -n 's/^[[:space:]]*project([^)]*VERSION[[:space:]]*\([0-9][0-9.]*\).*/\1/p' \
		"${ENGINE_S}/CMakeLists.txt" | head -n 1)
	[[ -n ${ver} ]] || die "could not read the engine version from engine/CMakeLists.txt"
	echo "${ver}"
}

src_configure() {
	local mycmakeargs=(
		-DSTRATA_BUILD_TESTS=OFF
		# upstream's release engine is portable: an AVX2 baseline instead of whatever CPU compiled it
		-DSTRATA_PORTABLE=ON
		# 0.2.25's package_engine.py (tools/packaging/elf_check.py) refuses a binary whose RUNPATH names a
		# build-machine folder such as the CUDA toolkit's; the component layout resolves its libraries
		# beside the binary, so the install RPATH is $ORIGIN, exactly as upstream's packaging scripts pass it.
		-DCMAKE_BUILD_WITH_INSTALL_RPATH=ON
		-DCMAKE_SKIP_BUILD_RPATH=OFF
		'-DCMAKE_INSTALL_RPATH=$ORIGIN'
	)
	# 0.2.16 keeps ggml in engine/third_party/strata-ggml and gives the reader no llama.cpp at all, so
	# -DSTRATA_GGML_DIR is left unset: it is the override for a llama.cpp checkout, not a requirement.
	# The strata binary runs both Flash-Next and Qwen3.6, selecting the latter's engine path from the
	# GGUF architecture, so the separate strata-q36 wrapper is not needed in the component.
	#
	# The other model families run on shape engines, separate programs packaged as their own components
	# under components/shapes/<shape>/ (strata_control/shape_engine.py):
	#   hy4     -> strata-hy4     (engine/src/hy4flash, target behind STRATA_BUILD_HY4, CUDA or HIP)
	#   inkling -> strata-inkling (engine/src/inkling2, target ON by default, CUDA or HIP)
	#   ling32  -> strata-ling32  (engine/src/ling32, its own CMake project, CUDA or HIP)
	#   qwen4   -> strata-q4-lite (the main engine rebuilt at the q4_lite geometry; since 0.2.34 it
	#              is the only program in the q4_lite package on every backend, the standalone
	#              host of engine/src/q4lite is no longer built or packaged)
	#   nemochonk -> strata-nemochonk (engine/src/nemochonk, its own CMake project, the ncx
	#              target; on HIP 0.2.36 builds it from engine/src/nemochonk/hip, see
	#              compile_nemochonk)
	#   glimmer -> strata-glimmer (engine/src/glimmer, its own CMake project, CUDA or HIP; the
	#              root project's STRATA_BUILD_GLIMMER option only accepts CUDA, so both backends
	#              use the standalone project as upstream's tools/packaging/glimmer/build.py does)
	#   dsv41   -> strata-dsv41 (engine/src/dsv41, its own CMake project, CUDA or HIP; standalone
	#              as upstream's tools/packaging/dsv41/build.py configures it)
	# STRATA_BUILD_SPLIT (the sFNX split engine, OFF) and STRATA_BUILD_BRIDGE (the .strata-bridge cache
	# translator, a static library and its tests only) stay off; strata_comm (src/comm, expert-parallel
	# dispatch) builds nothing but tests here, the engine includes its header-only planner.
	#
	# 0.2.30 compiles the Q4S expert route into the q4_lite geometry engine with STRATA_Q4S=ON by default,
	# so its `strata` can run the Qwen4 .strata tiers as well; package_engine.py records that by writing
	# the capability word `strata_on_main` into every q4_lite package of this generation, which is what
	# strata_control/qwen4_family.py reads to pick the route. Neither needs an option here.
	mycmakeargs+=(
		-DSTRATA_BUILD_HY4=$(usex hy4)
		-DSTRATA_BUILD_INKLING=$(usex inkling)
		-DSTRATA_BUILD_INKLING2=$(usex inkling)
	)

	if use hip; then
		# cmake/hip_backend.cmake refuses every architecture it does not know, so the list comes from
		# the eclass's USE_EXPAND and never from a probe of the build host.
		mycmakeargs+=(
			-DSTRATA_ENABLE_CUDA=OFF
			-DSTRATA_ENABLE_HIP=ON
			-DCMAKE_HIP_ARCHITECTURES="$(get_amdgpu_flags)"
		)
		export ROCM_TARGET_LST="${T}/rocm-targets.lst"
		printf '%s\n' "${AMDGPU_TARGETS[@]}" > "${ROCM_TARGET_LST}" || die
		rocm_add_sandbox
	elif use cuda; then
		local cuda_archs
		cuda_archs=$(cuda_architectures)
		mycmakeargs+=(
			-DSTRATA_ENABLE_CUDA=ON
			-DSTRATA_ENABLE_HIP=OFF
			# upstream's release default: no llama.cpp MMQ prompt kernels, Strata's own instead
			# (-DSTRATA_MMQ and -DSTRATA_PREFILL_MMQ left the tree in 0.2.16, with llama.cpp's ggml-cuda)
			-DCMAKE_CUDA_ARCHITECTURES="${cuda_archs}"
			# the Hy4-Flash GGUF builds (SQ-64/SQ-96/SQ-128) run inside the main engine with this;
			# upstream's own release script (tools/packaging/build_cuda_linux.sh) turns it on
			-DSTRATA_BUILD_HY4_FLASH=$(usex hy4)
		)
		if cuda_archs_below_75 "${cuda_archs}"; then
			# Upstream refuses targets below sm_75 unless its experimental Pascal/Volta code paths are
			# compiled in. The user asked for such a target (CUDAARCHS or the cards in this machine), so
			# enable it and say that the result is community-supported rather than silently building for
			# a newer card. CUDA 13 cannot compile these targets.
			mycmakeargs+=( -DSTRATA_EXPERIMENTAL_SM60=ON )
			ewarn "CUDA architectures below sm_75 (${cuda_archs}) need Strata's experimental Pascal/Volta"
			ewarn "build; enabling -DSTRATA_EXPERIMENTAL_SM60=ON. This is community-supported and requires"
			ewarn "a CUDA 12.x toolkit."
		fi
		local -x CUDAHOSTCXX="$(cuda_gccdir)"
		# nvcc's host compiler is the newest GCC that CUDA supports, which can be older than the
		# default. Build every C and C++ object with it: otherwise the link mixes its libstdc++
		# with the default GCC's headers and fails on symbols only the newer library has.
		local -x CC="${CUDAHOSTCXX}/gcc" CXX="${CUDAHOSTCXX}/g++"
		cuda_add_sandbox
		addpredict "/dev/char/"
	fi

	# The architecture list the component manifest records: computed once here, from the same value
	# CMake was given, so src_install never has to look at the machine again.
	package_archs=()
	if use hip; then
		package_archs=( "${AMDGPU_TARGETS[@]}" )
	else
		local arch norm arch_list
		arch_list=$(cuda_architectures)
		# ';'-separated (or spaced by hand), so split on both
		for arch in ${arch_list//;/ }; do
			norm=${arch%%-*}
			norm=${norm#sm_}
			norm=${norm#compute_}
			package_archs+=( "sm_${norm}" )
		done
	fi

	# compile_qwen4() reconfigures the same project at the q4_lite geometry; it must get exactly
	# these arguments, so they are kept for it.
	STRATA_ENGINE_CMAKE_ARGS=( "${mycmakeargs[@]}" )

	cmake_src_configure
}

# The plain architecture numbers of the CUDA build ("120" from "120-real"), as the standalone
# component project ling32 takes them.
cuda_arch_numbers() {
	local arch norm out=""
	for arch in ${package_archs[*]//sm_/}; do
		out+="${out:+;}${arch}"
	done
	echo "${out}"
}

# A direct configure+build of one of the standalone component projects (ling32) or of the engine at
# another geometry, the way upstream's packaging scripts do it: cmake_src_configure() would
# reuse BUILD_DIR, so these are invoked directly with the same compiler setup as the engine build.
component_cmake_build() {
	local src="$1" build="$2" target="$3"
	shift 3

	local -x CMAKE_BUILD_TYPE=Release
	if use cuda; then
		local -x CUDAHOSTCXX="$(cuda_gccdir)"
		# the same GCC as the engine (see src_configure)
		local -x CC="${CUDAHOSTCXX}/gcc" CXX="${CUDAHOSTCXX}/g++"
		cuda_add_sandbox
		addpredict "/dev/char/"
	else
		export ROCM_TARGET_LST="${T}/rocm-targets-${target}.lst"
		printf '%s\n' "${AMDGPU_TARGETS[@]}" > "${ROCM_TARGET_LST}" || die
		rocm_add_sandbox
	fi

	cmake -S "${src}" -B "${build}" -G Ninja "$@" || die "configuring ${target} failed"
	cmake --build "${build}" --target "${target}" -j "$(makeopts_jobs)" \
		|| die "building ${target} failed"
}

# The picture reader, terminal/tools/vision/strata-vision: its own CMake project. Up to 0.2.15 it
# linked llama.cpp's mtmd beside the engine's ggml; since 0.2.16 it is Strata's own vision tower
# (tools/vision/own) and builds no llama.cpp or ggml at all. It is built for the same architectures as
# the engine on purpose: a reader carried over from another build dies with "device kernel image is
# invalid" on a card the engine itself handles (#3669), and package_engine.py refuses such a package.
#
# A CUDA build has one reader, strata-vision, which reads on the GPU when started with --gpu and on the
# CPU otherwise. A HIP build has two, exactly as upstream's own packaging ships them: the CPU reader
# strata-vision, which starts on every PC, and strata-vision-hip for the card, which the terminal
# prefers when the HIP runtime loads.
#
# The HIP project renames its single target to strata-vision-hip, so the two readers come from two
# configure runs of the same project (upstream's packaging/build_hip_linux.sh does the same): one with
# the HIP backend on, one with it off.
build_vision_project() {
	local build="$1"
	shift

	# A second configure of a second project: cmake_src_configure() would reuse BUILD_DIR, so this one
	# is invoked directly, the way upstream's packaging/build_*.sh does it.
	local -x CMAKE_BUILD_TYPE=Release
	if use cuda; then
		local -x CUDAHOSTCXX="$(cuda_gccdir)"
		# the same GCC as the engine (see src_configure)
		local -x CC="${CUDAHOSTCXX}/gcc" CXX="${CUDAHOSTCXX}/g++"
	fi

	# -DSTRATA_PORTABLE=ON keeps the reader on an AVX2 baseline, like the engine, instead of the build
	# host's instruction set. No LLAMA_DIR is passed: since 0.2.16 the reader is Strata's own vision tower
	# (tools/vision/own) and the option only reaches the llama.cpp-backed test oracles.
	cmake -S "${TERMINAL_S}/tools/vision" -B "${build}" -G Ninja \
		-DCMAKE_BUILD_TYPE=Release \
		-DSTRATA_PORTABLE=ON \
		"$@" || die "configuring strata-vision (${build##*/}) failed"

	cmake --build "${build}" --target strata-vision -j "$(makeopts_jobs)" \
		|| die "building strata-vision (${build##*/}) failed"
}

compile_vision() {
	local -a archargs=()

	if use hip; then
		export ROCM_TARGET_LST="${T}/rocm-targets-vision.lst"
		printf '%s\n' "${AMDGPU_TARGETS[@]}" > "${ROCM_TARGET_LST}" || die
		rocm_add_sandbox
		archargs=(
			-DSTRATA_VISION_HIP=ON
			-DSTRATA_VISION_HIP_ARCHS="$(get_amdgpu_flags)"
			-DCMAKE_HIP_COMPILER="$(hipconfig -l)/clang++"
		)
	elif use cuda; then
		archargs=( -DSTRATA_VISION_CUDA=ON )
		# The reader is built for the same architectures as the engine: a reader without code for the
		# card dies where the engine runs (#3669), and package_engine.py refuses such a package.
		archargs+=( -DCMAKE_CUDA_ARCHITECTURES="$(cuda_architectures)" )
	fi

	if use cuda; then
		cuda_add_sandbox
		addpredict "/dev/char/"
	fi

	build_vision_project "${WORKDIR}/vision_build" ${archargs[@]+"${archargs[@]}"}

	if use hip; then
		# the CPU fallback: the same project with no GPU backend at all
		build_vision_project "${WORKDIR}/vision_build_cpu" -DSTRATA_VISION_HIP=OFF
	fi
}

# The NemoChonk-Nano-95B-A7B engine (shape "nemochonk", component strata-nemochonk): on CUDA
# engine/src/nemochonk is a standalone CMake project of its own, built the way upstream's
# tools/packaging/nemochonk/build.py does. On HIP since 0.2.36 upstream ships the same ncx runtime
# from the separate engine/src/nemochonk/hip project (CMake dialect "hip", -DNC_HIP_ARCH), because
# the root project's ncx target does not compile as HIP. The program a package holds is the "ncx"
# target, the .strata v3.1 pack runtime (it prints "strata-nemochonk <version>"), staged under that
# name; ncx does not depend on the libcuda/libcublas link of the main engine's geometry.
compile_nemochonk() {
	local src="${ENGINE_S}/src/nemochonk"
	local -a args=(
		-DCMAKE_BUILD_TYPE=Release
		-DNCX_FLEET_RPATH=OFF
		-DCMAKE_BUILD_WITH_INSTALL_RPATH=ON
		-DCMAKE_SKIP_BUILD_RPATH=OFF
		'-DCMAKE_INSTALL_RPATH=$ORIGIN'
	)
	if use cuda; then
		local archs
		archs=$(cuda_architectures)
		args+=( -DCMAKE_CUDA_ARCHITECTURES="${archs}" )
	else
		# 0.2.36 builds the Linux HIP package from engine/src/nemochonk/hip; the standalone project
		# takes the amdgpu_targets_* selection as given and names its output strata-nemochonk.
		src="${ENGINE_S}/src/nemochonk/hip"
		args+=(
			-DNC_HIP_ARCH="$(get_amdgpu_flags)"
			-DCMAKE_HIP_COMPILER="$(hipconfig -l)/clang++"
		)
	fi
	component_cmake_build "${src}" "${WORKDIR}/nemochonk_build" ncx "${args[@]}"
}

# The Meta Muse-Glimmer 1.5 30B engine (shape "glimmer", component strata-glimmer): a standalone
# CMake project in engine/src/glimmer. The root project's STRATA_BUILD_GLIMMER option requires
# native CUDA, so HIP builds the same standalone project directly, as upstream's
# tools/packaging/glimmer/build.py does. The program is strata-glimmer and carries its own vision
# reader; no strata-vision is packaged with it.
compile_glimmer() {
	local -a args=(
		-DCMAKE_BUILD_TYPE=Release
		-DGLIMMER_VERSION="$(engine_version)"
		-DSTRATA_BUILD_TESTS=OFF
		-DCMAKE_BUILD_WITH_INSTALL_RPATH=ON
		-DCMAKE_SKIP_BUILD_RPATH=OFF
		'-DCMAKE_INSTALL_RPATH=$ORIGIN'
	)
	if use cuda; then
		args+=(
			-DSTRATA_ENABLE_CUDA=ON
			-DCMAKE_CUDA_ARCHITECTURES="$(cuda_architectures)"
		)
	else
		args+=(
			-DSTRATA_ENABLE_HIP=ON
			-DCMAKE_HIP_ARCHITECTURES="$(get_amdgpu_flags)"
			-DCMAKE_HIP_COMPILER="$(hipconfig -l)/clang++"
		)
	fi
	component_cmake_build "${ENGINE_S}/src/glimmer" "${WORKDIR}/glimmer_build" strata-glimmer "${args[@]}"
}

# The DeepSeek-V4.1-Flash-1214 engine (shape "dsv41", component strata-dsv41): a standalone CMake
# project in engine/src/dsv41, configured directly on CUDA or HIP as upstream's
# tools/packaging/dsv41/build.py does. The program is strata-dsv41 and carries its own vision
# reader; no strata-vision is packaged with it.
compile_dsv41() {
	local -a args=(
		-DCMAKE_BUILD_TYPE=Release
		-DSTRATA_BUILD_TESTS=OFF
		-DSTRATA_BUILD_ID="gentoo-${PF}"
		-DCMAKE_BUILD_WITH_INSTALL_RPATH=ON
		-DCMAKE_SKIP_BUILD_RPATH=OFF
		'-DCMAKE_INSTALL_RPATH=$ORIGIN'
	)
	if use cuda; then
		args+=(
			-DSTRATA_ENABLE_CUDA=ON
			-DCMAKE_CUDA_ARCHITECTURES="$(cuda_architectures)"
		)
	else
		args+=(
			-DSTRATA_ENABLE_HIP=ON
			-DSTRATA_ENABLE_CUDA=OFF
			-DCMAKE_HIP_ARCHITECTURES="$(get_amdgpu_flags)"
			-DCMAKE_HIP_COMPILER="$(hipconfig -l)/clang++"
		)
	fi
	component_cmake_build "${ENGINE_S}/src/dsv41" "${WORKDIR}/dsv41_build" strata-dsv41 "${args[@]}"
}

# The Ling-3.2-Air engine, engine/src/ling32: a standalone CMake project (STRATA_BUILD_LING32 only
# add_subdirectory()s it). Mirrors upstream's tools/packaging/ling32/build_linux.sh: vendored zstd (a
# release package must not need libzstd.so.1), $ORIGIN RPATH, and for CUDA the engine's architectures
# as -real plus the last one as -virtual PTX.
compile_ling32() {
	local -a args=(
		-DCMAKE_BUILD_TYPE=Release
		-DLING32_VENDORED_ZSTD=ON
		-DCMAKE_BUILD_WITH_INSTALL_RPATH=ON
		-DCMAKE_SKIP_BUILD_RPATH=OFF
		'-DCMAKE_INSTALL_RPATH=$ORIGIN'
	)
	if use cuda; then
		local archs last
		archs=$(cuda_architectures)
		last=$(cuda_arch_numbers); last=${last##*;}
		args+=( -DLING32_CUDA=ON "-DLING32_CUDA_ARCH=${archs};${last}-virtual" )
	else
		args+=( -DLING32_HIP=ON "-DLING32_HIP_ARCH=$(get_amdgpu_flags)" )
	fi
	component_cmake_build "${ENGINE_S}/src/ling32" "${WORKDIR}/ling32_build" strata-ling32 "${args[@]}"
}

# The Qwen4-35B-A3B component (strata_control/qwen4_family.py) is the main engine rebuilt at the
# q4_lite geometry. Since 0.2.32 (CUDA) and 0.2.34 (HIP) that is the only program its package holds:
# every Qwen4 .strata tier runs on it and package_engine.py refuses the standalone host
# strata-q4-lite in every package (Q4LITE_PACKAGE_BACKENDS is empty). engine/CMakeLists.txt does not
# build the engine at that geometry, so it comes from its own configure run, mirroring
# tools/packaging/build_cuda_linux.sh's and build_hip_linux.sh's SHAPE=q4_lite path.
compile_qwen4() {
	local rpath=(
		-DCMAKE_BUILD_WITH_INSTALL_RPATH=ON
		-DCMAKE_SKIP_BUILD_RPATH=OFF
		'-DCMAKE_INSTALL_RPATH=$ORIGIN'
	)
	local -a extra=()

	if use cuda; then
		# upstream's build_cuda_linux.sh q4_lite gate: Linux q4_lite CUDA packages build with a
		# 128-row verify/batch window and package_engine records verify_max_t=128 for KQP defaults.
		extra+=( -DSTRATA_WINDOW_MAX_T=128 )
	elif use hip; then
		# upstream's build_hip_linux.sh enables STRATA_HALO_Q4_BUILD for q4_lite packages covering
		# gfx1151 (Strix Halo); qwen4_family.py now defaults STRATA_HALO_Q4 on for that card.
		local hip_archs
		hip_archs=" $(get_amdgpu_flags | tr ';' ' ') "
		if [[ ${hip_archs} == *" gfx1151 "* ]]; then
			extra+=( -DSTRATA_HALO_Q4_BUILD=ON )
		fi
	fi

	# the main engine at the q4_lite geometry
	component_cmake_build "${ENGINE_S}" "${WORKDIR}/q4lite_engine_build" strata \
		"${STRATA_ENGINE_CMAKE_ARGS[@]}" "${rpath[@]}" "${extra[@]}" -DSTRATA_GEOMETRY=q4_lite
}

src_compile() {
	# The default target also carries the parity and benchmark programs the terminal never starts.
	# Up to 0.2.15 the HIP backend split its engine into strata plus strata-device; 0.2.16 links it into
	# one strata binary for both backends, so a second target would no longer exist.
	cmake_build strata

	# the shape engines that are targets of the main project
	use hy4 && cmake_build strata-hy4
	use inkling && cmake_build strata-inkling

	use ling32 && compile_ling32
	use qwen4 && compile_qwen4
	use nemochonk && compile_nemochonk
	use glimmer && compile_glimmer
	use dsv41 && compile_dsv41

	use vision && compile_vision
}

# The component folder holds one directory per engine, <version>-<platform>-<backend>/, holding the
# binaries, BUILD.json and engine-component.json (schema 2: the SHA-256 and size of every file, the
# architecture list, the oldest driver, the build id). Strata resolves and verifies it at every start,
# so the packaging helper upstream ships is what builds it, and this ebuild only has to name the
# libraries that come from the GPU driver or the ROCm packages instead of being bundled.
#
# package_engine <shape|-> <stage> <arches...>
# The main engine ("-") goes to components/engine/; a shape engine goes to
# components/shapes/<shape>/engine/ with "shape" in its manifest, which is where
# strata_control/shape_engine.py looks for it (a shape package never replaces the Strata engine).
package_engine() {
	local shape="$1" stage="$2"
	shift 2
	local -a arches=( "$@" )
	local backend arch_json out
	backend=$(usex hip hip cuda)

	if [[ ${shape} == - ]]; then
		out="${ED}/usr/lib/${PN}/components/engine"
	else
		out="${ED}/usr/lib/${PN}/components/shapes/${shape}/engine"
	fi

	# The reader, if staged, and the architectures it was built for: package_engine.py refuses a CUDA
	# package whose reader does not cover the engine's architectures, so BUILD.json records
	# vision_archs. Only the main engine and the q4_lite shape carry a reader: the custom shape runners
	# (hy4, inkling2, ling32) read pictures inside their own program.
	local vision_json=""
	if [[ -f ${stage}/strata-vision ]]; then
		vision_json=", \"vision_archs\": \"$(printf '%s;' "${arches[@]}" | sed 's/;$//')\""
	fi

	# 0.2.34's KQP defaults (serve/kqp_default.py) are turned on for a package only when its
	# BUILD.json records the drafter-graph fix of the source it was built from: upstream's build
	# scripts ask tools/packaging/kqp_fix.py, which reads the fix out of the code, never a flag.
	# The marker belongs to the main engine and to the q4_lite shape, which is the same engine at
	# another geometry; a custom shape runner has no such route.
	local kqp_json="" kqp
	if [[ ${shape} == - || ${shape} == q4_lite ]]; then
		kqp=$(python3 -I "${S}/tools/packaging/kqp_fix.py" "${backend}" --repo "${S}") || die
		[[ -z ${kqp} ]] || kqp_json=", \"kqp_fix\": ${kqp}"
	fi

	# build_cuda_linux.sh and build_hip_linux.sh also write verify_max_t and kv_stream_chunk_guard
	# from `strata --build-info` into BUILD.json: kqp_default.py's KQP default refuses an NVIDIA or
	# B70 package whose verify_max_t key is missing. Compute the exact CMake STRATA_VERIFY_MAX_T
	# value without executing the target binary (compile_qwen4 passes STRATA_WINDOW_MAX_T=128 on
	# CUDA; the default "auto" is 8 on CUDA, and 64 on a gfx1200/gfx1201-only HIP build with
	# gfx1201 present, else 16 on HIP; STRATA_BW_Q4_BUILD is OFF by default).
	local window_json=""
	if [[ ${shape} == - || ${shape} == q4_lite ]]; then
		local wmax a all_gfx12=yes has_gfx1201=no
		if [[ ${shape} == q4_lite ]] && use cuda; then
			wmax=128
		elif use hip; then
			wmax=16
			for a in "${arches[@]}"; do
				[[ ${a} == gfx1201 ]] && has_gfx1201=yes
				[[ ${a} == gfx1200 || ${a} == gfx1201 ]] || all_gfx12=no
			done
			if [[ ${has_gfx1201} == yes && ${all_gfx12} == yes ]]; then
				wmax=64
			fi
		else
			wmax=8
		fi
		window_json=", \"verify_max_t\": ${wmax}, \"kv_stream_chunk_guard\": true"
	fi

	# 0.2.35 adds NemoChonk. Its BUILD.json is what upstream's tools/packaging/nemochonk/build.py
	# writes (backend, variant, shape, platform, the CMake arch list and the manifest arch words,
	# toolkit, cmake_dialect); the "archs" word is the CMake list string there, not the JSON array
	# the other components use. CUDA uses the "pr" dialect and the toolkit major the target list
	# needs: cuda13 for sm_75 and newer, cuda12 for the Pascal / Volta targets below sm_75 that
	# only CUDA 12 compiles. HIP since 0.2.36 uses the separate engine/src/nemochonk/hip project
	# (dialect "hip"); the ebuild builds one package over the selected amdgpu_targets_* list, so
	# it carries no upstream card-family variant.
	arch_json=$(printf '"%s", ' "${arches[@]}")
	local arch_field="\"archs\": [${arch_json%, }]"
	local nemo_json=""
	if [[ ${shape} == nemochonk ]]; then
		local toolkit variant word cmake_archs dialect="pr"
		cmake_archs=""
		if use hip; then
			toolkit="rocm"
			variant=""
			dialect="hip"
			for word in "${arches[@]}"; do
				cmake_archs+="${cmake_archs:+;}${word}"
			done
		elif cuda_archs_below_75 "$(cuda_architectures)"; then
			toolkit="cuda12"
			variant="${toolkit}"
			cmake_archs=$(cuda_arch_numbers)
		else
			toolkit="cuda13"
			variant="${toolkit}"
			# sm_90a and sm_120a: the architecture-specific feature set Hopper and Blackwell
			# targets get in upstream's build.py (75;86;89;90a;120a); the package manifest
			# records the plain sm_N the terminal matches cards against
			for word in $(cuda_arch_numbers | tr ';' ' '); do
				case ${word} in
					90|100|120) word+="a" ;;
				esac
				cmake_archs+="${cmake_archs:+;}${word}"
			done
		fi
		arch_field="\"archs\": \"${cmake_archs}\""
		local nemo_archs
		nemo_archs=$(printf '"%s", ' "${arches[@]}")
		nemo_json=",
	 \"backend\": \"${backend}\",
	 \"variant\": \"${variant}\",
	 \"shape\": \"nemochonk\",
	 \"platform\": \"$(engine_platform)\",
	 \"model_family\": \"nemochonk-nano-95b-a7b\",
	 \"toolkit\": \"${toolkit}\",
	 \"cmake_dialect\": \"${dialect}\",
	 \"manifest_archs\": [${nemo_archs%, }],
	 \"ptx_mxf4\": false"
	fi
	cat > "${stage}/BUILD.json" <<-EOF || die
	{
	 "version": "$(engine_version)",
	 "source": "Gentoo sci-ml/strata-${PV}",
	 "portable": true,
	 ${arch_field}${vision_json}${kqp_json}${window_json}${nemo_json}
	}
	EOF

	# The engine links its GPU libraries from RDEPEND; the helper refuses a package that imports
	# something neither bundled nor owned by the OS or a driver, so they are named explicitly.
	local -a allow=( --allow-lib libcuda.so.1 --allow-lib libnvidia-ml.so.1 )
	local lib bin
	while read -r lib; do
		case ${lib} in
			libamdhip64.so.*|libamd_comgr.so.*|libhsa-runtime64.so.*|libhipblas.so.*|libhipblaslt.so.*|libhiprtc.so.*|librocblas.so.*)
				allow+=( --allow-lib "${lib}" ) ;;
			libcudart.so.*|libcublas.so.*|libcublasLt.so.*|libcufft.so.*|libcurand.so.*|libcusparse.so.*|libcusolver.so.*|libnvrtc.so.*|libnvJitLink.so.*)
				allow+=( --allow-lib "${lib}" ) ;;
			# strata-hy4 links the system zstd (app-arch/zstd); ling32, q4lite and inkling2 use the
			# vendored decoder instead
			libzstd.so.*)
				allow+=( --allow-lib "${lib}" ) ;;
			# strata-inkling is built with -fopenmp; libgomp is part of the GCC runtime every
			# Gentoo system has (upstream bundles it with collect_libs.py instead)
			libgomp.so.*)
				allow+=( --allow-lib "${lib}" ) ;;
			# ROCm's own runtime libraries (librocm_sysdeps_*, libLLVM, libamd_comgr_loader) come
			# from the dev-util/hip stack in CDEPEND; allow the sysdeps their dependencies need
			libnuma.so.*|libdrm.so.*|libelf.so.*|libudev.so.*|libatomic.so.*|libbz2.so.*|liblzma.so.*|libz.so.*|libzstd.so.*|libLLVM.so.*|libamd_comgr_loader.so.*)
				allow+=( --allow-lib "${lib}" ) ;;
		esac
	done < <(
		for bin in "${stage}"/*; do
			[[ -f ${bin} && -x ${bin} ]] || continue
			readelf -d "${bin}" | sed -n 's/.*(NEEDED).*\[\(.*\)\]/\1/p'
		done | sort -u
	)

	local -a archargs=()
	local arch
	for arch in "${arches[@]}"; do
		archargs+=( --arch "${arch}" )
	done

	# A HIP package of the main engine or of the q4_lite shape must record which hipBLASLt it was built
	# against: the terminal matches its tuning tables on that number and refuses a package without it
	# (package_engine.py checks this for every shape that is not a custom runner). Upstream reads
	# <rocm>/include/hipblaslt/hipblaslt-version.h, but hipBLASLt installs the header flat as
	# <prefix>/include/hipblaslt-version.h, so the number is taken from there and passed as --version.
	# The tables themselves come from tools/hip in the source tree; an architecture without one for
	# this version keeps plain hipBLAS, which stage_tuning.py reports.
	if use hip && [[ ${shape} == - || ${shape} == q4_lite ]]; then
		local hdr="${ESYSROOT}/usr/include/hipblaslt-version.h"
		[[ -f ${hdr} ]] || die "hipBLASLt headers are missing (${hdr}); sci-libs/hipBLASLt is a dependency"

		local -a ver=( 0 0 0 )
		local comp
		for comp in MAJOR MINOR PATCH; do
			local v
			v=$(sed -n "s/^#define[[:space:]]*HIPBLASLT_VERSION_${comp}[[:space:]]\+\([0-9]\+\).*/\1/p" "${hdr}")
			[[ -n ${v} ]] || die "could not read HIPBLASLT_VERSION_${comp} from ${hdr}"
			case ${comp} in
				MAJOR) ver[0]=${v} ;;
				MINOR) ver[1]=${v} ;;
				PATCH) ver[2]=${v} ;;
			esac
		done
		local ver_num=$(( ver[0] * 100000 + ver[1] * 100 + ver[2] ))
		einfo "hipBLASLt ${ver[0]}.${ver[1]}.${ver[2]} (${ver_num})"

		python3 -I "${S}/tools/packaging/stage_tuning.py" \
			--stage "${stage}" \
			--archs "${arches[*]}" \
			--version "${ver_num}" \
			--tables "${TERMINAL_S}/tools/hip" || die
	fi

	# A package without the reader answers text only; package_engine.py says so itself when --src has no
	# strata-vision, so --no-picture-reader is not needed either way.
	# The packaging helpers stay at the top level (tools/packaging/) while the terminal's modules moved to
	# terminal/tools/, so the two paths in this function deliberately differ.
	local -a shapeargs=()
	if [[ ${shape} != - ]]; then
		shapeargs+=( --shape "${shape}" )
		# package_engine.py names the entrypoint of a custom shape (hy4, inkling2, ling32,
		# nemochonk, glimmer, dsv41) itself; 0.2.34's q4_lite package holds the main engine
		# alone, so no second program is named here.
		[[ ${shape} == nemochonk ]] && shapeargs+=( --entrypoint strata-nemochonk )
		# The glimmer and dsv41 packages carry the upstream NOTICE for the model and runtime,
		# as their verify_pkg.py expects it under licenses/.
		[[ ${shape} == glimmer || ${shape} == dsv41 ]] && shapeargs+=( --include 'licenses/*' )
	fi
	python3 -I "${S}/tools/packaging/package_engine.py" \
		--src "${stage}" \
		--backend "${backend}" \
		--version "$(engine_version)" \
		--platform "$(engine_platform)" \
		--out "${out}" \
		--build-id "gentoo-${PF}" \
		"${shapeargs[@]}" "${archargs[@]}" "${allow[@]}" || die
}

# Stage the picture reader into a component's stage folder, when it was built.
stage_vision() {
	local stage="$1"
	use vision || return 0
	if use hip; then
		# the HIP project names its single target strata-vision-hip; the CPU reader is the second run
		cp "${WORKDIR}/vision_build/bin/strata-vision-hip" "${stage}/" || die
		cp "${WORKDIR}/vision_build_cpu/bin/strata-vision" "${stage}/" || die
	else
		cp "${WORKDIR}/vision_build/bin/strata-vision" "${stage}/" || die
	fi
}

install_terminal() {
	# The terminal is the layout tools/packaging/package_terminal.py builds, minus the private
	# interpreter: the installed Python runs it. Everything it resolves is relative to the folder holding
	# strata.py, so the source tree upstream calls terminal/ is installed as the root.
	local root="/usr/share/${PN}"
	local mod

	pushd "${TERMINAL_S}" >/dev/null || die

	insinto "${root}"
	doins strata.py requirements.txt requirements-monitor.txt

	for mod in strata_cli strata_control serve; do
		insinto "${root}/${mod}"
		doins -r "${mod}/."
		# the API server's tests are shipped upstream but never run from an installed copy
		rm -f "${ED}${root}/${mod}"/test_*.py || die
	done

	# The install root is on sys.path, so `tools` resolves as a namespace package (tools/ has no
	# __init__.py upstream). Keep tools/packaging/package_terminal.py's TOOLS_SUBSET complete:
	# download_source.py is imported as `from tools import download_source` by update_cmd.py,
	# updater.py, feed.py, pictures.py and drafting_fetch.py. gguf_reader, strata_tokenizer and
	# dflash2_pack are imported by installed strata_control modules.
	insinto "${root}/tools"
	# nemochonk_tokenizer.py, hy4_tokenizer.py and inkling_tokenizer.py are selected by name from
	# serve/server.py (__import__) to extract missing serve tokenizers; inkling_tokenizer.py is also
	# imported as `from tools import inkling_tokenizer` by strata_manifest.read_header(), which runs
	# from strata_control/models.py and ling32_family.py. ling32_tokenizer.py additionally imports
	# the unpackaged `tokenizers` Python package and is left out (server.py catches the failed import).
	doins tools/gguf_reader.py tools/strata_tokenizer.py tools/dflash2_pack.py \
		tools/nemochonk_tokenizer.py tools/download_source.py \
		tools/hy4_tokenizer.py tools/inkling_tokenizer.py
	insinto "${root}/ref"
	doins ref/load.py

	insinto "${root}/data"
	# hy4-sources.json (0.2.18), inkling-sources.json (0.2.20), ling32-sources.json (0.2.25) and
	# qwen4-sources.json (0.2.26) carry the download bases that strata_control/hy4_family.py,
	# inkling_family.py, ling32_family.py and qwen4_family.py read: without them those families offer only
	# model files that are already on disk. ling32-ranks.json (0.2.25) is the per-rank byte table
	# ling32_fit.py plans with. draft_vocab_arabic.bin (0.2.20) is one of the drafter vocabularies that
	# strata_control/drafting.py selects by the computer's language.
	# qwen4_strp_ranks.bin (0.2.29) carries the calibrated Qwen4 STRP profile that qwen4_family.py
	# uses on Strix Halo; expert-profile-sycl.bin is the Intel profile selected by Windows Arc adoption.
	# nemochonk-sources.json and nemochonk-chat_template.jinja (0.2.35) belong to the NemoChonk family:
	# nemochonk_family.py reads the sources (its release switch is the "released" word there) and
	# serve/server.py falls back to the bundled chat template when the tokenizer folder has none.
	# glimmer-sources.json (0.2.38) is the release switch and source table of the Muse-Glimmer family;
	# dsv41-sources.json (0.2.39) is the same for DeepSeek-V4.1-Flash-1214.
	doins data/gguf_fingerprints.json data/hy4-sources.json data/inkling-sources.json \
		data/ling32-sources.json data/ling32-ranks.json data/qwen4-sources.json data/qwen4_strp_ranks.bin \
		data/nemochonk-sources.json data/nemochonk-chat_template.jinja data/glimmer-sources.json \
		data/dsv41-sources.json \
		data/draft_vocab.bin data/draft_vocab_arabic.bin data/draft_vocab_cyrillic.bin \
		data/draft_vocab_en.bin data/draft_vocab_fr.bin data/draft_vocab_latin.bin \
		data/expert-profile.bin data/expert-profile-coder.bin data/expert-profile-sycl.bin

	# setup.py reads the experimental speed-projection control vector from the install root
	# (ESP_VECTOR = data/experimental-speed-projection/...); it is off unless asked for, but the files have
	# to be there for the option to work at all.
	doins -r data/experimental-speed-projection

	# drafting_fetch.provide_licence() copies this Apache-2.0 text and the "modified by Strata"
	# notice beside the tuned drafter it fetches, resolving it from the install root. Upstream's
	# package_terminal.py PAYLOAD omits it, so it is added here: the tuned drafter is Apache-2.0
	# and is redistributed with that attribution.
	doins -r data/dflash2-tuned

	insinto "${root}/bench/prompts"
	doins -r bench/prompts/standard-v1

	# strata_cli.version() reads these; an installed terminal reports the engine build it was merged with
	echo "$(engine_version)" > "${T}/VERSION" || die
	echo "gentoo-${PF}" > "${T}/COMMIT" || die
	insinto "${root}"
	doins "${T}/VERSION" "${T}/COMMIT"

	# The launcher is a POSIX shell script that finds an interpreter and execs strata.py, so it keeps
	# its #!/bin/sh: python_fix_shebang is for Python scripts and refuses any other shebang. The
	# modules themselves are byte-compiled below.
	exeinto /usr/bin
	newexe "${FILESDIR}/${PN}-launcher.sh" ${PN}

	popd >/dev/null || die
	python_optimize "${ED}${root}"

	# The terminal resolves its modules, its web assets and tools/ from the folder holding strata.py.
	# It is installed under /usr/share, so the launcher points at it there; nothing else claims that
	# path, and the engine's component folder below /usr/lib/${PN} stays a real directory.
	dosym "../../share/${PN}" "/usr/lib/${PN}/terminal"
}

src_install() {
	# package_archs was filled in src_configure from the same list the engine and the reader were
	# built with, so BUILD.json's archs and vision_archs describe what was compiled, not a guess.
	local stage="${T}/engine-stage"
	mkdir -p "${stage}" || die
	cp "${BUILD_DIR}/strata" "${stage}/" || die
	stage_vision "${stage}"
	package_engine - "${stage}" "${package_archs[@]}"

	# The shape engines of the other model families, each its own component under
	# components/shapes/<shape>/ (strata_control/shape_engine.py resolves them there). The custom
	# runners carry no reader; q4_lite carries the same reader as the main engine and, since
	# 0.2.34, the main engine alone (no backend holds strata-q4-lite any more).
	if use hy4; then
		stage="${T}/hy4-stage"
		mkdir -p "${stage}" || die
		cp "${BUILD_DIR}/strata-hy4" "${stage}/" || die
		package_engine hy4 "${stage}" "${package_archs[@]}"
	fi
	if use inkling; then
		stage="${T}/inkling-stage"
		mkdir -p "${stage}" || die
		# the target lives in the src/inkling2 subdirectory of the build tree
		cp "${BUILD_DIR}/src/inkling2/strata-inkling" "${stage}/" || die
		package_engine inkling2 "${stage}" "${package_archs[@]}"
	fi
	if use ling32; then
		stage="${T}/ling32-stage"
		mkdir -p "${stage}" || die
		cp "${WORKDIR}/ling32_build/strata-ling32" "${stage}/" || die
		package_engine ling32 "${stage}" "${package_archs[@]}"
	fi
	if use qwen4; then
		stage="${T}/q4lite-stage"
		mkdir -p "${stage}" || die
		cp "${WORKDIR}/q4lite_engine_build/strata" "${stage}/" || die
		stage_vision "${stage}"
		package_engine q4_lite "${stage}" "${package_archs[@]}"
	fi
	if use nemochonk; then
		stage="${T}/nemochonk-stage"
		mkdir -p "${stage}" || die
		# the component's entrypoint is strata-nemochonk; the CUDA target is named ncx, while the
		# HIP project sets OUTPUT_NAME strata-nemochonk on its ncx target
		if use hip; then
			cp "${WORKDIR}/nemochonk_build/strata-nemochonk" "${stage}/strata-nemochonk" || die
		else
			cp "${WORKDIR}/nemochonk_build/ncx" "${stage}/strata-nemochonk" || die
		fi
		chmod 0755 "${stage}/strata-nemochonk" || die
		package_engine nemochonk "${stage}" "${package_archs[@]}"
	fi
	if use glimmer; then
		stage="${T}/glimmer-stage"
		mkdir -p "${stage}/licenses" || die
		cp "${WORKDIR}/glimmer_build/strata-glimmer" "${stage}/" || die
		cp "${S}/LICENSE" "${stage}/licenses/LICENSE-strata.txt" || die
		cp "${S}/tools/packaging/glimmer/NOTICE-glimmer.txt" \
			"${stage}/licenses/NOTICE-glimmer.txt" || die
		package_engine glimmer "${stage}" "${package_archs[@]}"
	fi
	if use dsv41; then
		stage="${T}/dsv41-stage"
		mkdir -p "${stage}/licenses" || die
		cp "${WORKDIR}/dsv41_build/strata-dsv41" "${stage}/" || die
		cp "${S}/LICENSE" "${stage}/licenses/LICENSE-strata.txt" || die
		cp "${S}/tools/packaging/dsv41/NOTICE-dsv41.txt" \
			"${stage}/licenses/NOTICE-dsv41.txt" || die
		package_engine dsv41 "${stage}" "${package_archs[@]}"
	fi

	use terminal && install_terminal

	dodoc README.md
	docinto "${PN}"
	dodoc docs/AMD_HIP.md docs/INSTALL.md docs/MANAGEMENT_PROTOCOL.md docs/TERMINAL_LAUNCH.md
	dodoc "${FILESDIR}/README.gentoo"
}

pkg_postinst() {
	if use hip; then
		elog "The engine was built for: ${AMDGPU_TARGETS[*]}."
		elog
	fi
	elog "Run 'strata launch' to pick and download a model, or 'strata serve' for the"
	elog "OpenAI/Anthropic-compatible API on localhost. Models and run configs live in the"
	elog "calling user's ~/.local/share/strata."
	elog
	elog "The engine runs Qwen3.8-Flash-Next and Qwen3.6-35B-A3B. 'strata launch'"
	elog "offers their supported quantizations, and 'strata models import' refuses"
	elog "unsupported GGUF files, naming llama-server instead. Use"
	elog "sci-misc/llama-cpp from guru for models of another family or size."
	if use terminal; then
		local -a families=()
		use hy4 && families+=( "Tencent Hy4-Flash (strata-hy4)" )
		use inkling && families+=( "Thinking Machines Inkling-2-Mini (strata-inkling)" )
		use ling32 && families+=( "Ling-3.2-Air (strata-ling32)" )
		use qwen4 && families+=( "Qwen4-35B-A3B (strata-q4-lite)" )
		use nemochonk && families+=( "Mistral 5 Nano NemoChonk-Nano-95B-A7B (strata-nemochonk)" )
		use glimmer && families+=( "Meta Muse-Glimmer 1.5 30B (strata-glimmer)" )
		use dsv41 && families+=( "DeepSeek-V4.1-Flash-1214 (strata-dsv41)" )
		if [[ ${families[@]} ]]; then
			elog
			elog "The model list also shows families whose engines are separate components,"
			elog "installed here as shape components under /usr/lib/${PN}/components/shapes:"
			local family
			for family in "${families[@]}"; do
				elog "  ${family}"
			done
		fi
		if use hy4 && use cuda; then
			elog
			elog "The main engine also carries the Hy4-Flash GGUF support (SQ-64/SQ-96/SQ-128),"
			elog "which upstream's own release build enables (STRATA_BUILD_HY4_FLASH)."
		fi
		local -a missing=()
		use hy4 || missing+=( hy4 )
		use inkling || missing+=( inkling )
		use ling32 || missing+=( ling32 )
		use qwen4 || missing+=( qwen4 )
		use nemochonk || missing+=( nemochonk )
		use glimmer || missing+=( glimmer )
		use dsv41 || missing+=( dsv41 )
		if [[ ${missing[@]} ]]; then
			elog
			ewarn "USE flags disabled: ${missing[*]} - the terminal still lists those model"
			ewarn "families, but starting one reports that its engine is not installed."
		fi
	fi
	elog
	elog "The engine is a system component under /usr/lib/${PN}/components,"
	elog "upgraded with Portage. 'strata install' and 'strata update' refuse to run and name"
	elog "Portage instead; export STRATA_PACKAGE_MANAGED=0 with a writable"
	elog "STRATA_COMPONENTS_DIR to run a per-user engine."
	if ! use terminal; then
		elog
		elog "USE=\"-terminal\" is set: only the engine component was installed."
	fi
	if ! use vision; then
		elog
		ewarn "USE=\"-vision\" is not set: the package carries no picture reader"
		ewarn "(strata-vision), so Strata answers text only."
	fi
}
