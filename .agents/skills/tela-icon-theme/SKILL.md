---
name: tela-icon-theme
description: Gentoo overlay packaging rules for x11-themes/tela-icon-theme, the Tela icon theme for desktops. Use when bumping, patching, or validating tela-icon-theme. This is unrelated to the sci-ml/tela inference engine.
---

# tela-icon-theme packaging notes

- Package location: `x11-themes/tela-icon-theme`. This is the flat colorful
  desktop icon theme from `vinceliuice/Tela-icon-theme`, unrelated to
  `sci-ml/tela` and `media-gfx/comfyui-mie-tela`.
- Keep both the release ebuild and
  `tela-icon-theme-99999999.ebuild` (git-r3, upstream `main` branch). The
  release tag uses `YYYY-MM-DD`, while the Gentoo PV is `YYYYMMDD`; the
  `github-date-iso` entry in `.github/scripts/check-updates.sh` handles that
  mapping. Keep both synchronized.
- `IUSE="+hardlink kde minimal"`:
  - `hardlink` hardlinks identical icon files with
    `sys-apps/util-linux[hardlink]`; keep its build dependency conditional.
  - `kde` installs the KDE Plasma folder colour variants (`-c`).
  - `minimal` installs only the standard colour variant (`standard`);
    otherwise pass `-a` for all variants.
- Disk-space checks are phase-specific and vary by USE combination:
  `CHECKREQS_DISK_USR=1700M` with `hardlink`, `2600M` without, and skipped
  for `minimal`. Keep the checks in both `pkg_setup()` and `pkg_pretend()`.
- `src_prepare()` removes `gtk-update-icon-cache` from upstream's `install.sh`
  because the `xdg` eclass handles the icon cache. Keep that edit validated
  with `sed ... || die` and re-check it on bumps.
- Run upstream `install.sh` with `-d "${ED}/usr/share/icons"` and the selected
  options; run `hardlink -pot` when the USE flag is enabled, then remove
  dangling symlinks (`find "${ED}" -xtype l -print -delete`) to avoid QA
  warnings.
- `DOCS` is `AUTHORS README.md tela-dark.png tela-light.png`, and the package
  sets `RESTRICT="binchecks strip test"`. The metadata USE descriptions live
  in `metadata.xml`; keep them in step with the ebuild flags.
