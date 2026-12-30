# Maxline rebased to Linux 7.4 and re-audited against every carried series

> Scope: maximum-mainline kernel (`kernel-versions/maxline/`), both profiles
> Source: Linux `v7.4@87b69755cfd3`, `next-20261218@1c7085b7b1c1`, Collabora
> `rockchip-v7.4@35a86880f1cc`, and the patchwork series pinned in
> [`public-series.tsv`](../kernel-versions/maxline/public-series.tsv)
> Date: 2026-12-21
> Trust: SOURCE-INSPECTED (audit and integration) / COMPILE-VERIFIED (both
> profiles, native arm64 `Image modules dtbs`) / MEASURED (build artifacts and
> source packages). No boot or hardware result; nothing was uploaded.

## Result

Both maxline stacks moved from `v7.3-rc2` to released Linux `v7.4`. The public
profile was not rebased commit by commit: the audit showed that most of the
248 pinned commits were either upstream, queued in linux-next in an
as-applied form, or superseded by a newer public revision, so it was replayed
from current sources instead.

| Profile | Was | Now |
| --- | --- | --- |
| `public` | `v7.3-rc2` + 248, `1e66ae0b4633` | `v7.4` + 189, `38e1e020273e` |
| `wip` | public + 19, `7306d4ede54c` | public + 24, `8652a544539a` |

The ledger grew from 41 to 49 rows: 22 `upstream`, 14 `applied`, 7
`reconciled`, 5 `linux-next`, and 1 `superseded`. `linux-next` is a new
disposition for series whose maintainer-applied commits were cherry-picked
from `next-20261218` instead of re-applying a mailbox; those rows carry the
as-applied `Link:` message id and no mailbox hash.

## Where the 248 pinned public commits went

### Reached Linus in v7.4

More than 80 pinned commits are redundant against `v7.4`; 78 match an upstream
subject verbatim. Six ledger rows moved to `upstream`:

| Series | What landed |
| --- | --- |
| `hdmi-2-scrambling` | All 16 patches of v12: the scrambling core, the dw-hdmi-qp bridge side, and the Rockchip HPD rework. |
| `usbdp-cleanup` | Parts 1 and 2 (28 `phy: rockchip: usbdp:` commits plus the ports binding). The rest of the old v14 is now two separate series, below. |
| `hdmi-scdc-debugfs` | All five patches. |
| `hdmi-qp-audio-ncts` | `drm_hdmi_acr_get_n_cts()` is in the v7.4 bridge. |
| `rk3588-can` | The driver landed earlier; the two DTS commits are `685b81f8c717` and `0fb792388d2d`. |
| `naneng-tx-detect-erratum` | `d68e47a06c5c`. |

`hdmirx-audio` is half upstream: the binding and driver landed, the two DTS
commits did not and are still carried, so its row is `reconciled`.

### Queued in linux-next — taken as applied

`next-20261218` already holds maintainer-applied versions of five things
maxline carried from mailboxes. The as-applied commits were cherry-picked with
`-x`, which keeps the queue's own fixups:

| Row | Commits | Notes |
| --- | ---: | --- |
| `rockchip-pcie-system-pm` | 9 | v9 as applied; replaces the pinned v5. |
| `pci-dw-rockchip-next` | 5 | Neighbouring `dw-rockchip` commits the PM series sits between. One is reverted again, see below. |
| `vc4-hdmi-scrambling` | 9 | The vc4 half of the old scrambling series, now its own v4, plus two vc4 fixes. |
| `hdmi-audio-warnings` | 1 | `247695b19afc`. |
| `rock5b-dp-altmode-dts` | 2 | "Add USB-C DP AltMode for ROCK 5B family" and "Fix USB-C DP AltMode vdo". |

The status table Collabora publishes lists HDMI YUV, usbdp part 3, and the
scrambling test tail as "7.5-rc1", but none of them is in `next-20261218`.
Those came from mailboxes.

### Newer public revision — re-applied from patchwork

| Row | Pinned | Now | Patchwork series |
| --- | --- | --- | ---: |
| `dw-dp-improvements` | v11 (21) | v13 (23) | 1241375 |
| `hdmi-yuv` | v3 (14) | v6 (15) | 1202597 |
| `rga3-multicore` | v1 (17) | v2 (17) | 1166580 |
| `rkvdec-multicore` | v1 (7) | v3 (6) | 1240037 |
| `samsung-csi-dcphy` | v4 (7) | v9 (10) | 1231392 |
| `v4l2-codec-tracepoints` | v2 (9) | v6 (8) | 1239962 |
| `v4l2-fdinfo` | v3 (5) | v7 (6) | 1237294 |

Tracepoints v6 depends on fdinfo v7; applying them in the old order fails at
patch 8.

### New rows

| Row | Revision | Why |
| --- | --- | --- |
| `hdmi-connector-cleanup` | v4 (24), series 1247214 | The successor of the old scrambling series' tail: the KUnit coverage, `drmm_connector_hdmi_ini2()` removal, redundant connector fields, and dropping `drm_atomic_helper_connector_hdmi_force()`. |
| `dwc3-rockchip-glue` | v19 (6), series 1211105 | "usbdp part 3" of the old cleanup: the Rockchip dwc3 glue driver and its PHY reset quirk. |
| `usbdp-part3` | v17 (7), series 1211124 | Runtime muxing between USB3 and DP. |
| `vop2-axi-reset-iommu` | v3 (1), series 1234996 | Fix for the AXI reset HDMI YUV v6 adds: resetting with the IOMMU still attached can hang the SoC. |
| `hdmi-audio-phy-serialize` | v9 (1), series 1239600 | Serializes HDMI audio callbacks against PHY enable/disable; fixes an SError panic on audio shutdown after display disable. Also the base Collabora's FRL patch is written against. |

### Superseded

`vop2-clock-reset` (the 2024 v4) is gone. HDMI YUV v6 patches 1, 7, and 15 add
the same AXI and DCLK reset handling, binding, and DTS, so re-applying the old
three commits would have duplicated them.

### Unchanged

The i915 tail of `force-color-format`, `i2c-scl-debounce`, `rk3588-crypto` v3,
`rkisp2` v3, `shared-media-graph`, `rocket-npu-workloads`,
`rkvdec-vp9-vdpu381` v1, and `hdmi-overscan` v1 have no newer public revision
and were carried over.

## The WIP tail was rebuilt, not rebased

Three of the 19 old WIP commits are in `v7.4` (the two PHY TxFFE commits and
the PHY-config-after-reload fix). Replaying the other 16 failed in the FRL
bridge commit, and for a real reason: Collabora redesigned FRL since the
donor snapshot. The `detect_ctx` bridge hook is gone, and link training, rate
validation, and ACR parameters moved out of the dw-hdmi-qp bridge into
`drm_connector`, the HDMI state helper, and new bridge ops.

The tail was therefore rebuilt from Collabora's current `rockchip-v7.4`
branch: its 21 FRL commits (`b60bdc0608a4..a6288b65ccbe`), the two
`SND_SOC_HDMI_CODEC` selects, and one whitespace cleanup — 24 commits.
Two needed a trivial resolution against the public overscan fields. The
result was compared file by file with Collabora's FRL tip: the FRL files
differ only by the debug `dev_dbg()` logging maxline excludes, by the public
overscan change, and by two Collabora-only VOP2 commits.

## Integration decisions worth keeping

- **PCI.** `v7.4` gained a late fix, `8e6f678dfd09` "Clear stale link down
  interrupt before unmasking it", that the linux-next PM series predates. The
  root-complex paths keep `rockchip_pcie_rc_unmask_link_down()` beside the new
  DLL-interrupt helper, and one integration commit makes the new resume path
  call it too.
- **PCI, reverted pick.** "PCI: dwc: rockchip: Use cached PCIe capability
  offset" was picked as context and applied cleanly, but it calls
  `dw_pcie_get_pcie_cap()`, which arrives through a separate DWC core change
  in linux-next. The compile gate caught it; it is reverted.
- **vc4.** The header keeps `v7.4`'s `packet_ram_enabled` and drops the
  fields the conversion removes.
- **HDMI connector cleanup.** `drmm_connector_hdmi_ini2()` was removed by
  hand because `v7.4`'s copy has an extra `reset` branch, and the max-bpc
  lookup in the state helper tolerates a connector without HDMI funcs.
- **RGA3 multicore v2.** `v7.4` has four RGA commits the series predates,
  including the IRQ quiesce fix `a875c43dd95e`. The IRQ number moved into
  `struct rga_core`, and the quiesce became a `synchronize_irq()` in the
  per-core `unbind`, so the master does not release the m2m state under a
  handler that already loaded the old pointer.
- **RKVDEC multicore v3 over fdinfo v7.** No conflict, but fdinfo read
  `rkvdec->axi_clk`, which the multicore series moves into the core. It now
  reads the main core's clock. Hardware-time accounting stays after the
  runtime-PM puts in `rkvdec_job_finish()`.
- **VDPU381 VP9.** The old "port to multicore device model" integration
  commit re-applied unchanged.
- **Old fixups that are no longer needed.** The duplicate Hantro context
  fix, the parallel-jobs export, and the HDMI init reset-API port all
  disappeared: the newer revisions and `v7.4` already contain them.

## Compile gate

Recorded in two stages, because the build host was shared and a full-tree
kernel build ran at roughly a third of its usual speed.

**Stage 1, focused gates — pass.** With the pinned configuration after arm64
`olddefconfig`:

- `public`: every directory the delta touches — the DRM bridge, display
  helper, Rockchip, and vc4 directories, `drm_connector.o`, `drm_bridge.o`,
  the Rockchip, Verisilicon, and Synopsys media platforms, `v4l2-core`, `mc`,
  the Rockchip PHYs, `dwc3`, the DWC PCIe controllers, Rockchip crypto,
  `accel/rocket`, `i2c-rk3x.o`, and `video/hdmi.o` — exits 0 with no warning.
- All 250 Rockchip device trees build with no warning. The ROCK 5B DTB is
  200,870 bytes.
- `wip`: the DRM bridge, display helper, and Rockchip directories, the
  connector and bridge core objects, `video/hdmi.o`, and the Rockchip PHYs
  exit 0 with no warning, and the FRL symbols are in the objects.

The pinned configuration does not compile everything the deltas carry: vc4,
sun4i, visl, and the DRM KUnit suites are off in it. Those were compiled
separately with `DRM_VC4`, `DRM_SUN4I_HDMI`, `VIDEO_VISL`, and
`DRM_KUNIT_TEST` enabled (the first three need `COMPILE_TEST` on arm64
without their platforms). All build clean, including `vc4_hdmi.o` and the
new HDMI 2.0 connector, bridge, and state-helper tests. The i915 color-format
tail is the one carried piece that no arm64 build can compile.

**Stage 2, full-tree `Image modules dtbs` — pass.** Both profiles exit 0
with no compiler warning, and each links a 39,844,352-byte `Image` and 3,480
modules. `wip` was built incrementally over the `public` object tree: the
263 objects its delta reaches were recompiled and everything was relinked,
so it is a full-tree result for the WIP source but not an independent cold
build. The measurements are in
[`verification.md`](../kernel-versions/maxline/verification.md#full-tree-gate).

The focused gate caught two defects that no merge tool reported:

1. The linux-next pick "PCI: dwc: rockchip: Use cached PCIe capability
   offset" applied cleanly and failed with an implicit declaration of
   `dw_pcie_get_pcie_cap()`. Reverted.
2. `v7.4` passes a `struct v4l2_subdev_client_info` pointer to the `set_fmt`,
   `get_selection`, and `set_selection` pad operations (`7eef49c16461`). The
   rkisp2 v3 posting predates that, and its `set_fmt` no longer matched the
   ops table. One integration commit takes the new argument.

Both source packages build from the checked-in deltas, and applying the two
exported patches to an archive of `v7.4` reproduces the public and WIP trees
exactly (`9b0e0662f6bd` and `94690b0295a6`).

## Configuration drift

The pinned config still dates from `7.2-rc6` and is brought forward by
`olddefconfig` at build time. Every RK3588 feature selection survives, and
the refreshed tree picks up `CONFIG_USB_DWC3_ROCKCHIP=y` and
`CONFIG_PCS_XPCS_ROCKCHIP=y`. What disappears is upstream removal, not a lost
request:

- `CONFIG_ANDROID_BINDER_IPC`/`BINDERFS` — the C binder driver is gone in
  `v7.4`; only `ANDROID_BINDER_IPC_RUST` remains, which this config cannot
  enable without a Rust toolchain. A maxline 7.4 kernel has **no binder**.
- `CONFIG_RTL8723BS`, `BFS_FS`, `EFS_FS`, `VXFS_FS`, `LLC2`,
  `OPENVSWITCH_{GENEVE,GRE,VXLAN}`, `TEST_BPF`, `CRYPTO_DEV_HISI_SEC`,
  `MOXA_INTELLIO` — symbols removed upstream.

## Upstream verdicts recorded, not acted on

- Collabora now lists RK3588 hardware crypto as `n/a` ("slower than ARMv8
  crypto extensions"). The series is effectively dead upstream; maxline still
  carries v3 because it is the only public implementation.
- `accel/rocket` DVFS is at v2 and still deferred for the reason recorded in
  September: it needs the unmerged RK3576 NPU enablement base.
  *Corrected 2026-12-30: the parts it needs are in `v7.4`, so it can be ported
  ([trial](2026-12-30-rk3588-npu-drivers-ports-and-rocket.md#trial-rocket-dvfs-on-the-maxline-tree)).*
- New in Collabora's status table and **not** carried: HDMI 8K v3, HDMI VRR
  v2, IEP2 v6, VDPU720 JPEG decoder v8, Hantro fault recovery v4, VOP2
  clocking/sync fixes v4, DW-DP HDR v1, GPIO-HPD eDP v9, CAN TX stall fix
  v10, USB port pairing v6, PHP IOMMU v1, SMMUv3 PM v11, PCIe IOMMU runtime
  PM v11, GPIO hibernation fix v2, generic USB-C DP-AltMode hotplug bridge
  v13; queued for 7.5: USB2 SError fix v5, MAC-address DT alias v6, SPI
  atomic v4, PCIe IOMMU clock v5, DFI clocks v3, HDMI-RX bridge prep v4,
  VICAP Y8/Y10 v2. Each is a candidate for the next refresh; none was
  evaluated for conflicts here. A
  [follow-up trial](2026-12-21-maxline-uncarried-series-trial.md) applied
  all of them: fifteen apply and build, six need a port. The fifteen were
  then pinned as `maxline-public-20261221`, so the heads, counts, and hashes
  in this finding describe the 2026-12-20 pin, which was superseded before
  any upload.

## Working in the shared shallow kernel repository

These cost hours and are not obvious from the error output:

- **Use `git cherry-pick -X no-renames` (and `git rebase -X no-renames`).**
  The repository is a shallow partial clone. Rename detection probes blobs
  that are not local, so a single pick takes ten minutes or more while Git
  reads gigabytes of pack data and prints "lazy fetching disabled; some
  objects may not be available". Without rename detection the same pick
  takes seconds.
- **`git am -3` cannot build a fake ancestor** when the mailbox's base blobs
  are not local. Either apply with `git apply --reject` and port the rejects
  by hand, or — better for a long series — reconstruct the series' base on a
  scratch branch in a sparse worktree, `git am` it there, and cherry-pick the
  result for a true three-way merge.
- **`git cherry-pick A B^..C` silently drops `A` when `A` is an ancestor of
  `B`.** Mixed single-commit and range arguments are one revision walk, and
  `^B^` excludes `A`. Pick it in a separate command.
- **`git cherry-pick --abort` and `git am --abort` discard the whole
  sequence**, including commits already applied. Use `--quit` to stop and
  keep them.
- **Importing a foreign branch without disturbing the shallow boundary.**
  Collabora's remote has no `v7.4` tag, so `--shallow-exclude=v7.4` fails with
  "expected 'packfile'". A scratch bare clone with `--shallow-since=<v7.4
  commit time + 1>` fetched exactly the 249 commits above `v7.4`; feeding its
  pack to `git index-pack --stdin` in the kernel repository made the objects
  available without creating a ref or rewriting `.git/shallow`.
- The Collabora GitLab REST API
  (`/api/v4/projects/<path>/repository/commits?ref_name=rockchip-v7.4`) lists
  the branch without a clone and is enough to find the commit range first.

## Boundary

This is a source refresh with a compile gate. No maxline package from this
pin has been installed or booted, and **nothing was uploaded**: the archive
still holds the 2026-09-13 `7.3.0~rc2` packages. The board device tree now
enables `dp0` and wires USB-C DP AltMode, but the FUSB302 Type-C controller is
still `status = "fail"` in the shared ROCK 5B file, so that path needs a
bootloader fixup before it can be tested. FRL, VP9, DP AltMode, PCIe system
suspend, and every other carried feature remain untested on hardware. The
uncarried series listed above were recorded from the status table, not
inspected.
