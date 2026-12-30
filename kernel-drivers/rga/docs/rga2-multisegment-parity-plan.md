# RGA2 discontinuous DMA-BUF and USERPTR parity plan

RGA2 reaches memory with gaps through page tables of its own MMU, which the driver builds
for each run. The BSP and the forward port always did this. The rewrite does it since
2026-07-31. This page says how, and what is still to be proved on the board.

> **Status (2026-12-29):** implemented in the code. A run of copies between scattered
> user buffers passed on both RGA engines on the board on 2026-12-19
> ([finding](../../../findings/2026-12-17-rewrite-rga2-scattered-userptr-fuzz-crashes-board.md#refusal-run)),
> and the required librga suite on 2026-12-28
> ([finding](../../../findings/2026-12-28-rewrite-6-18-alpha-first-board-boot-production-conformance.md)).
> The driver was refactored after that and has not run on the board since. The
> [completion gate](#completion-gate) below is not closed.

The contract behind it and the failure that started it are in
[the multi-segment memory finding](../../../findings/2026-07-31-rga-userptr-dmabuf-multisegment-contracts.md)
and [the system-heap finding](../../../findings/2026-07-31-rga-rewrite-multisg-dmabuf-cma-einval.md).

## Definition of RGA2 parity

This plan calls RGA2 mapping support at parity when all of the following are
true:

1. A normal system-heap DMA-BUF can run on RGA2 regardless of whether its
   selected-core attachment maps as one or several DMA segments.
2. The driver consumes only the mapped DMA view supplied for the selected RGA2
   device. It does not remap `sg_page()` behind an exporter-owned attachment.
3. The existing one-segment direct-address path remains the fast path.
4. When an RGA2 mapping requires the internal MMU, source, destination,
   pattern/source1, and palette/else channels receive correct page-table bases
   and virtual byte offsets.
5. Multiple image planes backed by either one DMA-BUF or separate DMA-BUFs are
   composed into the one page-table address space available to that hardware
   channel.
6. RGA2 USERPTR mappings use the same mapped-DMA-to-page-table mechanism. A
   32-bit RGA2 DMA mapping may therefore use SWIOTLB addresses for pages above
   4 GiB, with normal DMA unmap/copyback semantics.
7. Abort, timeout, core removal, session close, and every partial failure leave
   no attachment, mapping, coherent page table, hardware reference, or active
   counter behind.
8. Forced-RGA2 system-heap and USERPTR cases are content-exact and warning-free
   under the rewrite's normal KASAN/DMA-API/lockdep validation profile.

Parity does not mean that RGA2 must accept every possible exporter mapping. A
mapping whose logical discontinuity occurs inside a 4 KiB RGA-MMU page cannot
be represented without copying. It must fail with a precise `-EOPNOTSUPP` and
remain eligible for another core when the request did not force RGA2.

## Non-goals for this phase

- Do not add an RGA3 synthetic-IOMMU mapping for DMA-BUF attachments.
- Do not reuse the USERPTR Route-B helper on exporter-owned SG tables.
- Do not change RGA3's current single-safe-span admission rule.
- Do not promise support for exporter-specific staging, moving attachments, or
  sub-page discontinuities that the public DMA-BUF mapping does not make safe
  to reinterpret.
- Do not fold the still-unlocalized CMA `EINVAL` into this patch set unless a
  new trace proves that it shares the RGA2 mapping path.
- Do not broaden the rewrite's mixed DMA-BUF/USERPTR alias policy as part of
  this work.

## Donor contract to preserve

The BSP/forward-port RGA2 path supplies the useful model:

```text
DMA-BUF attachment or USERPTR SG table
  -> DMA-map against the executing RGA2 device
  -> mapped DMA segments, including any SWIOTLB addresses
  -> one 32-bit PTE per RGA-MMU virtual page
  -> DMA-visible page-table allocation
  -> RGA2 channel MMU base + virtual byte offsets
```

The donor's `rga_mm_sgt_to_page_table()` selects `sg_dma_address()` for
per-job RGA2 mappings. That point is essential: a page above 4 GiB may have a
valid below-4-GiB SWIOTLB DMA address even though `sg_phys()` cannot be encoded
in an RGA2 PTE. The data mapping must stay alive until hardware completion so
DMA synchronization and destination copyback still target the mapping that RGA
actually used.

The donor command encoding is also concrete:

| Command offset | Meaning |
|---|---|
| `0x06c` | Per-channel MMU enable/control nibbles |
| `0x070` | Source0 page-table DMA base, shifted right by four |
| `0x074` | Source1 page-table DMA base, shifted right by four |
| `0x078` | Destination page-table DMA base, shifted right by four |
| `0x07c` | Else/palette page-table DMA base, shifted right by four |

These five words already fit the rewrite's 32-word RGA2 command buffer. Port
the donor bit meanings and base encoding explicitly; do not infer them from
the userspace `mmu_flag`, which is import provenance before materialization and
not proof that the selected job mapping needs the internal MMU.

## How it is built

The code is in `rga2_mmu.c` (tables), `rga_map.c` (mapping of a buffer for a run) and
`rga2_emit.c` (command words).

1. **An import has no device address.** It keeps the dma-buf or the pinned pages. The buffer is
   mapped when a run starts on a chosen core, with the direction that the run needs, and stays
   mapped until the engine has stopped. This matters for memory above 4 GiB: the DMA API gives
   RGA2 a bounce buffer, and unmapping copies the result back.
2. **One table per channel, not per buffer.** RGA2 has four channels: source, second source or
   pattern, destination, and palette. The planes of an image can lie in different dma-bufs, so
   the table of a channel is put together from all of them. The planes then have offsets inside
   that one table.
3. **Direct addresses stay the fast path.** If the pieces of a buffer follow each other without a
   gap, no table is needed.
4. **Gaps must be page-sized.** A table entry names a 4 KiB page. A gap inside a page cannot be
   expressed and gives `-EOPNOTSUPP`. The definition above also wants the task to stay possible on
   another core; that is missing, because only `-EIO` leads to a second try (point 7).
5. **Guard entries.** Each table begins and ends with entries that point to sink pages. An access
   that strays outside the image hits them, and the driver looks at them after each run
   (`rga2_mmu_sink_hit_count`).
6. **A run gives everything back in one place**, `rk_rga_run_end()`: first the tables, then the
   mappings. That holds for success, error, timeout, abort and a run that failed half way.
7. **RGA3 as a second chance.** If mapping for RGA2 fails with `-EIO`, the task is offered to RGA3
   once (`dmabuf_rga2_reroute_count`).

The KUnit suites `rk_rga_rewrite_rga2_mmu`, `rk_rga_rewrite_map` and `rk_rga_rewrite_rga2_emit`
cover building the tables, gaps, offsets, limits and the four channels.

## On-hardware verification

Extend [`rga-core-match-test`](../../tests/rga-core-match-test.cpp) or add a
narrow sibling so every case records the requested and selected core, heap,
role, `orig_nents`, mapped `nents`, direct/MMU route, PTE count, errno, and byte
comparison.

Run the following forced on RGA2, first at a normal 352x352 RGBA size and then
at the 64/68-pixel scheduler boundary:

| Source | Destination | Required result |
|---|---|---|
| system heap | system heap | content-exact, including captures with `nents > 1` |
| system heap | CMA heap | content-exact source-table path |
| CMA heap | system heap | content-exact destination-table/copyback path |
| CMA heap | CMA heap | direct-address control remains content-exact |
| USERPTR | USERPTR | content-exact scattered-page path |
| above-4-GiB USERPTR | USERPTR and inverse | content-exact when SWIOTLB can map it; precise clean failure when bounded resources cannot |

Repeat the DMA-BUF matrix for single-plane RGBA, NV12, supported 10-bit
semi-planar formats, separate-plane imports, fill, palette, and a destination-
read/blend case. Run enough allocation churn and bounded memory pressure to
observe changing SG shapes rather than proving only one lucky allocation.

For every run require:

- selected-core evidence that RGA2 actually executed the job;
- matching counters, and no sink page hit;
- exact destination bytes under DMA-BUF CPU-access brackets;
- no DMA-direction warning, RGA2 MMU/bus/config error, timeout, KASAN report,
  lockdep report, or fatal journal line; and
- unchanged forced-RGA3 results for the same supported requests.

Then exercise timeout/abort, request cancellation, session close with queued
work, and RGA2 unbind/rebind while mappings exist. Finish with the maintained
librga, FFmpeg, GStreamer, mpv, ABI, recovery, booted-KUnit, and paired
forward-port/rewrite evidence gates.

## Counters

`dmabuf_rga2_map_failure_count`, `dmabuf_rga2_reroute_count`, `userptr_rga2_map_attempt_count`,
`userptr_rga2_map_failure_count`, `userptr_rga2_mmu_mapping_count`,
`userptr_rga2_mmu_prepare_failure_count` and `rga2_mmu_sink_hit_count` in
`/sys/kernel/debug/rk_rga_rewrite`. There is no counter for table-based runs of a dma-buf, so a
test has to look at the reported pieces of its buffer.

## Completion gate

RGA2 mapping parity is complete only when a booted debug kernel proves all of
the following on the same reviewed source/package identity:

1. forced-RGA2 system-heap jobs with measured multi-entry attachments are
   content-exact across source, destination, both-leg, multi-plane, and blend
   roles;
2. RGA2 scattered and above-4-GiB USERPTR controls are content-exact or hit only
   the documented bounded-resource failure;
3. direct CMA/single-span jobs remain on the direct path;
4. every success and injected lifecycle exit gives all tables and mappings
   back;
5. DMA-API debugging, KASAN, lockdep, RGA2 fault/status registers, and bounded
   journal scans stay clean; and
6. the full rewrite conformance and paired forward-port comparison remain
   green.

Only after this gate should work begin on a generic RGA3 response to genuinely
gapped exporter attachments. RGA2 parity removes the common non-IOMMU-core
failure without prejudging that separate ownership design.
