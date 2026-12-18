# Agent Guidelines

These instructions apply to the entire `ruizhi-overlay` repository. Preserve
unrelated user changes and follow the existing package style unless a task
explicitly requires otherwise.

## Language

- Write all repository comments and documentation in English. This includes
  source-code comments, ebuild comments, README and other documentation, and
  patch headers.
- Write GitHub issue and pull request comments, commit messages, and other
  content published to GitHub in English.

## Overlay workflow

- Use EAPI 8 for new ebuilds unless an upstream or Gentoo requirement calls for
  a newer EAPI.
- Every package must have a valid `metadata.xml`. Keep `Manifest` files current;
  this repository uses thin, unsigned manifests.
- Use `pkgdev manifest` to update manifests and `pkgcheck scan` for policy and
  QA checks. Also run `xmllint --noout metadata.xml` and `git diff --check`.
- When `pkgcheck` cannot write its default cache, set a task-specific
  `XDG_CACHE_HOME` under `/tmp`.
- An actual build of a meaningful source package can help catch regressions,
  preferably in the existing `docker-gentoo:latest` image, but local Docker
  validation is optional. Do not describe a configure-only check as a
  successful build.
- When bumping a package, remove an ebuild that is genuinely superseded. Keep a
  live `9999` ebuild when it is intentionally offered alongside releases.
- Add new release packages to `.github/scripts/check-updates.sh` when upstream
  provides a reliable machine-readable version source. Test unusual upstream
  tag-to-PV mappings so the scheduled checker does not report false updates.
- If an ebuild that has already been published needs packaging changes, create
  an incremented Gentoo revision such as `-r1`; do not silently alter the
  published revision. This does not apply while a new ebuild is still being
  prepared and has not been published.
- After completing an overlay update, commit the intended changes and push them
  to the configured remote. Never include unrelated or generated files in that
  commit.

## Dependencies and USE flags

- Verify dependency package names, versions, and USE requirements against
  authoritative sources before adding or changing them. Use the software
  project's official documentation or build metadata for upstream requirements,
  and the Gentoo or GURU repository for package atoms, available versions, and
  USE flags. Do not infer package names or version constraints from memory.
- Classify dependencies correctly: build-host tools belong in `BDEPEND`, build
  headers/libraries in `DEPEND`, and runtime requirements in `RDEPEND`.
- Check inherited eclasses before declaring dependencies they already provide.
  In particular, `ecm.eclass` supplies `extra-cmake-modules` in `BDEPEND`.
- Prefer Gentoo global USE flag names. Use the global uppercase `X` flag for
  X11 support, not a package-local `x11` flag.
- For Wayland-first packages that can optionally build for X11, use
  `IUSE="+wayland X"` and an appropriate `REQUIRED_USE`, unless upstream support
  requires a different arrangement.
- Do not add hard dependencies between visual themes and compatible KWin
  effects unless one is technically required to build or run the other.

## Patches

- Make deterministic source-tree edits during `src_prepare()`, not
  `src_compile()`. A small build-flag adjustment may use `sed` when the expected
  input is checked first and a mismatch calls `die`.
- Dynamic desktop-entry values derived from USE flags may be edited during the
  install phase with validated `sed` substitutions. A complete replacement
  desktop file should live under `files/` and be installed with `newmenu`.
- Keep source compatibility fixes as dedicated files under `files/` and apply
  them through `PATCHES`. Do not hide such changes in ad-hoc `sed` commands.
- Patch headers should explain the purpose and include author/date, a
  `[PATCH]` subject, and upstream status or source when known.
- Generate hunks against the exact release tarball and verify them with
  `patch --dry-run --fuzz=0`. Patches that require fuzz must be corrected.
- Backport patches should normally apply only to affected release ebuilds, not
  to `9999` after the fix has landed upstream.
- Remove obsolete backports when a later release contains the fix.

## Network and Docker

- When GitHub access needs a proxy, use the local HTTP proxy
  `http://127.0.0.1:10808`. Apply it through command environment variables;
  never hard-code a local proxy into an ebuild, `SRC_URI`, or repository file.
- Docker containers need host networking to reach that loopback proxy, for
  example `docker run --network host ...`.
- Fetch DataGrip and WeChat source archives without the configured proxy.
- Prefer read-only bind mounts for this overlay during container builds. Use
  temporary directories for distfiles, Portage state, logs, and generated
  packages.
- The `docker-gentoo:latest` image may not have the GURU repository configured.
  For local tests, register this overlay with a temporary `repos.conf` using
  `masters = gentoo`; do not change the repository's real
  `metadata/layout.conf`, which correctly declares `masters = gentoo guru`.

## Package-specific notes

### ComfyUI

- Package location: `media-gfx/comfyui`; its bundled runtime assets are packaged
  as `dev-python/comfyui-embedded-docs`,
  `dev-python/comfyui-frontend-package`, and
  `dev-python/comfyui-workflow-templates`.
- Keep those asset package versions aligned with the exact pins in the matching
  ComfyUI release's upstream `requirements.txt`. Do not bump them independently
  to their newest PyPI versions; update the pins together when bumping ComfyUI.
- The PyPI entries in `.github/scripts/check-updates.sh` are informational for
  release tracking. A newer asset release alone does not justify changing its
  ebuild while ComfyUI still pins the current version.
- `comfy-kitchen` and `comfy-aimdo` are also exact-pinned runtime dependencies
  in current ComfyUI releases. Keep their ebuilds aligned with the matching
  `requirements.txt`; build them from upstream sources, not published wheels.
  Include upstream submodule revisions as explicit distfiles so builds do not
  fetch code dynamically. Forward ComfyUI's CUDA/ROCm USE selection to
  `comfy-kitchen`.
- `comfy-angle` appears in the upstream non-essential dependencies list. Do not
  make it a hard dependency; its upstream build retrieves Chromium ANGLE and
  depot-tools sources dynamically, so package it separately only after those
  inputs can be pinned and built offline.
- `comfy-kitchen` CUDA builds choose their architectures at build time. A value of
  `COMFY_CUDA_ARCHS` already in the environment (for example from
  `/etc/portage/env`) is used unchanged. Otherwise the ebuild reads the compute
  capability of the GPUs in the build machine with `nvidia-smi` and stops with an
  error when that fails. Never write a card into the ebuild: the same overlay is
  used on machines with different GPUs.
- Blackwell (compute capability 12.x) gets the family-specific code (`120f`) and
  Hopper gets `90a-real`, as upstream's default list does. Other GPUs get
  `<major><minor>-real`.
- `CUDA_HOME` defaults to `${EPREFIX}/opt/cuda`, where
  `dev-util/nvidia-cuda-toolkit` installs. Otherwise `setup.py` searches `PATH` and
  `/usr/local/cuda` only.
- `nvcc` accepts host GCC only up to the `GCC_MAX_VER` of its toolkit: 14 for CUDA
  12.9.2 and 16 for CUDA 13.4.1 in the Gentoo tree. Check the toolkit ebuild when a
  build stops with "unsupported GNU version".
- Keep the notices in `pkg_setup` and `pkg_postinst` of the comfy-kitchen ebuild in
  step with this behaviour.

### kwin-effects-glass

- Package location: `kde-misc/kwin-effects-glass`.
- Keep both a release ebuild and `kwin-effects-glass-9999.ebuild` tracking the
  upstream `main` branch.
- The package is Wayland-first. Its CMake switches are `GLASS_WAYLAND` and
  `GLASS_X11`; expose X11 with the Gentoo `X` USE flag.
- KDecoration3 is provided by `kde-plasma/kdecoration`, not
  `kde-frameworks/kdecoration`.
- Keep compatibility backports only on affected release ebuilds, and remove
  them when a later upstream release includes the fix.

### Strata

- Package location: `sci-ml/strata`. Strata is an inference engine plus a Python
  terminal and API server, so it belongs in `sci-ml` (machine learning and NLP)
  rather than `sci-misc`, which is the fallback for packages that fit no other
  `sci-*` category. `sci-ml/ollama` and `sci-ml/ggml` are the neighbours.
- Strata's own engine runs two model families.
  `terminal/data/gguf_fingerprints.json` holds 23 selections under the qwen,
  swift, coder, unsloth and gyro keys and every one is Qwen3.8-Flash-Next
  (`qwen4exp`), split into two shards with exact upstream file names.
  Qwen3.6-35B-A3B (`qwen35moe`) is configured separately through
  `OWN_PATH_FAMILIES` in `terminal/setup.py`, with Unsloth's UD-Q4_K_XL,
  UD-Q6_K_XL and Q8_0 GGUFs. The `strata` binary selects its Qwen3.6 engine
  path from the file's architecture, so the separate `strata-q36` wrapper is
  not needed in the component package. Do not describe the package as running
  arbitrary GGUF models: `strata models import` refuses unsupported files,
  including another Qwen3.8 size such as the 27B (`qwen35`), with "this model
  type is not supported by the Strata engine". DeepSeek-V4.1 needs
  `STRATA_BUILD_DSV41=ON`, which this package does not build, so it is not
  available here either. Users with other models want
  `sci-misc/llama-cpp` from guru.
- The catalogue's other model families run on shape engines, separate programs
  the terminal resolves as components under
  `<components>/shapes/<shape>/engine/<version>-<platform>-<backend>/`
  (`strata_control/shape_engine.py`), never in place of the Strata engine. The
  ebuild builds them all, each behind its own USE flag (all on by default),
  and packages them with `package_engine.py --shape`:
  - `hy4` (USE `hy4`, 0.2.18): Tencent Hy4-Flash `.strata` files, offered
    through `terminal/data/hy4-sources.json` (installed). The component
    `strata-hy4` is the `strata-hy4` target of the main project
    (`STRATA_BUILD_HY4`, `engine/src/hy4flash`, CUDA or HIP); it links the
    system zstd (`app-arch/zstd` in the `hy4` deps).
  - `inkling2` (USE `inkling`, 0.2.20): Inkling-2-Mini. The component
    `strata-inkling` is the `strata-inkling` target of the main project
    (`engine/src/inkling2`, ON by default; the binary lands in
    `<build>/src/inkling2/`).
  - `ling32` (USE `ling32`, 0.2.25): Ling-3.2-Air `.strata` v1.1, offered
    through `terminal/data/ling32-sources.json` with the per-rank byte table
    `ling32-ranks.json` (both installed; `ling32_fit.py` resolves them from the
    install root). The component `strata-ling32` is the standalone project
    `engine/src/ling32` (`LING32_CUDA`/`LING32_HIP`), built like upstream's
    `tools/packaging/ling32/build_linux.sh`: vendored zstd, `$ORIGIN` RPATH,
    CUDA archs as `-real` plus the last one `-virtual`.
  - `q4_lite` (USE `qwen4`, 0.2.26): Qwen4-35B-A3B (`qwen4_moe`, `.strata`
    v1.2 Compact/Balanced/Ultra plus PLE table, MTP, Vision and Loop files,
    offered through `terminal/data/qwen4-sources.json`, installed). Since
    0.2.32's one-engine change a CUDA `strata-q4-lite` package carries ONLY
    `strata`, the main engine reconfigured at `-DSTRATA_GEOMETRY=q4_lite`, and
    runs every Qwen4 build on it; since 0.2.34 the same holds on AMD HIP too
    and `package_engine.py` refuses the standalone `strata-q4-lite` program in
    EVERY q4_lite package (`Q4LITE_PACKAGE_BACKENDS = ()`). The ebuild
    therefore builds no standalone host of `engine/src/q4lite` on any backend
    and never passes `--include strata-q4-lite`. The HIP q4_lite package, like
    the main engine, needs the hipBLASLt tuning tables staged.
    `package_engine.py` writes the q4_lite capability words (`strata_on_main`,
    plus `strata_q4s_tier` and `strata_spec_long_ctx` on CUDA) into the
    manifest on its own; do not pass `--feature`.
  With a flag off the terminal still lists the family but reports that its
  engine is not installed; keep the ebuild comments, `metadata.xml` and
  `files/README.gentoo` in step with what is actually built.
- When a release adds a catalogue family, check for a new shape component
  before bumping: each family module in `terminal/strata_control/*_family.py`
  names its `SHAPE` and `COMPONENT`, a new `terminal/data/*-sources.json` must
  be installed, and a new engine program means a new USE flag and a
  `package_engine --shape` call. After the build, verify with
  `strata components engines` (with `STRATA_COMPONENTS_DIR` pointing at the
  image) that every component is listed, and start each binary once
  (`--version`; the geometry engines also answer `--geometry`). Program
  versions may lag the package version (strata-hy4 prints its own); the
  package version is always the engine version from `engine/CMakeLists.txt`.
- 0.2.24 lists Tencent Hy4-Flash a second time, as GGUF builds
  (SQ-64/SQ-96/SQ-128) that run inside the main engine when it is compiled with
  `-DSTRATA_BUILD_HY4_FLASH=ON`. That option is CUDA-only; upstream's own
  release script (`tools/packaging/build_cuda_linux.sh`) enables it, and the
  ebuild does the same when USE `hy4` and `cuda` are both on. 0.2.24 also adds
  `STRATA_BUILD_SPLIT` (OFF, the sFNX split engine), which the ebuild leaves
  off. The vendored ggml pin is unchanged
  (`3cf03257f219afbe7334045ff7c6a06ac68c627d`).
- 0.2.25 also adds `terminal/data/experimental-speed-projection/` (a
  control-vector GGUF that `setup.py` reads from the install root as
  `ESP_VECTOR`), which the ebuild installs; `terminal/data/quant_quality/`
  serves only the uninstalled `tools/quant_quality.py` and stays out.
- Since 0.2.25 `tools/packaging/package_engine.py` (via `elf_check.py`)
  refuses a binary whose RUNPATH names a build-machine folder such as the CUDA
  toolkit's. The ebuild therefore configures the engine with
  `-DCMAKE_BUILD_WITH_INSTALL_RPATH=ON -DCMAKE_SKIP_BUILD_RPATH=OFF
  -DCMAKE_INSTALL_RPATH=$ORIGIN`, the flags upstream's own packaging scripts
  pass; the vision project sets `$ORIGIN` itself. Do not drop them: without
  them the install phase dies with "a program or library looks for libraries
  in a folder of the build machine".
- 0.2.26 adds `zstandard` to the terminal's requirements
  (`strata_control/strata_manifest.py` reads zstd-compressed `.strata`
  manifests), which the ebuild carries in the `terminal` RDEPEND. The vendored
  ggml pin is still unchanged.
- 0.2.30 adds no catalogue family, no data file and no dependency, so the bump
  is a rename, a manifest update and a re-derivation of the guard patch (its
  hunks move by 8 to 51 lines; `terminal/data/settings-register.json` only
  feeds `tools/test_qwen4_gsq_rco.py` and stays out). Two new CMake options are
  defaults that the ebuild leaves unnamed: `STRATA_Q4S` (ON: the q4_lite
  geometry engine also compiles the `.strata` Q4S expert route, so that
  component's `strata` can run the tiers) and `STRATA_BUILD_BRIDGE` (OFF:
  `strata_bridge` is a static library and its tests). `strata_comm`
  (`engine/src/comm`, expert-parallel dispatch) builds only tests here, the
  engine includes its header-only planner. None of the three is a shape
  engine, so none of them is a USE flag.
- Since 0.2.30 `package_engine.py` writes a `features` list into the component
  manifest and adds the capability word `strata_on_main` to every q4_lite
  package on its own. The terminal (`qwen4_family.program_for`) uses it to pick
  the route; since 0.2.32 that is the q4_lite geometry engine for every tier on
  CUDA, while HIP keeps both programs and picks per card class. Do not pass
  `--feature` and do not add a switch for that route: it is a run-time choice.
- 0.2.30 adds `strata models update` (`strata_cli/tier_update_cmd.py`), which
  replaces an installed `.strata` tier beside the old file in the user's data
  folder. It never writes `/usr/lib/strata/components`, so
  `files/redact-portage-managed.patch` keeps its 0.2.29 command set. Re-check
  which new commands touch the component folder before guarding them.
- 0.2.31 adds no catalogue family, no data file and no dependency, so the bump
  is a rename and a manifest update (-r1 only enables the experimental CUDA
  path for selected targets below sm_75); the engine project reports 0.1.80, the
  vendored ggml pin is unchanged and the terminal requirements did not move.
  The Qwen4 catalogue gains UD-Q4_K_M, SC117's abliterated and UkisAI's Swift
  GGUF builds, and `qwen4-sources.json` adds the two ModelScope sites; the
  installed terminal only reads that data file, while `setup.py` (not shipped
  here) uses `tools/download_source.py`, so the `tools/` subset stays the same
  three modules. The new `shape_engine.refresh` and the Qwen4 v3 update's
  engine step run only through `setup.py`, which this package does not
  install, and `qwen4_update.engine_plan` is read-only: the guard patch applies
  unchanged with `patch -p1 --fuzz=0`, and its command set is still complete.
- 0.2.32 is the one-engine release: on CUDA (and SYCL/Metal) the q4_lite
  package no longer carries `strata-q4-lite`, and every Qwen4 `.strata` tier
  runs on the geometry-rebuilt `strata`; HIP keeps both programs. The ebuild
  therefore skips the standalone host build and `--include strata-q4-lite` on
  CUDA and keeps them on HIP. There is no new catalogue family, data file or
  dependency; the engine project reports 0.1.81 and the vendored ggml pin and
  terminal requirements are unchanged. New `terminal/tools/hip/` table
  `gfx1201-hipblaslt-100200.txt` is consumed by `stage_tuning.py` from the
  source tree. New terminal modules `strata_control/qwen4_move.py`,
  `strata_control/qwen4_mtp_repair.py` and `strata_cli/route_move_cmd.py` are
  installed with their package folders. `strata models move-to-main` only
  converts model files and rewrites the run config in the user's data folder
  through `setup.py` (not shipped here), and `qwen4_move.of_config` is
  read-only; the new `strata update` model-move step is already behind the
  update guard. The guard patch's two hunks were re-derived to the new line
  numbers and apply with `patch -p1 --fuzz=0` without offsets. New CMake
  options `STRATA_CUDA_IQ_CUR_SLOT` (OFF), `STRATA_HIP_WAVE32_KERNELS` (OFF)
  and `STRATA_HIP_WAVE32_GFX103` (ON) stay at their defaults; none is a shape
  engine or a USE flag.
- 0.2.33 adds no catalogue family, data file, terminal module or dependency,
  so the bump is a rename and a manifest update; the engine project reports
  0.1.83, the vendored ggml pin and terminal requirements are unchanged, and
  `terminal/data/settings-register.json` remains test-only. The new RTX 30
  engine code is fenced by `STRATA_RTX30_CUDA`, which the CUDA toolchain and
  the standalone q4lite project define automatically, and no new CMake option
  is added. The terminal's AMD one-engine default now sends `.strata` tiers on
  the validated HIP card classes (gfx12, gfx11, gfx103) to the main engine,
  while the HIP q4_lite package still carries both programs, so the ebuild's
  HIP standalone host build and `--include strata-q4-lite` stay unchanged. The
  calibrated STRP profile data file installed since 0.2.29 is already merged.
  `strata_cli/cli.py` and `strata_cli/update_cmd.py` did not move, so the guard
  patch applies unchanged with `patch -p1 --fuzz=0` without offsets.
- 0.2.34 adds no catalogue family, data file, terminal module or dependency, and
  the vendored ggml pin and terminal requirements are unchanged; the engine
  project reports 0.1.84. It is the AMD one-engine release: `Q4LITE_BACKENDS`
  and `Q4LITE_PACKAGE_BACKENDS` are empty now, so upstream builds no
  `strata-q4-lite` program on any backend and `package_engine.py` refuses it in
  every q4_lite package. The ebuild no longer builds the standalone host of
  `engine/src/q4lite` nor passes `--include strata-q4-lite` (both were HIP-only
  in 0.2.33). Upstream's build scripts now write a `kqp_fix` marker into
  `BUILD.json` (read out of the source by `tools/packaging/kqp_fix.py`; this
  tree carries the fix at level 1) and the terminal's new KQP defaults
  (`terminal/serve/kqp_default.py`) turn on only for a package that records
  it, so the ebuild writes that key for the main engine and the q4_lite shape
  as well. New terminal modules `serve/hip_card_repair.py`,
  `serve/hip_graph_env.py` and `serve/kqp_default.py` live inside the `serve`
  package that is installed wholesale, so the install list is unchanged. HIP
  gains gfx1150 (Strix Point) in its arch list, which `hip_backend.cmake`
  fences behind `STRATA_HIP_GFX1150`; there is no new CMake option. The guard
  patch still applies unchanged with `patch -p1 --fuzz=0` without offsets, and
  no CLI subcommand was added.
- Version bumps follow upstream tags, not the release list. Upstream ships
  patch releases as tags only: `v0.2.7.1` is 127 commits newer than `v0.2.7`
  and is newer than the `v0.2.7` GitHub release, whose notes fold the 0.2.7.1
  section in. Always compare `tags` before bumping, and check which tag the
  tarball actually corresponds to.
- Because of that, the `github` update-check type in
  `.github/scripts/check-updates.sh` compares against releases and will sit
  quietly on an older PV once a release has a newer tag-only successor. Treat
  its silence as "no newer release", not "current": confirm against the tag
  list when touching the package.
- ggml is vendored: from 0.2.16 upstream keeps the pinned llama.cpp commit
  (`3cf03257f219afbe7334045ff7c6a06ac68c627d`) inside the tarball as
  `engine/third_party/strata-ggml`, so no ggml distfile or `-DSTRATA_GGML_DIR`
  is needed and the build stays offline. `engine/cmake/strata_ggml.cmake`
  builds that tree by default and treats `-DSTRATA_GGML_DIR` as an override for
  a llama.cpp checkout; do not set it. When bumping, re-read
  `engine/third_party/ggml/VERSION.txt` only to confirm the pin still matches
  the vendored tree (`tools/check_vendored.py` checks that upstream). Up to
  0.2.15 the tree came from a separate llama.cpp distfile; that ebuild's
  `LLAMA_COMMIT` is what 0.2.16 vendored.
- Do not add a `system-ggml` USE flag or link against `sci-ml/ggml`. The engine
  links ggml statically from its pinned tree and installs no headers or
  libraries, so it already coexists with `sci-ml/ggml` and `sci-misc/llama-cpp`;
  using the system library would break that and mix incompatible versions.
- The engine is installed as the component package the terminal verifies
  (`<version>-<platform>-<backend>/` holding `engine-component.json`, which
  records the SHA-256 of every file). Keep `RESTRICT="strip"`; stripping or
  splitdebug rewrites the binaries after `src_install` and the terminal then
  refuses to start them. Build the package with upstream's own
  `tools/packaging/package_engine.py` rather than reproducing the manifest by
  hand. Those helpers stay at the top-level `tools/packaging/` in 0.2.16, while
  the terminal's own modules moved to `terminal/tools/`: do not confuse them.
- Never call `cmake --install`; only `cmake --build` and copy the programs. That
  is what keeps upstream's vendored third-party code out of `/usr/include` and
  `/usr/$(get_libdir)`.
- The source tree splits its top-level folders from 0.2.16: the engine project
  is `engine/`, the terminal (Python, `data/`, `ref/`, `tools/`, `bench/`, and
  the packaging helpers) is `terminal/`, and the docs stay in `docs/`. The ebuild
  sets `ENGINE_S`/`TERMINAL_S` for them. `src_configure` configures `engine/`,
  and the terminal is installed with `terminal/` as the source root.
- `USE="vision"` builds `terminal/tools/vision` into the picture reader. Build
  it from the same architecture list as the engine and record that list as
  `vision_archs` in `BUILD.json`: `package_engine.py` refuses a CUDA package
  whose reader does not cover the engine's architectures, and a reader carried
  over from another build dies on a card the engine itself handles. Since
  0.2.16 the reader is Strata's own vision tower (`tools/vision/own`) and needs
  no llama.cpp or ggml, so do not pass `-DLLAMA_DIR`.
- On HIP the vision project renames its only target to `strata-vision-hip`, so
  the CPU fallback and the GPU reader come from two configure runs of the same
  project, as upstream's `tools/packaging/build_hip_linux.sh` does. A single run
  yields only the GPU reader.
- `sci-libs/hipBLASLt` installs `hipblaslt-version.h` flat as
  `<prefix>/include/hipblaslt-version.h`, but upstream's
  `tools/packaging/stage_tuning.py` looks under `include/hipblaslt/`. Read the
  version from the flat header and pass it with `--version` instead of relying
  on `--rocm`.
- Upstream's HIP backend refuses architectures it does not know
  (`engine/cmake/hip_backend.cmake`). Take the target list from `rocm.eclass`'s
  `amdgpu_targets_*` USE_EXPAND so it matches the installed ROCm, and never let
  CMake or hipcc probe the build host's cards.
- CUDA builds take `CMAKE_CUDA_ARCHITECTURES` from `/etc/portage/env` rather
  than upstream's default (sm_86, sm_89 and the sm_120 PTX), because a binary
  without code for the user's card stops at startup. Since 0.2.16 the engine
  refuses anything below sm_75 with a configure error unless
  `-DSTRATA_EXPERIMENTAL_SM60=ON` is set. Since 0.2.31-r1 the ebuild passes
  that option and prints a warning whenever the selected CUDA architecture
  list contains a target below sm_75 (Pascal sm_60/sm_61 or Volta sm_70);
  upstream marks those paths experimental and they require a CUDA 12.x toolkit
  because CUDA 13 dropped them.
- The terminal's file set is the one `tools/packaging/package_terminal.py`
  stages from the `terminal/` folder: `strata.py`, `strata_cli`, `strata_control`,
  `serve`, `tools/` (the `TOOLS_SUBSET` three, since `strata_control` imports
  `tools.*` from the install root), `ref/load.py`, `data/`,
  `bench/prompts/standard-v1` and the two docs. Drop the API server's `test_*.py`
  modules. The Rust helpers under `terminal/crates/` are opt-in and off by
  default (`STRATA_NATIVE_HELPERS`), so they are not shipped. Re-check that list
  when bumping: a missing module fails at run time, not at build time.
- Keep `files/redact-portage-managed.patch`, which makes `strata install` and
  `strata update` refuse under Portage and name emerge instead. It is not
  required to build, but it is required by the packaging policy that Portage
  owns `/usr/lib/strata/components`: a root-run `strata update`, `rollback`,
  `install-file`, `use` or `remove` would otherwise write or delete files
  there that the package database does not know about, leaving the installed
  component inconsistent with what this ebuild merged. `components add-build`
  joined that list in 0.2.16 and is guarded too. The shape components under
  `components/shapes/` are covered by the same policy: they live in the same
  Portage-owned tree and are written by the same guarded commands, and with a
  shape USE flag off `strata launch` cannot fetch the missing engine into the
  root-owned folder — that is intended; the answer is the USE flag, not a
  per-user fetch. Upstream's `STRATA_NO_ACQUIRE` is not a substitute: it only
  guards downloads and install steps, does not cover the `use`/`remove`
  writers, and does not name emerge.
- The guard is gated on `STRATA_PACKAGE_MANAGED=1`, which only the installed
  launcher exports, so it protects the normal entry point and not a sandbox. It
  must cover every command that writes the component folder, while read-only
  operations stay allowed (`update --check`, `components engines`). When a
  release adds a command that writes there, add it to the patch; when upstream
  grows an official package-managed switch, drop the patch instead.
- Re-derive the hunks against each new tarball with `patch --dry-run --fuzz=0`;
  upstream rewrites these functions often, and the reference ebuilds in the
  wild carry stale versions. The header must keep the upstream status, and the
  prose must describe the policy rather than the incident that prompted it.
- The launcher must keep the component folder at `/usr/lib/strata/components`
  and point the install and data folders at the caller's XDG data directory.
  Strata otherwise derives them from the component folder, which is root-owned
  here, and `strata install`/`update` need those to be the user's own.
- Do not install the terminal under a path that the component folder also
  lives in: `/usr/lib/strata` must stay a real directory holding `components/`,
  with the Python code in `/usr/share/strata`.
