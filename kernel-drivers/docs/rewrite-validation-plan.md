# Rewrite drivers — path to production readiness (validation & fuzzing plan)

What it takes to make `mpp-rewrite` and `rga-rewrite` a replacement for the forward port
that can ship. The commands are in the
[conformance runbook](../tests/conformance.md). What has been proven, and what comes next,
is in [`status.md` track 4](../../status.md). This page has the order of risk and the list
that must be green in the end. Do not copy commits, package names or counts into it.

> **Where the drivers stand (2026-12-29).** The release build of the 6.18 line passed every
> required conformance case on the board on 2026-12-28
> ([finding](../../findings/2026-12-28-rewrite-6-18-alpha-first-board-boot-production-conformance.md)).
> Then both drivers were split and refactored. The result has been compared with the old
> drivers on simulated hardware and tested in a KVM guest, but **it has not run on the board**
> ([finding](../../findings/2026-12-29-rewrite-drivers-split-and-refactored.md)). So phases P1
> to P3 below have to run again on it, before anything that builds on them.

**What the tests so far cannot see.** KUnit cases use objects of their own. They never touch
registers, DMA, the CCU or a real interrupt. The comparison on simulated hardware covers how
jobs start and end, but one event at a time, and never a core that refuses to stop. What
remains is how real hardware behaves, what happens when several things happen at once, and
recovery when it goes wrong. This plan is ordered by that risk, not by convenience.

## What already exists vs. what this plan adds

Do not rebuild the harness, extend it.

| Capability | In the repository | Still missing |
|---|---|---|
| Build on both kernel lines | [`rewrite-build-gate.sh`](../tests/rewrite-build-gate.sh) with [its profiles](rewrite-kunit.md#build-and-boot-path) | – |
| KUnit | the [manifest](../tests/rewrite-kunit-manifest.tsv), run in a [KVM guest](rewrite-kunit.md#executing-the-suites-in-a-kvm-guest) and on the board | the refactored drivers on the board |
| Rules about who may touch what | [`rewrite-layering-check.py`](../tests/rewrite-layering-check.py) | – |
| ABI probe without submitting | [`abi-probe.sh`](../tests/abi-probe.sh), [`abi-replay.sh`](../tests/abi-replay.sh) | – |
| Real programs | `*-suite.sh` and [`conformance.md`](../tests/conformance.md) for MPP, librga, GStreamer, FFmpeg | – |
| Comparison with the forward port | byte counts and hashes in `artifacts.tsv`, `*-suite-compare.sh`, [`rewrite-evidence-audit.sh`](../tests/rewrite-evidence-audit.sh) | output of most of librga's own samples |
| Counters and job records | debugfs of both drivers, [`debugfs-counter-check.sh`](../tests/debugfs-counter-check.sh), [`mpp-debug-capture.sh`](../tests/mpp-debug-capture.sh) | – |
| KASAN and lockdep kernel | [`debug-kernel.md`](./debug-kernel.md) | – |
| KCSAN kernel | compiled only, by the `race` profile | a bootable build (§1) |
| Recovery | [`rewrite-recovery-stress.sh`](../tests/rewrite-recovery-stress.sh): kill, close, reset, unbind around a load; [`ioctl-fuzz-smoke.sh`](../tests/ioctl-fuzz-smoke.sh) with `fail-nth` | runs on the board; planted timeouts and IOMMU faults (§4) |
| Hard CCU | – | everything; its [own test plan](../mpp/docs/hard-ccu-test-plan.md) |
| Fuzzing | bounded fuzzers for ioctls and for RGA user memory; a syzkaller draft in the private `rock-5b-security` repository | long runs with coverage (§5) |

---

## 1. Instrumented kernels

Three builds; the sanitizers do not usefully coexist.

- **Kernel A — memory/logic.** The existing [`debug-kernel.md`](./debug-kernel.md)
  build *is* this: KASAN(inline) + UBSAN + `DMA_API_DEBUG(_SG)` + `DEBUG_SG` +
  `DEBUG_LIST` + lockdep (`PROVE_LOCKING`) + `DEBUG_ATOMIC_SLEEP` +
  `PAGE_OWNER`/`PAGE_POISONING`, with ramoops so an IOMMU-fault oops survives the
  reboot. Add `CONFIG_KUNIT=y` + both `*_REWRITE_KUNIT_TEST=y` so the KUnit
  suites run under KASAN as the very first gate. Add `FAULT_INJECTION` +
  `FAILSLAB` + `FAIL_PAGE_ALLOC` + `FAULT_INJECTION_USERCOPY` +
  `FUNCTION_ERROR_INJECTION` for §4. The device-free preflight is
  `REWRITE_BUILD_PROFILES=memory kernel-drivers/tests/rewrite-build-gate.sh all`,
  which only proves that the IOMMU provider, the drivers and the Rock 5B DTB compile
  under this instrumentation.
- **Kernel B — race.** A *separate* build with `KCSAN=y` + lockdep. `debug-kernel.md`
  §3 turns KCSAN off on purpose (it conflicts with KASAN and adds noise), so the
  race pass needs its own kernel. This is the build that finds the
  IRQ-vs-timeout-vs-close-vs-completion data races the recovery code is full of.
  The device-free preflight is
  `REWRITE_BUILD_PROFILES=race kernel-drivers/tests/rewrite-build-gate.sh all`;
  it does not replace booting a KCSAN kernel and driving the P4 workloads.
- **Kernel C — production.** No sanitizers. The only build on which
  perf/latency/soak numbers mean anything (`debug-kernel.md` §8).

## 2. The oracle: differential testing against the forward-port

The rewrite is ABI-compatible with the vendor forward-port, so **the
forward-port is the golden reference** — the single strongest technique for a
rewrite. Kconfig makes the two tracks mutually exclusive per device node
(`rewrite-drivers.md` head), so A/B in one kernel is impossible: use the existing
`PROFILE=rewrite` / `PROFILE=forward-port` **dual-boot** flow
([`kernel-drivers/tests/conformance.md`](../tests/conformance.md) "Expanded conformance bundle"), keeping
`assets/` and command lines identical across the two boots.

The maintained
[`librga` consumer model](../rga/docs/userspace-consumers.md)
does not broaden the required Linux RK3588 profile beyond the current
conformance direction.  Outside ffmpeg-rockchip, JeffyCN GStreamer, and the
official librga samples, the strongest additional signal is RKNN/RKNPU
preprocessing plus simple display/compositor/desktop blits: fd or virtual
RGB/RGBA/NV12/NV21 resize/convert/crop/letterbox, legacy `c_RkRgaBlit()`
RGB-family fill/scale/rotate/simple-blend paths, and clean negative handling
for raw physical-address import plus AFBC32x8/RFBC64x4 destination modes.
No surveyed current Linux-media user promoted RFBC64x4/AFBC32x8, per-channel
rotation, tile alpha/pattern/color-key, broad RGA2-Pro modes, or Android
GraphicBuffer/HWC allocator behavior into the required Rock 5B rewrite gate.

**What is compared.** `abi-replay.sh` compares normalised logs of ioctls, not pixels. The
suites compare bytes: GStreamer and FFmpeg their decoded and encoded output, the MPP suite the
output of the official tests, and `librga-suite.sh` the destination buffers of
`ysp_librga_smoke`. Most of librga's own samples report only pass or fail. Extend the byte
comparison to more of them only where a remaining question needs it.

`debugfs-counter-check.sh` can require that the hardware really started
(`started_job_count`, `hw_total_ns`, or one of the per-core counters such as
`mpp:started_rkvdec_core:2`) and that no timeout, IOMMU fault or error interrupt was counted.
Without it, a program that falls back to software would pass.

**RGA multi-task parallelism differential.** The current rewrite serializes
tasks within one request, while preserving parallel execution between separate
requests. That source-level distinction still needs one focused hardware A/B
measurement against the forward port:

1. Submit two equal, independent 4K RGA3-compatible copies or resizes in one
   unflagged `imbeginJob()`/`imendJob()` request.
2. Submit the same operations as two separate `IM_ASYNC` one-task requests.
3. Repeat the single-request case with `IM_JOB_FLAGS_EXEC_SEQUENTIAL`, and add a
   genuinely dependent `src -> tmp -> dst` chain as the correctness control.
4. Record wall time, each release-fence completion time, output hashes, and the
   per-core `started_rga3_core:*`, scheduled-job, completed-job, timeout, fault,
   and IRQ-error counter deltas on both kernels.
5. Repeat with small independent rectangle fills to separate hardware time from
   mapping/IRQ/requeue overhead, and with large buffers to expose the DDR
   bandwidth ceiling.

Expected source-derived result: the forward port may overlap unflagged tasks in
one request, whereas the rewrite will show only one task from that request
active at a time. Both should overlap the two separate async requests, subject
to core eligibility and load. The sequential/dependent control must preserve
array order and bit-exact output; note that the current forward oracle stores
but does not interpret librga's newer sequential bit, so that case may expose a
forward-port correctness gap rather than a rewrite performance gap. Until this
run exists, describe the current-stack impact as **probably immaterial for
FFmpeg/GStreamer/ordinary IM2D calling shapes, but hardware-unmeasured for
explicit independent Task-API batches**.

- **RGA** is deterministic pixel math → expect **bit-exact** destination buffers.
  The in-repo `ysp_librga_smoke` path now writes destination dumps for direct
  im2d copy/resize/fill, dma-buf import/copy, RKNN/RKNPU-style
  RGB/NV12/NV21 preprocessing plus RKNN-style RGBA crop/letterbox,
  legacy GStreamer-shaped `c_RkRgaBlit()` conversions, display/compositor-shaped
  BGRx `c_RkRgaBlit()` 90-degree rotation, Gaussian matrix, forced-core,
  pre-intr, and async fence-chain cases. A one-pixel CSC or stride error is
  invisible to a pass/fail gate but caught instantly here. Add official-sample
  artifact dumps later only for sample coverage that exposes a new
  current-userspace behavior.
- **VDEC** decode is bit-exact per bitstream → compare decoded YUV through the
  MPP suite with `MPP_DUMP_OUTPUTS=1`.
- **VENC** encode is bit-exact only vs the *vendor encoder* at identical config
  (never vs a software encoder) — compare rewrite-VENC output to
  forward-port-VENC output for the same input+params, not PSNR against source.

## 3. Phase map

Ordered by risk. Each phase names the existing script to lean on and the
net-new work.

| Phase | Goal | Lean on | Net-new |
|---|---|---|---|
| **P1 Smoke** | silicon actually moves; happy path per backend | `rewrite-smoke.sh`, `abi-probe.sh` | confirm IRQ completion via `started_job_count`/`hw_total_ns` advancing |
| **P2 Conformance** | real consumers pass; unsupported → clean `-EOPNOTSUPP` | `mpp-suite.sh`, `librga-suite.sh`, `gstreamer-suite.sh`, `ffmpeg-suite.sh` + `-compare.sh` | wire pass/fail as a gate; KCOV/gcov coverage map to find cold paths |
| **P3 Differential-exact** | byte-identical output vs forward-port | dual-boot `PROFILE=` flow | §2 buffer/bitstream hashing |
| **P4 Concurrency/race** | no data races under load | debugfs per-core counters | Kernel B (KCSAN); N-thread/M-proc storms; PM-cycling |
| **P5 Fault injection** | every recovery path executes and recovers | Kernel A + `FAULT_INJECTION` | §4 recovery matrix |
| **P6 Fuzzing** | ioctl surface hardened | KCOV | §5 syzkaller + structure-aware |
| **P7 Security/ABI audit** | human review of the copy/overflow/lifetime surface | `bsp-audit.md` method | §6 checklist |

**Coverage.** Run the suites of P2 once with KCOV or gcov. What stays cold is mostly refusals
and recovery, and that is where P4, P5 and P6 should look.

## 4. Fault injection & recovery matrix (net-new, highest value)

The drivers have a lot of code for recovery. KUnit and the simulated hardware have run it.
**On the board almost none of it has run.** The script below passed once, on 2026-12-20, with the
code before the refactor
([finding](../../findings/2026-12-17-rewrite-rga2-scattered-userptr-fuzz-crashes-board.md#opt-in-stages-on-p7e7d-cad24)).
Nobody has provoked a timeout, a failed reset or an IOMMU fault there. These are the branches most
likely to hang, leak or free too early. Provoke each one on purpose, on Kernel A, and check the
outcome in debugfs.

[`rewrite-recovery-stress.sh`](../tests/rewrite-recovery-stress.sh) runs kill, close, reset
and unbind in a loop around a real load, then checks that the device still works, scans the
kernel log and saves the counters. It does not cause hardware timeouts or IOMMU faults. For
those the driver needs a few switches, built on the kernel's fault-injection framework. They
do not exist yet and are Phase 1 of the
[consolidation plan](rewrite-consolidation-plan.md#phases).

[`ioctl-fuzz-smoke.sh`](../tests/ioctl-fuzz-smoke.sh) with `IOCTL_FUZZ_FAIL_NTH_MAX=N` makes the
Nth allocation or copy inside one ioctl fail. This covers the ioctls that do not submit a job.
Failures while a job is submitted are still open.

| Trigger | How to provoke it | What must happen |
|---|---|---|
| **Timeout** | stop the engine or shorten the deadline (MPP 500 ms, RGA 1 s) | `timeout_count` rises, the core is reset, the caller gets `-ETIMEDOUT` (MPP) or `-EBUSY` (RGA), the fence signals, the next job runs. |
| **Failed reset** | make the reset line or the IOMMU restore fail | `recovery_failure_count` rises, the core takes no more work, waiting jobs end with `-EIO`. If the reset itself failed, the job that was running keeps its buffers. A failed coordinator reset does the same to both decoder cores. |
| **IOMMU fault** | program an address that is not mapped | `iommu_fault_count` rises, the job ends with `-EIO`, the core works again after its reset. |
| **Unbind under load** | unbind with jobs running and waiting | they end with `-ENODEV`, all fences signal, KASAN is quiet, a new bind works |
| **Close or `RESET_SESSION` in the middle** | while a job runs, or waits for a fence | all jobs of the file end before its buffers are released; no fence stays open. Also under Kernel B. |
| **Allocation failure** | `failslab`, `fail_page_alloc`, at each place | clean error, no leak, no fence left open |
| **Suspend under load** | suspend with jobs running and waiting | no job is lost: the suspend is refused while a core is busy, and RGA work that became ready meanwhile starts after resume |
| **Encoder pair** | jobs on both encoder cores, one of them killed | the other one ends; the next pair works |
| **Hard CCU** | [its test plan](../mpp/docs/hard-ccu-test-plan.md) | see there |
| **Fences** | an acquire fence that never signals, or signals an error; both values of `user_close_fence` | right status, right owner of the file descriptor |

A row passes when the error code is right, all fences signalled, the counters moved as
expected, and the next job works. Do it in a loop, not once.

## 5. Fuzzing (net-new)

Both device nodes take structured data from programs without privileges.

- **syzkaller** is the main tool. The description of both ABIs is kept in the private
  `rock-5b-security` repository, with its checks. Cover the message and batch grammar of
  `MPP_IOC_CFG_V1` also through `compat_ioctl`, and the full life of an RGA request. Start from
  recorded calls of the P2 programs, because random bytes do not get past the parsers.
- **Hardware safety.** A fuzzer will program strange strides and addresses. That is only
  acceptable because the IOMMU limits DMA. Use a board you can lose, with a serial console,
  `panic=10` and ramoops ([`debug-kernel.md`](./debug-kernel.md) §4).
- **First, the two small fuzzers of this repository**, on Kernel A:
  [`ioctl-fuzz-smoke.sh`](../tests/ioctl-fuzz-smoke.sh) changes ioctl payloads that do not
  submit. [`iommu-machinery-fuzz.sh`](../tests/iommu-machinery-fuzz.sh) runs RGA on scattered
  user memory with every offset inside a cache line, checks guard bytes on both sides, and can
  run beside AV1 decode. `run-conformance.sh --validate` only shows that they compile.

## 6. Security / ABI hardening review (in progress, human)

Tools do not replace reading. The method is that of [`bsp-audit.md`](./bsp-audit.md). Several
reviews of the rewrite have been done; their results are in the
[findings](../../findings/README.md), the last ones of
[2026-11-22](../../findings/2026-11-22-rewrite-6-18-64-7-4-rc3-rebase-and-driver-review.md),
[2026-12-20](../../findings/2026-12-20-rewrite-driver-critique-recovery-ownership-rule-duplication.md),
[2026-12-22](../../findings/2026-12-22-rewrite-bug-hunt-fixes-and-ownership-subtraction.md) and
[2026-12-23](../../findings/2026-12-23-rewrite-third-review-iotlb-and-overlay-placement.md).
The files are now small enough to review one at a time. What to look at in each:

- **Copies from and to userspace** (`mpp_ioctl.c`, `mpp_poll.c`, `rga_ioctl.c`): size checked
  before use, no pointer read twice, no uninitialised bytes in a reply.
- **User memory** (`rga_import.c`, `rga_userptr.c`): every pinned page is unpinned on every path.
- **File descriptors and fences** (`mpp_import.c`, `rga_fence.c`, `rga_resolve.c`): reference
  counts on every early return.
- **Locks**: the order is written down in the guide for
  [MPP](rewrite-driver-architecture/02-mpp-driver.md) and
  [RGA](rewrite-driver-architecture/03-rga-driver.md#49-locks). Lockdep checks it in P4.
- **Order of steps inside one file**: the layering check cannot see it. That a barrier is
  missing is seen by a reader or by nobody.

## 7. Production-readiness gate (definition of done)

Ship only when **all** hold, each with a dated record in
[`../../status.md`](../../status.md) / [`status.md`](./forward-port-status.md):

1. Every KUnit case of the [manifest](../tests/rewrite-kunit-manifest.tsv) green
   **under KASAN on the board**, recorded by `tests/rewrite-kunit-log-check.sh`;
   hardware-in-the-loop kselftests added (the KUnit cases themselves never open
   the device).
2. **Byte-exact** differential parity vs forward-port across the full P2 matrix —
   0 diffs (RGA pixels, VDEC YUV, VENC-vs-VENC bitstream).
3. Full `mpp-suite` / `librga-suite` / `gstreamer-suite` / `ffmpeg-suite` pass via the comparators
   with `PROFILE=rewrite RUN_COUNTER_CHECKS=1`; every unsupported profile
   returns `-EOPNOTSUPP` with no warning/hang/leak, and the default positive
   hardware-start/busy-time plus timeout/fault/error counter gates pass (the
   `tests/conformance.md` "expected rewrite result" rule, gated).
   `tests/rewrite-evidence-audit.sh` must also pass in normal mode with
   default artifact, counter-delta, clean dmesg, booted-KUnit, representative
   official-MPP core-case, and comparator requirements against paired
   forward-port/rewrite logs; its `--selftest` is only a maintenance check.
4. **72 h+ multi-instance soak**: 0 KASAN / KCSAN / lockdep / KMEMLEAK /
   DMA-debug splats; live import, MPP queue, RGA userptr-IOMMU, and boundary-
   shadow gauges return to baseline at idle, while cumulative job and
   `release_fence_count` counters stop changing. The latter is not an active-
   fence gauge; add one before claiming direct fence-reference leak coverage.
5. Every §4 fault scenario recovers cleanly, verified in a loop via debugfs.
6. syzkaller: multi-day run, 0 crashes, coverage plateau that **includes the
   recovery lines**.
7. Perf within an agreed ratio of the forward-port on Kernel C
   (`PERF_MAX_RATIO` in the `-compare.sh` gate; forward-port reference numbers in
   [`../tests/README.md`](../tests/README.md) "Observed results").

Until 1–7 hold, the hardware-validated stack stays the forward-port.

## 8. Scoped harness-maintenance backlog

This child scope improves the public harness without changing the risk order or
satisfying any production-readiness gate. Qualification work always takes
precedence, and each cleanup must preserve the command and evidence contracts
in [`../tests/conformance.md`](../tests/conformance.md).

The comparator-duplication item is closed: the five licensed
`*-suite-compare.sh` entry points are now thin launchers over the parameterized
`suite-compare.sh` engine, preserving suite-specific artifact policy and stable
commands.

- Give the remaining public single-purpose C/C++ probes a small manifest or
  runner so their coverage and privilege boundary are explicit. Destructive or
  memory-corruption triggers remain in the sibling `rock-5b-security`
  repository and must not be imported during this cleanup.
- Reconcile the external conformance seed's build helpers with the maintained
  `tests/build-*.sh` interfaces so the same third-party source is not built by
  two independently drifting recipes.

---

Cross-references: [rewrite-driver track](./rewrite-drivers.md) (what the drivers
implement, §2/§3 ABI facts, §6 pins), [`debug-kernel.md`](./debug-kernel.md)
(Kernel A / ramoops), [`kernel-drivers/tests/README.md`](../tests/README.md) (the smoke on-ramp)
and [`kernel-drivers/tests/conformance.md`](../tests/conformance.md) (the rewrite
build gate + `../rock-5b/build/rockchip-conformance` bundle), [`bsp-audit.md`](./bsp-audit.md)
(audit method), [`multicore-scheduling.md`](../mpp/docs/multicore-scheduling.md) (the
scheduling behaviour P4 exercises), [`hard-ccu-test-plan.md`](../mpp/docs/hard-ccu-test-plan.md)
(the opt-in HARD-CCU path in the §4 matrix), [kernel status](./forward-port-status.md) /
[`../../status.md`](../../status.md) (where results get recorded).
