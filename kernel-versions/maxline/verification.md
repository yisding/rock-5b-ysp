# RK3588 maxline implementation and build record

> Scope: 2026-12-20 move of the RK3588 maxline `public`/`wip` stacks from
> `v7.3-rc2` to released Linux `v7.4`, the replay of the public stack from
> current sources, the rebuilt FRL tail, and the compile and source-package
> gates; plus retained earlier evidence
> Source: this directory's [`README.md`](README.md), manifest, public/WIP
> ledgers, exported patches, pinned configuration, and the
> native build and package inspections recorded below
> Date: 2026-12-21
> Trust: MEASURED (build/package results) / SOURCE-INSPECTED (integrated trees
> and package payloads) / CONFIG-INSPECTED (pinned final configuration)
> Board/build host: Radxa ROCK 5B, native arm64
> Host OS: Armbian 26.5.1 / Ubuntu 26.04 (`resolute`)
> Running recovery kernel: `6.18.68-ysp-rockchip64`
> Result: both profiles replayed onto `v7.4`, then extended on 2026-12-21
> with the fifteen further public series that apply, and again the same day
> with the six that had to be ported. The full-tree native arm64
> `Image modules dtbs` build passes for both with no compiler warning, the
> code the pinned configuration skips compiles under an extended
> configuration, and the `public` profile passes the DRM and SMMUv3 KUnit
> suites in a guest. Both profiles produce source packages. The pin without
> the six ports was signed and uploaded to
> `ppa:yi-ding/ubuntu-rock-5b-experimental` on 2026-12-21, where it built and
> published; the pin with them was signed and uploaded there at 02:12 UTC on
> 2026-12-22. Nothing has been installed or booted.

## Repository handoff

Everything required to reproduce and audit the two kernel trees is in
this [`maxline/`](README.md) directory:

- `manifest.yaml` pins the upstream and linux-next bases, four integration
  heads, patch/config hashes, intended package releases, and current
  verification boundary.
- `public-series.tsv` records every public mailbox, patch count, mailbox hash,
  and integration disposition.
- `wip-donors.tsv` records every selected WIP donor commit, source URL,
  disposition, and subject.
- `patches/maxline-public.patch` and `patches/maxline-wip.patch` are the exact
  tree deltas used by the builder. They make the final sources independent of
  future mailing-list or integration-branch rebases.
- `config/arm64-rockchip64.config` is the exact final configuration.
- `build-kernel.sh` and `debian/` produce co-installable Armbian-compatible
  image, DTB, and headers packages.

Generated object trees and `.deb` files are intentionally ignored rather than
committed. The checked-in source deltas, configuration, and packaging reproduce
the refreshed source profiles. The only binary packages of the current pin are
Launchpad's, and their payloads have not been inspected.

## Exact source identities

| Layer | Identity | Size relative to parent |
| --- | --- | --- |
| Linus base | `v7.4`, `87b69755cfd30f028f8f8822a7f1ea88036f7d88` | pinned 2026-12-20; Makefile version `7.4.0` |
| Public | `maxline-public-20261221.1`, `f1c3103bfbe43db4a9e178c88e829b246ceca3b4` | 391 commits; 307 files, 51,780 insertions, 12,140 deletions above `v7.4`; uploaded 2026-12-22 UTC |
| WIP | `maxline-wip-20261221.1`, `e8b00aca8a908322f55d6e03386b1280c17ba593` | 24-commit tail; 20 files, 2,110 insertions, 142 deletions above the public head; uploaded 2026-12-22 UTC |
| Uploaded 2026-12-21 public | `maxline-public-20261221`, `1c980dcbc1dd600104bc719ab59c216bc8ee0c4b` | 289 commits above `v7.4`; the first 289 commits of the current head; Superseded in the experimental archive |
| Uploaded 2026-12-21 WIP | `maxline-wip-20261221`, `34c9dba83d4ddd751b03871295c09e6b3ea32a90` | the same 24-commit tail on that head; Superseded in the experimental archive |
| Superseded 2026-12-20 public | `maxline-public-20261220`, `38e1e020273ee29cce5dd82eefe4def97defec88` | 189 commits above `v7.4`; the first 189 commits of the current head; never uploaded |
| Superseded 2026-12-20 WIP | `maxline-wip-20261220`, `8652a544539ae8fc8f8f58e1da752010c4de1758` | the same 24-commit tail on that head |
| linux-next donor | `next-20261218`, `1c7085b7b1c1` | source of the `linux-next` ledger rows; not a build base |
| FRL donor | Collabora `rockchip-v7.4`, `35a86880f1cc1503a297c0b950d258cb069e9fa4` | source of the WIP tail; 249 commits above `v7.4`, of which 23 are taken |
| Superseded public | `maxline-public-20260913`, `1e66ae0b4633f6a3de00b7bd705b10c45f44ff8a` | 248 commits on `v7.3-rc2@df2908090cda` |
| Superseded WIP | `maxline-wip-20260913`, `7306d4ede54c9a78cebd3ed31156bdeecc57dc2d` | 19 commits on that public head |
| Older public | `rk3588-7.2-public`, `a52ffff8cb35f2c2bd99450ca22f5d1e268cc18a` | 299 commits on `v7.2` |
| linux-next base | `next-20260731`, `415606a7be939835db9b0d6b711887586646346d` | historical validation base; not replayed since 2026-08-02 |
| Public-next | `rk3588-maxline-public-next`, `0cae4ac6682384151b7c94c5db7f614775e0eee6` | historical; 264 commits above linux-next |
| WIP-next | `rk3588-maxline-wip-next`, `15a5179dc3b2318e6c56d300e2f4c74ef0a3fb7b` | historical; 19 commits above public-next |

The public ledger has 72 rows: 22 `upstream`, 22 `applied`, 17 `reconciled`,
10 `linux-next`, and 1 `superseded`. `applied`
means the posted implementation was retained, `upstream` means the relevant
current implementation was already in the base, `reconciled` means the
feature was ported, combined with overlapping work, or applied after a
context-only fix, `linux-next` means the
maintainer-applied commits from `next-20261218` were cherry-picked instead of
a mailbox, and `superseded` means another carried series now provides the
same change. `linux-next` rows record the series' first message id and have
no mailbox hash; `hantro-media-next` is 27 commits from several postings and
has neither. The WIP ledger records 29 Collabora donor commits: 23
taken, 2 superseded by public rows, and 4 that reached Linus. Only selected
non-debug feature work is retained; CI, debug, hack, and unrelated board work
from the Collabora integration branch is excluded.

The exported deltas are pinned as follows:

| File | SHA-256 |
| --- | --- |
| `patches/maxline-public.patch` | `43f2ee239ff6d02c1b6d2c009b424fe3e0332ba00cb30dc4a92dfc0921bcfca9` |
| `patches/maxline-wip.patch` | `379a6002cb58cd0acb8945b3b7d7db26c2dad293382df12f7080f1b2a684bab5` |
| `config/arm64-rockchip64.config` | `a17b273c0e5adecef046d702252644084dcfd2775b3fa9f9deb6ae5f93c6d8ae` |

The configuration changed on 2026-12-31, after the upload: TCP uses CUBIC by default
instead of Reno
([finding](../../findings/2026-08-01-armbian-rockchip64-defaults-tcp-reno.md)), and
real-time group scheduling is off by default, so that PipeWire gets real-time priority
([finding](../../findings/2026-12-30-rt-group-scheduling-blocks-pipewire-realtime.md)).
`olddefconfig` on the WIP head changes nothing else. It has not been built. The builds
and packages of 2026-12-21 recorded below used the configuration before it, SHA-256
`3bbf174222209cd72214c61bd2e4aa6129906c0256f52d5f4e61bfb5d80935da`.

That configuration differs from the one pinned through 2026-12-20
(`a571b504f7bd…`) by two added lines, `CONFIG_VIDEO_ROCKCHIP_IEP2=m` and
`CONFIG_VIDEO_ROCKCHIP_JPEGD=m`. The six ports did not change it:
`DRM_AUX_HPD_TYPEC_BRIDGE`, the one option they add, is hidden and defaults
to `TYPEC`, so `olddefconfig` sets it to `y`.

`lore.kernel.org` now serves an anti-bot challenge to non-browser clients, so
the reconstructed `https://lore.kernel.org/all/<first_message_id>/raw` URL no
longer works from a script. Fetch the mailbox through the
`patchwork.kernel.org` API instead — `/api/1.2/series/?q=<terms>` to resolve a
series id, then `https://patchwork.kernel.org/series/<id>/mbox/` — and check
the series record's `received_all` before trusting it: per-project copies are
sometimes short a patch. The ledger hash verifies the downloaded mailbox
either way.

This pass, including where each of the 248 previously pinned commits went, is
in the
[`7.4 refresh finding`](../../findings/2026-12-21-maxline-rebased-to-linux-7-4.md).
The 2026-09-13 pass is in the
[`update finding`](../../findings/2026-09-13-kernel-lines-updated-to-latest-upstreams.md)
and the 2026-08-02 refresh in the
[`proposal finding`](../../findings/2026-08-02-rk3588-maxline-proposal-refresh.md).

## Material integration work

The combined tree was not produced by blindly concatenating mailboxes. The
following integration choices were necessary and are present in the exported
patches:

- RGA3 multicore v2 was ported onto `v7.4`'s later RGA commits. The result
  was cross-checked against a direct three-way merge of `v7.4`, the series'
  reconstructed base, and the series tip: only the seven expected conflict
  sites in `rga.c` and one in `rga.h` differ.
- RKVDEC multicore v3 was applied over fdinfo v7; the fdinfo clock-rate read
  was repointed at the main core's AXI clock, which the multicore series
  moves.
- Public VDPU381 VP9 v1 is integrated with the multicore RKVDEC device model
  by the same port commit earlier pins used.
- The linux-next PCIe system-PM commits were reconciled with `v7.4`'s late
  stale-link-down fix, and the resume path was made to use that fix's helper.
- HDMI YUV v6 supersedes the 2024 VOP2 clock/reset series, and the posted
  AXI-reset ordering fix is applied on top.
- The HDMI connector API cleanup v4 was ported onto `v7.4`'s connector init
  helper and state helper.
- RKCIF, the Shared Media Graph RFC, and RKISP2 were combined into one
  camera media graph; the RFC's `devv_dbg()` typo was corrected, and RKISP2's
  `set_fmt` pad op was ported to the `v7.4` signature.
- DW-DP v13, Samsung DC-PHY v9, the dwc3 glue v19, and USBDP part 3 v17
  applied with at most one-line context ports.
- The six series ported on 2026-12-21 each needed a decision, recorded as
  a `[maxline: …]` note in the commit it belongs to: the HDMI 8K splice was
  merged with three other reworks of the same VOP2 functions; DW-DP HDR
  reads its max-bpc limit from the property because the carried cleanup
  removed the connector field it used; SMMUv3 PM's shutdown path was ported
  around `v7.4`'s devm disable action; the Hantro recovery series was ported
  onto the carried fdinfo and tracepoint series after its 27 linux-next
  prerequisites; and the VRR KUnit tests were adapted to a helper signature
  the carried cleanup changed. The
  [port finding](../../findings/2026-12-21-maxline-six-series-ported.md)
  has each one.
- The WIP tail is Collabora's current FRL stack with two trivial resolutions
  against the public overscan fields, and four more additive ones against
  the VRR series. Its FRL files were compared with
  Collabora's tip and differ only by excluded debug logging, the public
  overscan change, and two Collabora-only VOP2 commits.
- The linux-next validation trees were not replayed. Their identities above
  are historical.

## Configuration result

### 2026-12-20 `v7.4` audit

The pinned configuration is still the `7.2-rc6`-generated file; the package
rules and the gate both run arm64 `olddefconfig` over it. On the `v7.4`
public tree every explicitly listed RK3588 feature selection below is
unchanged, and the refreshed series add `CONFIG_USB_DWC3_ROCKCHIP=y` and
`CONFIG_PCS_XPCS_ROCKCHIP=y`.

55 lines of the old resolved configuration have no counterpart. None is an
RK3588 feature. They are symbols `v7.4` no longer has — most visibly
`CONFIG_ANDROID_BINDER_IPC` and `CONFIG_ANDROID_BINDERFS` (only the Rust
binder remains upstream, and this configuration cannot select it),
`CONFIG_RTL8723BS`, `CONFIG_BFS_FS`, `CONFIG_EFS_FS`, `CONFIG_VXFS_FS`,
`CONFIG_LLC2`, `CONFIG_OPENVSWITCH_{GENEVE,GRE,VXLAN}`, `CONFIG_TEST_BPF`,
and `CONFIG_CRYPTO_DEV_HISI_SEC` — plus hidden architecture symbols. A
maxline `v7.4` kernel therefore has no Android binder.

### 2026-08-23 release-base rebase audit

- Fetched upstream through `4352b8aee98005853aa63f57d6377282de17a33f` and tag
  `v7.2@8d3ae59288f1`.
- Rebased all 299 public commits cleanly from `7.2-rc6@237a1c39e8df` to `v7.2`,
  then rebased all 19 WIP commits cleanly from the old public head to the new one.
- Compared each refreshed final tree with its corresponding pre-rebase final tree:
  both differ only by the 747 commits between `7.2-rc6` and `v7.2` (603 files,
  +8,554/-3,055). The rebase introduced no integration-delta drift.
- Verified the exported WIP patch reproduces the WIP branch tree exactly when
  applied on top of the public head.
- Ran arm64 `olddefconfig` against the checked-in config on the WIP tree. Every
  explicitly listed RK3588 feature selection remained unchanged; observed differences
  were compiler/toolchain-derived hidden symbols plus new v7.2 defaults such as
  `COMPAT_VDSO` and `ARM64_BTI_KERNEL`, not losses of requested board features.

### Retained 2026-08-02 compile evidence

The full config is checked in. Important requested results include:

```text
CONFIG_CAN_ROCKCHIP_CANFD=m
CONFIG_CRYPTO_DEV_ROCKCHIP2=m
CONFIG_DRM_ACCEL_ROCKET=m
CONFIG_DRM_PANTHOR=m
CONFIG_DRM_ROCKCHIP=y
CONFIG_PHY_ROCKCHIP_SAMSUNG_HDPTX=m
CONFIG_PHY_ROCKCHIP_SAMSUNG_DCPHY=m
CONFIG_PHY_ROCKCHIP_USBDP=y
CONFIG_ROCKCHIP_DW_DP=y
CONFIG_ROCKCHIP_DW_HDMI_QP=y
CONFIG_ROCKCHIP_DW_MIPI_DSI2=y
CONFIG_ROCKCHIP_IOMMU=y
CONFIG_ROCKCHIP_VOP2=y
CONFIG_TYPEC_FUSB302=y
CONFIG_VIDEO_HANTRO=m
CONFIG_VIDEO_HANTRO_ROCKCHIP=y
CONFIG_VIDEO_ROCKCHIP_CIF=m
CONFIG_VIDEO_ROCKCHIP_ISP2=m
CONFIG_VIDEO_ROCKCHIP_RGA=m
CONFIG_VIDEO_ROCKCHIP_VDEC=m
CONFIG_VIDEO_SYNOPSYS_HDMIRX=m
CONFIG_VSI_IOMMU=y
```

## Build environment and commands

The 2026-12-20 refresh built on the board itself with the system toolchain
path this repository requires, through ccache into the shared
`~/Code/.ccache` store. The host was shared with unrelated work, so the
full-tree build ran at roughly a third of its usual speed and the gates were
ordered to surface integration errors first:

```bash
refresh="/home/yi/Code/rock-5b/build/maxline-refresh-20261220"
cp kernel-versions/maxline/config/arm64-rockchip64.config "$refresh/builds/public/.config"
PATH=/usr/sbin:/usr/bin:/sbin:/bin make -C "$refresh/public" \
  O="$refresh/builds/public" olddefconfig

# Focused gate: every directory the public delta touches.
CCACHE_DIR=/home/yi/Code/.ccache PATH=/usr/sbin:/usr/bin:/sbin:/bin \
  make -C "$refresh/public" O="$refresh/builds/public" CC="ccache gcc" -k -j8 \
  drivers/gpu/drm/bridge/ drivers/gpu/drm/display/ drivers/gpu/drm/rockchip/ \
  drivers/gpu/drm/vc4/ drivers/gpu/drm/tests/ \
  drivers/gpu/drm/drm_connector.o drivers/gpu/drm/drm_bridge.o \
  drivers/media/platform/rockchip/ drivers/media/platform/verisilicon/ \
  drivers/media/platform/synopsys/ drivers/media/v4l2-core/ drivers/media/mc/ \
  drivers/media/test-drivers/visl/ drivers/phy/rockchip/ drivers/usb/dwc3/ \
  drivers/pci/controller/dwc/ drivers/crypto/rockchip/ drivers/accel/rocket/ \
  drivers/i2c/busses/i2c-rk3x.o drivers/video/hdmi.o

# Full-tree gate.
CCACHE_DIR=/home/yi/Code/.ccache PATH=/usr/sbin:/usr/bin:/sbin:/bin \
  make -C "$refresh/public" O="$refresh/builds/public" \
  CC="ccache gcc" -k -j8 Image modules dtbs
```

`wip` was configured the same way in `builds/wip` and built
`drivers/gpu/drm/bridge/synopsys/ drivers/gpu/drm/display/
drivers/gpu/drm/rockchip/ drivers/gpu/drm/drm_connector.o
drivers/gpu/drm/drm_bridge.o drivers/video/hdmi.o drivers/phy/rockchip/`, then
`dtbs`. The WIP delta touches no file under `arch/`, so that device-tree
build stands for both profiles.

The full-tree `wip` build then reused the `public` object tree: with the
`public` build finished and measured, the WIP head was checked out detached
in the `public` worktree and the same full-tree command was run again into
`builds/public`.

The pinned configuration leaves vc4, sun4i, visl, and the DRM KUnit suites
off, so a third object tree, `builds/extra`, was configured from the resolved
WIP configuration plus `COMPILE_TEST`, `MEDIA_TEST_SUPPORT`,
`V4L_TEST_DRIVERS`, `DRM_VC4=m`, `DRM_VC4_HDMI_CEC=y`, `DRM_SUN4I=m`,
`DRM_SUN4I_HDMI=m`, `VIDEO_VISL=m`, and `DRM_KUNIT_TEST=m`, and built
`drivers/gpu/drm/vc4/ drivers/gpu/drm/sun4i/ drivers/gpu/drm/tests/
drivers/media/test-drivers/visl/`. That tree is a compile probe only; it is
not a package configuration.

The host reports `gcc (Ubuntu 15.2.0-16ubuntu1) 15.2.0` and `GNU ld 2.46`.

### Superseded 2026-09-13 environment

The 2026-09-13 refresh ran one eight-job native arm64 build of `public` with
the system toolchain path required by this repository, through ccache into the
shared `~/Code/.ccache` store:

```bash
refresh="/home/yi/Code/rock-5b/build/maxline-refresh-20260913"
cp kernel-versions/maxline/config/arm64-rockchip64.config "$refresh/builds/public/.config"
PATH=/usr/sbin:/usr/bin:/sbin:/bin make -C "$refresh/public" \
  O="$refresh/builds/public" olddefconfig
CCACHE_DIR=/home/yi/Code/.ccache PATH=/usr/sbin:/usr/bin:/sbin:/bin \
  make -C "$refresh/public" O="$refresh/builds/public" \
  CC="ccache gcc" -j8 Image modules dtbs
```

`wip` did not get a full-tree build, but it did get a focused gate over every
directory its 19-commit tail touches, in a freshly configured object tree:

```bash
cp kernel-versions/maxline/config/arm64-rockchip64.config "$refresh/builds/wip/.config"
PATH=/usr/sbin:/usr/bin:/sbin:/bin make -C "$refresh/wip" \
  O="$refresh/builds/wip" olddefconfig
CCACHE_DIR=/home/yi/Code/.ccache PATH=/usr/sbin:/usr/bin:/sbin:/bin \
  make -C "$refresh/wip" O="$refresh/builds/wip" \
  CC="ccache gcc" -j8 drivers/gpu/drm/ drivers/phy/rockchip/
```

That gate exits successfully with no compile error, and the FRL objects are
genuinely built rather than skipped: `dw-hdmi-qp.o` (581,040 bytes),
`dw_hdmi_qp-rockchip.o` (431,784), `rockchip_drm_vop2.o` (700,728),
`drm_scdc_helper.o` (380,504), and `phy-rockchip-samsung-hdptx.o` (641,064),
with FRL symbols present in the SCDC helper and the dw-hdmi-qp bridge. A
focused gate is not a full-tree build, but `wip` got one anyway the same
day: its `MAXLINE_SOURCE_PACKAGE=1` source package built successfully on
Launchpad's arm64 builders
([`33593390`](https://launchpad.net/~yi-ding/+archive/ubuntu/ubuntu-rock-5b-experimental/+build/33593390)),
which builds the real binary packages rather than a directory subset. That is
`wip`'s first full-tree compile on record, on gcc 15.2 rather than this host's
toolchain.

### Superseded 2026-08-02 environment

The 2026-08-02 refresh ran two concurrent four-job native arm64 builds. These
standalone compile gates invoked GCC directly and did not use ccache. They
describe the superseded `7.2-rc6` source identity. The same host reports:

```text
gcc (Ubuntu 15.2.0-16ubuntu1) 15.2.0
GNU ld 2.46
GNU Make 4.4.1
dpkg-buildpackage 1.23.7
pahole 1.31
git 2.55.0
```

The refreshed compile commands, after copying the pinned config and running
`olddefconfig` in each object directory, are:

```bash
maxline_refresh="$PWD/packaging/ppa/out/maxline/refresh-20260802"
PATH=/usr/sbin:/usr/bin:/sbin:/bin make \
  --jobserver-style=pipe \
  -C "$maxline_refresh/worktrees/mainline" \
  O="$maxline_refresh/builds/linus-public" \
  -j4 Image modules dtbs
PATH=/usr/sbin:/usr/bin:/sbin:/bin make \
  --jobserver-style=pipe \
  -C "$maxline_refresh/worktrees/wip-next" \
  O="$maxline_refresh/builds/next-wip" \
  -j4 Image modules dtbs
```

## 2026-12-21 compile results on `v7.4`

### Current pin: 391 public commits, 24 WIP commits

Both profiles of the current pin pass `make -k -j8 Image modules dtbs` with
the pinned configuration after `olddefconfig`:

| Measure | `public` @ `f1c3103bfbe4` | `wip` @ `e8b00aca8a90` |
| --- | ---: | ---: |
| Exit status | 0 | 0 |
| Compiler errors / warnings | 0 / 0 | 0 / 0 |
| Kernel release of the bare tree | `7.4.0+` | `7.4.0+` |
| `arch/arm64/boot/Image` bytes | 39,848,448 | 39,848,448 |
| `vmlinux` bytes (unstripped) | 472,432,376 | 472,539,504 |
| Modules (`modules.order`) | 3,482 | 3,482 |
| Rockchip DTBs | 250 | 250 |
| `rk3588-rock-5b.dtb` bytes | 203,085 | 203,085 |

How to read this build:

- **It is incremental.** The object tree is the one the previous pin was
  built in. This run started from the pinned configuration and recompiled
  1,040 objects for `public`; `wip` was built by checking out its
  head in the same worktree, recompiling 266. Neither is a cold
  build; Launchpad's builds of the uploaded packages are.
- **No log has a compiler warning.**
- **The pinned configuration does not build nine of the files the ports
  touch**: the DRM HDMI KUnit tests and test EDIDs, the SMMUv3 KUnit test
  and iommufd file, the Tegra CMDQV file, the i.MX8M, sunxi and STM32MP25
  Hantro variants, and i915's `intel_dp.c`. They were compiled in a second
  object tree with those options, `COMPILE_TEST`, and `DRM_XE=m` enabled.
  That run first failed with 36 errors, all in the VRR KUnit tests, which
  called a test helper with the argument list it had before the carried
  HDMI connector cleanup. After the fix it ends with exit status 0 and no
  warning.
- The VRR, SMMU PM and Type-C hotplug-bridge entry points are linked into
  both `vmlinux` files, and the FRL entry points into `wip`'s.
- Against the previous pin below, the ROCK 5B DTB grows by 272 bytes (the
  Hantro reset lines) and `Image` is the same size.

The DRM and SMMUv3 KUnit suites were also run, built into a minimal arm64
kernel by `kunit.py` and booted in a KVM guest on the board:

| Head | Cases | Passed | Failed |
| --- | ---: | ---: | ---: |
| `public`, previous pin (`1c980dcbc1dd`) | 760 | 760 | 0 |
| `public`, current pin (`f1c3103bfbe4`) | 787 | 787 | 0 |
| `wip`, previous pin (`34c9dba83d4d`) | 760 | 758 | 2 |
| `wip`, current pin (`e8b00aca8a90`) | 787 | 785 | 2 |

The 27 new cases are the VRR suite and two SMMUv3 runtime-PM cases. Both
`wip` failures are `drm_test_connector_hdmi_init_max_tmds_rate_inferred`
for HDMI 2.1 and 2.2: the HDMI cleanup's test creates such connectors
without FRL callbacks, which the FRL tail rejects. They predate the ports.
This is guest evidence about helper code run against mock devices, not a
board result. The
[port finding](../../findings/2026-12-21-maxline-six-series-ported.md#kunit-in-a-guest)
says how the console logs were cleaned before parsing.

Applying `patches/maxline-public.patch` to `git archive` of `87b69755cfd3`
gives tree `1d85fa67e40a396d1a5de50f40816b580c309c57`, and adding
`patches/maxline-wip.patch` gives
`3542584ff9c7dbf0ecc06373fcfd0c624bf04cb8`: the tree ids of the two pinned
heads.

`MAXLINE_SOURCE_PACKAGE=1 kernel-versions/maxline/build-kernel.sh` built
both unsigned source packages from the checked-in deltas and configuration:

| Artifact | Bytes | SHA-256 |
| --- | ---: | --- |
| `…-public_7.4.0+git20261221.1+rk3588maxlinepublic.orig.tar.gz` | 278,842,666 | `8cad372f3e4fd428237c9b1734665ac5e6ff2950063fcc856627cb5938101b29` |
| `…-public_…-0ubuntu1.dsc` | 1,776 | `7804c2a9009d41f0f818148eb1d087bbd3864cce86a2627ba8c2d4922d812856` |
| `…-public_…-0ubuntu1_source.changes` | | `54b4d98ab9623fab75e0f826ac2b8ac86addfdb18bb19020a0f008e4c6e747ec` |
| `…-wip_7.4.0+git20261221.1+rk3588maxlinewip.orig.tar.gz` | 278,136,814 | `32e17f8482c347ccb847f10a567e1927c6c2c81bd5fa91c35128285f17e6665e` |
| `…-wip_…-0ubuntu1.dsc` | 1,716 | `c0cbf8e971d9737fd4201e8ef6e667d080070700134225ee5114e4846efc946d` |
| `…-wip_…-0ubuntu1_source.changes` | | `f36205e66f3914b09f59e21f398912212871f0fdd42a81cdf07778761ed48205` |

They target `resolute`. The hashes above are of the unsigned files as
built. Signing rewrites the `.dsc` and `.changes`, and the signed files are
what was uploaded:

| Signed artifact | SHA-256 |
| --- | --- |
| `…-public_…-0ubuntu1.dsc` | `3dcdecf196f941fbb00f15c7dae1b7f67845ad57bd85c6c12a327a7bb4e86df7` |
| `…-public_…-0ubuntu1_source.changes` | `4b4d3dc82ec99d2bbf59863bc5449edbb923740be272a3999a0610967ccabffa` |
| `…-wip_…-0ubuntu1.dsc` | `ee2e8f26a52a3a7fce00820856656b2cb223b6d3a248bb2be8e1b672c7cd210c` |
| `…-wip_…-0ubuntu1_source.changes` | `e355318f6e1862c002437fb0d01ebcc5b4affd7c4da26b2e9e27986bca2be3dd` |

Before upload, the signatures on all four files verified against the
signing key, every payload matched its `Checksums-Sha256` entry, and each
`.dsc` extracted with `dpkg-source -x`; the extracted trees carry the
Type-C hotplug bridge, the SMMU PM ops and the adapted VRR tests, and FRL
code only in `wip`. Both were uploaded to
`ppa:yi-ding/ubuntu-rock-5b-experimental` at 02:12 UTC on 2026-12-22 (18:12
PST on 2026-12-21) and accepted as source publications `19245534`
(`public`) and `19245535` (`wip`). Arm64 builds `34742568` (`public`,
02:14–03:01 UTC) and `34742569` (`wip`, 02:15–02:58 UTC) both succeeded with
gcc 15.2.0 and no compiler warning or error in either log.
The binaries were Published at 04:17 UTC
([W05](../../status.md#watch-w05)). No binary package has been built
from this pin locally.

### First uploaded pin: 289 public commits, 24 WIP commits

This is the pin the experimental archive published on 2026-12-21: the first
289 commits of the current public head, without the six ported series. The patch hashes it was
built from are in this file's history, not in the table above.

Both profiles of that pin pass `make -k -j8 Image modules dtbs` with
the pinned configuration after `olddefconfig`:

| Measure | `public` @ `1c980dcbc1dd` | `wip` @ `34c9dba83d4d` |
| --- | ---: | ---: |
| Exit status | 0 | 0 |
| Compiler errors / warnings | 0 / 0 | 0 / 0 |
| Kernel release of the bare tree | `7.4.0+` | `7.4.0+` |
| `arch/arm64/boot/Image` bytes | 39,848,448 | 39,848,448 |
| `vmlinux` bytes (unstripped) | 472,191,448 | 472,297,816 |
| Modules (`modules.order`) | 3,482 | 3,482 |
| Rockchip DTBs | 250 | 250 |
| `rk3588-rock-5b.dtb` bytes | 202,813 | 202,813 |

Against the 2026-12-20 pin below, `Image` grows by 4,096 bytes, the ROCK 5B
DTB by 1,943 bytes, and there are two more modules: `rockchip-iep2.ko`
(823,040 bytes unstripped) and `rockchip-jpegd.ko` (919,008).
`rockchip-vdec.ko` is 6,046,360 bytes and `rockchip_canfd.ko` 2,945,952.

How to read this build:

- **It is incremental, twice over.** The object tree is the one from the
  2026-12-20 full-tree build. The fifteen added series were first built on a
  trial branch whose tree is byte-identical to the pinned public head
  (`447bfd50a01c`); the pinned head was then built again from the pinned
  configuration, which recompiled 792 objects and relinked everything. `wip`
  was built by checking out its head in the same worktree, recompiling the
  264 objects its delta reaches. Neither is a cold build.
- **No log has a compiler warning**, in the trial runs or the pinned runs.
  The only errors in the whole sequence are three from a DW-DP HDR attempt
  that is not in the pin; the
  [trial finding](../../findings/2026-12-21-maxline-uncarried-series-trial.md)
  explains it.
- **The pinned configuration does not build `exynos_dp.c`**, where one of the
  hand-resolved hunks lives. It and the Analogix bridge directory were
  compiled separately with `ARCH_EXYNOS`, `DRM_EXYNOS`, and `DRM_EXYNOS_DP`
  enabled, and build clean.
- The FRL entry points are linked into the `wip` `vmlinux`.

Applying that pin's `patches/maxline-public.patch` to `git archive` of
`87b69755cfd3` gave tree `447bfd50a01c3265261b8d67b156d51b103952bd`, and
adding its `patches/maxline-wip.patch` gave
`8984251bba2d0bfcb9ca47f5ab7bd731cdb50dca`: the tree ids of its two heads.

`MAXLINE_SOURCE_PACKAGE=1 kernel-versions/maxline/build-kernel.sh` built
both unsigned source packages from the checked-in deltas and configuration:

| Artifact | Bytes | SHA-256 |
| --- | ---: | --- |
| `…-public_7.4.0+git20261221+rk3588maxlinepublic.orig.tar.gz` | 278,560,453 | `a5d80011bbfa49b2d289ac6e9d3b104320961c0de578bd08ee8a285fc019aaf2` |
| `…-public_…-0ubuntu1.dsc` | 1,762 | `d79ab1b29635c9f026038eacdd78db4e8d38b011eaa557f83a78f8e3d23f9a3f` |
| `…-public_…-0ubuntu1_source.changes` | | `10584097d34e8f01d275dca94d1efc1c03fe8375f09ff7796850ce34b8a36034` |
| `…-wip_7.4.0+git20261221+rk3588maxlinewip.orig.tar.gz` | 277,838,849 | `5adb0686b987d7b9c906d11e016be78547616f918e11b92116d53c02ba1b5927` |
| `…-wip_…-0ubuntu1.dsc` | 1,702 | `f445fef99bd91707f8af7fdbc6d75f18f3cce2c481e0378704663f95e1a1af43` |
| `…-wip_…-0ubuntu1_source.changes` | | `115cbd4f14c2fd06ab57c31826a7509e30c6c571f85bbb4741ad5d22004a72ce` |

They target `resolute`. The hashes above are of the unsigned files as
built. Signing rewrites the `.dsc` and `.changes`, and the signed files are
what was uploaded:

| Signed artifact | SHA-256 |
| --- | --- |
| `…-public_…-0ubuntu1.dsc` | `7dccda07f80da5e7150aadfac8077ad2008e23bfe3d999b8ee2738057d3d2ede` |
| `…-public_…-0ubuntu1_source.changes` | `d79e390535b75042fc7ac391ebd8329fe221bb39166c7bd46863e2f3261f9c45` |
| `…-wip_…-0ubuntu1.dsc` | `2d51aad32bcd54879bde68955abeec1f2b573845ec5812e0b956f2564b537903` |
| `…-wip_…-0ubuntu1_source.changes` | `f6e4f28e95ff9c1b0a87731534fb0f5456c5a2c26a0f9d7f8e5f4fdf052f241c` |

Before upload, the signatures on all four files verified, every payload
matched its `Checksums-Sha256` entry, and each `.dsc` extracted with
`dpkg-source -x`; the extracted trees carry the two new config lines, the
`iep2` and `rkjpegd` driver directories, and FRL code only in `wip`. Both
were uploaded to `ppa:yi-ding/ubuntu-rock-5b-experimental` at 16:18 UTC on
2026-12-21 and accepted as source publications `19243566` (`public`) and
`19243569` (`wip`). [W05](../../status.md#watch-w05) owns the Launchpad build
and publication state. No binary package has been built from this pin
locally.

**The subsections below were recorded on the 2026-12-20 pin**, public
`38e1e020273e` and WIP `8652a544539a`. Those 189 commits are the first 189 of
both later public heads, so the focused gates, the two defects they caught,
and the extended-configuration compile still describe code the current pin
carries. Their sizes, tree ids, and package hashes belong to the superseded
heads.

### Focused gates

| Gate | Tree | Exit | Warnings |
| --- | --- | ---: | ---: |
| Touched directories | `public` | 0 | 0 |
| Touched directories | `wip` | 0 | 0 |
| `dtbs` (250 Rockchip device trees) | `wip`, identical `arch/` to `public` | 0 | 0 |
| vc4, sun4i, visl, DRM KUnit under the extended configuration | `wip` | 0 | 0 |

The focused gates ran first, to surface integration errors before the
many-hour full-tree build, and their objects were reused by it.

The ROCK 5B DTB is 200,870 bytes, up from 198,330 on `v7.3-rc2`; the delta now
carries the USB-C DP AltMode graph.

Objects the refreshed series own, from the `public` focused gate. These are
unlinked, unstripped `.o` files, so they are not comparable with the `.ko`
sizes in older sections:

| Object | Bytes | Series |
| --- | ---: | --- |
| `rkvdec/rkvdec.o` | 627,352 | RKVDEC multicore v3, fdinfo v7 |
| `rkvdec/rkvdec-vdpu381-vp9.o` | 490,184 | VDPU381 VP9 v1 |
| `rga/rga.o` | 544,712 | RGA3 multicore v2 |
| `v4l2-core/v4l2-mem2mem.o` | 542,496 | RGA3 multicore v2 parallel jobs |
| `rkisp2/rkisp2-isp.o` | 465,480 | rkisp2 v3 with the `set_fmt` port |
| `phy-rockchip-samsung-dcphy.o` | 441,464 | Samsung DC-PHY v9 |
| `phy-rockchip-usbdp.o` | 433,880 | USBDP part 3 v17 |
| `dwc3-rockchip.o` | 364,456 | dwc3 Rockchip glue v19 |
| `bridge/synopsys/dw-dp.o` | 768,272 | DW-DP v13 |
| `bridge/synopsys/dw-hdmi-qp.o` | 519,216 | HDMI YUV v6, audio/PHY serialization v9 |
| `rockchip/rockchip_drm_vop2.o` | 707,432 | HDMI YUV v6, AXI-reset fix v3, overscan |
| `pcie-dw-rockchip.o` | 518,376 | PCIe system PM v9 from linux-next |
| `rk2_crypto.o` | 303,504 | RK3588 crypto v3 |
| `rocket/rocket_job.o` | 401,400 | rocket workloads v1 |

`rkvdec-vdpu381-vp9.o` defines `rkvdec_vdpu381_vp9_fmt_ops` and `rkvdec.o`
references it, so the public VDPU381 VP9 backend survived the base bump.
`v4l2-mem2mem.o` exports `v4l2_m2m_set_max_parallel_jobs`, which is why the
old integration export fixup is gone.

FRL objects from the `wip` focused gate:

| Object | Bytes |
| --- | ---: |
| `bridge/synopsys/dw-hdmi-qp.o` | 542,792 |
| `rockchip/dw_hdmi_qp-rockchip.o` | 438,688 |
| `rockchip/rockchip_drm_vop2.o` | 709,200 |
| `display/drm_scdc_helper.o` | 387,512 |
| `display/drm_hdmi_state_helper.o` | 369,080 |
| `phy-rockchip-samsung-hdptx.o` | 646,088 |

`dw-hdmi-qp.o` defines `dw_hdmi_qp_bridge_frl_configure`,
`dw_hdmi_qp_bridge_frl_set_ltp`, `dw_hdmi_qp_bridge_frl_tx_start`, and
`dw_hdmi_qp_bridge_frl_set_ffe_level`; `drm_scdc_helper.o` exports
`drm_scdc_set_frl`, `drm_scdc_get_frl_ltp_request`, and
`drm_scdc_calc_lower_frl`. These prove the FRL code was compiled, not that the
hardware path works.

Under the extended configuration, `vc4/vc4_hdmi.o`, `sun4i/sun4i_hdmi_enc.o`,
`visl/visl-dec.o`, and the DRM tests — including `drm_connector_test.o`,
`drm_hdmi_state_helper_test.o`, `drm_bridge_test.o`, and
`drm_probe_helper_test.o` — all build. The i915 color-format tail is carried
but cannot be compiled by any arm64 configuration.

Two failures were found and fixed during the focused gate, both invisible to
the merge machinery:

1. "PCI: dwc: rockchip: Use cached PCIe capability offset", picked from
   linux-next as context for the PM series, applied without a conflict and
   failed with an implicit declaration of `dw_pcie_get_pcie_cap()`. That
   helper comes from a separate DWC core change maxline does not carry. The
   pick is reverted.
2. `drivers/media/platform/rockchip/rkisp2/rkisp2-isp.c` failed with an
   incompatible pointer type for `.set_fmt`: `v7.4`'s `7eef49c16461` added a
   `struct v4l2_subdev_client_info` argument to three pad operations after
   rkisp2 v3 was posted. One integration commit takes the new argument.

### Full-tree gate

Both profiles of the 2026-12-20 pin pass `make -k -j8 Image modules dtbs`
with the configuration pinned then, finished 2026-12-21:

| Measure | `public` @ `38e1e020273e` | `wip` @ `8652a544539a` |
| --- | ---: | ---: |
| Exit status | 0 | 0 |
| Compiler errors / warnings | 0 / 0 | 0 / 0 |
| Kernel release of the bare tree | `7.4.0+` | `7.4.0+` |
| `arch/arm64/boot/Image` bytes | 39,844,352 | 39,844,352 |
| `vmlinux` bytes (unstripped) | 472,007,576 | 472,113,552 |
| Modules (`modules.order`) | 3,480 | 3,480 |
| Rockchip DTBs | 250 | 250 |
| `rk3588-rock-5b.dtb` bytes | 200,870 | 200,870 |

How to read those numbers:

- **`public` was not one cold run.** Its object tree was filled by two
  interrupted full-tree attempts, the focused gate, and the final run, about
  12,700 compilations in all. The two `error:` lines across those logs are
  the two defects described above, both fixed before the final run, and no
  log has a compiler warning. The final run exited 0 on the pinned head with
  a clean worktree.
- **`wip` was built incrementally over the `public` object tree**, by
  checking out the WIP head in the same worktree and re-running the same
  command. That recompiled the 263 objects that depend on the 20 files the
  WIP delta changes and relinked `vmlinux`, `Image`, and every module. It is
  a full-tree result for the WIP source, but not an independent cold build:
  everything the WIP delta does not reach is the `public` object. A separate
  object tree for `wip` would have had no compiler-cache hits, because the
  cache keys include the worktree path.
- **The two `Image` files are the same size** because the WIP delta adds
  about 106 KB to the unstripped `vmlinux` and the image is padded to a page
  boundary; they are different kernels. In the WIP `vmlinux`, the FRL entry
  points are linked in: six `dw_hdmi_qp_bridge_frl_*` functions,
  `drm_scdc_set_frl`, `drm_scdc_get_frl_ltp_request`,
  `drm_scdc_calc_lower_frl`, `drm_connector_hdmi_enable_frl`, and the
  `drm_bridge_connector_frl_*` callbacks.
- **`7.4.0+` is the bare-tree release string.** The package build sets
  `7.4.0-ysp-maxline-{public,wip}-rockchip64`.

Linked modules the refreshed series own, from the `public` build. `wip`
changes none of them: FRL lives in built-in DRM code under this
configuration, and the WIP delta does not touch the HDPTX PHY.

| Module | Bytes |
| --- | ---: |
| `rockchip-vdec.ko` | 6,045,648 |
| `rockchip-isp2.ko` | 3,914,704 |
| `rockchip-cif.ko` | 2,175,864 |
| `rockchip-rga.ko` | 1,909,472 |
| `rocket.ko` | 1,578,792 |
| `synopsys-hdmirx.ko` | 1,438,488 |
| `rk_crypto2.ko` | 1,065,192 |
| `phy-rockchip-samsung-hdptx.ko` | 806,848 |
| `phy-rockchip-samsung-dcphy.ko` | 603,112 |

These are unstripped `.ko` files with BTF; packaged modules are smaller.
`rockchip-vdec.ko` carries `rkvdec_vdpu381_vp9_fmt_ops`. DW-DP, DW HDMI QP,
VOP2, the dwc3 Rockchip glue, the USBDP PHY, and the DWC PCIe host are
built in (`=y`), so they have no module to measure.

### Source packages and patch reproduction, 2026-12-20 pin

These packages were superseded before any upload and are no longer on disk.

Applying the then-current `patches/maxline-public.patch` to `git archive` of
`87b69755cfd3` gives tree `9b0e0662f6bdba0e2298cca60a7b62fa9e95c275`, and
adding `patches/maxline-wip.patch` gives
`94690b0295a6a7b7d50f99ba9cb3c12d9a5a170e`. Those are the tree ids of the two
integration commits, so the checked-in deltas reproduce the branches exactly.

`MAXLINE_SOURCE_PACKAGE=1 kernel-versions/maxline/build-kernel.sh` built
both unsigned source packages:

| Artifact | Bytes | SHA-256 |
| --- | ---: | --- |
| `…-public_7.4.0+git20261220+rk3588maxlinepublic.orig.tar.gz` | 278,508,769 | `7a414bdaabaa528ec543ab9abcb597bcc4c4672e936c988983c1bb822028d06f` |
| `…-public_…-0ubuntu1.dsc` | 1,762 | `25713f2ddcada9922d7a01e6e593607c951e13a05d4b0c02afdb1dc716b81b66` |
| `…-wip_7.4.0+git20261220+rk3588maxlinewip.orig.tar.gz` | 277,800,631 | `8dea8390bb16425f99c37aa7954e2dc860a10d8547206495724da29c52285eb8` |
| `…-wip_…-0ubuntu1.dsc` | not recorded | `5b18eb53713f90257fa57a66ec79b6757c0d2b0ce8cf003fe9fa21a7be94f6e6` |

The two orig tarballs list the same 103,793 entries and differ in exactly the
20 files the WIP delta changes; the WIP tree is 58,777 bytes larger
uncompressed even though its tarball compresses slightly smaller. The
packages are unsigned and **were not uploaded**.

This run also fixed the builder's source-only exit status: it used to fall
through to a `sha256sum` of binary packages that a source-only build never
produces, and exit non-zero after writing a correct source package.

## Superseded 2026-09-13 compile result — `public`

The command above exited successfully with no compile error. This was an
incremental resume after two fixes, so the log is not a whole-tree warning
census; treat it as a build-success result, not a warning-free claim.

| Result | `public` on `v7.3-rc2` |
| --- | ---: |
| Kernel release | `7.3.0-rc2+` |
| `Image` bytes | 39,578,112 |
| `vmlinux` bytes | 464,399,080 |
| ROCK 5B DTB bytes | 198,330 |
| Built modules | 3,484 |
| `rockchip-vdec.ko` bytes | 5,959,880 |

The objects the refreshed series own are all present and linked:

| Module | Bytes | Series |
| --- | ---: | --- |
| `rockchip-isp2.ko` | 3,860,880 | rkisp2 v3 |
| `rk_crypto2.ko` | built | RK3588 crypto v3 (module renamed from the v2 spelling) |
| `phy-rockchip-samsung-dcphy.ko` | 599,704 | Samsung DC-PHY v4 |

`rockchip-vdec.ko` still exports `rkvdec_vdpu381_vp9_fmt_ops`, so the public
VDPU381 VP9 backend survived the base bump.

Two failures were found and fixed during this gate, both invisible to the
merge machinery:

1. `drm/bridge: port OOB HPD to scoped Linus iterator` renamed
   `drm_for_each_bridge_in_chain()` to `_scoped` for the old Linus base;
   upstream `12f5090aaa3cc` renamed `_scoped` back, so the port produced an
   implicit-declaration error. The port was deleted.
2. `drm/display: bridge_connector: Use HDMI color format for HDMI conns`
   applied without conflicting even though upstream `9743ab2c18204` is the
   same patch, producing a duplicate definition of
   `drm_bridge_connector_color_format()`. The commit was dropped.
3. The retained rkisp2 shared-media-graph join still named
   `RKISP2_ISP_PAD_SINK_VIDEO`, which the v3 driver replaced with a
   `DMA_BASE`/`DMA_0..2` model plus a dedicated inline pad. It now targets
   `RKISP2_ISP_PAD_SINK_VIDEO_CIF`.

## Superseded 2026-08-02 compile results

The Linus/public command exited successfully, and an immediate incremental
rerun also exited successfully. These are raw, unstripped build-tree artifacts,
not packaged payload sizes:

| Result | Linus/public |
| --- | ---: |
| Kernel release | `7.2.0-rc6+` |
| `Image` bytes | 39,119,360 |
| `vmlinux` bytes | 462,354,488 |
| ROCK 5B DTB bytes | 198,298 |
| Built modules | 3,489 |
| `rockchip-vdec.ko` bytes | 5,984,984 |

`rockchip-vdec.ko` exports `rkvdec_vdpu381_vp9_fmt_ops`, confirming the new
public VDPU381 VP9 backend is present in the completed module.

The linux-next/WIP build first ran at four jobs, then resumed incrementally at
eight jobs after Linus completed. Focused builds had already passed for the
VDPU381 VP9 object and the next-only RKISP2 buffer-size helper port. The broad
build subsequently compiled the refreshed Rockchip PHY, PCIe, VOP2/DRM,
DW-DP, and HDMI paths without error. It was stopped at the user's request
before final link, so it has no successful full-build exit status or final
artifact measurements.

The standalone Debian package reproduction commands are:

```bash
kernel-versions/maxline/build-kernel.sh public
kernel-versions/maxline/build-kernel.sh wip
```

The superseded 2026-07-17 compile checkpoint was also exercised through the
package builder's guarded reuse path:

```bash
MAXLINE_BUILD_DIR=packaging/ppa/out/maxline/build-public-check \
MAXLINE_SOURCE_DIR=packaging/ppa/out/maxline/linux-public \
MAXLINE_JOBS=8 \
  kernel-versions/maxline/build-kernel.sh public

MAXLINE_BUILD_DIR=packaging/ppa/out/maxline/build-public-check \
MAXLINE_SOURCE_DIR=packaging/ppa/out/maxline/linux-wip \
MAXLINE_JOBS=8 \
  kernel-versions/maxline/build-kernel.sh wip
```

The helper rejects a checkpoint unless both paths are supplied, the source is
clean, and its `HEAD` is the exact pinned profile commit. The normal path does
not depend on checkpoint objects: it archives the pinned base, applies the
checked-in deltas, installs the checked-in config and Debian packaging, and
performs the full build.

## Historical 2026-07-17 compile and payload results

The superseded `v7.2-rc3` profiles passed `Image modules dtbs` and a binary
Debian package build. These sizes do not describe the 2026-08-02 refresh.

| Result | Public | WIP |
| --- | ---: | ---: |
| Kernel release | `7.2.0-rc3-ysp-maxline-public-rockchip64` | `7.2.0-rc3-ysp-maxline-wip-rockchip64` |
| `Image` bytes | 39,053,824 | 39,184,896 |
| `vmlinux` bytes | 462,123,272 | 462,246,680 |
| ROCK 5B DTB bytes | 197,796 | 197,796 |
| Installed modules | 3,489 | 3,489 |
| `rockchip-vdec.ko` bytes | 229,496 | 246,432 |

Representative packaged public modules were inspected directly:

| Module | Bytes |
| --- | ---: |
| `rk_crypto2.ko` | 58,456 |
| `rockchip-rga.ko` | 111,328 |
| `rockchip-cif.ko` | 123,008 |
| `rockchip-isp2.ko` | 185,848 |
| `rockchip-vdec.ko` | 229,496 |
| `synopsys-hdmirx.ko` | 148,024 |
| `rockchip_canfd.ko` | 48,520 |

The WIP `rockchip-vdec.ko` symbol table contains
`rkvdec_vdpu381_vp9_fmt_ops` and `rkvdec_vdpu381_vp9_decoded_fmts`. The WIP
`vmlinux` contains `dw_hdmi_qp_bridge_frl_rate_valid` and
`dw_hdmi_qp_rk3588_set_frl_rate`. These checks prove that the ported objects
were linked, not that the corresponding hardware paths work.

## Historical 2026-07-17 Debian artifacts

Public package version:
`7.2.0~rc3+rk3588maxlinepublic20260717-0ubuntu1`.

| Public package | Bytes | SHA-256 |
| --- | ---: | --- |
| `linux-dtb-ysp-maxline-public-rockchip64` | 693,854 | `4ad4d5834421b828debe3891a944a03c917580bdf1414dbcdb4f21b81c925190` |
| `linux-headers-ysp-maxline-public-rockchip64` | 16,788,148 | `a0c2a1718eb8f015a0fd5d85142bbf2d29173fdedaea1f525c0b63ac6b64f52c` |
| `linux-image-ysp-maxline-public-rockchip64` | 55,551,268 | `43e5e553f480f088949ed99d8faecc0bdd0b285ce62cb4eccb7970bbd163bb67` |

WIP package version: `7.2.0~rc3+rk3588maxlinewip20260717-0ubuntu1`.

| WIP package | Bytes | SHA-256 |
| --- | ---: | --- |
| `linux-dtb-ysp-maxline-wip-rockchip64` | 693,584 | `ef6a81166ad680c6c1fae171a9e05dace2f42e9d46b119bd4e15c3e81074eafb` |
| `linux-headers-ysp-maxline-wip-rockchip64` | 16,761,736 | `2db62d7d194c238f03245cbf47e5e93a5b4bd26a5726fbb0b9ef774cf5c266f1` |
| `linux-image-ysp-maxline-wip-rockchip64` | 55,569,264 | `2a0e06045b73f10dcf0d3cb43b85c2a2a17addc2d3ef79b2d7c0f080807bf369` |

All six packages are `arm64`. The image packages depend on
`initramfs-tools | linux-initramfs-tool`; the headers packages carry their
compiler, ELF, SSL, BTF, flex, and bison dependencies. The package names and
release paths are unique between profiles, allowing them to coexist with one
another and the known-good 6.18 packages. Their maintainer hooks intentionally
make the most recently installed profile the Armbian `/boot/Image` and
`/boot/dtb` target.

The installed layout was verified inside the packages:

```text
/boot/vmlinuz-$release
/boot/config-$release
/boot/System.map-$release
/boot/dtb-$release/rockchip/rk3588-rock-5b.dtb
/lib/modules/$release
/usr/src/linux-headers-$release
```

## Historical 2026-07-17 verification performed

The final source/package checks were:

- both exported patches reverse-apply cleanly to their pinned branch heads;
- commit counts are 241 above base and 21 above public;
- patch and config hashes equal the manifest;
- all 38 public mailbox hashes have valid SHA-256 form and unique IDs;
- all 26 WIP donor commit IDs are valid and unique;
- YAML parsing, `bash -n`, ShellCheck, and `git diff --check` pass;
- all six package control files parse and report the intended package,
  version, architecture, dependencies, and `Provides` fields;
- package payloads contain the intended Image, 3,489 modules, ROCK 5B DTB,
  `.config`, `Module.symvers`, and `scripts/module.lds`;
- both headers packages were extracted, their post-install preparation was
  run, and a minimal external module was built successfully;
- public external-module vermagic is
  `7.2.0-rc3-ysp-maxline-public-rockchip64 SMP preempt mod_unload aarch64`;
- WIP external-module vermagic is
  `7.2.0-rc3-ysp-maxline-wip-rockchip64 SMP preempt mod_unload aarch64`;
- packaged headers md5 manifests verify after extraction;
- every recorded package size and SHA-256 value was compared to the local
  generated artifact.

The headers test caught and fixed a staging defect in which cleanup could
remove architecture-selected static headers. The final helper restores static
source headers, overlays generated headers from the exact object tree, and the
rebuilt WIP headers package passes the external-module test. The already-built
public package was confirmed to contain every static header affected by the
same final helper.

One non-fatal compiler warning remains in imported proposed code:

```text
drivers/crypto/rockchip/rk2_crypto_skcipher.c:456: unused variable 'v'
```

It does not fail the build or package tests, but it should be checked against a
future revision of the RK3588 crypto series.

## Explicit boundary and next action

On `v7.4`, both profiles of the current pin pass the full-tree
`Image modules dtbs` build with no warning, and the carried code the pinned
configuration skips compiles under an extended configuration. Both results
are incremental over an existing object tree, not cold builds. Both profiles
build source packages, which were signed and uploaded to
`ppa:yi-ding/ubuntu-rock-5b-experimental` at 02:12 UTC on 2026-12-22.
Launchpad's arm64 builds `34742568` (`public`) and `34742569` (`wip`) are the
current pin's first cold, whole-package builds; both succeeded with no
compiler warning or error, and the six binaries are Published
([W05](../../status.md#watch-w05)). The pin before it, without the six
ported series, was uploaded there on 2026-12-21.
Launchpad's arm64 builds `34740133` (`public`) and `34740137` (`wip`) are
the first cold, whole-package builds of that pin; both succeeded with gcc
15.2.0 and no compiler warning or error in either log, and its six
binaries, Published that day, are now Superseded. No binary package has
been built from either pin locally, and the Launchpad binaries' payloads
have not been inspected. **No maxline package has been installed or
booted.** There is no claim for NVMe/root survival, Ethernet, USB, PCIe,
suspend, display, audio, DisplayPort AltMode, camera, codec, NPU, crypto,
HDMI-RX, FRL, or VP9 runtime behavior.

Two defects in this refresh were invisible to `git cherry-pick` and `git am`
and surfaced only at compile time — a linux-next pick whose helper lives in a
change maxline does not carry, and a V4L2 pad-op signature that changed under
a posted driver. The ports added two more: linux-next Hantro commits that
need a V4L2 control commit from outside their directory, and VRR KUnit tests
that called a helper with an argument list the carried cleanup had changed.
The second sat in a file the pinned configuration does not build, so both
full builds passed with it in place. Treat a clean replay across a release
boundary as unproven until the affected objects compile, including the ones
the package configuration skips.

The shared ROCK 5B device tree now wires USB-C DP AltMode, but its FUSB302
node is still `status = "fail"` as upstream leaves it; that path needs a
bootloader fixup before it can even probe. Linux 7.4 removed the C binder
driver, so these kernels have no Android binder.

The 2026-12-21 additions change the boot path, not only optional drivers.
The PHP SMMU is now enabled in front of SATA, both GMACs, and the host-only
USB 3.0 controller, and the PCIe SMMU, which the NVMe and Ethernet path
goes through, gains clock and reset handling. USB hub pairing, the USB2 PHY
clock handling, SPI, and the GPIO bank driver also change. A first boot
should watch for IOMMU faults on NVMe, Ethernet, and USB before anything
else.

Install public first while retaining the 6.18 packages and recovery access.
Keep the existing `snd_soc_hdmi_codec` blacklist for the survival boot, then
test the public platform/display/DP/media gates in the order documented in the
[`README`](README.md#install-and-test-order). Test public VP9 after the platform gates. Install `wip` only after
public is recoverable and understood; test FRL last.

The six series that needed a port are carried by the current pin: HDMI 8K,
HDMI VRR, DW-DP HDR, SMMUv3 PM, Hantro fault recovery, and the generic USB-C
DP hotplug bridge. They add to what a first boot should watch: SMMU suspend
and resume on the NVMe path, the Hantro reset paths on the AV1 decoder and
JPEG encoder cores, and a possible second hotplug bridge on the USB-C
connector once the FUSB302 probes. The
[port finding](../../findings/2026-12-21-maxline-six-series-ported.md#what-to-watch-on-the-board)
explains each. No-code status TODOs remain outside the possible build: HDMI
ARC/HDCP, DMC frequency scaling, VICAP DVP/scaler, unpublished codec
formats, and missing board/sensor descriptions. Compiling the 8K splice and
FRL does not show that an 8K mode works, and the upstream-oriented kernel
does not provide Rockchip BSP userspace ABIs.
