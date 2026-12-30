# Rewrite RGA2 corrupts kernel memory when both USERPTR bases are misaligned; refusing them fixes it

> Scope: clean-room rewrite RGA driver, RGA2 core (`fdb80000.rga2`), USERPTR
> buffers scattered across pages
> Source: `linux-rock5b:rk3588-rewrite-6.18@697cb614a8ef` (`P40a2-Cad24`,
> Linux 6.18.68, KASAN/lockdep/kmemleak); guard commit `21a9346b0b55`;
> refusal commit `28bcc9ebf469` (`Pac0b-Cad24`); mainline `721e28ecdfc6`;
> RGB565 fix `3e378a24c358` / `87922e4fd61d`;
> RGA2 routing `ab169b790c70` / `16a0f2e384a8`;
> `kernel-drivers/tests/rga-iommu-fuzz.cpp`
> Date: 2026-12-17; guard run 2026-12-18; refusal run 2026-12-19;
> conformance on `P974c-Cad24` 2026-12-20
> Trust: MEASURED for the two crashes, the replay, the guard run on
> `P8081-Cad24`, the refusal run on `Pac0b-Cad24`, and the conformance run on
> `P974c-Cad24`; SOURCE-INSPECTED for the driver comparison; INFERRED for how
> the stray writes reached kernel memory before the guard. ROOT-CAUSED,
> BOOT-VERIFIED, PARTIAL (`rkmppenc` open)

## Result

The first `iommu-stress` run on the rewrite crashed the board, and a pinned
replay crashed it again. Both crashes came from RGA2 jobs on scattered USERPTR
buffers. The evidence points to the RGA2 engine writing pixel data into memory
outside the job's buffers.

The cause is that the rewrite passed RGA2 image bases the engine cannot fetch
(see [Guard run](#guard-run)). Kernel `28bcc9ebf469` refuses them with
`EINVAL` before the hardware. On it the same fuzz run finishes
`PASS=320 FAIL=0` with no guard write (see [Refusal run](#refusal-run)).

### Crash 1: the `iommu-stress` stage

The board was rebooted after the
[default conformance run](2026-12-17-rewrite-6-18-68-kasan-conformance-passes.md),
and the stage ran `rga-iommu-fuzz -n 64 -o all -t both -s 1` on the scheduler's
own core choice. At 14:24:37 the RGA2 IRQ thread oopsed:

- `Unable to handle kernel paging request at virtual address 938cf802fa6fa410`
  in `__bfs+0x1b0`. That is lockdep's dependency search, reached from
  `rk_rga_job_complete+0x190` → `__wake_up` → `try_to_wake_up` →
  `_raw_spin_lock_irqsave`, in `irq/35-fdb80000`.
- The faulting pointer came from x19 `938cf802fa6fa3e0`. That is not a kernel
  address. It looks like the fuzzer's pattern fill sitting where lockdep keeps
  static dependency data.
- The IRQ thread exited with IRQs disabled and a preempt count of 4, and the
  board kept running degraded. Before the Oops, the stage had done 18 refused
  operations and about 52 RGA2 interrupts. No kernel report appeared between
  the start of the stage and the Oops, other than the fault-injection lines of
  the earlier stage.

A driver bug in the IRQ path would usually show KASAN or a NULL pointer. A
non-kernel value in lockdep's static tables suggests that a device wrote there,
not the CPU, because KASAN does not see DMA.

### Pinned replay

`rga-iommu-fuzz` gained `-c auto|rga3|rga2` (it calls
`imconfig(IM_CONFIG_SCHEDULER_CORE, …)`), and a fresh boot ran it one step at a
time, stopping on any kernel report or taint change:

| Step | Arguments | Kernel | Result |
|------|-----------|--------|--------|
| `rga3-sweep` | `-c rga3 -n 0 -s 1 -v` | clean | PASS 4, FAIL 60 |
| `rga3-full` | `-c rga3 -n 64 -o all -t both -s 1` | clean | PASS 80, FAIL 240 |
| `rga2-sweep` | `-c rga2 -n 0 -s 1 -v` | clean | PASS 64 (16 bit-exact, 48 refused as designed) |
| `rga2-full` | `-c rga2 -n 64 -o all -t both -s 1 -v` | **board reset** | none |

The board reset 20–40 s into `rga2-full`. Nothing survived it. The step's
log directory was empty, because ext4 lost the unsynced writes. The journal of
that boot ends at 14:43:40. `systemd-pstore` found `/sys/fs/pstore` empty. The
hardware watchdog needs about 89 s, so this was either a panic that left no
ramoops record or a reset below the kernel. A write into firmware-owned memory,
such as physical page 0, could cause the latter.

The sweep is 64 small 80x64 RGBA copies. The full run adds random-size copy,
resize, 180° rotate and RGBA→NV12 conversion up to 1024x768. RGA2 survives the
sweep and dies in the full run. So the trigger lies in those operations or
sizes. Which one is not known, because the per-trial log did not reach disk.

### RGA3 returns zeros for an unaligned scattered base

This is a separate bug that the replay exposed. RGA3 accepts a scattered
USERPTR window whose base is not 16-byte aligned and writes zeros
(`got=00 want=a5`) instead of refusing the job. The fuzzer expects the refusal
that forward-port patch `0071` adds. Both RGA3 replay steps showed it, with no
kernel report. It needs the rewrite's equivalent of `0071`. `28bcc9ebf469` adds it; see
[Refusal run](#refusal-run).

## Source comparison

The rewrite's RGA2 USERPTR path was compared with the vendor `rga3/rga_mm.c`,
the old `rga2/rga2_mmu_info.c`, and forward-port patches `0013`, `0015`,
`0022`–`0025`, `0049`, `0050` and `0071`. These causes were ruled out:

| Suspect | Rewrite behaviour |
|---------|-------------------|
| Page-table entries above 4 GiB | Mapped through the DMA API with a 32-bit mask. An entry above `U32_MAX - (PAGE_SIZE - 1)` is refused with `EOPNOTSUPP`, not truncated. |
| SWIOTLB moving a page offset (`0049`) | RGA2 sets the page-preserving `dma_set_min_align_mask`. |
| Scatter list to page table | Runs merge only when contiguous, and a break that is not page-aligned on both sides is refused. |
| Boundary shadow copies | Offsets and lengths stay inside one page. Shadow pages are `GFP_DMA32` for RGA2, so they are never bounced. |
| `697cb614a8ef` (fd close on preflight refusal) | Runs before anything reaches the hardware. |
| Prefetch thresholds | The vendor writes them only for the IOMMU-backed RGA2 variant. RK3588's RGA2 uses the plain MMU path, and its `MMU_CTRL1` and base writes match the rewrite's. |

One difference remains. The rewrite allocates each RGA2 table with
`dma_alloc_coherent` at exactly the image's page count. Entries past the end
are the allocation's zeroed slack, then whatever memory follows. Memory before
the table is unrelated. So an engine access that strays outside the computed
extent resolves to physical page 0 or to an arbitrary address. The vendor
drivers carve tables from a shared pool, and the old RGA2 driver rounds each
one up to 16 entries. There, the same stray access hits another table's valid
pages and does no harm the kernel can see. This fits both crashes, but nothing
shows yet that RGA2 strays at all.

## Sink-guard build

Commit `21a9346b0b55`, "frame RGA2 page tables with sink guards", tests the
hypothesis and contains it at the same time:

- Every RGA2 table gets 1024 guard entries before and after the image's
  entries. They point at a poisoned per-channel head or tail sink page,
  allocated at probe below 4 GiB. The image's RGA2 virtual addresses start
  after the head guard.
- When a job's tables are released, with the engine stopped, any sink page the
  engine wrote is reported as `RGA2 MMU <channel> <head|tail> guard written:`.
  The report includes the byte range, the table size and the job's source and
  destination geometry. It is counted in debugfs `rga2_mmu_sink_hit_count`,
  and the page is re-poisoned.

KUnit in the KVM guest passed 111 + 154 on `21a9346b0b55`. No RGA2 device
probes there, so the guard itself is exercised only on the board.

The `rewrite-debug` package built the same afternoon as `P8081-Cad24`, with a
config identical to `P40a2-Cad24`. Its `uname -v` ends `g21a9346b0b55`, and the
image contains the `guard written` report string. The `linux-image` deb
sha256 is `32ccf08c370a9b46ae5cbf8d861f840cb79227b5642fefa99f33b4aa8e17cb44`.
It took 48 minutes. The 130-minute build before it had compiled without ccache,
because Armbian now ignores `USE_CCACHE` (fixed in `af9fe0c`). It was installed
on 2026-12-18; see the next section.

## Guard run

`P8081-Cad24` booted on 2026-12-18 with `uname -v` ending `g21a9346b0b55`,
and boot KUnit passed 111 + 154. The run that reset the board,
`rga-iommu-fuzz -c rga2 -n 64 -o all -t both -s 1 -v`, now completed with
the taint unchanged (TEST only), `PASS=264 FAIL=56`. It logged 144
`guard written` reports, plus at least 30 lost to rate limiting. All of them
came from the destination table: 73 head, 71 tail. The guard caught writes that
used to land in kernel or firmware memory.

Single jobs then isolated the trigger. These were one RGBA 8888 80x64 or
224x384 copy on RGA2, both buffers scattered USERPTR, at chosen byte offsets
into the first page:

| Source offset | Destination offset | Result |
|---------------|--------------------|--------|
| multiple of 4 | multiple of 4 | success, bit-exact, no guard report |
| 1 or 2 | 0 or 16 | reported success, 2,566 bytes wrong |
| 0, 3 or 16 | 1, 2, 33, 62 or 63 | `EFAULT` from the request ioctl, no guard report |
| 1 or 2 | 61, 62 or 63 | `EFAULT` **and** a head-sink write: 48–104 bytes at sink offset `0x5a0` |

The last row repeats exactly. `EFAULT` here is `rk_rga2_irq_result()`'s answer
to the engine's error interrupt or a bus error, so these jobs ran on the
hardware and failed partway. They wrote into the head guard on the way, which
means below the destination's first page. Without the guard, that address
wraps below RGA2 virtual address 0. The engine then reads a table "entry"
about 4 MiB past the table and writes fuzz pixels to whatever physical address
it finds there. That matches crash 1's pattern-like value in lockdep's data,
and crash 2's reset with nothing logged.

So the fault is that the rewrite passes RGA2 a USERPTR image base that is not
4-byte aligned. RGA2 cannot handle such a base:

- a misaligned source reads the wrong bytes and reports success;
- a misaligned destination fails;
- misaligning both can make the engine write outside the destination.

The fuzzer counts the failures as expected refusals, and the wrong-pixel
successes are its 56 differential mismatches. The RGA2 sweep was not new
evidence of health either. Its 48 "refusals" were these hardware failures.

## Refusal run

Kernel commit `28bcc9ebf469` refuses a misaligned plane base before the job
is built. On RGA2 the luma/RGB base must be aligned to the format's
bytes-per-pixel when that is a power of two, and the chroma base to the chroma
plane's bytes-per-pixel. On RGA3 every plane's IOVA must be 16-byte aligned,
which matches forward-port `0071`. Each refusal increments the debugfs counter
`misaligned_base_reject_count`. The sink guard stays in. The KUnit case
`rk_rga2_img_base_align_kunit` covers the rule with 9 cases.

`Pac0b-Cad24` booted on 2026-12-19 with `uname -v` ending `g28bcc9ebf469`.
Boot KUnit passed 111 + 155.

**Single copies.** Each was one 80x64 RGA2 copy between scattered USERPTR
buffers, with offsets of 0, 1, 2, 3, 4, 6, 8 and 16 on each side alone, plus
the pairs 1/61, 2/62 and 1/63. That is 76 runs. The ioctl return values come
from `strace`:

| Format | Refused with `EINVAL` | Completed, all bit-exact |
|--------|-----------------------|--------------------------|
| RGBA 8888 | offsets 1, 2, 3, 6 on either side, all three pairs | 0, 4, 8, 16 |
| NV12 | offsets 1, 3 on either side, pairs 1/61 and 1/63 | even offsets, pair 2/62 |
| RGB888 | none | every case |
| Y8 | none | every case |

RGB888 and Y8 were already bit-exact at every offset on `P8081-Cad24`, so
they are rightly not refused. The probe's two silent errors on that kernel are
now refused: a misaligned RGBA source (2,566 wrong bytes) and an odd NV12
destination (1 wrong byte). No run returned `EFAULT`.

**Fuzz.** `rga-iommu-fuzz -c rga2 -n 64 -o all -t both -s 1 -v` finished
`PASS=320 FAIL=0`: 80 content-checked copies and 240 expected refusals.
On `P8081-Cad24` the same run gave `PASS=264 FAIL=56` and 144 guard reports.
The boot's kernel log has no `guard written`, KASAN or `BUG:` line, and the
taint stayed 262144 (TEST only).

**RGA3.** The two RGA3 replay steps that wrote zeros on `P40a2-Cad24` now
pass. `-c rga3 -n 0 -s 1 -v` gives `PASS=64 FAIL=0` (was 4/60), and
`-c rga3 -n 64 -o all -t both -s 1 -v` gives `PASS=320 FAIL=0` (was 80/240).
Under `strace` the sweep's 128 request ioctls return 0 for 68 and `EINVAL`
for 60. So the refusals come from the driver's 16-byte check, not from a
hardware fault. Neither step logged a kernel line, and the taint stayed
262144.

**RGB565 is refused outright.** On both kernels, every RGB565 copy, aligned
ones included, fails with `EOPNOTSUPP`, although the format is in the
rewrite's RGA2 format table. The cause, from source (not yet confirmed on the
board):

- librga turns dithering on for every RGB565 or BGR565 destination. In
  `NormalRga.cpp` the source-side test `!= RGB_565 || != BGR_565` is always
  true, so any RGB source gets `ditherEn = 1`. `NormalRgaSetBitbltMode` then
  sets bit 5 of `alpha_rop_flag`.
- The vendor driver maps that bit to the destination's dither-down enable for
  any destination format (`rga2_reg_info.c`, `s_RGA2_DST_INFO_SW_DITHER_DOWN_E`).
- The rewrite's `rk_rga2_dither_flags_allowed()` accepts a nonzero
  `alpha_rop_flag` only for a Y4 or Y8 destination, where it was added for Y4
  dither output (`7ec38d0ad9af`). For any other destination it returns false,
  and the RGA2 request validation returns `EOPNOTSUPP`.

Fix `3e378a24c358` (6.18) / `87922e4fd61d` (mainline) accepts bit 5 alone
on an RGB565 or BGR565 destination and sets `RK_RGA2_DST_DITHER_DOWN_EN` for
it, as the vendor driver does. Every other flag on a 565 destination is still
refused. The new KUnit case `rk_rga2_librga_565_dither_emit_kunit` passes, with
111 + 156 in the KVM guest on both lines. The board result is in the
[next section](#conformance-on-p974c-cad24).

## Conformance on `P974c-Cad24`

`P974c-Cad24` is the `rewrite-debug` build of `3e378a24c358` (40 min with
ccache; image deb sha256 `2e8a50e6…cdd4353b24`). It booted on 2026-12-20 with
`uname -v` ending `g3e378a24c358`, and boot KUnit passed 111 + 156. The
default `rewrite-kasan` conformance run `20261220-150944` passed all twelve
stages in 8.3 min:

| Suite | Required | Diagnostic |
|-------|----------|------------|
| MPP | 12/12 | none |
| librga | 31/31 | 1 fail, 5 missing |
| GStreamer | 103/103 | 31 pass, 10 fail |
| FFmpeg | 14/14 | 11/11 |

The diagnostic failures and missing cases are the same set as the 2026-12-17
green run (GStreamer's VP8 and JPEG encoder cases, librga's
`rga_allocator_drm_phy_demo` and five absent demos). Every suite's dmesg scan
found 0 new and 0 fatal lines with lockdep alive, the boot has no KASAN,
`BUG:`, `WARNING:` or `guard written` line, and the taint stayed TEST only. No
MPP or RGA timeout, IOMMU fault, IRQ error or sink hit was counted.
`ffmpeg_encode_h264_options` gave 47.4 dB average, 43.6 dB worst frame, so
the 2026-12-17 drop (42.6 / 27.7 dB) did not recur.

**The refusal is visible in a required case.** `misaligned_base_reject_count`
rose by 98 during the GStreamer stage, and by 0 during librga and FFmpeg (it
read 6 before librga; those 6 were not traced). All 98 are RGA blits in two
required cases, `parallel_enc_h264` (53) and `parallel_roundtrip_h264` (45),
logged by librga as `RGA_BLIT fail: Invalid argument`. Their sources are
`videotestsrc` CPU buffers at addresses such as `0x…74c8`: 8-byte aligned NV12,
not 16-byte aligned, so the RGA3 rule refuses them. Both cases still pass,
because `mpph264enc` falls back when the blit fails. On 2026-12-17 the same
blits succeeded on RGA3, which drops the low 4 address bits, so they probably
fed the encoder wrong pixels; the cases discard their output, so this was
never checked. Forward-port `0071` refuses them the same way. RGA2 can fetch
such a base, so a job RGA3 cannot fetch should be scheduled there instead of
refused.

**RGB565 on the board.** On `P974c-Cad24` the same 18 RGB565 single copies
that all returned `EOPNOTSUPP` before now behave as the 2-byte rule requires.
Offsets 0, 2, 4, 6, 8 and 16 on either side, and the pair 2/62, complete
bit-exact. Offsets 1 and 3 on either side, and the pairs 1/61 and 1/63, are
refused with `EINVAL`. No run returned `EFAULT`, and no kernel line or taint
change followed. These are RGB565-to-RGB565 copies; an RGBA-to-RGB565
conversion, where dithering changes pixels, was not probed.

**RGA2 routing.** `ab169b790c70` (6.18) / `16a0f2e384a8` (mainline) drops
RGA3 from a bitblt task's eligible engines when one of its USERPTR planes has
a sub-page offset that is not 16-byte aligned, so the scheduler runs it on
RGA2. It does so only when RGA2 can run the task: RGA2's bitblt validator
(formats, raster layout only, geometry, scale ratios, CSC and feature
combinations) has accepted it, and RGA2's own per-format base alignment,
predicted from the imports' sub-page offsets the way `rk_rga2_mmu_fill_img()`
lays the planes out, holds for every plane. Otherwise RGA3 keeps the task and
refuses it at map time, as it does for a task pinned to RGA3. RGA2 reaches
USERPTR pages above 4 GiB through SWIOTLB, so high memory does not exclude it;
a DMA-BUF RGA2 cannot map still fails at map time, as before. The KUnit case
`rk_rga_rga3_misaligned_userptr_prefers_rga2_kunit` covers the 8-byte NV12
source and destination, an odd NV12 base and a 2-byte RGBA base (both kept on
RGA3), a DMA-BUF, and an RGA3 pin; KVM KUnit passes 111 + 157 on both lines.

## Conformance on `P7e7d-Cad24`

`P7e7d-Cad24` booted on 2026-12-20 with `uname -v` ending `gab169b790c70`,
boot KUnit 111 + 157, and `plymouth.enable=0` on the command line. Run
`20261220-170450` passed all twelve stages in 9.4 min with the same required
and diagnostic results as `20261220-150944` (MPP 12/12, librga 31/31,
GStreamer 103/103, FFmpeg 14/14 required). Every dmesg scan was clean and no
RGA timeout, IOMMU fault or sink hit was counted.

**The routing removed the refusals.** `misaligned_base_reject_count` did not
move in any suite (it rose by 98 in GStreamer on `P974c-Cad24`), and
`parallel_enc_h264` and `parallel_roundtrip_h264` logged no `RGA_BLIT fail`.
The 98 blits ran on RGA2: during the GStreamer stage
`userptr_rga2_mmu_mapping_count` rose by 240 against 142, and RGA
`started_job_count` by 1278 against 1180, both exactly 98 more, with no RGA2
map failure. `ffmpeg_encode_h264_options` gave 45.1 dB average, 38.7 dB worst
frame (47.4 / 43.6 dB on the previous run, 42.6 / 27.7 dB on 2026-12-17); this
metric varies between runs and was not investigated further.

## Opt-in stages on `P7e7d-Cad24`

Run `20261220-172119` (`--only rkmppenc,ioctl-fuzz-kasan,iommu-stress,recovery-stress`)
finished with the board up: the 2026-12-17 crash did not recur.
`recovery-stress` passed. The three failures are harness or setup problems,
not driver faults:

- **`iommu-stress`** ran every phase with rc 0, no IOMMU or DMA fault, no
  leaked mapping and clean shadow attribution; the RGA scatter fuzzer was
  320/320 bit-exact. It failed only its route-B coverage check: the
  userptr-IOMMU `attempt` and `ok` counters did not move. On the rewrite the
  IOMMU DMA mapping already joins scattered pages into one IOVA range, so
  route B runs only when the debugfs `force_remap` knob is set; the stage
  assumed the forward-port, where the fallback fires unforced. The stage now
  adds phase A3, the fuzzer pinned to RGA3 with `force_remap` set (RGA2 has no
  IOMMU, so a forced remap there fails), restoring the knob on exit. In the
  default-scheduler phases RGA2 took 3056 USERPTR map attempts with no
  failure, and `misaligned_base_reject_count` rose by 672 for bases neither
  engine can fetch, which the fuzzer expects to be refused.
- **`ioctl-fuzz-kasan`** passed fail-nth rounds 1 and 2 and stopped at round
  3 with 91 setup errors (93 and 95 on 2026-12-17). When an ioctl reaches
  fewer than *n* fault sites the injection fires in the fuzzer's own
  `/proc/self/fail-nth` readback, which returned `EFAULT`; the fuzzer counted
  that as a harness failure. It now rereads the counter and counts the case
  as a pending injection. Rounds 1-4 then pass (round 3: 439 injected, 94
  pending; round 4: 215 injected, 316 pending) with no kernel report.
- **`rkmppenc`** did not run: the `rkmppenc` application is not installed on
  the board.

**Rerun with the fixed harness.** Run `20261220-173717`
(`--only ioctl-fuzz-kasan,iommu-stress`) passed both stages.
`ioctl-fuzz-kasan` passed fail-nth rounds 1-4 with no setup error (round 3:
436 injected, 95 pending; round 4: 224 injected, 309 pending).
`iommu-stress` ran phase A3 through `rk_rga_rewrite/route_b/force_remap`:
route B mapped 1040 times with 1040 successes and no active mapping left.
The scatter fuzzer was bit-exact in every phase (A 320/320, A3 320/320,
concurrent C 576/576), with no IOMMU or DMA fault, RGA timeout or RGA2 map
failure, and no kernel report.

## Evidence and reproduction

- **Crash 1:** run `20261217-142408`, `iommu-stress` stage. The Oops text is
  kept in `../rock-5b/build/rga-p010-rotate/` (disposable).
- **Replay:** scratch `~/Code/tmp/rga-replay/replay.sh` around a
  `rga-iommu-fuzz` built with `-c`. Per-step logs are in
  `../rock-5b/build/rga-iommu-replay/20261217-1443{45,18,29}/` (disposable).
  `-144429` is the empty `rga2-full` directory.
- **Single-copy probe:** scratch `~/Code/tmp/rga-replay/one/one.cpp`
  (arguments `w h src_off dst_off rot fmt`). `sweep.sh` runs the 76-case table
  under `strace`; the results are in `formats.txt` (`P8081-Cad24`) and
  `after.txt` (`Pac0b-Cad24`).
- **Refusal fuzz:** `../rock-5b/build/rga-iommu-replay/after-*/fuzz.log` for
  RGA2 and `20261219-132214/` for RGA3, via `replay.sh` (disposable).
- **Pass/fail signal:** the journal's kernel reports and the taint value before
  and after each step; the fuzzer's `PASS=`/`FAIL=` line.

## Boundary

- The alignment rule is measured for RGBA 8888, RGB888, NV12 and Y8 copies
  only. Other formats, rotation, scaling and blending follow the same
  bytes-per-pixel rule but were not probed one by one. RGB565 follows it
  too ([P974c-Cad24](#conformance-on-p974c-cad24)).
- The guard run's tail reports were not isolated to a single job.
- That the pre-guard crashes came from these writes is inferred. Both crashes
  ran the same fuzz, but neither left a record of the job that faulted.
- The forward port has not run `rga-iommu-fuzz -c rga2 -n 64`, so the claim
  that the vendor pool hides the same overreach is untested.
- The guard covers 1024 pages (4 MiB of RGA2 address space) on each side. A
  stray access farther out still escapes. Reads through a guard are not seen.

## Next gate

`P7e7d-Cad24` is the `rewrite-debug` build of `ab169b790c70` (50 min with
ccache; image deb sha256 `babe6689…ed1ff2259d0`). On it, the
standard set and the `ioctl-fuzz-kasan`, `iommu-stress` and `recovery-stress`
stages all pass. What remains open is `rkmppenc`, which needs the
`rkmppenc` application built for the board.
