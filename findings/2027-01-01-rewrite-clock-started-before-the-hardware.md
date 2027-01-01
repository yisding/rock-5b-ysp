# The rewrite drivers timed out frames that the hardware had not been given yet

> Scope: both rewrite drivers on RK3588; found on the refactored ones
> Source: local refactor `3a94f0ec108f`, `mpp-rewrite/mpp_run.c` `rk_mpp_hw_start()`, `rga-rewrite/rga_run.c` `rk_rga_irq_thread()`; published `41f06bffdc94`, read only
> Date: 2027-01-01
> Trust: MEASURED (the late start and the busy CPU), INFERRED (that the damaged pictures come from it); the fix is checked in a virtual machine and has NOT RUN ON THE BOARD

## Result

Under mixed load on the KASAN kernel, a decoder or encoder job sometimes "timed out", and its
picture was damaged. The hardware was fine. The driver can start the job's 500 ms clock, lose the
CPU for most of a second, and only then tell the hardware to start. By then the time is over, and
it resets a core that works. The late start was recorded; a damaged picture was not caught with its
history, but nothing else that was recorded explains one.

Two things came together:

1. **The clock started too early.** Both drivers set the deadline before they wrote the START
   register, so that no start was ever unwatched. So the job also paid for the driver's own delays.
2. **RGA's interrupt threads took the CPU.** All interrupts arrive on CPU 0, and a threaded
   interrupt handler runs there with real-time priority. RGA's thread did not only note the
   result. It unmapped the finished pictures, then mapped and started the next ones, about 6 ms each time
   with KASAN. With three busy engines there was almost always one of them running. The scheduler lets real-time
   tasks have 0.95 s of every second. The worker that starts video jobs was often on CPU 0, too, and is
   an ordinary task.

### What was seen

A watcher module recorded every start and interrupt of the decoder, and its registers when a job was overdue.
The load was eight jobs at once: decoding H.264, HEVC in 4K and AV1, encoding H.264 and HEVC, and
scaling on all three RGA engines.

| When | What happened |
|---|---|
| 11:11:56, decoder | START went out 806 ms after the clock had started. The hardware's own counter says 4.4 ms of work, and its interrupt came 0.8 ms before the watcher looked. The picture was right: the watchdog had been waiting for CPU 0 as well. |
| 11:14:23, encoder | A real timeout, `errno` 110 in userspace, and a wrong picture. The encoder was not recorded, so the cause is inferred. |
| 11:17:24, both decoder cores | Both frames were done 1.4 ms after their start, but for 0.92 s nobody ended the jobs. The start worker on CPU 0 most likely still held the lock that the interrupt thread needs. No timeout, because the watchdog waits for that thread. |

A sampler of `/proc` on CPU 0 saw the RGA threads use up to 82 percent of it over half a second,
and ordinary workers there wait for 802 to 939 ms seven times in 55 s.

Overlapping frames and AV1 are not needed for it: nothing in the recorded histories points to them. The
[1.16 s decode pause](2026-12-31-refactored-rewrite-drivers-first-board-run.md#one-pause-is-unexplained)
of 2026-12-31 looks the same and probably has this cause. It was not recorded, so that is not shown.

## What was changed

Three commits on `rewrite-arch-6.18`, and two that correct tests (`95e5c73605cc`, `79bd6334ec10`):

| Commit | Change |
|---|---|
| `f17fc6f50066` | MPP sets the deadline behind START. Nobody can end the job in between: every end needs `run_lock`, and the one who starts it holds that lock until the timer is armed. |
| `8ef04bffbc3f` | The workers that start jobs, time them out and handle IOMMU faults may run on any CPU. |
| `d0409c6034b2` | RGA has no interrupt thread any more. The handler notes the result and sends off a worker, the one that also handled deadlines and IOMMU faults, so there is now one path for every normal and failed end. The deadline follows the start of the engine. When it passes, the driver looks at the engine once more, and a task that is done ends well. |

MPP keeps its interrupt thread. It reads a few registers and ends the job, and does not start the next one.

## The published drivers have the same order

Read in `41f06bffdc94` (6.18) and `e396a4eaa55f` (7.4), not tested: MPP and RGA arm the watchdog
before START, use workers bound to a CPU, and RGA does its work in the interrupt thread. No timeout of this kind
is recorded for them, but they have not had a load like this one on a KASAN kernel. In a release build
each interrupt takes less time. They were left as they are.

## Boundary

- Seen on one board with one KASAN and lockdep kernel, where everything is several times slower. How
  often a release kernel would show it is unknown.
- FFmpeg's decoder gives up after about 400 ms, [before the driver does](2027-01-01-ffmpeg-rkmpp-gives-up-before-the-driver.md).
  So a shorter stall than these can still end a transcode.
- The fixed drivers passed 149 + 193 KUnit cases in a virtual machine, without and with KASAN. A virtual machine
  has no RGA, and nothing there keeps a CPU busy like that. The new test holds a start up on purpose.

## Evidence and reproduction

- **Kernel:** `6.18.71-video-rewrite-kasan-rockchip64`, `#9`, `(g3a94f0ec108f)`.
- **Load:** rounds of those eight jobs (`mpi_dec_test`, `mpi_enc_test`, FFmpeg's `scale_rkrga`), each output
  compared with a reference; 88 rounds in nine minutes, one wrong. Before that about 152,000 decoded frames with one timeout, three resets, no IOMMU
  fault and no failed recovery.
- **Artifacts, on the board only:** `~/Code/tmp/hevc-timeout/`: `run-20270101-110851/` with both
  histories and register dumps, the watcher module, the CPU sampler and the load scripts.
- **Tests:** `rewrite-kunit-qemu.sh` of the branch `rewrite-arch-docs`, 149 + 193 cases, without and with
  KASAN. Seven mistakes were planted one at a time, among them the old order, no clock at all, and an
  interrupt that does not send the work off; the cases notice each. The first version of the new
  MPP test missed the old order, because it compared `jiffies`. One CPU moves them on, and the test kept it
  busy with interrupts off.

## Verification gate

On a KASAN kernel built from `79bd6334ec10`:

1. The same load for an hour: no "timed out" in the log, no wrong picture, `timeout_count` of both
   drivers unchanged.
2. Conformance, and the overlap check. Its longest decode should be far below the 1.16 s of 2026-12-31.
3. Then what was open before: [suspend, contention of resets, and AV1 recovery](2027-01-01-rewrite-recovery-suspend-and-the-av1-gap.md#verification-gate).
