# Source trees — reconstructing every cited tree

Reference appendix. Every `file:line` citation in maintained documentation
resolves against a recorded tree state. This map owns immutable documentation
and comparison pins plus the commands needed to reconstruct them. Moving
branches, intended package inputs, publication state, installed-runtime results,
and feature inventories belong to the linked project, package, status, or
finding owners.

Dev-box paths (`/home/yi/Code/…`) appear only as provenance. Public sources and
tracked patches reconstruct every tree unless a row explicitly says otherwise.
The root [workspace guide](../README.md#local-workspace-layout) owns current
checkout and build-directory layout.

| # | Tree | Anchors for | Immutable pin or owner |
|---|------|-------------|------------------------|
| 1 | Forward-port kernel tree | [kernel driver guide](../kernel-drivers/docs/how-the-drivers-work.md), [uAPI guide](../kernel-drivers/docs/dev-uapis.md), [forward-port guide](../kernel-versions/docs/vendor-forward-port.md), [vendor delta](../kernel-drivers/docs/vendor-delta.md), [device-tree guide](../kernel-drivers/docs/device-tree.md) | `v6.18` + tracked driver patch 01; add DT patch 02 for DT anchors |
| 2 | Audited tree | [BSP audit](../kernel-drivers/docs/bsp-audit.md), cleanup-draft line numbers | parent of `56e403ede081` = `5614909e5803` |
| 3 | Vendor-delta comparison | [vendor delta](../kernel-drivers/docs/vendor-delta.md), [BSP 6.1/6.6 comparison](../kernel-drivers/docs/bsp-6.1-6.6-comparison.md) | tree 1 / `710e6ad12af6` vs BSP `b4ef083dc0c3`; BSP 6.6 `1ba51b059f25` |
| 4 | Userspace media trees | userspace, FFmpeg, VA-API, and Firefox source citations | table in §4 |
| 5 | GNOME Remote Desktop | capture-path anchors and historical patch replay | upstream `c14e09ef67e9` plus the pins in §5 |
| 6 | Register recipes and IEP2/VDPP identity | kernel/userspace driver docs and [IEP2 audit](../kernel-drivers/iep2/docs/rk3588-iep2-vdpp.md) | MPP HAL/vproc sources and RK3588 TRM Part 2 Rev 1.0 |
| 7 | Canonical uAPI headers | kernel uAPI docs | inside patch 01 |
| 8 | Clean-room rewrite drivers | [rewrite-driver track](../kernel-drivers/docs/rewrite-drivers.md) | dated source and package-composite snapshots in §8 |
| 9 | Upstream-style V4L2 RGA3 comparison | rewrite-driver comparison | `rk3588-rewrite-mainline@180ee72a9a80` |
| 10 | Expanded Rockchip conformance bundle | [rewrite-conformance](../kernel-drivers/tests/conformance.md) | tracked manifest and five immutable third-party pins |
| 11 | RK3588 AV1 / VSI-IOMMU comparison | [AV1 kernel note](../kernel-drivers/av1/docs/av1-rk3588.md) | `a81feb1e2971`, `839de47fcda2`, and `b4ef083dc0c3` |
| 12 | Mesa MR !43161 benchmark | [validation scorecard](../video-libraries/mesa/docs/validation.md#depth-bias-workaround-validation) | Mesa `647256dc2ae` + tracked override; equivalent local `6000414f9ea` |
| 13 | 2026-07-30 codec audit | [driver quality comparison](../kernel-drivers/docs/driver-architecture-comparison.md#12-current-mainline-and-maxline-rockchip-codec-audit-2026-07-30) | audit and prepared-fix pins in §13 |
| 14 | Maxline refresh trees | [7.4 refresh finding](../findings/2026-12-21-maxline-rebased-to-linux-7-4.md), [2026-09-13 update finding](../findings/2026-09-13-kernel-lines-updated-to-latest-upstreams.md), [2026-08-02 refresh finding](../findings/2026-08-02-rk3588-maxline-proposal-refresh.md) | current 7.4 pins plus the dated 2026-09-13 archive pins and 2026-08-02 linux-next pins in §14 |

---

## 1. The forward-port tree (the primary anchor tree)

Kernel-driver citations to `mpp_*.c`, `rga_*.c`, and `compat/` headers resolve
against pristine mainline `v6.18` plus the tracked patches:

```bash
git clone --branch v6.18 --depth 1 \
    https://git.kernel.org/pub/scm/linux/kernel/git/stable/linux.git linux-6.18
cd linux-6.18
git am /path/to/rock-5b-ysp/kernel-drivers/patches/rk3588-rkvenc2-01-vcodec-rga-drivers.patch
git am /path/to/rock-5b-ysp/kernel-drivers/patches/rk3588-rkvenc2-02-vcodec-rga-dt.patch
```

Driver anchors need only patch 01. Device-tree anchors need patch 02. Patch 02
applies to pristine `v6.18`, but the resulting DT compiles only with Armbian's
`media-0001` labels because vanilla 6.18 does not define `vdec0`/`vdec1`. See
the [patch catalog](../kernel-drivers/patches/README.md) and
[Armbian packaging guide](../packaging/docs/armbian-packaging.md).

The two patch origins are:

| Patch | Origin commit |
|-------|---------------|
| Driver import | `924f4232546d` |
| RK3588 device tree | `5614909e5803` |

Repository commit `23cbe21` later changed nine
`#ifdef CONFIG_PM_DEVFREQ` guards in patch 01 to the two-symbol OOT-safe guard.
Each replacement is one line, so all recorded line numbers remain stable. This
is the only deliberate source difference from `924f4232546d`.

The historical `rkvenc-fwport-6.18` line remains public at
`655d178191807`. The maintained `rk3588-video-6.18` line rebases 31 of its 32
commits with identical patch-ids; the omitted `e059aad8d68b` is an unrelated
libbpf tooling fix. The [patch catalog](../kernel-drivers/patches/README.md),
[W16](../status.md#watch-w16), [package record](../packaging/ppa/kernel-forward-port/README.md),
and status tracks 1–2 own moving source, export, publication, and validation.

For DKMS, pass
`KSRC=<reconstructed-tree>/drivers/video/rockchip` to
[`build-deb.sh`](../packaging/dkms/build-deb.sh); the script owns its current
default input.

## 2. The audited tree (bsp-audit.md line-number pin)

[BSP audit](../kernel-drivers/docs/bsp-audit.md) line numbers use the tree before
cleanup commit `56e403ede081`. Its parent is `5614909e5803`, the §1 tree
(modulo the nine same-line guard edits). The cleanup commit is the source of
the tracked `cleanup-split/` and `cleanup-draft/` archives. Reconstruct §1 to
re-derive the anchors; after applying cleanup patches, use function name and
nearby code because later line numbers drift.

## 3. The vendor-delta.md `$OURS` / `$BSP` measurement pair

| Variable | Tree | Pin |
|----------|------|-----|
| `$OURS` | §1 driver tree used for the recorded shipping comparison | `linux-6.18-rkvenc-av1-fwport@710e6ad12af6` |
| `$BSP` | `rockchip-linux/kernel` `develop-6.1`, `drivers/video/rockchip/` | `b4ef083dc0c3` |
| `$BSP66` | `rockchip-linux/kernel` `develop-6.6` | `1ba51b059f25` |

The vendor branches move. Use these hashes to reproduce the recorded count;
[vendor delta](../kernel-drivers/docs/vendor-delta.md) owns the measurements
and interpretation.

## 4. Userspace pins — libmpp, librga, FFmpeg, rockchip-vaapi, Firefox

| Component | Repository or artifact | Immutable pin | Citation owner |
|-----------|------------------------|---------------|----------------|
| libmpp v1.3.9 study | `rockchip-linux/mpp` | tag `v1.3.9`; commit was not recorded | [userspace library guide](../vendor-libraries/docs/how-the-userspace-libs-work.md) Part A |
| libmpp KMPP study | `mpp-rockchip` | `1375813cbbae5ad6861b166475dd8fb672183220` | [MPP architecture](../vendor-libraries/mpp/docs/mpp-library-architecture.md) and KMPP/Rust notes |
| libmpp AV1 design | `github.com/yisding/mpp` `ysp/main` | `3381fd2c9a0099135a94852c9434b47075458de1` | [direct AV1 design](../video-libraries/vaapi/docs/av1-direct-mpp-service-backend.md) |
| libmpp IEP2/VDPP audit | same | `ad325345` | [IEP2 audit](../kernel-drivers/iep2/docs/rk3588-iep2-vdpp.md) |
| libmpp VP9 repair / package snapshot | same | `a8b19653af1a0b23754afafd7de72919fa8d0c0c` | [VP9 ownership](../vendor-libraries/mpp/docs/mpp-library-architecture.md#vp9-presentation-event-ownership) and [artifact record](../packaging/ppa/docs/publishing.md#mpp-source-artifact-reconstruction) |
| librga 10-bit evidence | `github.com/yisding/librga` | `26a50ef`; lineage `2cffdf6f332c` → `cc39281`/mirror `32c3bf1` → `c80eea7`, `b8def3e`, `4c26ddf` | [P010/P210 note](../vendor-libraries/rga/docs/librga-p010-p210-rkrga.md) |
| librga historical study | `tsukumijima/librga-rockchip` | `2cffdf6f332c` (`v2.2.0`) | userspace library guide Part B |
| librga prebuilt study | `airockchip/librga` | `2b32edc` | [FFmpeg guide](../video-libraries/ffmpeg/README.md) |
| ffmpeg-rockchip documented build | `nyanmisaka/ffmpeg-rockchip` | `40c412daccf0` | FFmpeg guide and [implementation comparison](../video-libraries/ffmpeg/docs/implementation-comparison.md) |
| Jellyfin FFmpeg comparison | `jellyfin/jellyfin-ffmpeg` | `455bfe539220` | [8.1.2 comparison](../video-libraries/ffmpeg/docs/rockchip-812-jellyfin-comparison.md) |
| FFmpeg release comparisons | `FFmpeg/FFmpeg` | `n8.1.2@38b88335f99e`; `n8.0.3@151b17dd2400` | FFmpeg comparison docs |
| FFmpeg publication-base study | `FFmpeg/FFmpeg` | `master@ceabc9b306f5`; `release/8.0@435ae0581deb`; `release/8.1@94138f6973dd` | [rebase notes](../video-libraries/ffmpeg/docs/rebase-notes.md) §7 |
| rockchip-vaapi stable-export evidence | `github.com/yisding/rockchip-vaapi` | `70f26d950bcb` vs upstream `woodyst/rockchip-vaapi@e8c64dd` | [VA-API project](../video-libraries/vaapi/README.md) and [finding](../findings/2026-08-04-google-chrome-rockchip-vaapi-green-stable-export.md) |
| rockchip-vaapi AV1 design | same | `docs/AV1_SUPPORT_PLAN.md` change `4d98eca2c76a007bc46523a26d39f3043d80ec52` | direct AV1 design |
| Firefox RDD package audit | Mozilla Team PPA Resolute source | `153.0+build1-0ubuntu0.26.04.1~mt1`; `.dsc` SHA-256 `5fb63a47f969bc97479bf19abecc4d8d790ad2bcb1d3e7b2adde26248d50c8ed` | [VA-API consumer scorecard](../video-libraries/vaapi/docs/validation.md#consumer-and-sandbox-conclusions) |

The libmpp v1.3.9 study hash is unknown; do not substitute the different
`1375813cbbae` tree. Librga Part B anchors were rechecked at `2cffdf6f332c`.
Moving FFmpeg heads belong to [W07](../status.md#watch-w07) and the rebase notes;
package intent belongs to the build script.

## 5. GNOME Remote Desktop base

Capture-path file/line anchors and root-level patches `0001`–`0016` use
upstream `c14e09ef67e916ae83a4eddee6a56591078e78e0` (`50.1` + 16).
Pristine tag `50.1@5ef1a2aa6bef` is lineage only: it cannot replay the complete
series because patch `0003` needs upstream `cf250ed` and patch `0009` reverts
`5230bf3`.

The historical reconnect base is
`rdp-handover-reconnect-v2@eb91daf476dc1c4ba23ccfdd8c077b8b83e84773`.
The moving release/recovery heads belong to [W10](../status.md#watch-w10);
[`build-source-packages.sh`](../packaging/ppa/build-source-packages.sh) owns
package intent; the [artifact record](../packaging/ppa/docs/publishing.md#grd-source-artifact-reconstruction)
owns exact Published-source reconstruction.

| Historical experiment | Pin | Reconstruction |
|-----------------------|-----|----------------|
| Frame-starvation diagnostics | `1c870bc82d1920edfac1e1544b61bd7c7b9a1873` | public `debug/exp1-frame-starvation` |
| Recovery source export | `2571326322c754de7608ef4afb1dff8e4d031cbd` | replay `0001`–`0015` on `c14e09e`; use the artifact record for byte-exact package recovery |
| Cached-copy readback | `b3f0e20` | [pipeline archive](../apps/gnome-remote-desktop/patches/archive/pipeline-investigation/) |
| Bounded acknowledgement resume | `7e958e6` | archived patch `0018` |
| Corrected starvation baseline | `3e4480e066d30ba44015ae1b8cb3bbb92fe6414e` | public history plus archived patch `0019` |

Unpinned `exp8`–`exp10` states are represented by the
[archive](../apps/gnome-remote-desktop/patches/archive/README.md), not by
invented hashes.

The dirty package snapshot is `a59c904c99088235eb4de31ca340747d334494f3`
plus
[`dirty20260706-worktree.patch`](../packaging/ppa/gnome-remote-desktop/source-deltas/dirty20260706-worktree.patch).
`git apply --check` passed against a clean archive of that commit.

## 6. Where the register recipes live

The kernel drivers consume register arrays; userspace constructs codec values.
The cited recipes live in `rockchip-linux/mpp` under `mpp/hal/rkenc/` and
`mpp/hal/rkdec/`, with register-layout headers beside each HAL.

The IEP2 audit used RK3588 TRM Part 2, Revision 1.0, 2022-03-09. Extracted-text
SHA-256 identities are:

| Artifact | SHA-256 |
|----------|---------|
| TRM Part 1 | `fe16cd1e43596bf33cd94c7e50828b11102467b59fa7ccda109c789a7b0bb9af` |
| TRM Part 2 | `f92ba6cedaa774411f299606c2470f45d758eb185487c405463aed91ddac4261` |

The earlier address-map investigation did not record its revision; these hashes
pin the available artifacts without retroactively claiming they were the
copies used then.

## 7. Canonical uAPI headers (dev-uapis.md's definitions)

Patch 01 contains both documented headers:

| Header | Reconstructed path | Size in patch |
|--------|--------------------|---------------|
| MPP | `include/uapi/linux/rk-mpp.h` | +82 lines |
| RGA | `drivers/video/rockchip/rga3/include/rga.h` | +1007 lines |

`MPP_CMD_SET_ERR_REF_HACK`, `MPP_FLAGS_REG_OFFSET_ALONE`, and
`MPP_FLAGS_POLL_NON_BLOCK` are absent from patch 01. They occur in later
forward-port and rewrite trees; the [BSP comparison](../kernel-drivers/docs/bsp-6.1-6.6-comparison.md),
[uAPI guide](../kernel-drivers/docs/dev-uapis.md), and
[rewrite project](../kernel-drivers/docs/rewrite-drivers.md) own their lineage
and behavior.

## 8. Rewrite-driver tree

This section records dated trees needed to reproduce source comparisons. The
[rewrite project](../kernel-drivers/docs/rewrite-drivers.md) owns feature
history, parity claims, build/runtime evidence, and moving heads; status track 4
owns the public verdict.

| Snapshot | Pin and base | Historical relationships |
|----------|--------------|--------------------------|
| Refactored rewrite drivers on 6.18.71, **a branch of its own, in no package**, 2027-01-01 | `rewrite-arch-6.18@79bd6334ec109ca754cd7f0fb3f8558b1711c0c4`, worktree `kernel/linux-rewrite-arch-6.18`, on `rk3588-rewrite-6.18~1@fbc452303fa5` | 250 commits, all in the two driver directories: 126 MPP, 122 RGA, one that gives RGA3's addresses to the DMA API, one Kconfig rule. They have their own form of the encoder fix, which is why the base is the commit before it ([finding](../findings/2026-12-29-rewrite-drivers-split-and-refactored.md)). An earlier state, `3a94f0ec108f`, [passed conformance on the board](../findings/2026-12-31-refactored-rewrite-drivers-first-board-run.md) under KASAN. The eight commits after it correct a debug counter, make two tests independent of where memory lies, [copy a DMA-BUF that RGA2 cannot map](../findings/2026-08-08-rewrite-rga2-dmabuf-staging-design.md#what-was-built-2027-01-01), and [start the clock of a job behind the hardware](../findings/2027-01-01-rewrite-clock-started-before-the-hardware.md); they have run only in a virtual machine. Pushed 2027-01-01. One commit message was shortened for that, which changed the ids behind it but no file. What the findings call `3a94f0ec108f`, `395239395b91` and `5abd2673c33f` is `655d10eb4f32`, `8f649700e0a6` and `0d44ba96b97d` on the fork |
| 6.18 rewrite on 6.18.71 with the encoder fix, 2026-12-30 | `rk3588-rewrite-6.18@41f06bffdc94b6f130f2f1d2d746f60047526fe6` on `v6.18.71@68322516d397` | The 532 commits through `f83a72ab6867` rebased with identical diffs, plus one that refuses the encoder's link-table mode ([finding](../findings/2026-12-30-kernel-lines-on-6-18-71-and-7-4.md)). Pushed 2026-12-30. 533-commit local range |
| Mainline rewrite on 7.4 with the encoder fix, 2026-12-30 | `rk3588-rewrite-mainline@e396a4eaa55fc5cef06bd70f0ab80ccaade6acc7` on `v7.4@87b69755cfd3` | The 456 commits through `72739c352be9`, rebased with `vsi-iommu.c` merged by hand, plus the same fix. Pushed 2026-12-30. 457-commit local range |
| 6.18 rewrite misaligned-base refusal, RGB565 fix and RGA2 routing, 2026-12-20 | `rk3588-rewrite-6.18@ab169b790c70305eecf5dc3a2bf00d25be0299ea` on `v6.18.68@a3c82e3f4eda` | `697cb614a8ef` plus the RGA2 sink guard `21a9346b0b55`, the base-alignment refusal `28bcc9ebf469`, the RGB565 dither-flag fix `3e378a24c358` and RGA2 routing for RGA3-unfetchable USERPTR jobs. 481-commit local range |
| 6.18 rewrite review fixes R1, R2, M5, M9, 2026-12-20 | `rk3588-rewrite-6.18@1197604321b6359961cda475a554d39b89ee526d` on `v6.18.68@a3c82e3f4eda` | `ab169b790c70` plus one commit fixing four defects from the 2026-12-20 review. 482-commit local range |
| Mainline rewrite review fixes R1, R2, M5, M9, 2026-12-20 | `rk3588-rewrite-mainline@dd79c1db9003f3810cde675906cc11af1df899b9` on `v7.4-rc3@aebb72744764` | `16a0f2e384a8` plus the same commit. 406-commit local range |
| 6.18 rewrite reduction, 2026-12-23 | `rk3588-rewrite-6.18@f83a72ab68673de29b7bb156bf63bb6af511553d` on `v6.18.68@a3c82e3f4eda` | `6346124be84b` plus 35 commits, all in the two driver directories ([finding](../findings/2026-12-23-rewrite-drivers-reduced-vm-checked.md)). Pushed 2026-12-24. 532-commit local range |
| Mainline rewrite reduction, 2026-12-23 | `rk3588-rewrite-mainline@72739c352be9cd128ae4784a13b9f2492d53c75e` on `v7.4-rc3@aebb72744764` | `955e3e80e219` plus the same 35 commits. Pushed 2026-12-24. 456-commit local range |
| 6.18 rewrite third review, 2026-12-23 | `rk3588-rewrite-6.18@6346124be84ba22996fdb6b789d7d0ba7156b40d` on `v6.18.68@a3c82e3f4eda` | `5258a8dc1666` plus nine commits, one of them to `rockchip-iommu.c` ([finding](../findings/2026-12-23-rewrite-third-review-iotlb-and-overlay-placement.md)). Pushed 2026-12-23. 497-commit local range |
| Mainline rewrite third review, 2026-12-23 | `rk3588-rewrite-mainline@955e3e80e2197fef170ed6938f12dee0092d6e79` on `v7.4-rc3@aebb72744764` | `c4ab6912a89a` plus the same nine commits. Pushed 2026-12-23. 421-commit local range |
| 6.18 rewrite second review, 2026-12-22 | `rk3588-rewrite-6.18@5258a8dc16661d760faba772230bf1e62e748d05` on `v6.18.68@a3c82e3f4eda` | `1197604321b6` plus six commits ([finding](../findings/2026-12-22-rewrite-bug-hunt-fixes-and-ownership-subtraction.md)). Pushed 2026-12-22. 488-commit local range |
| Mainline rewrite second review, 2026-12-22 | `rk3588-rewrite-mainline@c4ab6912a89a27bc74649a717e58273229800994` on `v7.4-rc3@aebb72744764` | `dd79c1db9003` plus the same six commits. Pushed 2026-12-22. 412-commit local range |
| Mainline rewrite misaligned-base refusal, RGB565 fix and RGA2 routing, 2026-12-20 | `rk3588-rewrite-mainline@16a0f2e384a8e2316c9422474391b8f64a605b0d` on `v7.4-rc3@aebb72744764` | `708f2c98a384` plus the same four commits (`f46cc1484719`, `721e28ecdfc6`, `87922e4fd61d`, `16a0f2e384a8`); byte-identical RGA driver directory. 405-commit local range |
| 6.18 rewrite request-gate review fixes, 2026-12-17 | `rk3588-rewrite-6.18@697cb614a8efb5773680cfe017a96258b94817bb` on `v6.18.68@a3c82e3f4eda` | `3ea94dbd2e72` plus three RGA request-gate fixes. 477-commit local range |
| Mainline rewrite request-gate review fixes, 2026-12-17 | `rk3588-rewrite-mainline@708f2c98a384634dd2a495f0240e4e24fd692ea0` on `v7.4-rc3@aebb72744764` | `a7a0bc318c43` plus the same three commits; byte-identical RGA driver file. 401-commit local range |
| 6.18 rewrite direct-fd rotate preflight fix, 2026-12-16 | `rk3588-rewrite-6.18@3ea94dbd2e7294bd20a0dbe5124610c8a3a10b6b` on `v6.18.68@a3c82e3f4eda` | Clip-fix tip `78374112cfe3` plus one commit that un-swaps librga's 90/270-degree destination in the direct-fd preflight. 474-commit local range |
| Mainline rewrite direct-fd rotate preflight fix, 2026-12-16 | `rk3588-rewrite-mainline@a7a0bc318c437c7f145f22e41b3d06be40d97a8c` on `v7.4-rc3@aebb72744764` | Clip-fix tip `c51f2e7c0a91` plus the same commit; byte-identical RGA driver file. 398-commit local range |
| 6.18 rewrite librga clip fix on 6.18.68, 2026-12-15 | `rk3588-rewrite-6.18@78374112cfe35e7e8e99765a9c31a5addd84a00c` on `v6.18.68@a3c82e3f4eda` | Rebased from `c7aab336874b` plus clip fix `b54e909bd14d` (all 473 commits with identical diffs; backup `backup/rk3588-rewrite-6.18-pre-6.18.68`); the tip accepts the clip windows librga sends. 473-commit local range |
| Mainline rewrite librga clip fix, 2026-12-15 | `rk3588-rewrite-mainline@c51f2e7c0a91fb35ffe6abfa23b225eca12c31dc` on `v7.4-rc3@aebb72744764` | Shared-constructor tip `8dd8071bbab6` plus the same clip fix; byte-identical RGA driver file. 397-commit local range |
| 6.18 rewrite shared MPP hardware constructor, 2026-11-24 | `rk3588-rewrite-6.18@c7aab336874b70bf311746755a771f80d0cf8da4` on `v6.18.64@fd7cfd39c8859` | Fixture-repair tip `94b3d97d6a12`; adds two commits: `41f6e0eb526f` moves probe's device-independent hardware-object initialisation into `rk_mpp_hw_state_init()` (behaviour-neutral), and the tip builds the MPP KUnit hardware fixtures through it. 472-commit local range |
| Mainline rewrite shared MPP hardware constructor, 2026-11-24 | `rk3588-rewrite-mainline@8dd8071bbab6b126d26f50e2b7161ab6f0eaf1cf` on `v7.4-rc3@aebb72744764` | Fixture-repair tip `1bcfb8514376`; the same two commits (`8aeaa7a3f9cf` and the tip) and a byte-identical MPP driver file. 396-commit local range |
| 6.18 rewrite KUnit fixture repair, 2026-11-23 | `rk3588-rewrite-6.18@94b3d97d6a12da018d6b97c554ce90e34549ab51` on `v6.18.64@fd7cfd39c8859` | Review-fix tip `a6fa1f545507`; adds four commits confined to the KUnit regions plus one KUnit-only guarded field and helper in the RGA plan path (fixture repairs, KUnit-owned direct-emitter allocations, five cases removed). 470-commit local range |
| Mainline rewrite KUnit fixture repair, 2026-11-23 | `rk3588-rewrite-mainline@1bcfb8514376e8a37b3916709d927e56aed84781` on `v7.4-rc3@aebb72744764` | Review-fix tip `b153bd919515`; the same four commits and a byte-identical rewrite C/Kconfig/ABI/UAPI checkpoint. 394-commit local range |
| 6.18 rewrite driver-review fixes, 2026-11-22 | `rk3588-rewrite-6.18@a6fa1f5455071773c98eaf136233f2865bf26636` on `v6.18.64@fd7cfd39c8859` | Rebased tip `9f59bfd5f3b7`; adds twenty review commits (`rockchip_iommu_restore()` after reset, single completion owner, owned register words, frame-wait on close/reset, RGA2E envelope, suspend parking, hard-CCU shutdown stage, RGA2 line-only acknowledge, zeroed USERPTR shadows). Commit messages carry the kernel `Assisted-by:` trailer |
| Mainline rewrite driver-review fixes, 2026-11-22 | `rk3588-rewrite-mainline@b153bd9195151906c1b7910962536ba0bdd4d800` on `v7.4-rc3@aebb72744764` | Rebased tip `7d2bd0a3f72f`; the same twenty commits and a byte-identical rewrite C/Kconfig/ABI/UAPI checkpoint. The two provider commits differ from 6.18 by context and one forward declaration |
| 6.18 rewrite rebased to 6.18.64, 2026-11-22 | `rk3588-rewrite-6.18@9f59bfd5f3b7e18940aa8dcf6b68f82309964b94` on `v6.18.64@fd7cfd39c8859` | Prior tip `7c38fc4ffaba`, kept as `ysp-backup/rk3588-rewrite-6.18-before-6.18.64-20261122`; 445 commits replayed (through `63596abcb3c9`) with one `rk_iommu_enable()` conflict, plus the VSI three-argument `attach_dev` compile fix as the tip commit. The pin is that commit's id after the trailer reword recorded in the finding |
| Mainline rewrite rebased to 7.4-rc3, 2026-11-22 | `rk3588-rewrite-mainline@7d2bd0a3f72f600da349376a04b88c4478484e7f` on `v7.4-rc3@aebb72744764` | Prior tip `12a6a61b76ac`, kept as `ysp-backup/rk3588-rewrite-mainline-before-7.4-rc3-20261122`; 370 commits replayed with one `rk_iommu_probe()` conflict against upstream's `devm_kzalloc_objs()` conversion |
| 6.18 rewrite rebased to 6.18.51, 2026-09-13 | `rk3588-rewrite-6.18@7c38fc4ffaba723b839af96981875f349b1b337e` on `v6.18.51@f6388029ea9e2` | Rewrite payload byte-identical to prior tip `9030386c8bcc`, kept at `ysp-backup/rk3588-rewrite-6.18-before-6.18.51-20260913`. Source of the 2026-09-13 6.18 alpha, since superseded; the fork's branch head until 2026-11-24 |
| Mainline rewrite rebased to 7.3-rc2, 2026-09-13 | `rk3588-rewrite-mainline@12a6a61b76acab23f61b92cb36d301f537721bc8` on `v7.3-rc2@df2908090cda3` | Rewrite payload byte-identical to prior tip `a7a308ab6345`, kept at `ysp-backup/rk3588-rewrite-mainline-before-7.3-rc2-20260913`. Source of the 2026-09-13 mainline alpha, replaced on 2026-12-30; the fork's branch head until 2026-11-24 |
| 6.18 rewrite post-refactor boundary hardening, 2026-08-11 | `rk3588-rewrite-6.18@d9cbcf21cda1c047c053447a48a908dcb6e4c5d6` on `v6.18.42@856a9b51680c` | Phase 4/5 tip `149a9ecd38f78`; adds fixed-width MPP UAPI decoding and RGA validation, pin-accounting, fault-latching, reclamation, and suspend boundary repairs |
| Mainline rewrite post-refactor boundary hardening, 2026-08-11 | `rk3588-rewrite-mainline@b6335efd8f98bedabf426a80d224f85a266c8ea4` on `v7.2-rc6@075b74841bd0` | Phase 4/5 tip `280181e634a3`; byte-identical rewrite C/Kconfig/ABI/UAPI checkpoint |
| 6.18 rewrite Phases 4–5 complete, 2026-08-11 | `rk3588-rewrite-6.18@149a9ecd38f78daec7a2c6f8c6010e55ea8ad252` on `v6.18.42@856a9b51680c` | Phase 3 completion tip `77b60c9250cccc`; adds RGA task-execution ownership plus immutable RGA plans and sealed MPP register images |
| Mainline rewrite Phases 4–5 complete, 2026-08-11 | `rk3588-rewrite-mainline@280181e634a3a10a3a4f1659fe7c7287f7ee3760` on `v7.2-rc6@075b74841bd0` | Phase 3 completion tip `0a645ea1df042`; byte-identical Phase 4/5 checkpoint |
| 6.18 rewrite Phase 3 complete, 2026-08-09 | `rk3588-rewrite-6.18@77b60c9250ccccd8aa77c4b4426b7921e870a03d` on `v6.18.42@856a9b51680c` | Phase 3J tip `7481df21ca2b`; completes activation-owned resources, outcome arbitration, central completion, exact release, and reclaim |
| Mainline rewrite Phase 3 complete, 2026-08-09 | `rk3588-rewrite-mainline@0a645ea1df04225661e9611174abe3ca1451b07f` on `v7.2-rc6@075b74841bd0` | Phase 3J tip `4a632e00c4cd`; byte-identical Phase 3 completion checkpoint |
| 6.18 rewrite Phase 3J typed activation references, 2026-08-09 | `rk3588-rewrite-6.18@7481df21ca2b1481a3c4b4d222e3ebed28692544` on `v6.18.42@856a9b51680c` | Phase 3I tip `395644689db8f`; pairs each external activation identity/reference with its containing-job reference while retaining the base-biased storage; includes the KUnit-only stack-shape correction |
| Mainline rewrite Phase 3J typed activation references, 2026-08-09 | `rk3588-rewrite-mainline@4a632e00c4cd729cb7aa473686bed3ccd2bb271c` on `v7.2-rc6@075b74841bd0` | Phase 3I tip `38768c5cff419`; byte-identical typed-reference and KUnit stack-shape checkpoint |
| 6.18 rewrite Phase 3I clean terminal observations, 2026-08-09 | `rk3588-rewrite-6.18@395644689db8f1b3c34027da4d5471515d9d1b71` on `v6.18.42@856a9b51680c` | Phase 3H tip `1784358650e3c`; retires exact pre-publication, accepted IRQ, and accepted CCU-done claims while keeping recovered proof and quarantine separate |
| Mainline rewrite Phase 3I clean terminal observations, 2026-08-09 | `rk3588-rewrite-mainline@38768c5cff4199d3016cda5af47811ce48620863` on `v7.2-rc6@075b74841bd0` | Phase 3H tip `e71d368cc483`; byte-identical clean-terminal observation checkpoint |
| 6.18 rewrite Phase 3H recovered-terminal quarantine, 2026-08-09 | `rk3588-rewrite-6.18@1784358650e3c41abbd5154cbd1737da07d968de` on `v6.18.42@856a9b51680c` | Phase 3G tip `74c1b98def888`; retires recovered terminal claims on typed proof and transfers restore refusal to a ref-owning service tombstone |
| Mainline rewrite Phase 3H recovered-terminal quarantine, 2026-08-09 | `rk3588-rewrite-mainline@e71d368cc48374638eafbfdf1e9c6864cabbd118` on `v7.2-rc6@075b74841bd0` | Phase 3G tip `dd3a88cd5629`; byte-identical recovered-terminal/quarantine checkpoint |
| 6.18 rewrite Phase 3G retry retirement proof, 2026-08-09 | `rk3588-rewrite-6.18@74c1b98def888` on `v6.18.42@856a9b51680c` | Phase 3F tip `3e6d682519a02`; retains typed group/core closure evidence for each hard-CCU retry predecessor |
| Mainline rewrite Phase 3G retry retirement proof, 2026-08-09 | `rk3588-rewrite-mainline@dd3a88cd5629` on `v7.2-rc6@075b74841bd0` | Phase 3F tip `e72aaf3244fbf`; byte-identical retry-retirement checkpoint |
| 6.18 rewrite Phase 3F fresh retry activations, 2026-08-09 | `rk3588-rewrite-6.18@3e6d682519a02` on `v6.18.42@856a9b51680c` | Phase 3E tip `969b91ce7d4b`; allocates a distinct retained activation for each committed hard-CCU retry; includes frame-bound KUnit follow-up `3e6d682519a02` after implementation `e919f19e2d26b` |
| Mainline rewrite Phase 3F fresh retry activations, 2026-08-09 | `rk3588-rewrite-mainline@e72aaf3244fbf` on `v7.2-rc6@075b74841bd0` | Phase 3E tip `8f67fb6fc7d9`; byte-identical fresh-attempt implementation `612b5cb2cc146` plus frame-bound follow-up |
| 6.18 rewrite Phase 3E reasoned claim owner, 2026-08-09 | `rk3588-rewrite-6.18@969b91ce7d4b` on `v6.18.42@856a9b51680c` | Phase 3D tip `e3a24baa7ee7`; funnels every active-slot detach through one pointer/generation/reason claim and records provisional claim state |
| Mainline rewrite Phase 3E reasoned claim owner, 2026-08-09 | `rk3588-rewrite-mainline@8f67fb6fc7d9` on `v7.2-rc6@075b74841bd0` | Phase 3D tip `738f910e645b`; byte-identical reasoned claim-owner checkpoint |
| 6.18 rewrite Phase 3D activation slots, 2026-08-09 | `rk3588-rewrite-6.18@e3a24baa7ee7` on `v6.18.42@856a9b51680c` | Phase 3C tip `a72abb9809fc`; stores the active and timeout slots as exact embedded-activation pointers while preserving their containing-job references |
| Mainline rewrite Phase 3D activation slots, 2026-08-09 | `rk3588-rewrite-mainline@738f910e645b` on `v7.2-rc6@075b74841bd0` | Phase 3C tip `2ea836184b5f`; byte-identical activation-slot representation checkpoint |
| 6.18 rewrite Phase 3C selected-hardware owner, 2026-08-09 | `rk3588-rewrite-6.18@a72abb9809fc` on `v6.18.42@856a9b51680c` | Phase 3B tip `7b9a4fe4e3eb`; moves the retained selected-core reference into the embedded activation |
| Mainline rewrite Phase 3C selected-hardware owner, 2026-08-09 | `rk3588-rewrite-mainline@2ea836184b5f` on `v7.2-rc6@075b74841bd0` | Phase 3B tip `8439e3abc142`; byte-identical selected-hardware ownership checkpoint |
| 6.18 rewrite Phase 3B dispatch owner, 2026-08-09 | `rk3588-rewrite-6.18@7b9a4fe4e3eb` on `v6.18.42@856a9b51680c` | Phase 3A tip `7548afe6a8b1b`; replaces the split session/job dispatch booleans with one exact activation-owner pointer |
| Mainline rewrite Phase 3B dispatch owner, 2026-08-09 | `rk3588-rewrite-mainline@8439e3abc142` on `v7.2-rc6@075b74841bd0` | Phase 3A tip `af89363ffa5ed`; byte-identical dispatch-ownership checkpoint |
| 6.18 rewrite Phase 3A activation identity, 2026-08-09 | `rk3588-rewrite-6.18@7548afe6a8b1b` on `v6.18.42@856a9b51680c` | Phase 2 tip `ab9f6e2d2023f`; embeds the current-attempt generation and absolute watchdog deadline without changing the job-pointer slot |
| Mainline rewrite Phase 3A activation identity, 2026-08-09 | `rk3588-rewrite-mainline@af89363ffa5ed` on `v7.2-rc6@075b74841bd0` | Phase 2 tip `5890133da0c46`; byte-identical activation representation checkpoint |
| 6.18 rewrite Phase 2 IRQ/register epoch lease, 2026-08-08 | `rk3588-rewrite-6.18@ab9f6e2d2023f` on `v6.18.42@856a9b51680c` | Hard-CCU DMA recovery tip `43fca8a3d80cf`; binds IRQ status to the live reset epoch and direct-core generation |
| Mainline rewrite Phase 2 IRQ/register epoch lease, 2026-08-08 | `rk3588-rewrite-mainline@5890133da0c46` on `v7.2-rc6@075b74841bd0` | Hard-CCU DMA recovery tip `91bac563e4a5d`; byte-identical register-lease and IRQ funnel |
| 6.18 rewrite Phase 2 hard-CCU DMA recovery, 2026-08-08 | `rk3588-rewrite-6.18@43fca8a3d80cf` on `v6.18.42@856a9b51680c` | Single-core recovery tip `e99b3da2f3318`; deduplicates participant DMA groups and gates reuse on every group refresh |
| Mainline rewrite Phase 2 hard-CCU DMA recovery, 2026-08-08 | `rk3588-rewrite-mainline@91bac563e4a5d` on `v7.2-rc6@075b74841bd0` | Single-core recovery tip `63bbb63bec44d`; byte-identical hard-group recovery funnel |
| 6.18 rewrite Phase 2 single-core recovery result, 2026-08-08 | `rk3588-rewrite-6.18@e99b3da2f3318` on `v6.18.42@856a9b51680c` | Cluster-CCU tip `805a216a1e8d1`; types reset/translation effects and gates reuse on refresh |
| Mainline rewrite Phase 2 single-core recovery result, 2026-08-08 | `rk3588-rewrite-mainline@63bbb63bec44d` on `v7.2-rc6@075b74841bd0` | Cluster-CCU tip `4cb7913f84669`; byte-identical single-core recovery funnel |
| 6.18 rewrite Phase 2 cluster CCU ownership, 2026-08-08 | `rk3588-rewrite-6.18@805a216a1e8d1` on `v6.18.42@856a9b51680c` | Power-lease tip `129a49a2bec96`; routes running-list/link and soft/hard arm/START mechanics through cluster methods |
| Mainline rewrite Phase 2 cluster CCU ownership, 2026-08-08 | `rk3588-rewrite-mainline@4cb7913f84669` on `v7.2-rc6@075b74841bd0` | Power-lease tip `f03e5cd9f44d3`; byte-identical coordinator ownership funnel |
| 6.18 rewrite Phase 2 cluster power lease, 2026-08-08 | `rk3588-rewrite-6.18@129a49a2bec96` on `v6.18.42@856a9b51680c` | Group-reset tip `e41bdb50a9ab7`; replaces the job's fixed powered-core array with one refcounted cluster lease |
| Mainline rewrite Phase 2 cluster power lease, 2026-08-08 | `rk3588-rewrite-mainline@f03e5cd9f44d3` on `v7.2-rc6@075b74841bd0` | Group-reset tip `1c91ffc853f7a`; byte-identical cluster power ownership |
| 6.18 rewrite Phase 2 hard-CCU reset ownership, 2026-08-08 | `rk3588-rewrite-6.18@e41bdb50a9ab7` on `v6.18.42@856a9b51680c` | Shadow-cluster tip `e854cacd64c21`; makes the retained participant pulse one cluster-validated reset epoch |
| Mainline rewrite Phase 2 hard-CCU reset ownership, 2026-08-08 | `rk3588-rewrite-mainline@1c91ffc853f7a` on `v7.2-rc6@075b74841bd0` | Shadow-cluster tip `130fb983eeaf3`; byte-identical MPP group-reset ownership |
| 6.18 rewrite Phase 2 shadow-cluster construction, 2026-08-08 | `rk3588-rewrite-6.18@e854cacd64c21` on `v6.18.42@856a9b51680c` | Reset-domain tip `53a7fa1acbc00`; adds read-only cluster membership/diagnostics without changing admission or recovery |
| Mainline rewrite Phase 2 shadow-cluster construction, 2026-08-08 | `rk3588-rewrite-mainline@130fb983eeaf3` on `v7.2-rc6@075b74841bd0` | Reset-domain tip `ba8e11de18a8e`; byte-identical MPP cluster construction |
| 6.18 rewrite Phase 2 reset-domain construction, 2026-08-08 | `rk3588-rewrite-6.18@53a7fa1acbc00` on `v6.18.42@856a9b51680c` | Phase 1 tip `ab69ece998642`; adds stable reset-domain identity/membership and complete single-target operations |
| Mainline rewrite Phase 2 reset-domain construction, 2026-08-08 | `rk3588-rewrite-mainline@ba8e11de18a8e` on `v7.2-rc6@075b74841bd0` | Phase 1 tip `3a0da2f33e963`; byte-identical MPP reset-domain construction |
| 6.18 rewrite, 2026-08-08 | `rk3588-rewrite-6.18@c20fc8c1cbf76` on `v6.18.42@856a9b51680c` | prior repair tip `f371868322027`; adds per-session RKVDEC dispatch serialization and RGA command-buffer publication |
| Mainline rewrite, 2026-08-08 | `rk3588-rewrite-mainline@09e39082007dd` on `v7.2-rc6@075b74841bd0` | mirrors the three earlier MPP repairs plus the same session-serialization and RGA-publication fixes |
| 6.18 rewrite, 2026-08-06 | `rk3588-rewrite-6.18@67f323aebdf39` on `v6.18.42@856a9b51680c` | pre-rebase backup `33c30ec6989e`; forward-port oracle `rk3588-video-6.18@12a7da02bea83`; pre-forward-port backup `40cf22629cf63` |
| Mainline rewrite, 2026-08-06 | `rk3588-rewrite-mainline@7a6d4cb075a67` on `v7.2-rc6@075b74841bd0` | prior backups `9e503f6b16df` and `5bae68d8381c` |
| Upstream-style RGA3 comparison | `rk3588-rewrite-mainline@180ee72a9a80` | detailed in §9 |

The two 2026-11-24 shared-constructor snapshots have a byte-identical MPP
driver file, SHA-256
`4131702dbc085f2f9f6a2156c52b8d6e15229330c21e377c10834e593cb9e5c5`; the RGA
file is unchanged from 2026-11-23, SHA-256
`4e1304446262fb52066f64f5914c584dcc1ff2fa2c9249d59fdf9ffabd5433f0`. The exact
source manifest is unchanged at 111 MPP + 152 RGA = 263 cases, ownership
passes at 2,326 signals/tree, and KUnit fixture debt passes at 310/tree. The
6.18 tip was executed in a KVM guest with four CPUs: all 263 cases pass with
lockdep and debug objects and the raw-lock nesting checker off, with a quiet
console and lockdep alive at the end, and the same with generic KASAN; with
the checker on every case passes and the one known `Invalid wait context`
report is printed. No package,
board boot, or hardware result exists for them; the
[KVM gate and shared-constructor finding](../findings/2026-11-24-rewrite-kunit-kvm-gate-and-shared-hw-fixture-constructor.md)
owns the detail.

The two 2026-11-23 KUnit fixture-repair snapshots also have byte-identical
tracked MPP/RGA rewrite sources, Kconfig, ABI ledgers, and UAPI. Their MPP
source SHA-256 is
`07d4a76b0b2a6c43683389cafd7aa3e5f109130aeb15a296176f74f6e93858de`; the RGA
source SHA-256 is
`4e1304446262fb52066f64f5914c584dcc1ff2fa2c9249d59fdf9ffabd5433f0`. The exact
source manifest was 111 MPP + 152 RGA = 263 cases, ownership passed at 2,326
signals/tree, and KUnit fixture debt passed at 310/tree. Both KUnit suites
were executed at those tips under QEMU arm64 `virt` emulation, and on 6.18 all
263 cases passed with lockdep and debug objects and separately with KASAN and
kmemleak; the lockdep run carried one unfixed `Invalid wait context` report
from production lock nesting. No package, board boot, or hardware result exists for them; the
[first-execution finding](../findings/2026-11-23-rewrite-kunit-first-execution-fixture-repair-and-case-audit.md)
owns the detail.

The two 2026-11-22 review-fix snapshots also have byte-identical tracked MPP/RGA
rewrite sources, Kconfig, ABI ledgers, and UAPI. Their MPP source SHA-256 is
`dd41cdd67da5b60e66e12d63b28886dd45f27f3ab599abf6385c565b47ac3f6e`; the RGA
source SHA-256 is
`de3af8980707bb1be4e70dedc97c266a4b01af893f74e9df2215e7743a1cc436`. Their exact
source manifest was 112 MPP + 156 RGA = 268 cases, ownership passed at 2,326
signals/tree, and KUnit fixture debt passed at 313/tree. Both tips pass a
warning-free `W=1` build and the gate's `normal` profile; the `test-disabled`,
`memory`, and `race` profiles and the ABI-mutation gate were not rerun on
them. Strict checkpatch reports no code-style finding on the twenty commits;
what it says about the `Assisted-by:` trailer differs between the two lines.
This table pins branch tips and does not record what the `linux-rock5b` fork
holds. No runtime result exists for those two tips; the
[rebase and review finding](../findings/2026-11-22-rewrite-6-18-64-7-4-rc3-rebase-and-driver-review.md)
owns the detail.

The two 2026-08-11 boundary-hardening snapshots also have byte-identical
tracked MPP/RGA rewrite sources, Kconfig, ABI ledgers, and UAPI. Their MPP
source SHA-256 is
`349709b66254d6f3c1aeb7b5023e4fc2836d3a7dbedadfe287d14ac5d5344c7a`;
the RGA source SHA-256 is
`86100ff095475551ea043f6b89160b621183a649b865c599718d2194937f6619`.
Strict checkpatch over each boundary-hardening delta is zero errors, zero
warnings, and zero checks. Their exact source manifest was 109 MPP +
152 RGA = 261 cases. Ownership passed at
2,313 signals/tree and KUnit fixture debt at 306/tree. All eight
warning-fatal final-head profiles pass across both kernel lines (`normal`,
`test-disabled`, `memory`, and `race`), including both IOMMU providers, both
rewrite objects, and the Rock 5B DTB. The dedicated test-disabled policy/ABI
gate passes on both heads: both KUnit options resolve disabled, the same
providers/objects/DTB compile warning-fatally, and the deliberate MPP ABI
mutation fails at compile time. `bash scripts/check-repo.sh` passes against
this exact evidence state; runtime results remain pending. The Phase 3 and older
2026-08-08 rows preserve activation/recovery, pre-cluster, and pre-refactor snapshots,
while the 2026-08-06 rows remain historical pins rather than claims about later
branch heads.

The Debian composite trees remain reconstructible:

| Composite | Base and layering |
|-----------|-------------------|
| `rk3588-rewrite-armbian-6.18.71@5a91e72195a0` | `v6.18.71@68322516d397` + Armbian build checkout `a4a89b8a` / snapshot `1f39af06caf6` (four core patches disabled), then all 533 commits of `rk3588-rewrite-6.18@41f06bffdc94`, then one commit removing the patcher backups |
| `rk3588-rewrite-armbian-7.4@3481c20b1216` | `v7.4@87b69755cfd3` + Armbian build checkout `a4a89b8a` / snapshot `34cb2e1136b6`, then all 457 commits of `rk3588-rewrite-mainline@e396a4eaa55f`, then one commit removing the patcher backups |
| `rk3588-rewrite-armbian-6.18.68@4bbcd48c3a35` | The next row plus the 35 commits `6346124be84b..f83a72ab6867` of `rk3588-rewrite-6.18` |
| `rk3588-rewrite-armbian-6.18.68@848d79eb8afc` | The next row plus the nine commits `5258a8dc1666..6346124be84b` of `rk3588-rewrite-6.18` |
| `rk3588-rewrite-armbian-6.18.68@9b988267440b` | The next row plus the six commits `1197604321b6..5258a8dc1666` of `rk3588-rewrite-6.18` |
| `rk3588-rewrite-armbian-6.18.68@231c919f144d` | `v6.18.68@a3c82e3f4eda` + Armbian build checkout `bb94f01e` / snapshot `ee90bda2aaf4` (four core patches disabled), then all 482 commits of `rk3588-rewrite-6.18@1197604321b6`, then one commit removing six patcher backups |
| `rk3588-rewrite-armbian-7.3-rc2@23383677d9809` | `v7.3-rc2@df2908090cda3` + Armbian build checkout `2a53f158` / snapshot `f57f0d57308eb`, then all 370 mainline rewrite commits |
| `rk3588-rewrite-armbian-6.18.51@a498b9bfc93b` | `v6.18.51@f6388029ea9e2` + Armbian build checkout `2a53f158` / snapshot `5288609495ad`, then the 445 commits of the 6.18 rewrite through `7c38fc4ffaba` |
| `rk3588-rewrite-armbian-6.18.38@8daf5e9513b8` | Armbian snapshot `2ff6303a64ce`, then the 6.18 rewrite through `563f329dd8c4` |
| `rk3588-rewrite-armbian-7.2-rc3@24f7424fb958` | `v7.2-rc3@a13c140cc289` + Armbian build checkout `5cbc1c59c` / snapshot `2657f01c9b9a`, then the mainline rewrite |

`5a91e72195a0` and `3481c20b1216` are the current 6.18 and 7.4 package pins, made on
2026-12-30 and neither compiled locally nor booted. `4bbcd48c3a35` was the 6.18 pin
from 2026-12-24. It passes the focused build and both
KUnit suites in a KVM guest, and on 2026-12-28 it passed KUnit and conformance on
the board ([finding](../findings/2026-12-28-rewrite-6-18-alpha-first-board-boot-production-conformance.md)); its
[package record](../packaging/ppa/kernel-rewrite-alpha-6.18/README.md) owns
that evidence. The 7.3-rc2 composite was the mainline package pin until 7.4 and
carries the 2026-09-13 rewrite tip. The others are historical package reconstruction pins
rather than validation evidence. No other composite carries a boot or hardware
result. Fetch the public `yisding/linux-rock5b` branches and
check out the hashes above; the Armbian snapshot commits live in the Armbian
build tree's bare kernel cache and are regenerated by
`./compile.sh kernel-patches-to-git`. Package metadata and build scripts own
any newer intended input.

## 9. Upstream-style V4L2 RGA3 comparison tree

The comparison in rewrite-drivers §1 uses
`rk3588-rewrite-mainline@180ee72a9a80`,
`drivers/media/platform/rockchip/rga/`. The public history contains the
mainline V4L2 mem2mem driver plus local RK3588/RGA3 work, including
`rga3-hw.c` and the then-present multicore-disable logic in `rga.c`. The
rewrite project owns the measured line count and interpretation.

## 10. Expanded Rockchip conformance bundle

The tracked seed and authoritative reconstruction interface are
[`kernel-drivers/tests/conformance/`](../kernel-drivers/tests/conformance/README.md).
Its `MANIFEST.tsv` records the five third-party snapshots; its
`scripts/bootstrap-sources.sh` reconstructs them beneath the disposable bundle.

| Component | Bundle path | Pin |
|-----------|-------------|-----|
| JeffyCN GStreamer Rockchip | `sources/jeffycn-gstreamer-rockchip` | `JeffyCN/mirrors.git` `gstreamer-rockchip@dcbcd6454ef892e385b3a782600369eb6c0719db` |
| Rockchip MPP library/tests | `sources/rockchip-mpp` | `rockchip-linux/mpp.git` `develop@c2c1ee502b3a26efebcf843f7a0aeb4d172c6237` |
| Official librga/IM2D samples | `sources/airockchip-librga` | `airockchip/librga.git` `main@2b32edcb97b601b25683e2941d888c8515da6d55` |
| Linux MPP/RGA/DRM demo | `sources/mpp-linux-cpp-demo` | `WainDing/mpp_linux_cpp.git` `master@3d7cca63c4f5f0febacef0b0d0cdb36394fb5ca0` |
| Android RKMediaCodecDemo | `sources/rkmediacodec-demo` | `c-xh/RKMediaCodecDemo.git` `master@38b85b3c160bf58f2237d5f49b601c1636d484a5` |

The manifest and bootstrap script own source intent. The
[rewrite-conformance runbook](../kernel-drivers/tests/conformance.md)
owns suite composition, commands, results, and future priorities. Generated
sources, assets, logs, and comparator outputs remain external build artifacts.

## 11. RK3588 AV1 / VSI-IOMMU comparison trees

The AV1 analysis used these dated 2026-07-02 snapshots:

| Tree | Pin | Relevant source |
|------|-----|-----------------|
| 6.18 rewrite/forward-port | `rk3588-rewrite-6.18@a81feb1e2971` | MPP, Rockchip-IOMMU compatibility, RK3588 DT |
| Mainline comparison | `rk3588-rewrite-mainline@839de47fcda2` | VSI IOMMU, Hantro, RK3588 DT |
| Rockchip BSP donor | `develop-6.1@b4ef083dc0c3` | AV1 MPP, Rockchip AV1 IOMMU, RK3588s DT |

The mainline comparison contains this VSI-IOMMU sequence:

| Commit | Subject |
|--------|---------|
| `90d50734815a` | DT binding |
| `917ace84b770` | VSI IOMMU driver |
| `6ddfbec80077` | RK3588 VSI-IOMMU DT node |
| `80b0d3546ce1` | format-security repair |
| `3040784f8721` | list-iteration cleanup |

These files are not vendored here. The
[AV1 note](../kernel-drivers/av1/docs/av1-rk3588.md) owns the design conclusion.

## 12. Mesa MR !43161 benchmark tree

Reconstruct the benchmark driver behavior from public Mesa MR commit
`647256dc2ae` and the tracked override:

```bash
git clone https://gitlab.freedesktop.org/mesa/mesa.git mesa-mr43161-bench
cd mesa-mr43161-bench
git checkout 647256dc2ae
git apply /path/to/rock-5b-ysp/video-libraries/mesa/patches/mr43161-benchmark-override.patch
```

The external local snapshot `benchmark/mr43161-all-blits@6000414f9ea` contains
the same driver source. The
[reproducer runbook](../video-libraries/mesa/reproducers/README.md) owns build
and execution; raw logs remain external.

## 13. Current mainline media and maxline codec audit trees

The 2026-07-30 codec audit used these immutable pins:

| Ref | Pin | Role |
|-----|-----|------|
| Torvalds mainline | `3708dd9488440e35a165aee2bb2a1a7b1d0d5777` | audit base |
| Prepared mainline fixes | `c28b6586f74f7fb37c071174b66a445cf4ce0884` | seven RKVDEC/Hantro corrections |
| Media next | `a52e6f7923c17a672135b485ffd96fbd72f46267` | integration cross-check |
| Maxline public | `f12fb0acf7bb923c5958e9430edd0dae93400951` | public RK3588 integration |
| Maxline WIP | `74b24e96da6245ef951ec34de481b7b8a2b91d34` | WIP including VDPU381 VP9 |
| VP9 donor | `6f0159ae61a89d4e4eee2e4f0170c351bf7543fa` | VDPU381 VP9 change |

Reconstruct the public audit tree:

```bash
git clone git://git.kernel.org/pub/scm/linux/kernel/git/torvalds/linux.git linux
cd linux
git remote add linux-rock5b https://github.com/yisding/linux-rock5b.git
# The fork's maxline branches were rebased on 2026-08-02 and lack these pins. In the
# local kernel repository they are backup/rk3588-maxline-{public,wip}-pre-20260802.
git fetch linux-rock5b f12fb0acf7bb923c5958e9430edd0dae93400951  # if GitHub still has it
git fetch https://git.linuxtv.org/media.git next:refs/remotes/media/next
git worktree add ../linux-maxline f12fb0acf7bb923c5958e9430edd0dae93400951
```

Reconstruct prepared mainline corrections by checking out
`3708dd9488440e35a165aee2bb2a1a7b1d0d5777` and applying
`kernel-drivers/patches/mainline-codec-fixes/0*.patch`.

The VSI-IOMMU correction, one patch since 2026-12-30, uses subsystem base
`iommu/next@3fa8ec2639bf2`. The commit is on the local branch
`iommu-vsi-probe-fixes`; the August series (`1240a1c2c6894` on `b4f6d7b19f3ae`) is
kept as `backup/iommu-vsi-probe-fixes-20260802`:

```bash
git remote add iommu git://git.kernel.org/pub/scm/linux/kernel/git/iommu/linux.git
git fetch iommu next
git worktree add ../linux-iommu-vsi-fixes 3fa8ec2639bf2
git -C ../linux-iommu-vsi-fixes am \
  /path/to/rock-5b-ysp/kernel-drivers/patches/iommu-vsi-probe-fixes/0001-*.patch
```

`drivers/iommu/vsi-iommu.c` is byte-identical in that base, in `v7.4` and in
mainline on 2026-12-30. Recheck before rebasing.
The driver-quality document owns findings and line-level interpretation.

## 14. Maxline refresh trees

The second 2026-12-21 pin, which is the current package input: the
2026-12-20 refresh onto `v7.4`, the fifteen further public series that apply
on it, and the six that had to be ported. Its source packages were uploaded
to `ppa:yi-ding/ubuntu-rock-5b-experimental` at 02:12 UTC on 2026-12-22
(18:12 PST on 2026-12-21), after the first 2026-12-21 pin, without the six
ports, had been uploaded and published there that morning:

| Ref | Pin | Role |
|-----|-----|------|
| Torvalds base | `87b69755cfd30f028f8f8822a7f1ea88036f7d88` | Linux 7.4 |
| `next-20261218` | `1c7085b7b1c1` | donor of the `linux-next` ledger rows, not a build base |
| Collabora `rockchip-v7.4` | `35a86880f1cc1503a297c0b950d258cb069e9fa4` | donor of the FRL WIP tail |
| Maxline public | `f1c3103bfbe43db4a9e178c88e829b246ceca3b4` | `maxline-public-20261221.1`, 391 commits; built and Published in the experimental archive 2026-12-22 UTC |
| Maxline WIP | `e8b00aca8a908322f55d6e03386b1280c17ba593` | `maxline-wip-20261221.1`, +24 commits; built and Published in the experimental archive 2026-12-22 UTC |
| Uploaded 2026-12-21 public | `1c980dcbc1dd600104bc719ab59c216bc8ee0c4b` | `maxline-public-20261221`, 289 commits; the first 289 of the current head; Published there on 2026-12-21, now Superseded |
| Uploaded 2026-12-21 WIP | `34c9dba83d4ddd751b03871295c09e6b3ea32a90` | `maxline-wip-20261221`, +24 commits; Published there on 2026-12-21, now Superseded |
| Superseded 2026-12-20 public | `38e1e020273ee29cce5dd82eefe4def97defec88` | `maxline-public-20261220`, 189 commits; never uploaded |
| Superseded 2026-12-20 WIP | `8652a544539ae8fc8f8f58e1da752010c4de1758` | `maxline-wip-20261220`, +24 commits; never uploaded |

The 2026-09-13 refresh, which is what
`ppa:yi-ding/ubuntu-rock-5b-experimental` served until the 2026-12-21 upload:

| Ref | Pin | Role |
|-----|-----|------|
| Torvalds base | `df2908090cda368b01ff43709f51890076c56157` | Linux 7.3-rc2 |
| Maxline public | `1e66ae0b4633f6a3de00b7bd705b10c45f44ff8a` | Published public source, 248 commits |
| Maxline WIP | `7306d4ede54c9a78cebd3ed31156bdeecc57dc2d` | Published FRL WIP source, +19 commits |

The superseded 2026-08-02 refresh captured:

| Ref | Pin | Role |
|-----|-----|------|
| Torvalds base | `075b74841bd0065a3bda3440873c747938e69b68` | Linux 7.2-rc6 |
| `next-20260731` | `415606a7be939835db9b0d6b711887586646346d` | linux-next base |
| Maxline public | `e6951bc3f935427a24140421f780113a64b8a54c` | packaged public source |
| Maxline WIP | `73d29539f7bba7d5865680d35a291ed48bb19cd5` | packaged FRL WIP source |
| Public on linux-next | `0cae4ac6682384151b7c94c5db7f614775e0eee6` | validation replay |
| WIP on linux-next | `15a5179dc3b2318e6c56d300e2f4c74ef0a3fb7b` | validation replay |

The [public-series manifest](../kernel-versions/maxline/public-series.tsv)
owns proposal identities and mailbox hashes. The refresh findings own conflict
and acceptance results.

To reconstruct package profiles without external branches, archive the
manifest's exact Linus base and apply `patches/maxline-public.patch`, followed
by `patches/maxline-wip.patch` for WIP. Use the exact published hashes above
for the linux-next comparison; those refs are validation snapshots, not package
inputs.
