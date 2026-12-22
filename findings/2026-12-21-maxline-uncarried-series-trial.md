# Fifteen of the 21 uncarried RK3588 series apply and build on the 7.4 maxline; six need porting

> Scope: maximum-mainline kernel (`kernel-versions/maxline/`), `public` profile
> Source: `maxline-public-20261220@38e1e020273e`, the patchwork series listed
> below, and `next-20261218@1c7085b7b1c1`
> Date: 2026-12-21
> Trust: SOURCE-INSPECTED (trial application) / COMPILE-VERIFIED (trial branch,
> native arm64 `Image modules dtbs`, incremental) / MEASURED (build artifacts).
> No boot or hardware result. The trial itself pinned nothing; the fifteen
> series that apply were pinned afterwards (see "Pinned the same day").

## Result

The [7.4 refresh](2026-12-21-maxline-rebased-to-linux-7-4.md#upstream-verdicts-recorded-not-acted-on)
listed 22 public series from Collabora's status table as not carried and not
evaluated. Two of those lines are one posting (the SMMUv3 PM series and "PCIe
IOMMU runtime PM" share a cover letter), so there are 21 series, 179 patches.

Each was applied to the pinned `public` head on its own, then together:

- **Eleven apply cleanly**, alone and stacked (64 commits).
- **Four conflict on context only** and were fixed by hand (36 commits).
- **Six need a port**, not a re-apply, and are left out.

The 15 that apply are on a local kernel branch,
`maxline-public-20261221-trial@c922e20ff192` (public + 100 commits, tree
`447bfd50a01c`, 80 files, 6,767 insertions, 502 deletions). It builds.
The trial changed no pin. The same tree was pinned later that day as
`maxline-public-20261221`; see "Pinned the same day" below.

## Method

1. Resolve each status-table link to its patchwork series and download the
   series mailbox.
2. For each series, reset a scratch branch to the `public` head and apply
   patch by patch with plain `git am`. A failing patch is either already
   present (it reverse-applies) or is applied with `git apply --reject` and
   its rejected hunks counted, so the rest of the series can still be tried.
3. Repeat the failing series on bare `v7.4`. A series that fails there too
   is based on some other tree; one that only fails on maxline collides with
   something maxline carries.
4. Stack everything that applies on one branch, fix what is only context,
   and build the whole tree.

Step 4 mattered. DW-DP HDR passed steps 2 and 3 after a small port and then
failed to compile.

## The eleven that apply cleanly

| Series | Rev | Patchwork | Patches | In `next-20261218` |
| --- | --- | ---: | ---: | --- |
| IEP2 deinterlacer | v6 | 1225056 | 4 | no |
| VOP2 clocking, sync polarity and window fixes | v4 | 1215690 | 8 | no |
| CAN TX stall fix | v10 | 1215888 | 10 | no |
| USB port pairing across controllers | v6 | 1215972 | 3 | no |
| PHP IOMMU | v1 | 1210763 | 9 | no |
| PCIe IOMMU clock | v5 | 1239025 | 3 | no |
| USB2 SError fix on resume | v5 | 1207502 | 6 | no |
| MAC-address DT alias (RTL8125) | v6 | 1206036 | 6 | yes, all 6 |
| SPI atomic transfer | v4 | 1216226 | 6 | no |
| DFI clocks | v3 | 1223469 | 6 | yes, all 6 |
| VICAP and CSI Y8/Y10 | v2 | 1199481 | 3 | yes, all 3 |

Collabora's table marks USB2 SError, SPI atomic, and PCIe IOMMU clock as
"7.5-rc1", but their commits were not in `next-20261218` by subject. The
three that are in linux-next should be carried as their as-applied commits,
the way the refresh did for the PCIe PM series, not from the mailbox.

## The four fixed by hand

| Series | Rev | Patchwork | Patches | Conflict | Resolution |
| --- | --- | ---: | ---: | --- | --- |
| VDPU720 JPEG decoder | v8 | 1219774 | 4 | `MAINTAINERS` entry position; applies on bare `v7.4` | Re-placed the entry next to the carried ISP entries |
| GPIO hibernation restore fix | v2 | 1205425 | 1 | One hunk; the match table's first line differs by a trailing comma | Inserted the suspend/resume block by hand |
| GPIO-based HPD for the eDP controller | v9 | 1234238 | 21 | One hunk in `exynos_dp.c`; `v7.4` changed the line after the removed block | Removed the same block by hand |
| HDMI-RX bridge preparations | v4 | 1212913 | 9 | Based on linux-next: needs "free the driver data when the last user is gone", which is not in the series | Took that prerequisite and patches 1–6 as linux-next commits, 7–9 from the mailbox; two one-line resolutions |

None of these changes what a patch does. The Exynos file is not built by the
pinned configuration, so it was compiled separately (below).

## The six that need a port

All six were ported and pinned later the same day; the
[port finding](2026-12-21-maxline-six-series-ported.md) has the result. What
follows is what the trial found. The hotplug bridge entry describes the
posting the status table links; the port used the current one, v8.

- **HDMI 8K v3 (1212449, 3 patches).** Applies on bare `v7.4`. On maxline,
  the two-video-port splice patch rejects 8 of 79 hunks in
  `rockchip_drm_vop2.c`, and 12 once the VOP2 fixes v4 are also present. The
  collisions are with HDMI YUV v6, overscan, and the VOP2 window fixes, in the
  plane update, CRTC disable, and post-config paths. Each hunk is portable,
  but together they are a merge of three reworks of the same functions.
- **HDMI VRR v2 (1203311, 27 patches).** Applies on bare `v7.4`. On maxline,
  21 patches apply; the Rockchip glue rejects 4 hunks over two patches
  against the YUV and overscan changes, and four KUnit patches do not apply
  against the carried HDMI connector cleanup v4 (about 1,800 lines of
  rejects).
  It is also v2 of a new KMS uAPI.
- **DW-DP HDR v1 (1142620, 5 patches).** Textually a small port: the series
  unwinds bind errors with `dw_dp_unbind()`, which DW-DP v13 replaced with a
  `goto` label. After that port it applies and then **fails to compile**:
  it stores the property maximum in `drm_connector.max_bpc`, and the carried
  HDMI connector cleanup v4 deletes that field ("Drop redundant max_bpc
  field"). The fix is a design decision about where that value lives, not a
  merge. The ported, non-building result is kept as the local branch
  `maxline-trial-dw-dp-hdr-nobuild`.
- **SMMUv3 runtime and system PM v11 (1175745, 16 patches).** Fails on bare
  `v7.4` too. One patch is already upstream, 12 apply, and the three that add
  the PM ops and wrap shutdown reject, because `v7.4` moved SMMU teardown to
  a devm action (`arm_smmu_disable_action()`). The port has to decide how
  that action behaves on a runtime-suspended SMMU. This driver sits in front
  of PCIe, so a wrong answer is a storage risk.
- **Hantro fault and timeout recovery v4 (1233228, 18 patches).** Fails on
  bare `v7.4` too: it is based on the media tree, and `next-20261218` has
  about 20 `verisilicon` commits that `v7.4` lacks. Six patches reject there
  and on maxline, where the carried fdinfo and tracepoint patches also touch
  `hantro_drv.c`. Carrying it means carrying that linux-next backlog first.
- **Generic USB-C DP AltMode hotplug bridge v13 (1031212, 11 patches).** A
  year old. One patch is upstream, one no longer applies at all, and the two
  that reject are in `cdn-dp`, the RK3399 controller, which RK3588 does not
  use. The RK3588 path already has the USBDP and DW-DP series maxline
  carries. Low value for this board.

## Compile gate

The trial branch was built incrementally over the `public` object tree from
the [7.4 full-tree build](../kernel-versions/maxline/verification.md#full-tree-gate),
with the pinned configuration plus `VIDEO_ROCKCHIP_IEP2=m` and
`VIDEO_ROCKCHIP_JPEGD=m`, the two new symbols the series add.

| Measure | Trial @ `c922e20ff192` | `public` @ `38e1e020273e` |
| --- | ---: | ---: |
| `make -k -j8 Image modules dtbs` exit | 0 | 0 |
| Compiler errors / warnings | 0 / 0 | 0 / 0 |
| `arch/arm64/boot/Image` bytes | 39,848,448 | 39,844,352 |
| Modules | 3,482 | 3,480 |
| Rockchip DTBs | 250 | 250 |
| `rk3588-rock-5b.dtb` bytes | 202,813 | 200,870 |

The two extra modules are `rockchip-iep2.ko` (823,040 bytes unstripped) and
`rockchip-jpegd.ko` (919,008).

The object tree was filled over three runs, because the series set changed
while it was building: 1,839 compilations in all, with no warning in any
log. The only errors are the three `max_bpc` errors from the DW-DP HDR
attempt, which is not on the branch. This is an incremental result on top
of the `public` objects, not a cold build.

`drivers/gpu/drm/exynos/exynos_dp.o` and the Analogix bridge directory were
compiled separately with `ARCH_EXYNOS`, `DRM_EXYNOS`, and `DRM_EXYNOS_DP`
enabled, to cover the hand-resolved hunk. They build clean.

## What carrying them would change on the board

The 15 series are not all inert additions. Before any of this is installed:

- **PHP IOMMU v1 turns the PHP SMMU on for every RK3588 board** and attaches
  its masters: SATA, both GMACs, and the host-only USB 3.0 controller. On the
  ROCK 5B that is one USB 3.0 host path, because the board's Ethernet and
  NVMe are on PCIe. The PCIe IOMMU clock series is the one on the NVMe path:
  it describes the PCIe SMMU's clock and reset and keeps the clock running.
  These two are the riskiest of the clean set for a board that boots from
  NVMe.
- The ROCK 5B device tree grows by 1,943 bytes: IEP2 and JPEG decoder nodes,
  the two SMMU changes, DFI clocks, and the RTL8125 node that lets the
  bootloader hand over a MAC address.
- IEP2 and the JPEG decoder add SoC nodes that are enabled by default, but
  the drivers only exist if the package configuration builds them. The
  configuration pinned on 2026-12-20 did not.
- USB port pairing and SPI atomic transfer change core USB and SPI code, not
  just Rockchip drivers.

## Pinned the same day

The fifteen series were then pinned as the maxline `public` profile:
`maxline-public-20261221@1c980dcbc1dd`, v7.4 + 289 commits. Its tree is
byte-identical to the trial branch's (`447bfd50a01c`); the only difference
is provenance. The three series that are in linux-next (MAC-address DT
alias, DFI clocks, VICAP Y8/Y10) are cherry-picked from `next-20261218` with
`-x` instead of applied from their mailboxes, as the refresh did for the
PCIe PM series.

The WIP tail rebased onto it without a conflict
(`maxline-wip-20261221@34c9dba83d4d`, still 24 commits and the same delta).
The pinned configuration gained `VIDEO_ROCKCHIP_IEP2=m` and
`VIDEO_ROCKCHIP_JPEGD=m`. The ledger has 16 new rows; the pin's build and
package evidence is in
[`verification.md`](../kernel-versions/maxline/verification.md).

## Boundary

The trial is a trial application and a compile result, and the pin adds a
full build of both profiles. Nothing was booted. The pinned source packages
were uploaded to the experimental archive later the same day;
[W05](../status.md#watch-w05) owns that record.
The six series listed above were not carried by that pin. They were ported
afterwards into `maxline-public-20261221.1`; see the
[port finding](2026-12-21-maxline-six-series-ported.md).
