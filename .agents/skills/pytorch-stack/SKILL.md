---
name: pytorch-stack
description: Gentoo overlay packaging rules for the PyTorch-dependent Python packages sci-ml/einops, sci-ml/kornia, sci-ml/kornia-rs, sci-ml/spandrel, sci-ml/torchaudio, sci-ml/torchsde, and dev-python/trampoline. Use when bumping, patching, or validating these packages.
---

# PyTorch Python stack

- These packages do not package PyTorch or TorchVision themselves. Depend on the
  Gentoo/GURU `sci-ml/pytorch` and `sci-ml/torchvision` packages with the
  matching single Python implementation.
- The PyTorch-bound packages (`kornia`, `kornia-rs`, `spandrel`, `torchaudio`,
  `torchsde`) use `DISTUTILS_SINGLE_IMPL=1`. Use `${PYTHON_SINGLE_USEDEP}` for
  PyTorch/TorchVision and `${PYTHON_USEDEP}` inside `python_gen_cond_dep` for
  pure-Python dependencies. Keep `PYTHON_COMPAT` aligned with the Python
  targets enabled in Gentoo's `sci-ml/pytorch` (and check upstream's supported
  Python range) before adding or dropping an interpreter.
- `sci-ml/einops` and `dev-python/trampoline` are pure Python: set their
  `PYTHON_COMPAT` from upstream package metadata without tying them to
  PyTorch's interpreter list unless a package here actually needs that.

## Package notes

- `sci-ml/einops`: `distutils-r1` + `pypi`, hatchling backend,
  `EPYTEST_PLUGINS=()`, tests enabled with `distutils_enable_tests pytest`.
- `sci-ml/kornia`: `distutils-r1`, hatchling backend, source tarball from the
  GitHub `v${PV}` tag. Check upstream's `pyproject.toml`/`requirements` on each
  bump for its PyTorch, `kornia-rs`, NumPy and packaging minimums and keep
  `RDEPEND` (especially the `kornia-rs` minimum) in step.
- `sci-ml/kornia-rs`: wheel-only prebuilt package. Upstream publishes
  manylinux x86_64 CPython-specific wheels for selected interpreters, so set
  `PYTHON_COMPAT` to the CPython versions for which wheels actually exist and
  keep `RESTRICT="strip"` with `QA_PREBUILT`. `SRC_URI` pins one explicit PyPI
  wheel URL per interpreter; when bumping, update every URL, verify each wheel
  filename's `cp3XX` tag matches `PYTHON_COMPAT` and its platform tag matches
  `AMD64_WHL_TAIL`, then refresh `Manifest`. `S` is `${WORKDIR}`; `src_unpack()`
  copies `${A}` into `${S}/wheel/`, and `python_install()` asserts the expected
  wheel before running `installer`. The build dependency is
  `dev-python/installer[${PYTHON_USEDEP}]`.
- `sci-ml/spandrel`: `distutils-r1` + `pypi`, setuptools backend. `RDEPEND`
  requires PyTorch, TorchVision, `sci-ml/safetensors`, NumPy, `sci-ml/einops`,
  and typing-extensions with the matching usedeps.
- `sci-ml/torchaudio`: `distutils-r1`, setuptools backend, source tarball from
  the GitHub `v${PV}` tag with `S="${WORKDIR}/audio-${PV}"`. Re-check upstream's
  PyTorch version matrix and build scripts on each bump: keep the minimum
  `sci-ml/pytorch` version in `RDEPEND` and the `USE=cuda` requirement on a CUDA
  build of PyTorch aligned with upstream's declared minimums. `python_compile()`
  exports `USE_CUDA`, `USE_ROCM=0`, and `BUILD_CUDA_CTC_DECODER=0`, and builds
  with one job using `MAX_JOBS="$(get_makeopts_jobs)" distutils-r1_python_compile -j1`.
  Tests need `soundfile` and a network corpus, so keep `RESTRICT="test"`.
- `sci-ml/torchsde`: `distutils-r1` + `pypi`, setuptools backend. `RDEPEND`
  covers PyTorch plus NumPy, SciPy and `dev-python/trampoline`, and `BDEPEND`
  carries `dev-python/setuptools` and `dev-python/wheel`; re-check upstream
  `setup.py`/`pyproject.toml` for current minimum versions on each bump.
- `dev-python/trampoline`: wheel-only package on `pypi` with
  `DISTUTILS_USE_PEP517=no` and `SRC_URI="$(pypi_wheel_url "${PN}")"`. Keep
  `S="${WORKDIR}"`, the no-op `src_compile()`, and the `installer`-based
  `install_wheel()` so the wheel is installed with its metadata rather than
  being built from source.

## Update tracking

- `.github/scripts/check-updates.sh` tracks `einops`, `kornia`, `kornia-rs`,
  `spandrel`, `torchaudio`, and `torchsde` through their GitHub `v` tags.
  `trampoline` is not in the checker; if adding it, use the PyPI wheel/source
  version rather than assuming a GitHub tag.
- Bump related packages together when a dependency minimum changes (for
  example `kornia` and `kornia-rs`, or `torchsde` and `trampoline`), and run
  `pkgdev manifest` for every package whose distfile changes.
