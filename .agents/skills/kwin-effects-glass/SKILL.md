---
name: kwin-effects-glass
description: Gentoo overlay packaging rules for kde-misc/kwin-effects-glass. Use when adding, bumping, patching, or validating the KWin glass effect package.
---

# kwin-effects-glass packaging notes

- Package location: `kde-misc/kwin-effects-glass`.
- Keep both a release ebuild and `kwin-effects-glass-9999.ebuild` tracking the
  upstream `main` branch.
- The package is Wayland-first. Its CMake switches are `GLASS_WAYLAND` and
  `GLASS_X11`; expose X11 with the Gentoo `X` USE flag.
- KDecoration3 is provided by `kde-plasma/kdecoration`, not
  `kde-frameworks/kdecoration`.
- Keep compatibility backports only on affected release ebuilds, and remove
  them when a later upstream release includes the fix.
