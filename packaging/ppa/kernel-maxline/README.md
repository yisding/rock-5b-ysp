# kernel-maxline/ - maximum-mainline Debian packaging

This directory owns only the Debian packaging overlay for the maximum-mainline
kernel profiles. The kernel-version project itself—its pinned integrations,
patches, config, source ledgers, design record, build entry point, and
verification evidence—lives in
[`kernel-versions/maxline/`](../../../kernel-versions/maxline/README.md).

## Contents

| Path | Responsibility |
|------|----------------|
| [`debian/`](debian/) | Templated source and binary package metadata, payload installation, and maintainer-script generation for the co-installable `public` and `wip` packages. |
| [`kernel-versions/maxline/build-kernel.sh`](../../../kernel-versions/maxline/build-kernel.sh) | Apply the pinned integration delta, overlay this packaging, and build the selected package profile. |

The out-of-tree package layout differs from the in-tree forward-port and
rewrite packages, so its `install-kernel-packages.sh` helper is intentionally a
separate implementation. The shared `write-maintainer-scripts.sh` helper is
still checked for byte-for-byte drift by the repository consistency gate.

Generated source trees and packages remain ignored under
`packaging/ppa/out/maxline/`. They are disposable build artifacts, not inputs
owned by this directory.

## Archive

Maxline source packages go to `ppa:yi-ding/ubuntu-rock-5b-experimental`, per
the [archive topology](../README.md#archive-topology). Both profiles are
co-installable: unique source names, unique binary names, and a unique kernel
release each, so neither can replace the normal system ABI or the recovery
kernel.

The build entry point emits binary packages by default. Pass
`MAXLINE_SOURCE_PACKAGE=1` to get the orig tarball, Debian tarball, `.dsc`, and
source `.changes` that Launchpad requires, written to
`packaging/ppa/out/artifacts`:

```sh
MAXLINE_SOURCE_PACKAGE=1 kernel-versions/maxline/build-kernel.sh public
MAXLINE_SOURCE_PACKAGE=1 kernel-versions/maxline/build-kernel.sh wip
```

Sign and upload with the [publication runbook](../docs/publishing.md). A
successful upload proves transfer only; the kernel-version project owns the
compile and hardware boundary, and no maxline profile has been booted.

**Current upload:** the second pin on Linux `v7.4`,
`7.4.0+git20261221.1+rk3588maxline{public,wip}-0ubuntu1`, which adds the six
series that had to be ported (HDMI 8K, HDMI VRR, DW-DP HDR, SMMUv3 PM,
Hantro fault recovery, and the USB-C DP hotplug bridge). Both source
packages were signed, uploaded at 02:12 UTC on 2026-12-22 (18:12 PST on
2026-12-21), and accepted (`public` source `19245534`, build
[`34742568`](https://launchpad.net/~yi-ding/+archive/ubuntu/ubuntu-rock-5b-experimental/+build/34742568);
`wip` source `19245535`, build
[`34742569`](https://launchpad.net/~yi-ding/+archive/ubuntu/ubuntu-rock-5b-experimental/+build/34742569)).
Both arm64 builds succeeded by 03:01 UTC. They are the first cold,
whole-package builds of this pin, and neither log has a compiler warning.
The sources and all six arm64 binaries are **Published** (binaries at 04:17
UTC), so `apt` now selects this pin. Neither package is installed on the
board, and the binaries' payloads have not been inspected.

**Pending for the next build** (config changed 2026-12-31, not in `20261221.1`): TCP
uses CUBIC by default instead of Reno
([finding](../../../findings/2026-08-01-armbian-rockchip64-defaults-tcp-reno.md)), and
`RT_GROUP_SCHED_DEFAULT_DISABLED=y`, so that PipeWire gets real-time priority
([finding](../../../findings/2026-12-30-rt-group-scheduling-blocks-pipewire-realtime.md)).
Name both in that build's changelog entry.
[W05](../../../status.md#watch-w05) owns the live archive record.

| Binary | `public` bytes | `wip` bytes |
| --- | ---: | ---: |
| `linux-image-ysp-maxline-*-rockchip64` | 56,768,974 | 56,777,674 |
| `linux-dtb-ysp-maxline-*-rockchip64` | 782,748 | 782,456 |
| `linux-headers-ysp-maxline-*-rockchip64` | 17,209,228 | 17,191,826 |

**Previous upload, now Superseded:** 2026-12-21, the first pin on Linux `v7.4`,
`7.4.0+git20261221+rk3588maxline{public,wip}-0ubuntu1`. Both source packages
were signed, uploaded and accepted (`public` source `19243566`, build
[`34740133`](https://launchpad.net/~yi-ding/+archive/ubuntu/ubuntu-rock-5b-experimental/+build/34740133);
`wip` source `19243569`, build
[`34740137`](https://launchpad.net/~yi-ding/+archive/ubuntu/ubuntu-rock-5b-experimental/+build/34740137)).
Both builds succeeded on Launchpad's arm64 builders, and the sources and all
six arm64 binaries Published that day. The local compile was incremental;
Launchpad's is the first cold, whole-package build of this pin, and neither build log has a compiler
warning. Neither package was installed on the board.

These are the previous upload's binaries:

| Binary | `public` bytes | `wip` bytes |
| --- | ---: | ---: |
| `linux-image-ysp-maxline-*-rockchip64` | 56,778,958 | 56,773,650 |
| `linux-dtb-ysp-maxline-*-rockchip64` | 781,874 | 781,614 |
| `linux-headers-ysp-maxline-*-rockchip64` | 17,210,708 | 17,192,924 |

First upload, now Superseded: 2026-09-13, `7.3.0~rc2+git20260913+rk3588maxline{public,wip}-0ubuntu1`.
Both were Published as source publications, both built successfully on
Launchpad's arm64 builders (`public` build
[`33593389`](https://launchpad.net/~yi-ding/+archive/ubuntu/ubuntu-rock-5b-experimental/+build/33593389),
`wip` build
[`33593390`](https://launchpad.net/~yi-ding/+archive/ubuntu/ubuntu-rock-5b-experimental/+build/33593390)),
and both had Published binaries. That was `wip`'s first full-tree compile of
any kind — the local gate before this was a focused directory subset, not a
whole-package build.
