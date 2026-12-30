# iommu/vsi: one probe error-code fix

One small correction to mainline's Verisilicon IOMMU driver,
`drivers/iommu/vsi-iommu.c`. Unlike most of [`patches/`](../README.md), it targets
**mainline itself**, not this project's forward port.

It was redone on 2026-12-30. In August this was a series of three:

| August patch | Now |
|---|---|
| `0001` propagate the register mapping error | **Kept**, with a corrected message. The old one said that `-EPROBE_DEFER` was lost. The helper never returns that; it returns `-EINVAL`, `-EBUSY` or `-ENOMEM`. |
| `0002` unwind the clocks when there is no interrupt | **Dropped.** Linux 7.4 has the same fix by another author, `807bf13083be8`. |
| `0003` check that the DMA mask was applied | **Dropped, it fixed nothing.** The old message said the driver might go on with a wider mask. A platform device starts with a 32-bit mask, and setting one of 32 bits or more cannot fail (`dma_direct_supported()`, `Documentation/core-api/dma-api-howto.rst`). Only under Xen could it be refused. |

The old files are in this repository's history before 2026-12-30, and the old commits on
the local branch `backup/iommu-vsi-probe-fixes-20260802`.

| Field | Value |
|-------|-------|
| Target tree | IOMMU subsystem, `git://git.kernel.org/pub/scm/linux/kernel/git/iommu/linux.git` |
| Base | `iommu/next` @ `3fa8ec2639bf2` (2026-12-18, Linux 7.4-rc7) |
| Prepared branch | `iommu-vsi-probe-fixes` in `../rock-5b/kernel/linux-iommu-vsi-fixes` |
| Prepared commit | `a15d5f3bb80b3` |
| Author | `Yi Ding <yi.s.ding@gmail.com>` |
| Sign-off | **Missing on purpose.** Only the submitter may add it; see [Before sending](#before-sending) |
| Fixes target | `917ace84b770 ("iommu: Add verisilicon IOMMU driver")` |
| Tested | In a virtual machine, before and after. **Not on a board** |

## The defect

`vsi_iommu_probe()` turns every failure of `devm_platform_ioremap_resource()` into
`-ENOMEM`. A device without a register range, or with one that another driver owns, is then
reported as an allocation failure. The effect is small: only the error number is wrong, and
the helper itself already logs the real reason one line earlier.

## Validation

| Check | Result on 2026-12-30 |
|-------|--------|
| Device without `reg`, in QEMU | before: `failed with error -12`; after: `-22` (`-EINVAL`) |
| Device with the serial port's `reg`, which its driver owns | before: `failed with error -12`; after: `-16` (`-EBUSY`) |
| `make W=1 drivers/iommu/vsi-iommu.o`, native arm64 | No warnings |
| `checkpatch.pl --strict` | Only the missing `Signed-off-by:` |
| `git am` of the exported file on the base | Same tree as the prepared commit |

To repeat it: build `arm64` `allnoconfig` plus `ARCH_ROCKCHIP`, `VSI_IOMMU`, `PM` and the
PL011 console, and boot it in QEMU's `virt` machine with a `verisilicon,iommu-1.2` node
added to its device tree. Leave `reg` out for the first case, and give it the range of the
serial port for the second. Do not give such a node a free `reg` and an interrupt: the
driver would then drive an IOMMU that is not there. The idea is from
[the test-design finding](../../../findings/2026-08-02-driver-probe-error-path-test-design.md).

## Overlap with other posted patches

Checked on 2026-12-30 in the archive of `iommu@lists.linux.dev`. Nobody has posted this fix.
[A patch that deasserts the reset lines on probe](https://lore.kernel.org/linux-iommu/20261206-hantro-robust-v4-12-b99d33a5ec6d@gmail.com/)
(v4, 2026-12-06) adds code a few lines below in the same function. The two do not depend on each
other.

## Before sending

1. Read the patch, and check that you can defend it. The text below its `---` line says how AI
   was used; correct it if it is not true for you. Upstream wants that text since it
   [dropped the `Assisted-by:` tag](../../../findings/2026-08-02-mainline-tool-assisted-contribution-policy.md)
   in October.
2. Rebase onto the current `iommu/next`, or onto the first release candidate of the next
   kernel if the merge window has just closed.
3. Add your sign-off with `git am -s`, or `git commit --amend -s` on the prepared branch.

```bash
git clone git://git.kernel.org/pub/scm/linux/kernel/git/iommu/linux.git
cd linux
git checkout 3fa8ec2639bf2
git am -s /path/to/rock-5b-ysp/kernel-drivers/patches/iommu-vsi-probe-fixes/0001-*.patch
```

Recipients, from `scripts/get_maintainer.pl` on 2026-12-30:

```text
Benjamin Gaignard <benjamin.gaignard@collabora.com>   # VERISILICON IOMMU DRIVER, and wrote the blamed commit
Joerg Roedel (AMD) <joro@8bytes.org>                  # IOMMU SUBSYSTEM
Will Deacon <will@kernel.org>                         # IOMMU SUBSYSTEM
Robin Murphy <robin.murphy@arm.com>                   # IOMMU SUBSYSTEM reviewer
iommu@lists.linux.dev
```

Add `linux-kernel@vger.kernel.org`, as is usual. The script also prints `joerg.roedel@amd.com`, from an old signature. Leave it out.
`linux-rockchip@lists.infradead.org` is optional but reasonable, since the RK3588 is the only
user in the tree.

## We already carry the fix

Mainline's driver and the copy in our forward port both come from Collabora's `rockchip-3588`
tree. `rk3588-fwport-0005` already returns `PTR_ERR()` here, unwinds the clocks and checks the
DMA mask, without mentioning it in its message. See
[the convergence finding](../../../findings/2026-08-02-vsi-iommu-mainline-convergence-and-resync-collision.md)
for what that means at the next resync.
