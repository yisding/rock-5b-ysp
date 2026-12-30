# Third rewrite review: 19 defects fixed on both lines; stale IOMMU translations and misplaced overlays lead the list

> Scope: clean-room rewrite MPP and RGA drivers and the Rockchip IOMMU provider
> (status track 4)
> Source: `rk3588-rewrite-6.18@6346124be84b` on `v6.18.68` and
> `rk3588-rewrite-mainline@955e3e80e219` on `v7.4-rc3`: nine commits on top of
> `5258a8dc1666` / `c4ab6912a89a`, byte-identical driver files
> Date: 2026-12-23
> Trust: SOURCE-INSPECTED against the vendor driver, librga, libmpp and
> ffmpeg-rockchip; COMPILE-VERIFIED; MEASURED only as KUnit in a KVM guest.
> Nothing here has run on the board.

> **Updated 2026-12-28 by** [the first board run](2026-12-28-rewrite-6-18-alpha-first-board-boot-production-conformance.md).
> Items 1 to 3 of the gate below pass on the board, with the limits listed there,
> in a build without sanitizers. The KASAN build and unbind under load are still
> open.

## Result

The [second review](2026-12-22-rewrite-bug-hunt-fixes-and-ownership-subtraction.md)
compared the drivers with what userspace sends. This one split both drivers into
six slices, read each in full, and checked every report against the source
before changing anything. One defect was introduced by the second review. A
fresh reader then went through the resulting diff and found three problems in
it, which are fixed in the same commits (see
[Second reading](#second-reading-of-the-diff)).

### Wrong output, or a fault that is not the job's own

| Defect | Effect | Commit (6.18) |
|---|---|---|
| `rockchip-iommu.c` skipped a TLB zap when the IOMMU was powered but had no user | A core that resumes before its IOMMU suspends keeps translating through replaced mappings. MPP maps buffers before it powers a core, and an encoder start does not flush | `fbe518fa7995` |
| An RGA3 blend of two images into a third ignored a destination offset for the bottom image | ffmpeg's `overlay_rkrga` and librga's blend demos: bottom image at the origin, top image cut off, output too small | `d06c69af9f68` |
| USERPTR sources were mapped for writing | Bounce and boundary copies of a source were written back over newer data | `b10967c355ae` |
| The encoder's OSD bitmaps were not cleaned from the CPU cache | Stale lines in an overlay that is redrawn for each frame | `7230fe7e0583` |
| A YVYU 4:2:2 destination set a swap bit the vendor sets only for reading | Wrong channel order on RGA2 | `b573acf08150` |
| A palette upload did not program the table's geometry | The table may load incompletely; the vendor always programs it | `b573acf08150` |
| RGBA/BGRA 5551 and 4444 were accepted as RGA2 sources | The read side has only the alpha-first layouts; now `EOPNOTSUPP` | `b573acf08150` |
| A packed 4:2:2 window could start inside a macropixel (R15, in part) | Chroma from the wrong pixel pair; now `EINVAL` | `b573acf08150` |

The IOMMU gap has been met twice before and handled in the drivers. An
[RGA USERPTR fault](2026-08-06-rewrite-rga-userptr-map-before-power-iommu-fault.md)
was traced to it, and RGA has mapped only after power-up since. The
[Main10 soft-CCU failure](2026-07-31-rewrite-soft-ccu-iotlb-closes-vaapi-main10-packetized-failure.md)
fits it, and the decoder has flushed the TLB at every soft-CCU start since. Both
measures stay. Whether they are still needed is a board question.

### Requests that were refused or failed

| Defect | Commit (6.18) |
|---|---|
| H.265 frames with several tiles and no reconstruction output: libmpp sends an offset for an empty register, and the driver refused the frame | `7230fe7e0583` |
| A full slice FIFO dropped records, sometimes the final one, and returned `EOVERFLOW`, which libmpp does not handle | `9dec9d45c07c` |
| Any signal during a synchronous blit with a pending acquire fence failed the blit | `6346124be84b` |
| Overlapping USERPTR channels were refused anywhere in a request, also between tasks that run in turn | `b10967c355ae` |

### Races and unbind

| Defect | Commit (6.18) |
|---|---|
| The expiry of a finished job's watchdog could take the next job's reference and reset a healthy core (MPP and RGA, counted as two) | `db901aa56da7`, `6346124be84b` |
| An IOMMU fault that arrived after a core's last job failed the next job with `EBUSY` | `db901aa56da7` |
| A debug event read the job's core without a reference | `db901aa56da7` |
| A soft-CCU decoder core was left disconnected after an unbind, so a rebind started it that way. Introduced by the second review | `a9d3ac5bc556` |
| Unbinding one encoder or soft-CCU decoder core aborted its siblings' jobs | `a9d3ac5bc556` |
| A cluster rebuild cleared the coordinator while a sibling could be starting a job (M10, which the register had filed as hard CCU only) | `a9d3ac5bc556` |

### Less mechanism

The slice overflow flag, the separate acquire-fence wait, the restart fix-up
added for R10, the RGA `RECLAIMABLE` state and two unread mapping fields are
gone. One helper now decides the mapping direction for DMA-BUF and USERPTR.

## Decisions worth knowing

- **Which image is at the bottom of an RGA3 blend.** RGA3 writes the bottom
  layer's whole window from the surface origin. With a destination offset, that
  layer is therefore read from as far above and left of its own window. It needs
  the destination's size and at least its offset, by a multiple of four pixels.
  The driver takes the image the blend mode puts underneath, else the other one,
  else it refuses with `EOPNOTSUPP`.
- **This differs from the vendor in two ways.** The vendor swaps the layers on a
  size comparison, and always reads from the image's origin. A decoder's AFBC
  picture starts 4 lines down (8 for AVS2), so `overlay_rkrga` with AFBC input
  shifts the video by those lines there; the rewrite keeps them. And when both
  images qualify under `SRC_OVER`, the vendor puts the source at the bottom. The
  rewrite keeps the pattern there, so the source's global alpha fades the source,
  as it already does without an offset.
- **The area above and to the left of the window is rewritten** from the bottom
  image. The hardware offers nothing else, the vendor does the same, and
  `ABI.rst` now says so.
- **Global alphas do not move when the layers swap.** This is the vendor's
  behaviour, and `overlay_rkrga`'s `alpha` option depends on it. All paired blend
  modes swap; the vendor swaps only the first four.
- **A synchronous blit that waits for a fence ignores ordinary signals.** The
  request is consumed by then and cannot be restarted. Only a fatal signal ends
  the wait. It can be frozen, so a stuck fence does not block a system suspend.

## Second reading of the diff

| Problem in the first version | Now |
|---|---|
| The bottom image had to have exactly the destination's window. An AFBC source is 4 lines off, so the overlay's scratch canvas went to the bottom instead and would have overwritten the picture above and left of the overlay | The blend mode picks the image, and the extra offset is kept |
| The new fence wait could not be frozen, so a late fence would have made a system suspend fail | Freezable |
| A job refused for a late IOMMU fault was submitted twice, which could replace its error code | The fault worker is flushed before the only submit |

## Still open

- **RGA2 bounce buffers and boundary pages.** Two reports say a destination that
  shares a cache line or page with data the CPU changes during the job can lose
  that change on copy-back. Not settled by reading; it needs the board.
- **R6**: a read-only source mapping still fails with `EFAULT`. The write-back
  that blocked this is gone, so it is now a small change of its own.
- **A suspend between the scheduler and the hardware** still fails one job with
  `ENODEV`. The late-fault half of that row is fixed.
- **M4, M7, R7**: owner decisions, unchanged. **M1, M3, R11, R13, R14**, the rest
  of **R8** and **R15** (CSC mode), **R5** and **R12**: not touched.
  *Later that day the [reduction](2026-12-23-rewrite-drivers-reduced-vm-checked.md)
  fixed R12, part of R5, and the copy-back of boundary pages. Bounce buffers are
  still open.*
- **In-place blends of three images** are refused; the vendor turns them into a
  two-image blend.
- **No engine-level stop before a reset**, as in the second review.

## Evidence

All results are for the final commits.

- `rewrite-build-gate.sh` with the `normal`, `kunit-run`, `test-disabled` and
  `memory` profiles passes on `6346124be84b` and `955e3e80e219`: source audits, KUnit
  manifest (111 + 159), both IOMMU providers, both driver objects and the ROCK 5B
  DTB, with no compiler warning.
- KUnit in a KVM guest passes 111 + 159 on both lines with no kernel report, and
  once more on 6.18 with KASAN.
- The package composite `848d79eb8afc` carries the same delta as the branch. It
  passes 111 + 159 KUnit, and its drivers build with the package config without a
  warning.
- Each of the eight driver commits passes a compiler syntax check by itself, on
  6.18. The IOMMU commit was built only as part of the tips.
- `checkpatch.pl` reports no error. Its only code warning is a memory barrier
  without a comment; the comment is directly above it.
- The source audits needed one rule changed: the scheduler's submit must now be
  preceded by the fault-worker flush. The `RECLAIMABLE` state and the overflow
  flag left their rules. All other baseline changes are rows for the edited lines.
- No KUnit case was added or removed. New assertions in existing cases cover the
  blend layout (including an AFBC offset and both layer orders), USERPTR
  direction and overlap, the slice FIFO, the watchdog, the soft-CCU reconnect,
  empty address registers, the YVYU bit, palette geometry and 4:2:2 evenness.

## Boundary

- No board result exists for anything here, or for the second review. The green
  KASAN conformance runs belong to earlier tips.
- KUnit checks command words, not pixels. The YVYU bit and the palette geometry
  rest on the vendor driver being right. The blend layout rests on it too, except
  for the AFBC read offset, which has no reference to compare with.
- No KUnit case covers the IOMMU change, the OSD clean, the fault-worker
  flush, the remove path or the debug-event lock. Those rest on reading.
- No encoder failure has been traced to the IOMMU gap. That it is exposed is
  read from the code.
- Hard-CCU start and resend logic was read but not changed.

## Verification gate

Build `rewrite-debug` from `6346124be84b`, boot it, and require 111 + 159 KUnit.
Then run the [second review's gate](2026-12-22-rewrite-bug-hunt-fixes-and-ownership-subtraction.md#verification-gate),
which this tip includes, and add:

1. `overlay_rkrga` with a small image at x=64, y=32 on NV12 and RGBA, compared
   with the forward port inside and outside the window; then the same with
   `-afbc on` for the video, compared with the raster result, since the forward
   port shifts that picture;
2. a USERPTR source whose edges the CPU keeps writing while blits run: no write
   may be lost;
3. encodes that map fresh buffers after short idle gaps, so that the core
   suspends and resumes between frames: no IOMMU fault and no corrupt frame;
4. unbind and rebind of one RKVDEC2 core while the other decodes: the other
   stream stays bit-exact and the rebound core takes jobs again.
