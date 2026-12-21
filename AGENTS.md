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

## Upstream self-updaters

- Portage owns upgrades. If an application ships its own updater (Sparkle,
  electron-updater, an in-app release check, a distro-specific `.deb` updater,
  or an upgrade agent), disable it by default so it cannot replace
  Portage-owned files or run `sudo`, `pkexec`, `dpkg`, or `apt` behind
  Portage's back.
- Prefer the application's supported configuration or environment switch. If
  none exists, remove the updater component or patch its initializer during
  `src_prepare()`, validating the expected input and calling `die` on a
  mismatch. For in-place binary patches (for example Electron `app.asar`
  files), keep the replacement byte length identical so embedded offsets stay
  valid, and verify exactly one match before editing.
- Leave user-visible release checks off by default. An opt-in is acceptable
  only when it reports updates without installing or modifying files outside
  the user's own data directory.
- Mention the disabled updater in `pkg_postinst` and keep the mechanism
  documented in the package ebuild or its skill. Disabling or re-enabling an
  updater in a published ebuild is a packaging change and needs a revision
  bump.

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

## Package-specific skills

Detailed package notes live in project skills under `.agents/skills/`, so agents
load them only when working on the matching package. Keep skills limited to
cross-package or unusually complex packaging; ordinary package details stay in
the ebuild comments and general rules stay in this file. Read the relevant
`SKILL.md` before changing that package:

- `.agents/skills/comfyui/SKILL.md` for `media-gfx/comfyui` and its asset and
  runtime dependency packages.
- `.agents/skills/pytorch-stack/SKILL.md` for `sci-ml/einops`,
  `sci-ml/kornia`, `sci-ml/kornia-rs`, `sci-ml/spandrel`,
  `sci-ml/torchaudio`, `sci-ml/torchsde`, and `dev-python/trampoline`.
- `.agents/skills/strata/SKILL.md` for `sci-ml/strata`.
- `.agents/skills/tela/SKILL.md` for `sci-ml/tela` and
  `media-gfx/comfyui-mie-tela`.
