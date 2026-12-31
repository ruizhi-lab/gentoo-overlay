---
name: strata
description: Gentoo overlay packaging rules for sci-ml/strata, including version bumps, shape-engine USE flags, CUDA/HIP builds, component packaging, and the Portage-managed guard patch. Use whenever editing sci-ml/strata.
---

# Strata packaging notes

- Package location: `sci-ml/strata` (inference engine plus a Python terminal and
  API server). Keep `RESTRICT="strip"` and `splitdebug` disabled: upstream's
  component manifest records the SHA-256 of every installed file, and rewriting
  binaries afterwards makes the terminal refuse to start them.
- Follow upstream **tags**, not the GitHub release list: upstream sometimes ships
  tag-only patch releases newer than the latest release notes. The `github` entry
  in `.github/scripts/check-updates.sh` compares releases, so its silence does not
  prove the tag list has nothing newer.
- On every bump, dry-run all `PATCHES` with `patch -p1 --fuzz=0 --dry-run` against
  the new release tarball: drop entries merged upstream from `PATCHES` and
  delete their files, and re-derive line offsets of still-needed patches that
  only apply with offsets so `eapply` applies cleanly.

## What to re-check on every bump

- **Engine version vs PV**: the component manifest version comes from
  `project(strata VERSION ...)` in `engine/CMakeLists.txt` (the ebuild's
  `engine_version()` reads it from source), not from PV. Never hardcode it.
- **Catalogue families and shape components**: list
  `terminal/strata_control/*_family.py` and read `SHAPE` and `COMPONENT`, plus
  `terminal/data/*-sources.json` and any sibling data files the family module or
  installed terminal loads. Each new shape engine needs a USE flag, build logic,
  and a `package_engine.py --shape` call; with its USE flag off the terminal may
  list the family as not installed, which is intended. Keep ebuild comments,
  `metadata.xml` and `files/README.gentoo` in sync with what is built.
- **Data and tool file set**: use `tools/packaging/package_terminal.py` as the
  authoritative list for the terminal payload and `TOOLS_SUBSET`, and cross-check
  runtime string lookups (`__import__`, dynamically built paths). Install runtime
  data files actually read by the installed terminal; exclude `test_*.py`,
  test-only data (such as `settings-register.json`), and Rust native helpers
  (`STRATA_NATIVE_HELPERS`, off by default). Files used only by uninstalled
  `tools/` scripts or `setup.py` stay out, but do install data read from the
  install root (e.g. control vectors, rank/profile tables, chat templates).
- **Python and C dependencies**: compare the terminal's requirements files and
  `find_package`/link lines against `RDEPEND`/`DEPEND`/`BDEPEND`. Use `BDEPEND` for
  host build tools and prefer upstream build metadata over guessing. `zstandard`
  is needed by the terminal to read zstd-compressed `.strata` manifests.
- **New CMake options and vendored pins**: review the diff of root
  `CMakeLists.txt` and `engine/CMakeLists.txt` for new options. Keep non-shape
  options at their defaults unless they are part of upstream's release script;
  `STRATA_BUILD_SPLIT` and `STRATA_BUILD_BRIDGE` stay off. Check new shape engines
  for whether upstream builds them from the root project or a standalone
  CMake project, on CUDA and on HIP separately.

## Vendored ggml and target layout

- ggml is vendored in `engine/third_party/strata-ggml` and built by
  `engine/cmake/strata_ggml.cmake` by default, keeping offline builds working.
  Never pass `-DSTRATA_GGML_DIR` (that override points at a llama.cpp checkout),
  never add a `system-ggml` USE flag, and do not link against `sci-ml/ggml` or
  `sci-misc/llama-cpp` — the static vendored ggml installs no headers or shared
  libraries. Confirm the recorded commit in `engine/third_party/ggml/VERSION.txt`
  matches the vendored tree rather than assuming a fixed commit hash. Some custom
  shape engines (e.g. NemoChonk) intentionally contain no ggml.

## Main engine and shape engines

- The terminal resolves components under
  `<components>/shapes/<shape>/engine/<version>-<platform>-<backend>/` through
  `strata_control/shape_engine.py`. Build the main engine and its component
  packages with upstream's `tools/packaging/package_engine.py`, never by writing
  manifests by hand. Do not run `cmake --install` (it would install vendored
  third-party headers and libraries); run `cmake --build` and copy the built
  target programs into the staging folder.
- Current shape engines and their build wiring (re-verify source dirs and
  options against upstream's `tools/packaging/` scripts on bump):
  - `hy4` (`strata-hy4`): target of the main project behind `STRATA_BUILD_HY4`,
    CUDA or HIP; links system `app-arch/zstd` (allow `libzstd.so.*`). With USE
    `hy4` and `cuda` also set `STRATA_BUILD_HY4_FLASH` so the Hy4-Flash GGUF builds
    run inside the main engine, as upstream's release script does.
  - `inkling` (`strata-inkling`): main-project target `STRATA_BUILD_INKLING` /
    `STRATA_BUILD_INKLING2`, CUDA or HIP. Built with `-fopenmp`, so allow
    `libgomp.so.*` (provided by the GCC runtime) in `package_engine.py`.
  - `ling32` (`strata-ling32`): standalone CMake project `engine/src/ling32`
    with `LING32_CUDA`/`LING32_HIP` and the upstream arch convention (selected
    archs as `-real` plus the last one as `-virtual`), vendored zstd and
    `$ORIGIN` RPATH. Mirrors upstream's `tools/packaging/ling32/build_linux.sh`.
  - `q4_lite` (USE `qwen4`): runs on the main engine reconfigured at
    `-DSTRATA_GEOMETRY=q4_lite`, packaged with `package_engine.py --shape q4_lite`.
    `Q4LITE_PACKAGE_BACKENDS` is empty upstream, so never build the standalone
    `engine/src/q4lite` host or pass `--include strata-q4-lite` on any backend.
    `package_engine.py` writes `strata_on_main` and related capability words
    itself: do not pass `--feature` and do not add a USE flag for this route.
  - `nemochonk` (`strata-nemochonk`): standalone CMake project, target `ncx`.
    On CUDA build `engine/src/nemochonk` with upstream's `build.py` dialect/arch
    conventions; on HIP build `engine/src/nemochonk/hip` with `-DNC_HIP_ARCH` and
    the HIP compiler, passing the one-arch package a dialect/variant matching its
    source. Custom shapes need `--entrypoint strata-nemochonk` when packaging.
  - `glimmer` (`strata-glimmer`) and `dsv41` (`strata-dsv41`): standalone CMake
    projects (`engine/src/glimmer`, `engine/src/dsv41`; the root
    `STRATA_BUILD_GLIMMER`/`STRATA_BUILD_DSV41` options are not used). Build on
    CUDA or HIP with tests off and their `BUILD.json` flags matching upstream's
    `tools/packaging/<shape>/build.py`. Include `licenses/LICENSE-strata.txt` and
    the model NOTICE files (`--include 'licenses/*'`) that upstream's
    `verify_pkg.py` checks.

## Compiler, CUDA and HIP rules

- Build every C/C++/CUDA object with an nvcc-compatible GCC (`cuda_gccdir`, set
  `CC`, `CXX`, `CUDAHOSTCXX` consistently): mixing the default compiler's
  libstdc++ with nvcc's compiler breaks linking. Check the toolkit's maximum
  supported GCC when CUDA is upgraded ("unsupported GNU version" from nvcc).
- CUDA architectures come from `CMAKE_CUDA_ARCHITECTURES` (e.g.
  `/etc/portage/env`) or `CUDAARCHS`, falling back to `nvidia-smi` on the build
  host — never hardcode a GPU list. Targets below sm_75 (Pascal sm_60/sm_61,
  Volta sm_70) need `-DSTRATA_EXPERIMENTAL_SM60=ON` (the ebuild adds it and warns
  automatically when `cuda_archs_below_75` matches) and a CUDA 12.x toolkit,
  because CUDA 13 dropped those architectures. `STRATA_RTX30_CUDA` and similar
  internal switches are defined by the toolchain/CMake logic; do not define them
  manually in the ebuild.
- Keep the RPATH flags upstream's packaging scripts pass:
  `-DCMAKE_BUILD_WITH_INSTALL_RPATH=ON -DCMAKE_SKIP_BUILD_RPATH=OFF
  '-DCMAKE_INSTALL_RPATH=$ORIGIN'`. `package_engine.py` (via `elf_check.py`)
  rejects binaries whose RUNPATH names build-machine paths such as the CUDA
  toolkit folder.
- HIP targets come from `rocm.eclass`'s `amdgpu_targets_*` USE_EXPAND (what
  `hip_backend.cmake` accepts), never by probing build-host cards. Pass
  `--allow-lib` in `package_engine.py` for ROCm runtime libraries from the
  `dev-util/hip` stack and any CUDA runtime libraries actually imported
  (`readelf -d` NEEDED entries), rather than disabling ELF checks.
- HIP q4_lite/main packages must record the hipBLASLt version in their manifest:
  Gentoo installs `hipblaslt-version.h` flat under `/usr/include/`, so read
  `HIPBLASLT_VERSION_MAJOR/MINOR/PATCH` from that header and pass the computed
  number via `--version` to `tools/packaging/stage_tuning.py` with
  `--tables terminal/tools/hip`.
- `vision` builds `terminal/tools/vision` (Strata's own reader; do not pass
  `-DLLAMA_DIR`) from the same architecture list as the engine and records
  `vision_archs` in `BUILD.json` — `package_engine.py` refuses a CUDA package
  whose reader covers fewer architectures than the engine. On HIP the project
  renames its GPU target (`strata-vision-hip`), so run two configure passes
  (CPU fallback and GPU reader) as upstream's `build_hip_linux.sh` does.

## Kernel and architecture compatibility checks

- Build and check **every** target `src_compile` invokes (`strata`, `strata-hy4`,
  `strata-inkling`, standalone component builds, vision). Passing the main
  engine target does not prove the secondary shape targets compile.
- CUDA static shared memory per block is capped at 48 KB (`0xc000`) on all compute
  capabilities; `__launch_bounds__` only bounds registers, not static shared
  memory. If `ptxas` fails with `uses too much shared data`, compute the exact
  `__shared__` byte sum for every template instantiation. Prefer existing global
  or `__constant__` lookup-table fallbacks, unioning mutually exclusive buffers,
  or `extern __shared__` dynamic memory with `cudaFuncSetAttribute` over dropping
  features. Keep HIP shared-memory code unchanged when HIP's larger limit (64 KB)
  already accommodates it. When removing shared-memory tables, confirm the
  replacement path works via generic/device pointers on old architectures.
- For experimental Pascal/Volta builds, arch-specific kernels must be gated both
  per device pass (`__CUDA_ARCH__`) and at host dispatch so cards never dispatch
  into code whose kernels were not compiled, and kernels whose bodies are gated
  off must still have linkable symbols. Watch AVX2 host paths: intrinsic headers
  such as `<immintrin.h>` and intrinsics must be enabled for `__AVX2__` too, so
  builds with `-march=skylake` or other AVX2 host flags do not fail. Kernel
  launch helpers such as `hipLaunchKernelGGL` route through a function-pointer
  wrapper (`gpu_launch`) that does not carry default arguments: pass every
  parameter explicitly at call sites.

## Component metadata and BUILD.json

- Stage `BUILD.json` with the fields upstream's build scripts record, because the
  terminal keys runtime behaviour off them:
  - Main engine and `q4_lite` record `kqp_fix` from upstream
    `tools/packaging/kqp_fix.py` (read from source, never hardcoded); custom shape
    runners do not use this route.
  - Shape packages record `backend`, `variant`, `shape`, `platform`,
    `model_family`, `toolkit`, `cmake_dialect`, `archs` and `manifest_archs` in
    the exact shapes upstream's `BUILD.json` writer uses (e.g. NemoChonk's
    `"archs"` is a CMake list string and `"manifest_archs"` a JSON array).
  - Record `"source": "Gentoo sci-ml/strata-${PV}"` and a stable build id.

## Portage-managed components and guard patch

- Portage owns `/usr/lib/strata/components`, including `components/shapes/`.
  Keep `files/redact-portage-managed.patch`, which blocks component-writing
  commands only when `STRATA_PACKAGE_MANAGED=1` is exported by the installed
  launcher, and apply it via `PATCHES`.
- The guard must cover every command that writes or deletes files in the
  component tree: `install`, `update` (except read-only `update --check`),
  `rollback`, `install-file`, `use`, `remove`, `components add-build`, and any
  new subcommands or flags upstream adds that fetch, refresh, convert or replace
  component files. Internal flags that resume an update run must stay guarded.
  Keep user-data-only operations (model move/import helpers that write the
  user's XDG data folder) and read-only queries (`components engines`) allowed.
  `STRATA_NO_ACQUIRE` is not a substitute because it does not cover `use`/`remove`
  writers or name `emerge`. Drop the patch only if upstream ships an official
  package-managed mode.
- Re-derive or verify the patch against every new release tarball with
  `patch -p1 --fuzz=0 --dry-run` and diff `strata_cli/cli.py`, `update_cmd.py` and
  the component-writing modules to confirm the command set is still complete.
  Keep the header's upstream status and describe the packaging policy.
- The installed launcher must keep components at `/usr/lib/strata/components`,
  point install/data directories at the caller's XDG data directory, and set
  `STRATA_PACKAGE_MANAGED=1`. Install the Python terminal under `/usr/share/strata`
  so `/usr/lib/strata` stays a real directory holding only the component tree.
- When testing an installed image, point `STRATA_COMPONENTS_DIR` at the image's
  component directory and run `strata components engines` plus each built binary
  with `--version` (or `--geometry` where supported). Program `--version` output
  can lag PV; the component package version is the engine `project()` version.
