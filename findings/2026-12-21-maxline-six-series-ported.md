# The six left-out RK3588 series are ported onto the 7.4 maxline; both profiles build

> Scope: maximum-mainline kernel (`kernel-versions/maxline/`), `public` and
> `wip` profiles
> Source: `maxline-public-20261221@1c980dcbc1dd`, the patchwork series listed
> below, `next-20261218@1c7085b7b1c1`, and Collabora
> `rockchip-v7.4@35a86880f1cc`
> Date: 2026-12-21
> Trust: SOURCE-INSPECTED (ports) / COMPILE-VERIFIED (native arm64
> `Image modules dtbs` for both profiles, incremental; extended-configuration
> compile) / MEASURED (build artifacts, KUnit in a KVM guest). No boot or
> hardware result. Uploaded after this was measured; see "Pin and packages".

## Result

The [trial](2026-12-21-maxline-uncarried-series-trial.md#the-six-that-need-a-port)
left six public series out of the 7.4 maxline because each needed a port
rather than a re-apply. All six are now ported and pinned:

| Series | Posting | Commits | Ledger row |
| --- | --- | ---: | --- |
| HDMI 8K output | v3, patchwork 1212449 | 3 | `hdmi-8k` |
| HDMI VRR and QMS | v2, 1203311 | 27 | `hdmi-vrr` |
| DW-DP HDR metadata and BT.2020 | v1, 1142620 | 5 | `dw-dp-hdr` |
| SMMUv3 runtime and system PM | v11, 1175745 | 15 of 16 | `smmuv3-pm` |
| Hantro prerequisites from linux-next | `next-20261218` | 27 | `hantro-media-next` |
| Hantro fault and timeout recovery | v4, 1233228 | 18 | `hantro-fault-recovery` |
| Generic USB-C DP hotplug bridge | v8, 1189490 | 7 | `usbc-dp-hpd-bridge` |

That is 102 commits (98 files, 7,752 insertions, 1,881 deletions) on top of
the pin of earlier the same day:

- `public`: `maxline-public-20261221.1@f1c3103bfbe4`, `v7.4` + 391 commits,
  tree `1d85fa67e40a`.
- `wip`: `maxline-wip-20261221.1@e8b00aca8a90`, the same 24-commit FRL tail,
  tree `3542584ff9c7`.

Both profiles build with the pinned configuration with no error or warning.
The public profile passes all 787 DRM and SMMUv3 KUnit cases in a guest.
The ledger has 72 rows. All 21 series the trial looked at are now carried.

This pin is versioned `7.4.0+git20261221.1+…`, above the previous pin
(`7.4.0+git20261221+…`, 289 commits) that the archive published that
morning. Its source packages were uploaded once these checks had passed.

## How each was ported

Every hand resolution is recorded in the commit it belongs to, as a
`[maxline: …]` note at the end of the message (17 notes).

### HDMI 8K v3 (3 commits)

Taken from Collabora's `rockchip-v7.4` branch, which carries the same three
patches, so that `git cherry-pick` could do a real three-way merge. Two
apply. The third, the video-port splice, conflicts in
`rockchip_drm_vop2.c` with HDMI YUV v6, overscan, and the VOP2 window fixes
v4:

- `vop2_afbc_transform_offset()` now takes both the source rectangle (from
  this series) and the block width (from the fixes).
- The RK3588 VP0 limit is raised to 7680×4320 without the
  `max_pixel_clock_rate` field the posted patch also sets. This tree has no
  such field.

Compared line by line with the posted patch afterwards; those are the only
differences.

### HDMI VRR and QMS v2 (27 commits)

Applied to bare `v7.4` on a scratch branch, where it applies as posted, and
cherry-picked from there. Conflicts:

- `dw-hdmi-qp.c`: context only, against the audio infoframe rework. Both
  functions kept.
- The Rockchip glue: context only, against the overscan margins.
- The four KUnit patches, against the carried HDMI connector cleanup v4,
  which added its own suites and a test EDID at the same places. The VRR
  suites go after them.

The KUnit patches then needed a real change that no merge showed; see
"Defects the compile gates caught".

This series adds KMS connector properties (`vrr_display_mode`, target frame
rate, `vrr_display_min`/`max`). It is v2 of a new user-space interface.

### DW-DP HDR v1 (5 commits)

The trial had already ported it and found that it does not compile: patch 2
keeps the "max bpc" property maximum in `drm_connector.max_bpc`, and the
carried cleanup deletes that field.

The port drops the field. `drm_connector_attach_max_bpc_property()` creates
the range property per connector with the attach limit as its maximum, so
the reset path reads the limit back from the property
(`connector->max_bpc_property->values[1]`) when it restores
`max_requested_bpc` and `max_bpc`. The `drm_connector.c` hunks that set the
field are dropped. The other four patches are unchanged.

### SMMUv3 runtime and system PM v11 (15 commits)

Patch 2 of 16 is in `v7.4`. Twelve apply. The three that add the PM ops
were ported around `v7.4`'s `arm_smmu_disable_action()`:

- v11 makes that devm action tear runtime PM down. Shutdown must not do
  that, so `arm_smmu_device_shutdown()` no longer calls the action. It
  returns early if the SMMU is runtime-suspended, otherwise takes a runtime
  PM reference and disables the implementation and then the SMMU itself, in
  the order the action used.

On RK3588 only half of this is live. The driver enables runtime PM only for
an SMMU with a power domain (`if (dev->pm_domain)`), and neither RK3588 SMMU
node has one. The system sleep ops are unconditional, so suspend and resume
now save and restore both SMMUs, including the one in front of NVMe.

### Hantro fault and timeout recovery v4 (27 + 18 commits)

The series is based on the media tree. `next-20261218` has 26 `verisilicon`
commits that `v7.4` lacks, and they were cherry-picked first with `-x`. They
did not compile: two of them use `V4L2_AV1_REF_FRAME_INVALID` and
`V4L2_AV1_PRIMARY_REF_NONE`, which come from a V4L2 control commit
(`7ced84a1887b`) outside the driver directory. That commit was added ahead
of its first user, making 27.

Resolutions, all against the carried fdinfo v7 and tracepoint v6 series:

- The VP9 prepare-failure path keeps the `hw_done` trace event.
- "Remove useless internal fields" keeps `enc_clk_idx`, which a carried
  patch added beside the removed fields.
- "Reset the RK3588 AV1 decoder after an error" is a port, not a merge. The
  watchdog keeps its hardware-time accounting and `hw_done` event, and the
  AV1 interrupt handler still reports the cycle count for a good frame and
  resets the core otherwise.

The series adds reset lines to the RK3588 device tree for the four VEPU121
cores and the AV1 decoder and its IOMMU. These nodes are enabled on every
RK3588 board.

### Generic USB-C DP hotplug bridge v8 (7 commits)

Collabora's status table links v13 of the previous incarnation of this
work, from 2025-12-08 (patchwork 1031212). The current posting is v8 of
2026-10-20 (1189490), and that is what is carried. Six apply. One `cdn-dp` hunk was
applied by hand against `devm_kzalloc_obj()`.

`DRM_AUX_HPD_TYPEC_BRIDGE` is a hidden option that defaults to `TYPEC`, so
`olddefconfig` turns it on (built in) without a change to the pinned
configuration.

## Compile gates

The first six groups were each compiled in the directories they touch before
the next was stacked. Every one of those focused runs ended with exit status
0 and no warning, after the fix described below for the Hantro
prerequisites. The hotplug bridge was first compiled by the full build.

Then both profiles, `make -k -j8 Image modules dtbs` with the pinned
configuration after `olddefconfig`:

| Measure | `public` @ `f1c3103bfbe4` | `wip` @ `e8b00aca8a90` |
| --- | ---: | ---: |
| Exit status | 0 | 0 |
| Compiler errors / warnings | 0 / 0 | 0 / 0 |
| Objects compiled in this run | 1,040 | 266 |
| `arch/arm64/boot/Image` bytes | 39,848,448 | 39,848,448 |
| `vmlinux` bytes (unstripped) | 472,432,376 | 472,539,504 |
| Modules (`modules.order`) | 3,482 | 3,482 |
| Rockchip DTBs | 250 | 250 |
| `rk3588-rock-5b.dtb` bytes | 203,085 | 203,085 |

Both builds are incremental over the object tree of the previous pin, and
`wip` is built over `public`'s objects. Neither is a cold build. The ROCK 5B
DTB grows by 272 bytes over the previous pin, from the Hantro reset lines.

The pinned configuration does not build nine of the files the ports touch.
They were compiled in a second object tree with `KUNIT`, `DRM_KUNIT_TEST`,
`ARM_SMMU_V3_KUNIT_TEST`, `IOMMUFD`, `ARM_SMMU_V3_IOMMUFD`,
`TEGRA241_CMDQV`, `COMPILE_TEST`, the i.MX8M, sunxi and STM32MP25 Hantro
variants, and `DRM_XE=m` added. After the fix below that run ends with exit
status 0 and no warning, and covers the DRM KUnit tests, the SMMU KUnit
test, the SMMU iommufd and Tegra files, the three non-Rockchip Hantro
variants, and `intel_dp.c` through the `xe` driver.

## KUnit in a guest

The DRM and SMMUv3 KUnit suites were built into a minimal arm64 kernel with
`kunit.py` and run in a KVM guest on the board, before and after the ports:

| Head | Cases | Passed | Failed |
| --- | ---: | ---: | ---: |
| `public` before (`1c980dcbc1dd`) | 760 | 760 | 0 |
| `public` after (`f1c3103bfbe4`) | 787 | 787 | 0 |
| `wip` before (`34c9dba83d4d`) | 760 | 758 | 2 |
| `wip` after (`e8b00aca8a90`) | 787 | 785 | 2 |

The 27 new cases are the VRR suite (25) and two SMMUv3 runtime-PM cases.

The two `wip` failures are the same before and after, so the ports did not
cause them. `drm_test_connector_hdmi_init_max_tmds_rate_inferred` creates
HDMI 2.1 and 2.2 connectors without FRL callbacks. That test comes from the
HDMI connector cleanup in `public`; the FRL tail makes connector init reject
exactly that ("FRL callbacks missing for HDMI 2.1+"). It is a mismatch
between two unmerged series, present since the 7.4 refresh, and is not fixed
here.

Two things about the harness:

- The guest console replays a line when a higher-priority context takes the
  console over, leaving a cut-off copy before a
  `** replaying previous printk message **` marker. `kunit.py` counts those
  fragments as protocol errors and can lose whole suites. The raw console
  was cleaned of those fragments and parsed again; the counts above are from
  the cleaned logs, each of which ends with the guest's normal restart.
- This is a guest. It runs helper and state-machine code against mock
  devices. It says nothing about the hardware.

## Defects the compile gates caught

None of these produced a merge conflict.

1. **VRR KUnit tests called a helper with its old signature.** The posted
   tests pass the supported formats and max bpc to
   `drm_kunit_helper_connector_hdmi_init_with_edid_funcs()`. The carried
   cleanup moved both into `struct drm_connector_hdmi_funcs` and shortened
   the macro. The patches applied cleanly and the pinned configuration does
   not build the file, so both full builds passed with 36 errors waiting.
   Only the extended-configuration compile found them. The two arguments
   were dropped at all 18 call sites, in the four commits that add them; the
   dummy funcs already declare RGB444 and 8 bpc.
2. **The Hantro prerequisites did not compile** without the V4L2 AV1 control
   commit described above.
3. **A hunk join in the KUnit test file** left one initializer without its
   closing brace. It was repaired during the port, in the commit that
   introduced it.

## What to watch on the board

Nothing here has run on hardware. Read from the source:

- **Hantro reset paths.** The AV1 decoder and the JPEG encoder cores are
  real ROCK 5B paths. The new code resets a core, and reinitializes its
  IOMMU, on a timeout or decode error. The error paths are the ones that
  changed and are the ones to provoke.
- **SMMU suspend and resume**, on the PCIe SMMU in front of NVMe and
  Ethernet. This is new behaviour on the storage path.
- **Two hotplug bridges for one USB-C connector.** In `v7.4` the FUSB302
  driver already registers its own DP hotplug bridge. The generic bridge
  skips a connector that has one, but it looks for a bridge that is already
  *added*, and FUSB302 adds its bridge after it registers the port, which is
  when the generic bridge is notified. Both are built in. If the FUSB302
  probes, both may register for the same connector node. Whether that
  matters is untested; the FUSB302 node is still `status = "fail"` in the
  ROCK 5B tree.
- **VRR properties** appear on both HDMI connectors. A compositor that
  knows the eventual upstream names could find these v2 names instead.
- **8K** needs the splice here and, above HDMI 2.0 rates, the FRL code in
  `wip`. No such mode has been tried.

One hunk looks wrong as posted. In `cdn_dp_probe()` the series replaces
`if (IS_ERR(extcon) || IS_ERR(phy)) continue;` with
`if (IS_ERR(phy) || PTR_ERR(extcon) != -ENODEV) continue;`. For a valid
extcon pointer the second test is true, so a port that has an extcon is now
skipped. It is carried as posted. `cdn-dp` is the RK3399 controller and
RK3588 does not use it.

## Pin and packages

- Applying `patches/maxline-public.patch` to `git archive` of
  `87b69755cfd3` gives tree `1d85fa67e40a396d1a5de50f40816b580c309c57`; adding
  `patches/maxline-wip.patch` gives `3542584ff9c7dbf0ecc06373fcfd0c624bf04cb8`. Those are the tree
  ids of the two heads.
- `MAXLINE_SOURCE_PACKAGE=1 kernel-versions/maxline/build-kernel.sh` built
  both source packages; their hashes are in
  [`verification.md`](../kernel-versions/maxline/verification.md).
- Both were signed and uploaded to
  `ppa:yi-ding/ubuntu-rock-5b-experimental` at 02:12 UTC on 2026-12-22
  (18:12 PST on 2026-12-21) and accepted as source publications `19245534`
  (`public`) and `19245535` (`wip`).
- Both kernel branches are pushed to the `linux-rock5b` fork.

## Boundary

Ports, compile results, and a guest KUnit run. Nothing was installed or
booted. The local builds are incremental; Launchpad's builds of the uploaded
packages are the first cold ones, and both succeeded without a compiler
warning ([W05](../status.md#watch-w05)). The `accel/rocket` DVFS series is still deliberately left
out.
