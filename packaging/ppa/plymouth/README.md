# Plymouth incomplete-CSI boot-hang backport

This package is Ubuntu Resolute's unmodified
`plymouth 24.004.60+git20250831.4a3c171d-0ubuntu8.2` source plus upstream commit
[`45655f12`](https://gitlab.freedesktop.org/plymouth/plymouth/-/commit/45655f12fa2d5553ab4ba509f2e203c249191664).
The commit fixes a non-advancing loop in `on_key_event()` when a terminal read
ends partway through a CSI control sequence: `continue` becomes `break`, so the
partial sequence waits for the next read instead of being rescanned forever.

The backport version is
`24.004.60+git20250831.4a3c171d-0ubuntu8.3~rk1`. It sorts above Ubuntu's
`-0ubuntu8.2` and below a future Ubuntu `-0ubuntu8.3`. Re-cut it whenever
Ubuntu publishes a newer resolute `plymouth`, because Launchpad then flags the
PPA copy as outdated and apt would replace it with a version that lacks the
fix (checked against `getPublishedSources` for the primary archive).

`-0ubuntu8.2` was still in `resolute-proposed` when this rebase was cut on
2026-12-15. Over `-0ubuntu8` it adds the early-reload fix
`lp2144770-Fix-reload-when-happening-early.patch` (`src/main.c`, LP: #2144770,
from `-0ubuntu8.1`) and seven DRM-renderer patches that draw a tiled monitor as
one display (LP: #2167376). None touches `ply-keyboard.c`, so `45655f12` still
applies unchanged as the last quilt patch.

The fix is correct but did not cure the ROCK 5B boot stall it was picked up
for; see [W20](../../../status.md#watch-w20).

## Build

The helper [`build-source-package.sh`](build-source-package.sh) downloads the
exact Ubuntu source files from Launchpad, verifies their pinned SHA-256 digests,
adds the single DEP-3 patch and changelog entry, and creates an unsigned source
package. Drive it through the packaging front door rather than directly:

```bash
bash packaging/ppa/build-source-packages.sh plymouth
```

Generated source and artifacts are written below `packaging/ppa/out/`, which is
git-ignored. The patch only changes `libply-splash-core`; rebuilding the full
source keeps all binary package versions synchronized.

For a local native binary validation, build the generated tree with the system
tool path required by this repository:

```bash
cd packaging/ppa/out/work/plymouth-24.004.60+git20250831.4a3c171d
PATH=/usr/sbin:/usr/bin:/sbin:/bin dpkg-buildpackage -b -us -uc
```

## Upload

Sign and upload the exact source changes file:

```bash
debsign -k 0FDDE6BC55FF095DF2A92BB78F3025C4AA2228E6 \
  packaging/ppa/out/artifacts/plymouth_24.004.60+git20250831.4a3c171d-0ubuntu8.3~rk1_source.changes
dput ppa:yi-ding/ubuntu-rock-5b \
  packaging/ppa/out/artifacts/plymouth_24.004.60+git20250831.4a3c171d-0ubuntu8.3~rk1_source.changes
```

**2026-12-15 (`-0ubuntu8.3~rk1`, on `-0ubuntu8.2`):** the helper verified the
pinned Ubuntu files (the orig tarball is unchanged from `-0ubuntu8`; the `.dsc`
checksums validated, but its uploader signature was not checked because that
key is not in the local keyrings). The extracted source carries 28 quilt
patches ending in the CSI fix, and a local `dpkg-buildpackage -b` produced all
nine binary packages. The `.dsc`, `.buildinfo` and source `.changes` were
signed with `0FDDE6BC55FF095DF2A92BB78F3025C4AA2228E6` (good signatures),
`dput --check-only` passed, and `dput` uploaded at 21:35 UTC. Launchpad
accepted it as source publication
[`19089871`](https://launchpad.net/~yi-ding/+archive/ubuntu/ubuntu-rock-5b/+sourcepub/19089871)
(`Pending`, created 21:35 UTC); arm64 build
[`34263099`](https://launchpad.net/~yi-ding/+archive/ubuntu/ubuntu-rock-5b/+build/34263099)
was `Needs building` at commit time. Rechecked 2026-12-16: the build was
`Successfully built` at 21:42 UTC and the source and its arm64 binaries
Published at 22:16 UTC on 2026-12-15; the board installed it from the PPA
at 19:59 PST that evening. Signed-artifact SHA-256 values:

- Debian tar: `7f0fd06bcc6af9d7d2a8db92a9c662cc72d447d8949457228d1cb0d65301a1a3`;
- `.dsc`: `78b08834a5718c4acd13b43e51c7a6334bf801c9e0124dfcb5a92b0b20b34ec8`;
- `.buildinfo`: `3f33798b59281fe97a46c024d41afc383ef4d005d11f2cfd2d3563b36882047c`;
- source `.changes`: `0fd1aec66f24dd549267c8a01c177dc6536d88fb08fd8dbd90a099189e738b3f`.

**2026-07-23 (`-0ubuntu8.1~rk1`, on `-0ubuntu8`):** the signed source upload
was accepted as Launchpad source
publication
[`18636085`](https://launchpad.net/~yi-ding/+archive/ubuntu/ubuntu-rock-5b/+sourcepub/18636085).
Its arm64 build
[`33428910`](https://launchpad.net/~yi-ding/+archive/ubuntu/ubuntu-rock-5b/+build/33428910)
completed successfully, and all nine binary publications are Published in the
normal PPA as rechecked through Launchpad's API on 2026-08-05.

Installing the rebuilt `plymouth` package queues Ubuntu's `update-initramfs`
trigger. Confirm that the target initramfs contains the PPA's rebuilt
`libply-splash-core.so.5` before rebooting.
