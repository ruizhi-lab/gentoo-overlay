---
name: tela
description: Gentoo overlay packaging rules for sci-ml/tela and its ComfyUI custom nodes media-gfx/comfyui-mie-tela, including CUDA architecture selection, the private FFmpeg 5.1 codec gazer, runtime tree layout, and system custom-node integration. Use when bumping, patching, or validating Tela or ComfyUI-Mie-Tela.
---

# Tela packaging notes

- Package locations: `sci-ml/tela` is the CUDA inference engine and
  `media-gfx/comfyui-mie-tela` is its ComfyUI custom node set. They are a
  paired package: keep the runtime-tree layout that the plugin resolves.
- Tela has no HIP backend. It targets NVIDIA RTX 20 series and newer (sm_75+),
  its release archives and build scripts are x86_64 only, and the ebuild is
  `KEYWORDS="~amd64"`. Do not add a HIP path or unsupported keywords.

## Runtime tree and plugin integration

- Install `sci-ml/tela` as an upstream-style runtime tree under
  `/usr/lib/tela`:
  - `/usr/lib/tela/bin/tela`
  - `/usr/lib/tela/lib/{libtela.so,libtela_w4a4.so}`
  - `/usr/lib/tela/lib/codec_gazer/...`
  - `/usr/lib/tela/assets/` and `/usr/lib/tela/presets/`
  - `/usr/include/tela/{engine.h,w4a4_c.h}`
  - `/usr/bin/tela` as a symlink to `/usr/lib/tela/bin/tela`
- Keep the runtime tree layout. `comfyui-mie-tela` finds `tela` on `PATH`,
  treats `/usr/lib/tela` as its runtime root, and loads `libtela.so` from
  `lib/`. The previous FHS split (bin in `/usr/bin`, libraries in
  `/usr/lib64`, assets in `/usr/share/tela`) broke that lookup.
- Keep `files/tela-0.5.26-libdir-rpath.patch` (or its re-derived successor):
  it makes the CLI RPATH follow `CMAKE_INSTALL_LIBDIR` and makes
  `TELA_ASSETS_DIR` a cache variable. Pass `-DCMAKE_INSTALL_LIBDIR=lib`,
  `-DCMAKE_BUILD_WITH_INSTALL_RPATH=ON`, `-DCMAKE_SKIP_BUILD_RPATH=OFF`,
  `'-DCMAKE_INSTALL_RPATH=$ORIGIN'`, and
  `-DTELA_ASSETS_DIR=/usr/lib/${PN}/assets`. Re-derive the patch and rename it
  when bumping, since both the release and `9999` ebuild use it.
- Build only `tela-cli libtela.so tela_w4a4`. Do not build `tela-bench` (needs
  NVML) or `tela-validate` (test utility). Copy the built files with `doexe`
  and `doins`; do not call `cmake --install`.
- `media-gfx/comfyui-mie-tela` installs its nodes as a system custom node, not
  in a user's ComfyUI directory:
  - `/usr/lib/comfyui-mie-tela/custom_nodes/comfyui-mie-tela/`
  - `/etc/comfyui/extra_model_paths.d/comfyui-mie-tela.yaml`
- The yaml entry adds `/usr/lib/comfyui-mie-tela/custom_nodes` to ComfyUI's
  `custom_nodes` search path. The ComfyUI launcher (`media-gfx/comfyui`
  0.49.3-r1 and newer) passes every yaml file in that directory with
  `--extra-model-paths-config`; do not copy nodes into the user's profile.
- Do not run or package the plugin's own runtime installer (`install.py` or
  the "Update Tela" button) as a supported path: the plugin directory is
  root-owned and updates go through `emerge`. The plugin launches the system
  `/usr/bin/tela`; no `TELA_EXECUTABLE` setting is needed.

## Version bumps and update tracking

- `sci-ml/tela` keeps both the release ebuild and
  `tela-9999.ebuild` (git-r3, `EGIT_BRANCH=main`). The release tarball comes
  from the `v${PV}` tag, and the FFmpeg 5.1 codec gazer tarball is a separate
  distfile used by both ebuilds.
- `media-gfx/comfyui-mie-tela` upstream publishes no tags or releases. Pin the
  release commit with `EGIT_COMMIT`, use the version from `pyproject.toml`,
  and update it through the `github-pyproject` lookup in
  `.github/scripts/check-updates.sh`.
- `media-gfx/comfyui-mie-tela` installs only `*.py`, `*.json`,
  `pyproject.toml`, `js/`, and `example_workflows/`. Do not install the
  README screenshots under `assets/`. Its `RDEPEND` is `media-gfx/comfyui`,
  `media-video/ffmpeg`, and `sci-ml/tela`; Python dependencies come from
  ComfyUI and its dependency tree.

## CUDA and toolchain

- Choose CUDA architectures from `CMAKE_CUDA_ARCHITECTURES` (for example in
  `/etc/portage/env/tela`) or `CUDAARCHS`; if neither is set, read the build
  host's GPU compute capabilities with `nvidia-smi` and fail if that does not
  answer. Cache the resolved list in `_TELA_CUDA_ARCHS` so configure and
  `pkg_postinst` see the same value; install it as
  `/usr/lib/tela/cuda_archs` and report it in `pkg_postinst`. Never hardcode a
  GPU model or architecture list in the ebuild.
- Use `cuda_gccdir` and build every C and C++ object with the same GCC that
  nvcc accepts (`CC`, `CXX`, `CUDAHOSTCXX`); mixing the default compiler's
  libstdc++ with nvcc's compiler breaks linking. Keep `CUDACXX` from
  `tc-getPROG ... nvcc` and `CUDA_DEP="dev-util/nvidia-cuda-toolkit"` in
  `BDEPEND`, `DEPEND`, and `RDEPEND` as upstream needs.
- `RDEPEND` also needs `x11-drivers/nvidia-drivers` at runtime, and
  `media-video/ffmpeg` is the CLI's media helper for video encoding and
  reference media handling.

## Codec gazer (private FFmpeg 5.1)

- `tela --ref-tokens codec` needs the minimal patched FFmpeg 5.1 "codec gazer"
  (LGPL-2.1+). Fetch `https://ffmpeg.org/releases/ffmpeg-5.1.tar.bz2` as a
  distfile and apply the patch shipped in the tela tree at
  `native/third_party/ffmpeg_gazer/ffmpeg-5.1.patch` during `src_unpack()` to
  a separate `FFMPEG_S` tree, never to `${S}`.
- Build it as upstream's `scripts/build_codec_gazer.sh` does: shared, PIC,
  minimal, in a private `${T}/codec_gazer` prefix. Its shared libraries keep
  FFmpeg 5.1 sonames (`libavformat.so.59`, `libavcodec.so.59`,
  `libavutil.so.57`) and must not collide with the system
  `media-video/ffmpeg`. Install the real files under
  `/usr/lib/tela/lib/codec_gazer` and put soname links beside `libtela.so` in
  `/usr/lib/tela/lib`, reading each soname from the built library with
  `readelf`.
- Keep the codec gazer's `-fPIC`, `$ORIGIN` rpath, minimal configure switches,
  and the `TELA_CODEC_GAZER_ROOT` CMake setting in step with upstream.

## Licence and notices

- Tela is `BUSL-1.1` (custom `licenses/Tela-BUSL-1.1`), the patched codec
  gazer is LGPL-2.1+ (`licenses/Tela-CodecOPSD-FFmpeg-2.1`), and bundled
  components are MIT, BSD-3, and Apache-2.0. Keep the licence texts installed
  under `/usr/share/licenses/${PF}/` and keep `LICENSE` accurate.
- Keep `files/README.gentoo`, `pkg_postinst`, and `metadata.xml` in step with
  the actual package: model weights are not shipped (point users at
  `tela doctor`, `TELA_MODELS`, and `COMFYUI_MODELS`), the codec gazer and
  runtime tree layout are package-specific, and `tela serve` has no
  authentication and must not be exposed publicly.
- `sci-ml/tela` is listed in `.github/install-skip.txt` because CI's stage3
  image lacks cmake, ninja, and the CUDA toolkit. Keep that entry until CI can
  provide the build dependencies.
