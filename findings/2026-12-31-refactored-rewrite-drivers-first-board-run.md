# Refactored rewrite drivers run on the board: conformance passes under KASAN, and overlapping decode frames are exact

> Scope: refactored clean-room rewrite MPP and RGA drivers (status track 4), first run on a ROCK 5B
> Source: branch `rewrite-arch-6.18` at `3a94f0ec108f` (on the fork: `655d10eb4f32`) on Linux 6.18.71, booted as
> `6.18.71-video-rewrite-kasan-rockchip64` (`P9377-Cad24`)
> Date: 2026-12-31
> Trust: MEASURED, BOOT-VERIFIED, KASAN-CLEAN; PARTIAL (one pause is unexplained; suspend, a
> release build, long runs and provoked timeouts or IOMMU faults are untested)

## Result

The [split and refactored drivers](2026-12-29-rewrite-drivers-split-and-refactored.md) work on
the board. This was a debug kernel with KASAN, lockdep and kmemleak, in one boot of about an hour.

| Check | Result |
|---|---|
| KUnit at boot | 337 of 337 (148 MPP, 189 RGA), none skipped |
| Cores | all there: two decoders, two encoders, AV1, RGA2, two RGA3, and both coordinators |
| [Conformance](../kernel-drivers/tests/conformance.md), the standard stages | pass, 9.5 minutes |
| Overlapping decode frames | exact |
| Kill and reset under load | 10 + 10 rounds pass |
| **Unbind and rebind under load**, a first for a rewrite driver on the board | 5 rounds on three cores pass |
| `ioctl-fuzz-kasan`, `recovery-stress` | pass |
| `iommu-stress` | **failed on a counter**; every copy and decode in it was right ([below](#the-failed-stage-was-a-counter)) |
| Overlay case of the FFmpeg suite (opt-in) | passes, first time on a rewrite kernel |
| Kernel log | no report from KASAN, lockdep, the IOMMU or the drivers; only the failures that the fuzzer injects on purpose |

At the end MPP had started 54,109 jobs, with no timeout, IOMMU fault or failed recovery counted
and no import left over. Lockdep was still on.

### Overlapping frames

The published driver sends one frame of a stream to the hardware at a time, because
[overlapping frames came out corrupted](2026-08-07-rewrite-mpp-same-session-dual-core-dispatch-race.md)
in August. The refactored one gives a buffer the same address on both decoder cores and has no such
limit. On the board:

- In two 1080p clips, H.264 and HEVC, 118 of 119 reference frames were produced by the other core.
  **None had a different address there.**
- All six clips, 1080p and 4K, equal software decoding.
- 80 decodes under load, 20 for each 1080p clip, had no wrong frame. In August 9 of 20 were wrong.
- The FFmpeg suite's own repeat test under load passed too.

So two addresses for one buffer were very likely the cause in August. That driver was not run again
with only this change, so it is not proven.

One 4K stream is faster, although this kernel has all the debug checks:

| Clip, 4K, median of 9 | One frame at a time, release kernel, 2026-12-28 | Overlapping, this debug kernel |
|---|---:|---:|
| H.264 | 164.8 fps | 297.8 fps |
| HEVC | 217.4 fps | 364.1 fps |

The same script measured both, with `mpi_dec_test` and the file already in memory. The load average was
16 in the older run and 9 in this one, so part of the gain may come from a quieter moment.

### Conformance compared with the published drivers

All 218 cases have the same status as in the
[run of the published drivers on 2026-12-28](2026-12-28-rewrite-6-18-alpha-first-board-boot-production-conformance.md).
Every required case passes: MPP 12, librga 31, GStreamer 103, FFmpeg 14. Sixteen optional cases pass
on neither: five demos are not there, one demo wants memory by physical address, and ten need a VP8
or JPEG encoder.

The pictures agree as well. All 29 librga outputs and all four from GStreamer are identical. Fourteen
outputs of the MPP and FFmpeg suites differ. They come from encoder runs, and the same ones differed
between earlier runs of the published driver.

### The failed stage was a counter

`iommu-stress` makes RGA map user memory the hard way ("route B": the driver reserves one range of
addresses and links the scattered pages into it). It compares two counters, attempts and successes,
and treats a difference as a failure. It saw 1,101 attempts and 830 successes.

Nothing had failed. The fuzzers inside passed 320 of 320, 320 of 320 and 576 of 576, without an IOMMU
fault, and decoding beside them was exact. The refactored driver counted the attempt when it
reserved the addresses, but the success only when it started the engine. In between it refuses jobs
whose address the engine cannot fetch, and the fuzzer sends many of those on purpose. Recomputing the
jobs from the fuzzer's seeds gives exactly 271 such refusals, which is the whole difference.

The published driver counts both at the same point, so the driver was wrong and not the test. It is
fixed on the branch in `395239395b91`. All 337 KUnit cases pass with the fix in a virtual machine,
under KASAN, but that machine has no IOMMU and cannot count a success. **The stage has not been
repeated on the board with the fix**, which needs a new kernel.

### One pause is unexplained

> **2027-01-01:** probably explained. Interrupt threads of RGA kept the driver off CPU 0 for most of a second
> ([finding](2027-01-01-rewrite-clock-started-before-the-hardware.md)).

Once, during the overlap test under load, both decoder cores had a job that took 1.16 s, in the
seconds around 22:34:47. Frames of that stream came up to 1.56 s apart. The output was right, and no
timeout was counted, although the limit is 500 ms.

It did not come back in 110 more decodes under load and 104 without. All decoder interrupts are
handled on CPU 0, so a stall of that CPU by the debug kernel would look like this. So would a lock held too
long in the driver. Neither is shown. A release build would tell whether the debug kernel is to blame.

## Boundary

- One board, one boot, one debug kernel, about an hour. Not a long run.
- **Not tested:** suspend and resume, a release build, KCSAN, provoked timeouts and IOMMU faults, a
  failed reset, hard CCU, and the 7.4 line. The speed above is for decoding only; short RGA copies
  were not timed.
- Unbind covered one RGA3, one decoder and one encoder core. RGA2, AV1 and the coordinators were
  left alone.
- The overlay case shows that the chain that faulted in August works with this driver. It was not run
  on the published one, where only a small overlay was tried by hand.
- Nothing was pushed or packaged at the time.

## Evidence and reproduction

- **Identity:** `uname -v` `#9`, `(g3a94f0ec108f)`; booted 2026-12-31 22:29; taint 262144 (KUnit only);
  configuration SHA-256 `a7517fc323584c3f217e96ea869882fe62ea985301f55a191ca2bb19e1244362`.
- **Scripts:** the conformance scripts came from the documentation branch `rewrite-arch-docs`
  (`286af44`), which has the list of 148 + 189 cases. They differ from `main` only in comments.
- **Exercise:** `run-conformance.sh` with the standard profile, then with `iommu-stress`,
  `ioctl-fuzz-kasan` and `recovery-stress`; then
  [`rewrite-recovery-stress.sh`](../kernel-drivers/tests/rewrite-recovery-stress.sh) with its `kill`,
  `reset` and `unbind` cases while decoding and transcoding ran. Unbound: `fdb70000.rga`,
  `fdc40100.video-codec`, `fdbe0000.rkvenc-core`. Programs using them got `ENODEV`.
- **Overlay:** `FFMPEG_RUN_OVERLAY_BLEND=1`, case `ffmpeg_filter_overlay_rkrga_alpha`, twice.
- **Artifacts, on the board only:** conformance logs `20261231-223738-standard-*` and
  `20261231-223738-safety-*`; counters and kernel logs for each part in
  `~/Code/tmp/refactor-board-20261231`. `*-safety-conformance-results.tsv` lists only
  `recovery-stress`: that stage starts the runner again with the same run name and overwrites the
  file. `safety.log` has all three.

## Verification gate

Of the [five gates](2026-12-29-rewrite-drivers-split-and-refactored.md#verification-gate) of the refactor,
on this kernel: KUnit, conformance, overlap, and unbind under load pass. Left:

1. Suspend and resume while jobs run, on a KASAN kernel.
2. `iommu-stress` on a kernel with `395239395b91`: attempts and successes must be equal.
3. A release build: conformance, the overlap check, short RGA copies against the published driver, and
   the longest decode time (`hw_max_ns_rkvdec_core0` and `core1`) under load.
4. A long run.
