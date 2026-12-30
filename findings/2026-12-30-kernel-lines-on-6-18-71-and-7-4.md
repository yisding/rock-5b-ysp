# Forward port and both rewrite lines moved to Linux 6.18.71 and 7.4, with an encoder fix in the rewrite

> Scope: forward-port, 6.18 rewrite and mainline rewrite kernel lines, and their
> PPA packages; maxline needed nothing
> Source: Linux `v6.18.71@68322516d397` and `v7.4@87b69755cfd3`; Armbian
> `build@a4a89b8a`; `linux-rock5b` branches named below
> Date: 2026-12-30
> Trust: SOURCE-INSPECTED (diffs, merges, source audits), MEASURED (package
> payloads, Launchpad state). Nothing was compiled or booted here: Launchpad's
> builds are the first compile of all three trees.

## Result

| Line | Was | Now | Commits | Conflicts |
|---|---|---|---:|---|
| Forward port `rk3588-video-6.18` | 6.18.68 | **6.18.71**, `267beb21927c` | 109, unchanged | none |
| Rewrite `rk3588-rewrite-6.18` | 6.18.68 | **6.18.71**, `41f06bffdc94` | 532 unchanged + the fix | none |
| Rewrite `rk3588-rewrite-mainline` | 7.4-rc3 | **7.4**, `e396a4eaa55f` | 456 + the fix | `vsi-iommu.c`, by hand |
| Maxline | 7.4 | 7.4 | | already on the newest release |

6.18.71 and 7.4 were the newest releases on kernel.org that day. The old tips are
kept on the fork and locally as `ysp-backup/<branch>-before-6.18.71-20261230` and
`ysp-backup/rk3588-rewrite-mainline-before-7.4-20261230`.

The 6.18 lines were easy: 6.18.69 to 6.18.71 bring 1,336 commits and change none
of the files either series touches. Every commit has the same patch ID, author
and message as before. On mainline that holds for every commit that does not touch
`vsi-iommu.c`. The two rewrite drivers are byte-identical on both lines.

## The encoder fix

The rewrite's MPP driver checks every buffer address in the registers a client
sends. The RK3588 encoder can also be told to take its registers from a table in
memory. The driver accepted that start mode, although it cannot check the
addresses in such a table. Both lines now refuse it with `EINVAL`
([ABI.rst](https://github.com/yisding/linux-rock5b/blob/rk3588-rewrite-6.18/drivers/video/rockchip/mpp-rewrite/ABI.rst)
says so too).

libmpp never uses the mode on this encoder, so no working program is affected.
The forward port is not affected, and maxline has no `/dev/mpp_service`. Every
rewrite package before this one lacks the check. What the hardware does in that
mode was read from libmpp's headers and not tried on a board.

A new KUnit case, `rk_mpp_rkvenc2_link_table_kunit`, covers it, so the manifest is
112 MPP + 155 RGA cases. The final review of the unpublished
[refactored driver](2026-12-30-rk3588-media-driver-design-choices.md) found the
gap; that branch has the same fix.

## The one merge by hand

Linux 7.4 and this project both reworked suspend, attach and TLB flushing in
`drivers/iommu/vsi-iommu.c`, the AV1 decoder's IOMMU. The result:

- **From 7.4:** enabling the IOMMU flushes its TLB; resume takes only the IOMMU's
  own lock; suspend no longer writes the enable register; the interrupt handler
  uses `pm_runtime_get_if_active()`; `pm_ptr()`.
- **Kept from the series:** interrupts masked on suspend, the fault handling, the
  admission lock, and unlinking an IOMMU from its domain under both locks. That
  makes 7.4's new `vsi_iommu_list_del()` helper redundant, so it is gone.

This is the riskiest part of the update. The mainline line has never run on the
board, so AV1 decode with suspend and resume is the first thing to check there.

## Armbian moved 6.18 to `oldlts`

Since `4883d71b` (2026-12-24) Armbian's `current` is 7.3, `edge` and
`bleedingedge` are 7.4, and 6.18 is `oldlts`. Two things here depended on the old
name:

- The snapshot command for the 6.18 composite needs `BRANCH=oldlts`.
- `config-rock5b-video-port.conf.sh` and `config-rock5b-video-rewrite.conf.sh`
  named the kernel config `linux-rockchip64-current`, which is the 7.3 config now.
  They name `linux-rockchip64-oldlts`. The PPA packages carry their own config, so
  this affects local builds only.

Armbian `a4a89b8a` is also needed for 6.18.71 itself: `d562636f` drops the `dw_wdt`
patches that 6.18.71 contains.

## Packages

Uploaded on 2026-12-30. The two rewrite packages are exports of a branch on the fork.
The forward port is Armbian's patched 6.18.71 tree with the 109 patches applied. No
kernel was compiled here first.

| Package | Archive | Source from |
|---|---|---|
| `linux-rockchip64-ysp` 6.18.71 | `ubuntu-rock-5b` | Armbian `a4a89b8a` + `0001`–`0109` |
| `linux-rockchip64-ysp-alpha-6.18` 6.18.71 | `rock5b-kernel618-rewrite` | `rk3588-rewrite-armbian-6.18.71@5a91e72195a0` |
| `linux-rockchip64-ysp-alpha-7.4` 7.4.0 | `rock5b-kernel72rc2-rewrite` | `rk3588-rewrite-armbian-7.4@3481c20b1216` |

All three builds succeeded without a warning in our drivers or the IOMMU code, and the
packages are published.
[W05](../status.md#watch-w05) has the publication and build state of all three.

Two things are new in the 7.4 package
([package record](../packaging/ppa/kernel-rewrite-alpha-7.4/README.md)):

- Armbian's 7.4 layer adds an IOMMU recovery step, which also runs when our drivers
  restore an IOMMU after a core reset.
- [Android binder is gone](#linux-74-has-no-c-binder).

## Linux 7.4 has no C binder

Binder is how Android processes call each other. A normal desktop does not use it; only
Android in a container does (Waydroid, Anbox, redroid). None of those is installed on the
board, and no binder device is set up.

Linux 6.18 and 7.3 have a C and a Rust version of the driver. 7.4 removed the C one, so our
6.18 kernels have binder, and the 7.4 alpha and the maxline 7.4 kernels do not.

`CONFIG_RUST` was never turned off on purpose. Kbuild offers it only if it finds `rustc` and
`bindgen`, and no package here lists them as build dependencies, so it stays off silently.

To get binder back on 7.4 (not tried):

- Add `rustc`, `rust-src` and `bindgen` to the build dependencies. 7.4 wants Rust 1.85 on
  arm64, and Resolute has 1.93.
- Set `CONFIG_RUST` and `CONFIG_ANDROID_BINDER_IPC_RUST`.
- KASAN kernels cannot have it as they are: with GCC, `CONFIG_RUST` and `CONFIG_KASAN`
  exclude each other.

The other Rust driver that matters to this board is Tyr, for Mali GPUs like the RK3588's. In
7.4 its own help text still says that it may not be functional.

## Verification gate

1. Done on 2026-12-30: Launchpad built all three sources without a warning in
   `drivers/video/rockchip/` and `drivers/iommu/`.
2. On the board, boot the 6.18 alpha: 112 + 155 KUnit, then the conformance run.
   The new KUnit case has run nowhere yet.
3. Boot the 6.18.71 forward port and run the production conformance set.
4. For 7.4, boot the alpha with a recovery kernel installed, and start with AV1.
