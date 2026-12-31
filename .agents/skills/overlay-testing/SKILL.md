---
name: overlay-testing
description: Network fetching and Docker build/testing rules for the ruizhi-overlay Gentoo ebuild repository. Use when fetching upstream sources, accessing GitHub or PyPI, using slow-download mirrors, or validating overlay packages in Docker.
---

# Network and Docker testing

- Do not use the proxy by default. Only when a download fails, stalls, or is
  abnormally slow, use the local HTTP proxy `http://127.0.0.1:10808` through
  command environment variables; never hard-code it in an ebuild, `SRC_URI`,
  `Manifest`, or repository file. Give manual `curl` fetches `--max-time` (and
  `-C -` when resuming) so a stalled transfer fails fast instead of hanging.
- To test a `.deb` ebuild's `src_prepare` edits locally on a non-Debian host
  without `dpkg-deb`, unpack with `ar p file.deb data.tar.* | tar -x...` (or
  reuse the extracted tree). Put pre-fetched distfiles named after their
  expected `${P}` filenames into a temp `DISTDIR` when running
  `pkgdev manifest` offline/slow-network.
- Some origins are normally very slow from this network, especially PyPI
  downloads for ComfyUI and the Python/PyTorch stack. For local fetching,
  dependency inspection, or test setup, use a Chinese mirror (for example a
  Tsinghua or USTC PyPI mirror) through temporary command environment or tool
  configuration such as `PIP_INDEX_URL`. Apply the same temporary-mirror
  approach to other slow ecosystems. Keep committed ebuild `SRC_URI` values on
  the canonical upstream URLs, and verify versions and checksums against
  upstream rather than trusting the mirror.
- Docker containers need `--network host` when they must reach that loopback
  proxy, for example `docker run --network host ...`.
- Fetch DataGrip and WeChat source archives without the configured proxy.
- Prefer read-only bind mounts for this overlay during container builds. Use
  temporary directories for distfiles, Portage state, logs, and generated
  packages.
- The `docker-gentoo:latest` image may not have the GURU repository configured.
  For local tests, register this overlay with a temporary `repos.conf` using
  `masters = gentoo`; do not change the repository's real
  `metadata/layout.conf`, which correctly declares `masters = gentoo guru`.
- A real build of a meaningful source package catches regressions; Docker
  validation is optional. Do not describe a configure-only check as a
  successful build.
