---
name: comfyui
description: Gentoo overlay packaging rules for media-gfx/comfyui and its pinned ComfyUI asset and runtime dependency packages. Use when bumping, patching, or validating ComfyUI, comfyui-embedded-docs, comfyui-frontend-package, comfyui-workflow-templates, comfy-kitchen, or comfy-aimdo.
---

# ComfyUI packaging notes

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
- `nvcc` accepts host GCC only up to the toolkit's maximum supported version
  (`GCC_MAX_VER` / compatibility list in the Gentoo `nvidia-cuda-toolkit` build).
  On a CUDA toolkit bump, check that limit and the GCC selected for nvcc; do not
  assume the host default GCC works when builds stop with "unsupported GNU version".
- Keep CUDA architecture feature suffixes aligned with upstream `setup.py`'s
  arch mapping (e.g. family-specific `f` targets on Blackwell, `a` on Hopper) as
  upstream's policy evolves, rather than pinning suffix rules to a toolkit version.
- Keep the notices in `pkg_setup` and `pkg_postinst` of the comfy-kitchen ebuild in
  step with this behaviour.
