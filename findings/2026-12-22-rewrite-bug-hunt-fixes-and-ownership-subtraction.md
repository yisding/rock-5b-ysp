# Second rewrite review: 26 defects fixed on both lines, with less code; the RGA3 changes need the board first

> Scope: clean-room rewrite MPP and RGA drivers (status track 4)
> Source: `rk3588-rewrite-6.18@5258a8dc1666` on `v6.18.68` and
> `rk3588-rewrite-mainline@c4ab6912a89a` on `v7.4-rc3`: six commits on top of
> `1197604321b6` / `dd79c1db9003`, byte-identical driver files
> Date: 2026-12-22
> Trust: SOURCE-INSPECTED against the vendor driver, librga and libmpp;
> COMPILE-VERIFIED; MEASURED only as KUnit in a KVM guest. Nothing here has run
> on the board.

> **Updated 2026-12-23 by** [the third review](2026-12-23-rewrite-third-review-iotlb-and-overlay-placement.md):
> it fixes a defect introduced here (a soft-CCU decoder core stayed disconnected
> after an unbind) and the late-IOMMU-fault half of an open item below. Its tips
> replace the ones named here for the board run.

> **Updated 2026-12-28 by** [the first board run](2026-12-28-rewrite-6-18-alpha-first-board-boot-production-conformance.md).
> Items 1 to 3 of the gate below pass on the board in a build without sanitizers.
> The KASAN build and unbind under load are still open.

## Result

This pass read the open rows of the
[2026-12-20 defect register](2026-12-20-rewrite-driver-critique-recovery-ownership-rule-duplication.md#defect-register)
again and looked for defects it does not list, comparing codec programming and
RGA emission with the vendor driver. Most of what matters to a user was in the
second group: the register was built by reading the driver, and these come from
reading what userspace sends and what the vendor does with it.

### Wrong output reported as success

| Defect | Effect | Commit (6.18) |
|---|---|---|
| The encoder's source frame was cleaned from the CPU cache only when its fd was first mapped | Intermittently corrupt H.264/HEVC from a reused, CPU-written frame pool. The forward port fixed the same defect in `9330cc8f7857`, which measured 8 to 11 of 12 encodes below 35 dB | `415d4bdfeb8e` |
| A bitstream overflow was forgotten before the frame's DONE | A frame whose head was overwritten was accepted, and the core was not reset | `415d4bdfeb8e` |
| An RGA3 DONE after an error replaced the error | A failed blit succeeded and skipped the recovery reset | `1ac37a5b2ab3` |
| RGA3 raster output at a non-zero offset added the offset to the write base | The base ignores its low four bits, so output probably lands up to 15 bytes to the left | `5258a8dc1666` |
| In-place ROP with a 90/270° rotate tested the wrong rectangle (R4) | Source overwritten while it is read | `ddf0d6815450` |
| A compact 10-bit RGA2 crop could start between byte addresses (R3) | Shifted samples; now `EINVAL` | `ddf0d6815450` |
| The bilinear step was one too large at 2.5x, 3.5x and similar ratios | Breaks a rule the vendor calls a hardware requirement; pixel effect unmeasured | `1ac37a5b2ab3` |

### Requests librga builds that were refused

`imquantize()`; alpha blends and in-place copies onto RGB565; fills of BT.709
YUV; a palette upload inside a task list. All in `1ac37a5b2ab3`. The common
cause is one rule written several times: seven validators each decided "is this
rotated" from raw fields librga leaves at 1.0, and three places each decided
what a zero fence fd means.

### Hangs, stranded work and lifetime

| Defect | Commit (6.18) |
|---|---|
| Slice mode never delivered a last-slice record when a frame ended in an error, so userspace took the next frame's slices | `415d4bdfeb8e` |
| One refused job ended its whole batch and left earlier jobs' completions unread, offsetting the session's stream | `934737539598` |
| Unbinding the encoder coordinator during an encode retried forever | `934737539598` |
| Unbind and shutdown reset a soft-CCU decoder core without the coordinator bracket | `934737539598` |
| One quarantined core blocked the unbind of every MPP device (M2) | `507e184024bc` |
| An activation could be used after its last reference was dropped (M6, hard CCU only) | `507e184024bc` |
| The encoder thread read registers after recovery had gated the clocks (M11) | `507e184024bc` |
| A restarted ioctl repeated `TRANS_FD_TO_IOVA`, `RELEASE_FD` or `RESET_SESSION` (M12) | `507e184024bc` |
| RGA dispatch used the core after giving away its only reference (R9) | `ddf0d6815450` |
| A failed RGA reroute stranded every job queued behind it | `ddf0d6815450` |
| A synchronous blit could not be killed while its core was stuck (R8, in part) | `ddf0d6815450` |
| A restarted blit looked up acquire fds the driver had already closed (R10) | `ddf0d6815450` |
| A USERPTR job RGA2 could not map failed instead of moving to RGA3 | `1ac37a5b2ab3` |

On equal load the scheduler kept whichever core probed first, which on this
board is RGA2. One recorded GStreamer run started 1,278 jobs on RGA2 and none on
RGA3. It now prefers RGA3 (`5258a8dc1666`).

### Less code

Most of these are fixed by removing a copy or a mechanism:

- The activation reclaim step is gone. It took two mutexes on every reference
  drop, set a state nothing depended on, and contained the M6 race.
- Eleven fields and two states that nothing read are gone (M8).
- One helper each now decides: same raster surface, not rotated, feature flags
  without librga's dither bit, no fence, how to stop a job's core, and the
  transition into quarantine.
- RGA3 output offsets use the overlay path the driver already had, so the
  offset arithmetic in the write emitter is deleted.
- `rk_mpp_execute_jobs()` is two loops over two helpers.

Production code is 74 lines shorter in total (MPP +7, RGA −81), with the fixes
included. The ownership audit falls from 2,328 signals to 2,235 per tree.

## Withdrawn

M13 (late `TRANS_FD_TO_IOVA` errors leave mappings on the session) is not a
defect. The mappings are the session's import cache, `ABI.rst` documents that
they stay, and the vendor driver does the same.

## Still open

- **M1, M3, M4, M7, R7, R13**, and the rest of R8: they need a board
  measurement or an owner decision (D2, D3) from the
  [consolidation plan](../kernel-drivers/docs/rewrite-consolidation-plan.md#decisions-for-the-owner).
  M10 and M14 go with hard CCU (D1); R5 waits for D5.
- **R6**: a read-only source mapping still fails with `EFAULT`. The fix changes
  what the driver may copy back into pinned pages, so it needs its own change.
- **R11, R12, R14, R15**: not touched.
- **New: no engine-level stop before a reset.** `ABI.rst` said no core has one.
  The vendor runs a safe clear on RKVENC2 (`rkvenc_soft_reset()`) and a soft
  reset on RKVDEC2 before pulsing the reset lines, so the rewrite may reset an
  engine with transactions outstanding. The text is corrected; the sequence is
  not added, because recovery has to be observed on the board before it changes.
- **New: a job between the scheduler and the hardware can fail for a passing
  reason.** A late AV1 IOMMU fault gives the next frame `-EBUSY`, and a suspend
  in that window gives it `-ENODEV`. Requeueing needs a guaranteed later wakeup,
  or it turns one failed frame into a stuck queue.

## Evidence

- KUnit in the KVM guest: 111 MPP + 159 RGA pass on both lines with lockdep and
  debug objects alive, and again under generic KASAN on 6.18. Every commit of
  the series passes on its own.
- Twelve of the fixes were undone together in a scratch copy, and each one's
  own case failed.
- `rewrite-build-gate.sh all` with the `normal`, `kunit-run`, `test-disabled`
  and `memory` profiles: every profile passes on
  both lines. `test-disabled` is the release configuration of the drivers.

## Boundary

- No board result exists for anything here. The green KASAN conformance runs
  belong to earlier tips.
- `5258a8dc1666` changes which core runs ordinary requests and how RGA3 places
  output. KUnit checks command words, not pixels. It is last in the series so it
  can be reverted alone.
- No KUnit case covers the source cache clean, the overflow latch, the dispatch
  reference, the killable wait, the unbind paths or the USERPTR reroute. Those
  rest on reading.
- The claim that RGA3 ignores the low base bits was measured on read windows
  only (2026-12-17). For writes it is inferred from the vendor's refusal to use
  an offset there.
- Hard-CCU start and resend logic was not reviewed.

## Verification gate

Build `rewrite-debug` from `5258a8dc1666`, boot it, and require 111 + 159 KUnit.
Then, in this order:

1. the default conformance set, checking that `started_rga3_core*` now moves and
   that H.264/HEVC/VP9/AV1 decode stays bit-exact;
2. an RGA3 copy to destination x offsets 2, 8, 16 and 100, for RGBA and NV12,
   compared byte for byte with the forward port;
3. repeated fixed-QP encodes from a reused CPU-written pool without
   `DMA_BUF_IOCTL_SYNC`: every bitstream must be identical;
4. unbind of `rkvenc-ccu` and of one RKVDEC2 core under load.
