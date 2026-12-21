# Agent Guidelines

Preserve unrelated user changes and follow the existing package style.

## Language

- Write repository comments, documentation, ebuild and patch comments, commit
  messages, and GitHub content in English.

## Overlay workflow

- Use EAPI 8 for new ebuilds unless upstream or Gentoo requires a newer EAPI.
- Every package needs a valid `metadata.xml` and a current thin, unsigned
  `Manifest`. Use `pkgdev manifest` for updates, and run `pkgcheck scan`
  (setting a task-specific `XDG_CACHE_HOME` under `/tmp` if needed),
  `xmllint --noout metadata.xml`, and `git diff --check`.
- A real source build, preferably in `docker-gentoo:latest`, catches
  regressions; Docker validation is optional. Never call a configure-only
  check a successful build.
- On bumps, remove superseded release ebuilds but keep an intentional live
  `9999` ebuild. Changes to a published ebuild need a revision such as `-r1`;
  this does not apply to unpublished ebuilds still being prepared.
- Add new release packages to `.github/scripts/check-updates.sh` when upstream
  has a reliable machine-readable version source, and test unusual tag-to-PV
  mappings.
- After completing overlay changes, commit only the intended files and push to
  the configured remote.

## Dependencies and USE flags

- Verify dependency names, versions, and USE requirements from authoritative
  upstream docs/build metadata and the Gentoo or GURU tree; do not guess.
- Use `BDEPEND` for build-host tools, `DEPEND` for headers/libraries, and
  `RDEPEND` for runtime requirements. Check inherited eclasses first
  (`ecm.eclass` already supplies `extra-cmake-modules`), and prefer global USE
  names (`X`, not a local `x11`).
- For Wayland-first packages with optional X11 support, use
  `IUSE="+wayland X"` and an appropriate `REQUIRED_USE` unless upstream
  requires a different arrangement.

## Patches

- Make deterministic source edits in `src_prepare()`, not `src_compile()`.
  Checked `sed` substitutions are fine for small build-flag changes; call
  `die` on an unexpected input. USE-derived desktop-entry edits may use
  validated `sed` during install; complete replacement desktop files belong
  under `files/` and use `newmenu`.
- Keep compatibility fixes as patch files under `files/` applied via
  `PATCHES`, not ad-hoc `sed`. Patch headers need purpose, author/date, a
  `[PATCH]` subject, and upstream status or source.
- Generate hunks against the exact release tarball and verify with
  `patch --dry-run --fuzz=0`. Backports normally apply only to affected release
  ebuilds and are removed when superseded.

## Upstream self-updaters

- Portage owns upgrades. Disable application-bundled updaters by default
  (Sparkle, electron-updater, in-app release checks, `.deb` or upgrade agents)
  so they cannot replace Portage-owned files or invoke `sudo`, `pkexec`,
  `dpkg`, or `apt`.
- Prefer the application's configuration or environment switch; otherwise
  remove the updater or patch its initializer in `src_prepare()` with checked
  input and `die` on a mismatch. In-place binary patches (such as Electron
  `app.asar`) must preserve replacement byte length and match exactly once.
- Leave release checks off by default; allow opt-in only when they report
  updates without changing files outside the user's data directory. Mention
  the disabled updater in `pkg_postinst`; changing updater behavior in a
  published ebuild needs a revision bump.

## Network and Docker

- Use `http://127.0.0.1:10808` through command environment variables when
  GitHub access needs the local HTTP proxy; never hard-code it in ebuilds,
  `SRC_URI`, or repository files. Docker needs `--network host` for the
  loopback proxy.
- Fetch DataGrip and WeChat source archives without the configured proxy.
- Prefer read-only bind mounts for the overlay in container builds; use
  temporary directories for distfiles, Portage state, logs, and packages.
- If `docker-gentoo:latest` lacks GURU, register the overlay in a temporary
  `repos.conf` with `masters = gentoo`; do not change `metadata/layout.conf`,
  which correctly declares `masters = gentoo guru`.

## Package skills

Detailed notes live in `.agents/skills/<name>/SKILL.md`; load the matching skill
before editing. Keep skills for cross-package or unusually complex packaging;
ordinary details stay in ebuild comments.

- `comfyui`: `media-gfx/comfyui` and its asset/runtime dependency packages.
- `pytorch-stack`: `sci-ml/{einops,kornia,kornia-rs,spandrel,torchaudio,torchsde}`,
  `dev-python/trampoline`.
- `strata`: `sci-ml/strata`.
- `tela`: `sci-ml/tela`, `media-gfx/comfyui-mie-tela`.
