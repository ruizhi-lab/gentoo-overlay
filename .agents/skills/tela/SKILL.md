---
name: tela
description: Gentoo overlay packaging rules for sci-ml/tela and its ComfyUI custom nodes media-gfx/comfyui-mie-tela, including CUDA architecture selection, the private FFmpeg 5.1 codec gazer, runtime tree layout, and system custom-node integration. Use when bumping, patching, or validating Tela or ComfyUI-Mie-Tela.
---

# Tela packaging notes

- `sci-ml/tela` is the CUDA inference engine and `media-gfx/comfyui-mie-tela` its
  paired ComfyUI custom node set. Keep the runtime-tree layout the plugin resolves.
- Tela has no HIP backend: it targets NVIDIA RTX 20 series and newer (sm_75+), its
  release archives and build scripts are x86_64 only, so keep `KEYWORDS="~amd64"`
  and do not add a HIP path or extra keywords.

## sci-ml/tela: runtime tree and build

- Install an upstream-style runtime tree under `/usr/lib/tela`:
  - `bin/tela` (with `/usr/bin/tela` symlinked to it via `dosym -r`)
  - `lib/{libtela.so,libtela_w4a4.so}` plus `lib/codec_gazer/...`
  - `assets/` and `presets/`
  - headers in `/usr/include/tela/`
  - the resolved CUDA architecture list in `/usr/lib/tela/cuda_archs` for
    `pkg_postinst`
  The plugin finds `tela` on `PATH`, treats `/usr/lib/tela` as its runtime root
  and loads `lib/libtela.so` from it; the binary resolves its own assets through
  `/proc/self/exe`. Do not split back into lib64/share paths.
- Keep the CMake patch making the CLI `INSTALL_RPATH` follow
  `CMAKE_INSTALL_LIBDIR` and turning `TELA_ASSETS_DIR` into a cache variable:
  - Both the release ebuild and `tela-9999.ebuild` reference it from `PATCHES`;
    when bumping, re-derive its hunks against the new `native/CMakeLists.txt`,
    rename the patch file, update both `PATCHES` entries, and verify with
    `patch -p1 --fuzz=0 --dry-run`. Inspect CMake's `target_compile_definitions`
    lines on bump because new static libraries can change which targets receive
    `TELA_ASSETS_DIR`.
  - Pass `-DCMAKE_INSTALL_LIBDIR=lib`, `-DCMAKE_BUILD_WITH_INSTALL_RPATH=ON`,
    `-DCMAKE_SKIP_BUILD_RPATH=OFF`, `'-DCMAKE_INSTALL_RPATH=$ORIGIN'` and
    `-DTELA_ASSETS_DIR=/usr/lib/${PN}/assets`, plus `-DTELA_TESTS=OFF`,
    `-DTELA_ROOFLINE_BENCH=OFF` and `-DTELA_WARNINGS_AS_ERRORS=OFF` (check option
    names still exist upstream).
- Build only `tela-cli libtela.so tela_w4a4` with `cmake_build` (the CLI target is
  `tela-cli` with `OUTPUT_NAME tela`, so pass `libtela.so` to name the shared
  library target). Do not build `tela-bench` (needs NVML) or `tela-validate` (test
  utility), and never `cmake --install`. Copy `${BUILD_DIR}/tela`,
  `libtela.so` and `libtela_w4a4.so` with `doexe`/`doins` and set library perms
  `0755`.
- Check `native/CMakeLists.txt` and `THIRD_PARTY_NOTICES.txt` on bump for newly
  bundled libraries, output targets or renamed docs/headers; confirm every file
  named in `src_install` (`README.md`, `THIRD_PARTY_NOTICES.txt`, `docs/...`,
  `assets`, `presets`, `include/tela`) still exists.

## CUDA and toolchain

- Resolve CUDA architectures from `CMAKE_CUDA_ARCHITECTURES` (e.g. in
  `/etc/portage/env/tela`) or `CUDAARCHS`; if unset or `native`, query
  `nvidia-smi --query-gpu=compute_cap --format=csv,noheader` (converting `12.0` to
  `120`) and `die` with a clear message if it fails. Cache the result in
  `_TELA_CUDA_ARCHS` so configure and `pkg_postinst` use the same value, write it
  to `${T}/cuda_archs` and install it as `cuda_archs`. Never hardcode a GPU model
  or architecture list in the ebuild.
- Use `cuda_gccdir` and build all C/C++ objects with that same GCC (`CC`, `CXX`,
  `CUDAHOSTCXX` under `local -x`) so libstdc++ ABI matches nvcc's host compiler;
  keep `CUDACXX` from `tc-getPROG CUDACXX nvcc`. Verify host GCC compatibility
  whenever the CUDA toolkit is upgraded.
- `dev-util/nvidia-cuda-toolkit` belongs in `BDEPEND`, `DEPEND` and `RDEPEND`
  (libcudart/libcublasLt are linked at run time); `x11-drivers/nvidia-drivers`
  and `media-video/ffmpeg` are also runtime dependencies. Use `cuda_add_sandbox`
  and `addpredict "/dev/char/"` as in the ebuild.

## Codec gazer (private FFmpeg 5.1)

- `--ref-tokens codec` needs the minimal patched FFmpeg 5.1 (LGPL-2.1+) fetched
  as the separate distfile `https://ffmpeg.org/releases/ffmpeg-5.1.tar.bz2`.
  Apply `${S}/native/third_party/ffmpeg_gazer/ffmpeg-5.1.patch` to `FFMPEG_S`
  (`ffmpeg-5.1`) inside `src_unpack()` after checking the file exists — never
  patch the tela `${S}` tree with it.
- Diff upstream's `scripts/build_codec_gazer.sh` on each bump for changed
  configure flags or enabled decoders/demuxers. Build shared, PIC (`-fPIC` in
  CFLAGS/CXXFLAGS), minimal, installed to private `${T}/codec_gazer`, with
  FFmpeg's own `./configure` (not `econf`). Keep the `$ORIGIN` rpath appended to
  `ffbuild/config.mak` and `-DTELA_CODEC_GAZER_ROOT="${T}/codec_gazer"`.
- Keep FFmpeg 5.1 sonames (`libavformat.so.59`, `libavcodec.so.59`,
  `libavutil.so.57`) away from system `media-video/ffmpeg`: install real library
  files under `/usr/lib/tela/lib/codec_gazer` (`fperms 0755`) and place symlinks in
  `/usr/lib/tela/lib` pointing to `codec_gazer/<file>`, naming each link from the
  SONAME read with `readelf -d` rather than hardcoding filenames.

## Licensing, docs and Portage ownership

- Engine license is `BUSL-1.1` (`licenses/Tela-BUSL-1.1`); codec gazer is
  `LGPL-2.1+` (`licenses/Tela-CodecOPSD-FFmpeg-2.1`); bundled third-party code
  adds MIT/BSD/Apache notices. Keep `LICENSE` and installed notices in step with
  `THIRD_PARTY_NOTICES.txt` and `native/third_party/`.
- Keep `files/README.gentoo` and `pkg_postinst` accurate: model weights are not
  shipped (`tela doctor`, `TELA_MODELS`, `COMFYUI_MODELS`); `pkg_postinst` warns
  about the compiled `cuda_archs` and that `tela serve` is an unauthenticated HTTP
  API that must stay on localhost/VPN; state the BUSL-1.1 commercial-use terms.

## media-gfx/comfyui-mie-tela: packaging and tracking

- Upstream tags are not published reliably (and release detection may compare
  releases rather than commits): pin the release commit in `EGIT_COMMIT` using
  the commit that sets `version = "..."` in `pyproject.toml` (`gh api
  repos/MieMieeeee/ComfyUI-Mie-Tela/commits?path=pyproject.toml`), use that value
  as PV, and keep `SRC_URI` pointing at the GitHub commit archive with explicit
  `S`. Keep the `github-pyproject` lookup in `.github/scripts/check-updates.sh`.
- Check installed file globs and docs against the tarball on bump: install
  `./*.py`, `./*.json`, `./pyproject.toml`, `./js` and `./example_workflows` into
  `/usr/lib/${PN}/custom_nodes/${PN}`; do not install README screenshots in
  `assets/` or test-only folders (check whether folders such as `locales/` are
  referenced at runtime or only by `tests/` before adding them). Only run
  `dodoc` on markdown files verified present.
- Keep `RDEPEND` on `media-gfx/comfyui`, `media-video/ffmpeg` and `sci-ml/tela`
  (Python packages like torch, numpy, safetensors, av and PIL come from ComfyUI's
  dependency tree — verify new imports against that tree before adding deps).
- Write `/etc/comfyui/extra_model_paths.d/comfyui-mie-tela.yaml` pointing
  `custom_nodes` at `/usr/lib/${PN}/custom_nodes`; the ComfyUI launcher passes
  every yaml in that directory via `--extra-model-paths-config`. Do not install
  into user profiles.
- Portage owns Tela and the plugin directory: never run or enable the plugin's
  runtime installer or "Update Tela" download path as a supported update route.
  The plugin launches system `/usr/bin/tela` (no `TELA_EXECUTABLE` needed).
  On bump, check `prestartup_script.py`, `install.py`, `runtime_node.py` and
  `runtime_release.json` for changes to offline startup backups, runtime version
  pins, ABI expectations (`abi` in `runtime_release.json` vs `engine.h`) or
  management-blocker logic; if `runtime_release.json` recommends a newer engine
  ABI than `sci-ml/tela` provides, bump `sci-ml/tela` together with the plugin.
  Entries with `"recommended": false` are optional and do not force an engine
  bump when their `abi` already matches.

## Tracking exclusions

- `sci-ml/tela` is listed in `.github/install-skip.txt` because CI's stage3 lacks
  cmake, ninja and CUDA. Keep that entry until CI provides those build deps.
