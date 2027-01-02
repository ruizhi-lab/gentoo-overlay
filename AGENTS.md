# Agent Guidelines

Preserve unrelated user changes, follow existing package style, and write all
repository content (comments, docs, patches, commits, GitHub text) in English.

## Overlay workflow

- Use EAPI 8 for new ebuilds unless upstream or Gentoo requires newer. Every
  package needs a valid `metadata.xml` and a current thin, unsigned `Manifest`
  updated with `pkgdev manifest`.
- Run `pkgcheck scan` (with a task-specific `XDG_CACHE_HOME` under `/tmp` if
  needed), `xmllint --noout metadata.xml` and `git diff --check`.
- When fetching distfiles manually (proxy or mirror workarounds), download them
  straight into the Portage `DISTDIR` configured in `/etc/portage/make.conf`
  (currently `/data/gentoo/distfiles`) under their expected `${P}` filenames,
  not throwaway temp directories, so `pkgdev manifest` and builds reuse them.
- On bumps, remove superseded release ebuilds but keep intentional live `9999`
  ebuilds. Add a revision (`-r1`) to a published ebuild only when build/install
  script logic or patches change (or updater behaviour changes); pure Manifest
  hash corrections and unpublished ebuilds still being prepared do not need one.
- Add new release packages to `.github/scripts/check-updates.sh` when upstream
  has a reliable machine-readable version source, and test unusual tag-to-PV
  mappings.
- After completing overlay changes, commit only the intended files and push to
  the configured remote.

## Dependencies and USE flags

- Verify dependency names, versions and USE requirements from authoritative
  upstream docs/build metadata and Gentoo or GURU; never guess.
- Use `BDEPEND` for build-host tools, `DEPEND` for headers/libraries and `RDEPEND`
  for runtime requirements. Check inherited eclasses first (`ecm.eclass` already
  supplies `extra-cmake-modules`) and prefer global USE names (`X`, not `x11`).
- For Wayland-first packages with optional X11 support, use
  `IUSE="+wayland X"` with suitable `REQUIRED_USE` unless upstream requires
  otherwise.

## Patches

- Make deterministic source edits in `src_prepare()`, not `src_compile()`.
  Checked `sed` with `die` on unexpected input is fine for small build-flag
  changes (and validated `sed` for USE-derived desktop edits at install);
  complete replacement desktop files belong in `files/` via `newmenu`.
- Keep compatibility fixes as patch files under `files/` in `PATCHES`, not ad-hoc
  `sed`. Headers need purpose, author/date, `[PATCH]` subject and upstream
  status/source. Generate hunks against the exact release tarball, verify with
  `patch --dry-run --fuzz=0`, and drop backports when superseded.

## Upstream self-updaters

- Portage owns upgrades. Disable bundled updaters by default (Sparkle,
  electron-updater, in-app self-update release checks, `.deb` or upgrade agents)
  so they cannot replace Portage-owned files or invoke `sudo`, `pkexec`, `dpkg`
  or `apt`.
- Prefer upstream config/env switches; otherwise remove the updater or patch its
  initializer in `src_prepare()` with checked input and `die` on mismatch.
  In-place binary patches (e.g. Electron `app.asar`) must match exactly once and
  preserve replacement byte length. Run the package's disable-updater script on
  the new release's extracted binary on every bump: minified identifiers in the
  matched snippet change across releases, and a 0-match failure means finding
  the new `getVersion()` guard near `autoUpdater` and updating the pattern.
- Keep release checks off by default (opt-in only when they merely report and
  never write outside user data), mention the disabled updater in `pkg_postinst`,
  and revbump published ebuilds when changing updater behaviour.

## Skills

- Load matching notes in `.agents/skills/<name>/SKILL.md` (`overlay-testing`,
  `comfyui`, `pytorch-stack`, `strata`, `tela`) when relevant. Use skills for
  cross-package or unusually complex packaging; ordinary details belong in
  ebuild comments.
- Skills are version-independent references for future upgrades: dependency
  compatibility, build/configure contracts, packaging layout and patch strategy.
  Do not append per-release changelogs or "version X added Y" history, and do not
  hardcode pins or minimum versions that merely describe the current release;
  read current pins from ebuilds and upstream metadata at bump time. Update
  existing rules in place, delete obsolete details, and distil bump lessons into
  general rules without release-version bindings. Version-specific findings
  belong in commit messages, patches or ebuild comments.
