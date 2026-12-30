# RGA rewrite reconciliation with Rockchip 5.10

> Scope: the RGA changes that Rockchip made on its `develop-5.10` branch after the 6.1 and 6.6
> branches split off, and what the clean-room rewrite took from them
>
> Date: 2026-07-17; shortened 2026-12-29 for the code as it is
>
> Trust: SOURCE-INSPECTED; the librga suite passed on the board on 2026-12-28, before the
> refactor of 2026-12-29; the special cases listed at the end are untested

**Result.** Five groups of changes were needed and are in the rewrite. They could not be
cherry-picked, because the rewrite is built differently. Several other fixes of the branch were
already covered, or concern modes that the rewrite refuses.

## Scope and source pins

| Role | Revision |
|------|----------|
| Newest Rockchip RGA donor examined | `rockchip-linux/kernel develop-5.10@bfa51d2ab08140d1309afc9a9fe0fc2878cee35a` |
| First version in the rewrite | `rk3588-rewrite-6.18@0d71ded1690c`, `rk3588-rewrite-mainline@32696e87c9c7` |
| Rewrite source today | `drivers/video/rockchip/rga-rewrite/` |

Why the 5.10 branch has newer RGA work than 6.1 and 6.6 is explained in the
[comparison of the branches](../../docs/bsp-6.1-6.6-comparison.md).

## What was taken

| 5.10 change | Where it is in the rewrite |
|---|---|
| RGA3 needs its logic clock forced on at low voltage (`561aab30f22b`) | `rga3.c`, at each start |
| RGA2 must not reset itself after a job at low voltage (`718fad971319`) | `rga2.c`: no `AUTO_RST`; the driver resets the engine before each start |
| RGA2 reports commands it cannot parse (`ae8e8c4da037`) | `rga2.c`: the job ends at once with `-EACCES`; `rga2_config_error_count` and `rga2_last_parse_status` in debugfs |
| User buffers that begin or end inside a cache line (`a4afb82d881c`, `6a74aeec3409`, `31aa12084e3b`) | `rga_userptr.c`: the engine gets a copy of the first and last page |
| librga sets `full_csc.flag` for RGB to BT.709 limited, which RGA3 converts by itself (`b5061ad9d83f`) | `rga3_validate.c` accepts exactly this case and ignores the coefficients |

### The copies of boundary pages

This is the one that needs an explanation. Cache maintenance works on whole cache lines. If a
user buffer begins in the middle of a line, the bytes before it belong to somebody else, who
may be writing them at this moment. So the engine gets a page of its own there. Before the run
the driver copies the active bytes in; afterwards it copies back only what the engine changed.

Rockchip replaces the page in the import. The rewrite does not, because an import can be used by
several jobs at once. The copies belong to the mapping of one run (`struct rk_rga_userptr_view`), and
an import never changes. When the DMA API cannot give one gapless range, the driver maps the
pages itself ([RGA userptr and IOMMU](userptr-iommu.md)); the copies work the same way there.

## Changes the rewrite already covers

These donor changes are important regression oracles, but they do not require a
new implementation transplant.

| 5.10 change | Why no rewrite port is needed |
|-------------|-------------------------------|
| Acquire fence already signaled (`f7643d9a9d22`) | `rga_fence.c` waits for one fence after the other with one callback, and handles a fence that has already signalled. |
| Failed multi-task submit leak (`3727985456c1`) | A job owns all it needs, and one function gives it back when creation fails. |
| Reject discontinuous DMA IOVAs (`f2f903866ece`) | dma-bufs fail closed unless they form one safe span; driver-owned userptr pages use contiguous-IOMMU Route B when normal DMA mapping fragments the IOVA. |
| Bilinear scale-down guard (`864c7565ca65`) | `rk_rga2_plan_bilinear_down()` in `rga2_validate.c` works the coefficient out for the size of the source window. |
| Correct R2Y bit shift (`e519206d10d9`) | The rewrite decodes R2Y from `yuv2rgb_mode >> 2` and has emission tests for that representation. |
| LUT/update-palette validation (`56de3c1ee427`) | The rewrite checks the palette command on its own terms. |
| Sequential request correctness (`02e0554b1e66`) | The rewrite starts a task only after the one before it has ended, so dependent tasks cannot run at the same time. |

The last row leaves a performance distinction: unflagged independent BSP tasks
can fan out across cores, while the rewrite serializes them too. A later
optimization may preserve the current serial path for
`IM_JOB_FLAGS_EXEC_SEQUENTIAL` and split unflagged requests into independently
owned jobs. Alternatively, RGA3 hardware command batching could reduce
per-command IRQ and power overhead for flagged requests. Either design needs
new release-fence aggregation, cancellation, error, and mixed-RGA2/RGA3 rules;
it is not a prerequisite for semantic correctness.

## Changes that become necessary only with new features

### Prefetch of RGA2's own MMU

`e78e66240ba6` corrects the thresholds for prefetch in the MMU inside RGA2. The rewrite uses that
MMU for memory with gaps (`rga2_mmu.c`) but does not turn prefetch on. Whoever turns it on needs
this fix.

### RGA2 tile4x4 input

Commit `c2df109b01ad` zeros secondary input bases for tile4x4. The rewrite
currently rejects non-raster RGA2 sources, so it cannot reach the affected
command shape. Treat this fix as mandatory in the same change that introduces
RGA2 tile4x4 input.

### Formats, compression, secure mode, and extra SoCs

The 5.10 RKCFA/Y1/RGBA1010102/YUV101010/full-CSC-10-bit work and AFBC32x8
expansion are feature additions, not fixes to a rewrite path that claims to
support them. The rewrite deliberately targets RK3588 RGA2E/RGA3 and rejects
RGA2-Pro RFBC64x4/AFBC32x8 modes. Keep those boundaries explicit until a
current librga, FFmpeg, GStreamer, display, or NPU consumer demonstrates need.
RK3538/RK3572 match data is outside this target entirely.

## What is left to prove on the board

- that the two low-voltage settings hold under load and across suspend and resume;
- that a command RGA2 cannot parse ends the job at once and the next one works;
- that bytes around an unaligned user buffer survive, on both mapping paths
  ([`iommu-machinery-fuzz.sh`](../../tests/iommu-machinery-fuzz.sh) checks this);
- that the forced-RGA3 conversion to BT.709 limited is right to the pixel.
