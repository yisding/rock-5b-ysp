# kernel-rewrite-alpha-7.4/ - Armbian-based rewrite kernel package

This directory defines the co-installable ROCK 5B 7.4 rewrite kernel package. It
applies Armbian's `rockchip64-bleedingedge` patch layer to official `v7.4`, then
the clean-room rewrite series. It replaces
[`kernel-rewrite-alpha-7.3-rc2/`](../kernel-rewrite-alpha-7.3-rc2/README.md).

> **Not booted, not compiled locally (2026-12-30):** Launchpad's build is the first
> compile of this source, and the mainline rewrite line has never run on the board.
> Its driver files are the same as the 6.18 package's, but `vsi-iommu.c` was merged
> by hand. Keep a recovery kernel installed.

## Package shape

| Field | Value |
|-------|-------|
| PPA | `ppa:yi-ding/rock5b-kernel72rc2-rewrite` (legacy archive name) |
| Source package | `linux-rockchip64-ysp-alpha-7.4` |
| Binary packages | `linux-image-ysp-alpha-7.4-rockchip64`, `linux-dtb-ysp-alpha-7.4-rockchip64`, `linux-headers-ysp-alpha-7.4-rockchip64` |
| Kernel release | `7.4.0-ysp-alpha-7.4-rockchip64` |
| Debian version | `7.4.0+rk3588rewritealpha20261230-0ubuntu1` |
| Publication state | Uploaded 2026-12-30 (11:50 UTC); accepted at 11:54 UTC as source publication [`19271335`](https://launchpad.net/~yi-ding/+archive/ubuntu/rock5b-kernel72rc2-rewrite/+sourcepub/19271335/+listing-archive-extra); arm64 build [`34783142`](https://launchpad.net/~yi-ding/+archive/ubuntu/rock5b-kernel72rc2-rewrite/+build/34783142) succeeded (11:54–12:49 UTC, gcc 15.2.0); the source was `Published` at 13:07 UTC and all three arm64 binaries at 14:19 UTC. Not installed. [W05](../../../status.md#watch-w05) owns later observations. |

## Source inputs

| Layer | Pin |
|-------|-----|
| Official base | kernel.org `v7.4`, commit `87b69755cfd30f028f8f8822a7f1ea88036f7d88` |
| Armbian patch source | build checkout `a4a89b8a`, `rockchip64-bleedingedge` patch set (`archive/rockchip64-7.4`), nothing disabled |
| Armbian-patched snapshot | `34cb2e1136b6a64b29455ed523daf9963dcec0f8` (500 commits above the base) |
| Rewrite series source | `rk3588-rewrite-mainline` at `e396a4eaa55fc5cef06bd70f0ab80ccaade6acc7` |
| Composite branch | `rk3588-rewrite-armbian-7.4` (pushed to `linux-rock5b`) |
| Composite package head | `3481c20b1216def0b9eef3c9069a0816c4699d20` (958 commits above the base) |
| Default repository | `$WORKSPACE_ROOT/kernel/linux`; the exporter archives the composite commit directly, independent of the checked-out branch |
| Config | carried over from the 7.3-rc2 package (`debian/config/arm64-rockchip64.config`); `olddefconfig` resolves new 7.4 symbols at build time. Both rewrite drivers, their tests and both IOMMU drivers stay on. 20 options drop out, mostly old file systems and protocols. The notable one is Android binder: 7.4 has only the Rust version, and this config has no Rust. **Replaced for the next build**, see [Pending config](#pending-config) |

```sh
./compile.sh kernel-patches-to-git BOARD=rock-5b BRANCH=bleedingedge \
    KERNELBRANCH=tag:v7.4 KERNEL_EXTRA_DIR=ppa-rewrite-snapshot
```

All 457 rewrite commits were then put on that snapshot, and one more commit removes
five of the patcher's `*.orig` backups.
The series has the same effect on both bases, and the driver files and `vsi-iommu.c`
are byte-identical to the branch tip. Three files are changed by both Armbian and the
series, and all changes of both are intact:

- `drivers/iommu/rockchip-iommu.c`. Armbian adds a recovery step for an IOMMU of which
  only one bank still pages after a reset, and a separate variant for RK3568. RK3588
  keeps the same operations. The series calls the function with the new step after it
  resets a core, so it takes effect there too. Read, not run.
- `rk3588-base.dtsi` and the binding `rockchip,iommu.yaml`: separate places.

## What the 7.3-rc2 package did not have

That package carries the series as it was on 2026-09-13. This one has everything
since: the same reviews, fixes and reduction as the 6.18 packages, up to the
[encoder fix](../../../findings/2026-12-30-kernel-lines-on-6-18-71-and-7-4.md#the-encoder-fix).

The rebase from `v7.4-rc3` needed one merge by hand, in
`drivers/iommu/vsi-iommu.c`
([what was kept from each side](../../../findings/2026-12-30-kernel-lines-on-6-18-71-and-7-4.md#the-one-merge-by-hand)).

## Pending config

Changed on 2026-12-30, not in `20261230`. The July config that was carried from package
to package is replaced by Armbian's `linux-rockchip64-bleedingedge.config` at `a4a89b8a`
(sha256 `77cf10a4c3f2e57d…`) with these deliberate differences only:

- both rewrite drivers and their tests on, with `KUNIT=y`;
- the mainline RGA driver off, because it conflicts with the rewrite;
- `RUST` off. Armbian turns it on for the Android binder driver. Here nothing needs it,
  and the package has no Rust build dependency.

Against the old config, `olddefconfig` turns 40 options on, turns 5 off and changes 3.
The 5 are the Unisoc Wi-Fi options that Armbian does not set. What matters on the ROCK 5B
and belongs in the next changelog entry:

- TCP uses CUBIC by default instead of Reno
  ([finding](../../../findings/2026-08-01-armbian-rockchip64-defaults-tcp-reno.md)).
- `RT_GROUP_SCHED_DEFAULT_DISABLED=y`, so that PipeWire gets real-time priority
  ([finding](../../../findings/2026-12-30-rt-group-scheduling-blocks-pipewire-realtime.md)).
- `REALTEK_PHY=y`, `BLK_DEV_DM=y`, `MODULE_ALLOW_BTF_MISMATCH=y` and Armbian's `LSM` list,
  as in the [forward port](../kernel-forward-port/README.md#source-inputs).

The rest are drivers for other boards. They have not been compiled in this package.

## Build

```sh
bash kernel-drivers/scripts/build-kernel.sh ppa-rewrite-7.4
# (delegates to packaging/ppa/build-source-packages.sh kernel-alpha-7.4)
```

`build-source-packages.sh` archives the composite package pin above directly;
the repository's checked-out branch does not affect the export.

## Validation

- **Source audits: pass** on the contents of the branch tip `e396a4eaa55f`: nothing
  new in ownership, writers or test fixtures, and the manifest is 112 + 155.
- **Not compiled locally, not run in the KVM guest,** at the owner's request.
- **Configuration: pass.** `olddefconfig` on the packaged source and config leaves both
  rewrite drivers, their tests and both IOMMU drivers on.
- **Source package: pass.** Signatures and `Checksums-Sha256` verify and the archive has
  no `*.orig` file. Of its driver, IOMMU, device tree and header files that the series
  touches, 98 match the branch tip; `rockchip-iommu.c` and `rk3588-base.dtsi` differ
  only by Armbian's own changes. SHA-256 of the source `.changes`:
  `f0273ed91ec6f19039ca027a3c1cf9cd13e261fca74f27f6fe4c75c53bf6826a`.
- **Launchpad arm64 build:** build `34783142` is the first compile of this pin. It
  succeeded in 55 minutes. The log has no warning or error in `drivers/video/rockchip/`
  or `drivers/iommu/`; its 49 compiler warnings are all in Armbian's `rtl8852bs`
  wireless driver.

## Runtime behavior and post-reboot validation

When this package's `7.4.0-ysp-alpha-7.4-rockchip64` kernel is booted, the MPP and
RGA rewrite drivers are built in and own `/dev/mpp_service` and `/dev/rga`; the
conflicting stock RGA driver is disabled. Installing the co-installable package
does not prove that this release is running.

Use the package-identity, debugfs-owner, boot-log, smoke, full-suite, and paired
comparison checklist in
[`conformance.md`](../../../kernel-drivers/tests/conformance.md#rewrite-acceptance-one-command),
and retain a known-good recovery kernel until the runtime gate passes.

The Debian helpers
[`install-kernel-packages.sh`](debian/scripts/install-kernel-packages.sh) and
[`write-maintainer-scripts.sh`](debian/scripts/write-maintainer-scripts.sh) are
kept byte-identical with the forward-port package and the other rewrite
packages; `scripts/check-doc-consistency.py` enforces that invariant.
