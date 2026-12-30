# RK3588 maximum-mainline kernel builds

This project builds two reproducible, Armbian-compatible maximum-mainline
kernel package sets for the ROCK 5B. Both start at Torvalds Linux
`v7.4@87b69755cfd3`, pinned on 2026-12-20. The integration deltas are
checked in, so a rebuild does not depend on whatever a mailing-list endpoint
calls "latest" in the future.

For a reader-first comparison with Armbian 6.18, Ubuntu 26.04's 7.0 kernel,
and the pinned upstream snapshot, including the distinction between code that is
present and hardware the ROCK 5B device tree actually enables, see [what
maxline adds for the ROCK 5B](board-support.md).

## Project brief

| Field | Contents |
|-------|----------|
| User outcome | Compare the known-good 6.18 vendor-media path with a broad, auditable mainline RK3588 feature integration, without replacing the recovery kernel or confusing compilation with board support. |
| Developer focus | Reproduce the pinned proposal integration, review conflict resolutions and profile boundaries, build co-installable packages, and advance them through explicit boot and hardware gates. |
| Owns | The manifest, public/WIP ledgers, exported integration patches, pinned config, build helper, board comparison, historical design record, and measured verification record in this directory. The Debian packaging overlay remains under [`packaging/ppa/kernel-maxline/`](../../packaging/ppa/kernel-maxline/README.md). |
| Depends on | Torvalds Linux `v7.4@87b69755cfd3`, the pinned proposal sources, Armbian's boot/package contract, and tested serial or physical recovery access before installation. |
| Current state | Both stacks moved from `v7.3-rc2` to released Linux `v7.4`. The release absorbed more than 80 of the 248 public commits; the rest were replayed from current sources — seven series at newer public revisions, five as their maintainer-applied linux-next commits, and five new rows — leaving 189 public commits. A second pass on 2026-12-21 added the fifteen public series from Collabora's status table that apply on that base, for 289, and a third ported the six that did not, for 391. The WIP tail was rebuilt from Collabora's current FRL stack and is 24 commits. Both profiles pass a full native arm64 compile and build source packages. The 289-commit pin was uploaded to `ppa:yi-ding/ubuntu-rock-5b-experimental` on 2026-12-21, built there, and Published that day. The 391-commit pin with the six ports was signed and uploaded there at 02:12 UTC on 2026-12-22, both arm64 builds succeeded, and its binaries are Published, superseding the 289-commit pin ([W05](../../status.md#watch-w05)). No maxline profile has been installed, booted, or hardware-tested. See [`status.md` track 13](../../status.md#dashboard). |

## Maintained records

| Path | Purpose |
|------|---------|
| [`board-support.md`](board-support.md) | Reader-first comparison of upstream, Armbian, and maxline code versus ROCK 5B device-tree enablement and untested hardware. |
| [`manifest.yaml`](manifest.yaml) | Exact Linus/linux-next bases, profile commits, patch/config hashes, intended releases and package versions, and verification boundary. |
| [`public-series.tsv`](public-series.tsv) | Every pinned public mailbox, patch count, mailbox hash, and integration disposition. |
| [`wip-donors.tsv`](wip-donors.tsv) | Every selected WIP donor commit, source, subject, and disposition. |
| [`integration-design-record.md`](integration-design-record.md) | Historical proposal analysis and conflict plan that produced the profiles; the manifest and ledgers supersede its revision labels as operational truth. |
| [`verification.md`](verification.md) | Native arm64 compile, package, payload, symbol, and external-module-headers evidence, plus the explicit unbooted boundary. |
| [`build-kernel.sh`](build-kernel.sh) | Reconstruct a pinned profile and build it with the separate Debian packaging overlay. |

## Profiles

- `public` is the recommended first-boot kernel. It contains the applicable
  current public queued, posted, RFC, and pending series from the supplied
  Collabora status document. Where a series is already in the Linus base, it is recorded
  but not duplicated. Where proposals overlap, the exported result contains
  one reconciled implementation.
- `wip` adds the selected non-debug Collabora HDMI 2.1 FRL controller stack.
  VDPU381 VP9 moved to `public` when a four-patch public v1 series appeared.
  This remains the maximum-feature build, not a stability claim.

The public integration is 391 commits above the selected Linus base, and the
WIP delta is 24 more. Exact input identities, hashes, exported
patch hashes, branch heads, config hash, and resulting kernel release names are
in [`manifest.yaml`](manifest.yaml),
[`public-series.tsv`](public-series.tsv), and
[`wip-donors.tsv`](wip-donors.tsv).

The 2026-12-20 refresh moved the base to `v7.4` and replayed the public
stack from current sources instead of rebasing it. Each ledger row has one of
five dispositions:

- `upstream` (22) — in the Linus base; recorded for provenance only. `v7.4`
  retired HDMI 2.0 scrambling v12, USBDP cleanup parts 1 and 2, SCDC debugfs,
  the HDMI audio N/CTS fix, RK3588 CAN-FD, and a Naneng erratum fix.
- `applied` (22) — the posted mailbox, as posted.
- `reconciled` (17) — ported, combined with overlapping work, or applied
  after a context-only fix.
- `linux-next` (10) — the maintainer-applied commits from `next-20261218`,
  cherry-picked with `-x`, instead of a mailbox: PCIe system PM v9 with five
  neighbouring `dw-rockchip` commits, the vc4 HDMI scrambling conversion, the
  HDMI audio `-EOPNOTSUPP` fix, the ROCK 5B DP AltMode device tree, and from
  the second pass the RTL8125 MAC-address device trees, DFI clocks, VICAP
  Y8/Y10, and the HDMI-RX media commits. These rows carry the series'
  first message id and `-` for the mailbox hash. The third pass added
  `hantro-media-next`, 27 commits from several postings that the Hantro
  recovery series is based on; it has `-` in both columns.
- `superseded` (1) — `vop2-clock-reset`; HDMI YUV v6 adds the same reset
  handling.

Seven series moved to newer public revisions — DW-DP v11→v13, HDMI YUV v3→v6,
RGA3 multicore v1→v2, RKVDEC multicore v1→v3, Samsung MIPI DC-PHY v4→v9, V4L2
codec tracepoints v2→v6, and V4L2 fdinfo v3→v7. Five rows are new: the HDMI
connector API cleanup v4, the Rockchip dwc3 glue v19, USBDP part 3 v17, the
VOP2 AXI-reset IOMMU-ordering fix v3, and the HDMI audio/PHY serialization
fix v9.

A second pass on 2026-12-21 trial-applied the 21 public series in Collabora's
status table that the refresh had only listed, and pinned the fifteen that
apply (100 commits, 16 ledger rows):

- Applied as posted: IEP2 v6, VOP2 clocking, sync-polarity and window fixes
  v4, the CAN TX stall fix v10, USB port pairing v6, PHP IOMMU v1, PCIe IOMMU
  clock v5, the USB2 SError fix v5, and SPI atomic transfers v4.
- From linux-next as applied: the RTL8125 MAC-address device trees v6, DFI
  clocks v3, and VICAP/CSI Y8/Y10 v2.
- After a context-only fix: the VDPU720 JPEG decoder v8, the GPIO
  hibernation fix v2, and GPIO-based HPD for the eDP controller v9.
- HDMI-RX bridge preparations v4 is split over two rows. It is based on
  linux-next and needs a prerequisite that is not in the series, so that
  prerequisite and patches 1–6 are linux-next commits (`hdmirx-media-next`)
  and patches 7–9 come from the mailbox (`hdmirx-bridge-prep`).

Two of these change more than a driver. PHP IOMMU v1 turns on the PHP SMMU
for every RK3588 board, in front of SATA, both GMACs, and the host-only USB
3.0 controller. IEP2 and the JPEG decoder add SoC nodes that are enabled by
default, and the pinned configuration now builds both as modules.

The `accel/rocket` RK3588 DVFS series, now at v2, is **not integrated yet**.
Its prerequisites, `struct rocket_device::max_cores` and the core-slot rework,
are in `v7.4`, so the earlier reason for leaving it out no longer applies.
Armbian's version of the series applies to the 2026-12-21 public pin without a
rejected hunk; it has not been compiled there
([trial](../../findings/2026-12-30-rk3588-npu-drivers-ports-and-rocket.md#trial-rocket-dvfs-on-the-maxline-tree)).
RK3588 hardware crypto is still carried at v3 even though Collabora's status
table now lists it as not applicable upstream.

A third pass the same day ported the six series the trial had left out (102
commits, 7 ledger rows), so all 21 series the trial looked at are now
carried:

- **HDMI 8K v3** (3 commits), merged by hand with HDMI YUV v6, overscan, and
  the VOP2 window fixes in `rockchip_drm_vop2.c`.
- **HDMI VRR and QMS v2** (27). It adds KMS connector properties that are
  still at v2 upstream, so this user-space interface can change.
- **DW-DP HDR metadata and BT.2020 v1** (5). The series stores the property
  maximum in `drm_connector.max_bpc`, which the carried HDMI connector
  cleanup deletes; the port reads it from the property instead.
- **SMMUv3 runtime and system PM v11** (15 of 16; one is in `v7.4`). On
  RK3588 only the system sleep half is live: the driver enables runtime PM
  only for an SMMU that has a power domain, and neither RK3588 SMMU node has
  one.
- **Hantro fault and timeout recovery v4** (18), on top of the 27 linux-next
  `verisilicon` commits it is based on.
- **Generic USB-C DP hotplug bridge v8** (7). The status table links a
  year-old posting of the same work; v8 of 2026-10-20 is the current one.

The [port finding](../../findings/2026-12-21-maxline-six-series-ported.md)
records each resolution, and one hunk in the hotplug bridge series that looks
wrong as posted and only affects RK3399.

The audit used the `patchwork.kernel.org` API rather than `lore`, which
serves an anti-bot challenge to non-browser clients. Patchwork's per-project
series copies are not always complete, so check `received_all` before
trusting a mailbox.

The refresh is recorded in the
[`7.4 refresh finding`](../../findings/2026-12-21-maxline-rebased-to-linux-7-4.md),
the second pass in the
[`trial finding`](../../findings/2026-12-21-maxline-uncarried-series-trial.md),
and the third in the
[`port finding`](../../findings/2026-12-21-maxline-six-series-ported.md).
The earlier passes remain in the
[`2026-09-13 update finding`](../../findings/2026-09-13-kernel-lines-updated-to-latest-upstreams.md)
and the
[`2026-08-02 refresh finding`](../../findings/2026-08-02-rk3588-maxline-proposal-refresh.md).

## Important integration decisions

The public patch is an exact tree delta rather than a command that downloads
and blindly applies every mailbox. That matters because the combined tree
needed real ports:

- RGA3 multicore v2 was ported onto the four RGA commits `v7.4` gained after
  the series was posted. The per-core IRQ number lives in `struct rga_core`,
  and `v7.4`'s IRQ quiesce became a `synchronize_irq()` in the per-core
  `unbind`, so the master cannot release the m2m state under a running
  handler.
- RKVDEC multicore v3 moves the AXI clock into the core, which silently
  broke the fdinfo series' clock-rate read without a merge conflict. fdinfo
  now reads the main core's clock, and hardware-time accounting stays after
  the runtime-PM puts.
- Public VDPU381 VP9 is ported to the multicore RKVDEC device model: register
  access and watchdogs follow the selected core, while persistent DMA tables
  use the main core's device.
- The linux-next PCIe system-PM commits predate `v7.4`'s late "Clear stale
  link down interrupt before unmasking it" fix. Root-complex paths keep that
  fix's helper beside the new DLL-interrupt helper, and the new resume path
  calls it too. One neighbouring linux-next commit is reverted because it
  needs a DWC core helper maxline does not carry.
- HDMI YUV v6 replaces the 2024 VOP2 clock/reset series; the reset is then
  reordered after the IOMMU detach by the posted fix, because resetting with
  the IOMMU attached can hang the SoC.
- The HDMI connector API cleanup v4 was ported onto `v7.4`'s
  `drmm_connector_hdmi_ini2()`, which has a `reset` branch the series
  predates.
- The camera RFCs were combined into the RKCIF/RKISP2 shared media graph.
- The Shared Media Graph RFC contained a `devv_dbg()` typo; its explicit
  integration fix uses the kernel's `dev_dbg()` helper.
- The shared ROCK 5B device tree gains the queued USB-C DP AltMode wiring.
  Earlier pins changed no ROCK 5B board file.
- Three fixups earlier pins needed are gone because the newer revisions and
  `v7.4` contain them: the duplicate Hantro IRQ context, the exported
  parallel-job setter, and the HDMI init reset-API port.

The WIP patch deliberately excludes Collabora debug and hack commits. It is
Collabora's current `rockchip-v7.4` FRL stack, not a rebase of the earlier
donor snapshot: FRL moved out of the dw-hdmi-qp bridge into connector
infrastructure, the HDMI state helper, and new bridge ops, and the old
`detect_ctx` hook is gone. It keeps the public HDMI YUV, overscan, and audio
behavior while adding SCDC link training, FRL rate validation, ACR parameters
in FRL mode, Rockchip PHY mode switching, VOP ACLK scaling, and TxFFE control.
The PHY TxFFE controls and the ROCK 5B FRL-enable GPIOs it relies on are in
`v7.4`.

Features marked TODO in the source status document but lacking public code
cannot be manufactured by an integration build. This includes HDMI ARC/HDCP,
DMC frequency scaling, VICAP DVP/scaler, unpublished encoder/decoder format
work, and missing board/sensor descriptions. HDMI 8K and IEP2 are carried now;
compiling them does not show that an 8K mode or deinterlacing works.

## Build

The builder uses a local Torvalds Linux Git repository only to archive the
pinned base commit. It applies the checked-in deltas, copies the pinned
Armbian-derived config, and builds three unique binary packages: image, DTBs,
and headers.

```bash
kernel-versions/maxline/build-kernel.sh public
kernel-versions/maxline/build-kernel.sh wip
```

To produce an **unsigned source package** instead — the only form Launchpad
accepts — set `MAXLINE_SOURCE_PACKAGE=1`. The builder then writes the orig
tarball from the reconstructed tree before the Debian overlay lands, runs
`dpkg-buildpackage -S`, and moves the orig tarball, Debian tarball, `.dsc`,
and source `.changes` into `packaging/ppa/out/artifacts` (override with
`MAXLINE_ARTIFACTS`). Sign and upload them with the
[publication runbook](../../packaging/ppa/docs/publishing.md); the archive is
`ppa:yi-ding/ubuntu-rock-5b-experimental`, per the
[archive topology](../../packaging/ppa/README.md#archive-topology).

```bash
MAXLINE_SOURCE_PACKAGE=1 kernel-versions/maxline/build-kernel.sh public
MAXLINE_SOURCE_PACKAGE=1 kernel-versions/maxline/build-kernel.sh wip
```

Defaults assume the upstream repository is at the sibling path
`~/Code/rock-5b/kernel/linux`, use all CPUs, and write ignored build/output trees to
`packaging/ppa/out/maxline/package-{public,wip}`. Overrides are explicit:

```bash
MAXLINE_KERNEL_GIT=/path/to/torvalds/linux \
MAXLINE_JOBS=8 \
MAXLINE_OUTPUT_DIR=/path/to/new-empty-output \
  kernel-versions/maxline/build-kernel.sh public
```

`MAXLINE_BUILD_DIR` may point at a completed out-of-tree checkpoint build of
the exact selected integration tree. Set `MAXLINE_SOURCE_DIR` to the matching
clean integration worktree at the pinned commit. Keeping both the source and
object paths stable lets the Debian build preserve and incrementally reuse
those objects (`dpkg-buildpackage -nc`) while still constructing packages
from the pinned archived source and checked-in config. This is useful after
the full-tree compile gate:

```bash
MAXLINE_BUILD_DIR=packaging/ppa/out/maxline/build-public-check \
MAXLINE_SOURCE_DIR=packaging/ppa/out/maxline/linux-public \
  kernel-versions/maxline/build-kernel.sh public
```

The builder rejects a mismatched commit, tracked source changes, or setting
only one checkpoint variable. The normal path, with both variables unset,
always builds in the freshly archived package source and remains the
standalone reproduction route.

The script refuses to overwrite an existing output directory. Each profile
has unique binary package names and a unique kernel release:

```text
linux-{image,dtb,headers}-ysp-maxline-public-rockchip64
7.4.0-ysp-maxline-public-rockchip64

linux-{image,dtb,headers}-ysp-maxline-wip-rockchip64
7.4.0-ysp-maxline-wip-rockchip64
```

The package layout follows this repository's existing Armbian-compatible
contract: `/boot/vmlinuz-$release`, `/lib/modules/$release`,
`/boot/dtb-$release`, `/usr/src/linux-headers-$release`, initramfs hooks, and
the `/boot/Image` and `/boot/dtb` last-installed symlinks.

The Debian rules delegate the package payload and lifecycle details to two
tracked helpers:

- [`debian/scripts/install-kernel-packages.sh`](../../packaging/ppa/kernel-maxline/debian/scripts/install-kernel-packages.sh)
  installs the built image, modules, DTBs, and external-module-capable headers
  into their three binary-package staging trees.
- [`debian/scripts/write-maintainer-scripts.sh`](../../packaging/ppa/kernel-maxline/debian/scripts/write-maintainer-scripts.sh)
  generates the image, DTB, and headers maintainer scripts that run kernel
  hooks, maintain Armbian's last-installed `/boot` targets, and prepare headers
  after installation.

`write-maintainer-scripts.sh` is byte-identical across all kernel source
packages and `scripts/check-doc-consistency.py` enforces that.
`install-kernel-packages.sh` is **deliberately** not identical here: this
package builds out-of-tree from a separate kernel source, so `debian/rules.in`
passes it three extra arguments (localversion, build root, kernel source) and
the helper resolves `Image`/`System.map`/`.config`/generated headers from the
object tree rather than the source root. The other packages build in-tree
and share one copy between them. Do not "resync" this file across all of them
without also changing their `debian/rules`.

## Verified build

Both profiles pass the full-tree native arm64 `Image modules dtbs` build on
`v7.4` with the pinned configuration after `olddefconfig`, with no compiler
warning. Each links a 39,848,448-byte `Image` and 3,482 modules, including
the new `rockchip-iep2.ko` and `rockchip-jpegd.ko`; all 250 Rockchip device
trees build, and the ROCK 5B DTB is 203,085 bytes. The FRL entry points are
linked into the `wip` kernel. Both builds are incremental over the object
tree of the 2026-12-20 full-tree build — full-tree results for their
sources, but not independent cold builds.

The pinned configuration does not compile everything the deltas carry. vc4,
sun4i, visl, and the DRM KUnit suites are off, so the vc4 scrambling
conversion and the new HDMI 2.0 tests were compiled separately with those
options enabled, and they build clean. The six ports touch nine more files
it skips (the VRR and SMMUv3 KUnit tests, SMMU iommufd and Tegra files,
non-Rockchip Hantro variants, i915's DP file); those compile under a second
extended configuration, which is where 36 errors in the VRR KUnit tests
showed up and were fixed. The `public` profile then passes all 787 DRM and
SMMUv3 KUnit cases in a KVM guest. `wip` fails two that it also failed
before the ports: an HDMI cleanup test creates HDMI 2.1 connectors without
the FRL callbacks the tail requires.

A focused gate over the touched directories ran before the first full-tree
build and caught two defects that no merge tool reported: a linux-next
pick that needs a DWC helper from a change maxline does not carry, and the
rkisp2 v3 driver's `set_fmt` pad op, whose signature `v7.4` changed. A
conflict-free replay across a release boundary is not evidence that the tree
builds.

Applying the two exported patches to an archive of `v7.4` reproduces both
integration trees exactly, and both profiles build source packages from the
checked-in deltas. The current pin's packages were signed and uploaded to
the experimental archive at 02:12 UTC on 2026-12-22, where both cold arm64
builds succeeded without a compiler warning and the binaries are Published
([W05](../../status.md#watch-w05)). The
previous pin's, without the six ports, were uploaded there on 2026-12-21,
where both cold arm64 builds succeeded without a compiler warning and the
binaries Published; they are now Superseded. Local
binary `.deb` builds have not been rerun; the six packages, payload
inspection, and external-module headers smoke tests recorded on 2026-07-17
belong to superseded source identities and remain historical evidence in the
verification record. Generated objects and packages stay under ignored
`packaging/ppa/out/maxline/`; they are not Git artifacts.

The complete [`verification record`](verification.md) preserves build-host
versions, exact tree and payload sizes, package metadata, symbol checks,
headers testing, and the remaining hardware boundary.

No package has been installed or booted on the ROCK 5B yet, so compile and
historical payload verification must not be read as hardware validation.

## Install and test order

Install `public` before `wip`. Installing either profile switches Armbian's
last-installed `/boot/Image` and `/boot/dtb` targets, so keep the known-good
6.18 package installed and have serial-console or physical recovery access.
Do not remove the working kernel.

After package installation, confirm that `/boot/armbianEnv.txt` still names
`rockchip/rk3588-rock-5b.dtb`, regenerate/check the initramfs and boot script,
and reboot into the explicit new release. Validate storage, both Ethernet
ports, USB, PCIe/NVMe, display, suspend/resume, and rollback before testing
accelerators.

Test the public-only areas next: HDMI YUV output, DP AltMode and audio (the
FUSB302 node needs a bootloader fixup first), RKVDEC H.264/H.265/VP9 under
concurrent RGA load, Rocket NPU, camera/DCPHY, media graph, crypto, PCIe
system suspend, and HDMI-RX audio. End-to-end RKISP2 also needs
the userspace libcamera pipeline/IPA and a supported sensor description.

The ported series add four things to try once the platform gates pass:
system suspend and resume with both SMMUs active, Hantro error recovery (AV1
decode of a damaged stream, and a JPEG encode timeout if one can be
provoked), HDMI VRR on a display that supports it, and HDR over DisplayPort.

The current installation blacklists `snd_soc_hdmi_codec` in its kernel
command line. Leave that in place for the first boot, then remove both
blacklist spellings only for the HDMI/DP audio phase. Test the WIP kernel last;
FRL and VP9 are experimental and a successful compile does not prove either
hardware path.
