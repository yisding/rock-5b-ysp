# Rewrite drivers split into many files and refactored

> Scope: clean-room rewrite MPP and RGA drivers (status track 4)
> Source: `drivers/video/rockchip/{mpp,rga}-rewrite`; before: `72739c352be9`, one file for
> each driver; after: `3a94f0ec108f`, 242 commits on Linux 6.18.71;
> on the fork since 2027-01-01 as `655d10eb4f32` on `rewrite-arch-6.18`
> Date: 2026-12-29, brought up to date 2026-12-31
> Trust: SOURCE-INSPECTED, COMPILE-VERIFIED, BOOT-VERIFIED; the drivers' logic checked in a
> virtual machine and against simulated hardware; PARTIAL: suspend, a release build and long
> runs are open

**Board result, 2026-12-31: good so far.** Under KASAN and lockdep they pass conformance, decode
overlapping frames exactly, and survive unbind under load
([first board run](2026-12-31-refactored-rewrite-drivers-first-board-run.md)). Suspend, a release build and a long run are still
to do. Everything below comes from before that run: from builds, from tests in a virtual machine,
and from reading.

**In no package yet.** Since 2027-01-01 the drivers are on the fork as `rewrite-arch-6.18`, a branch of
their own. The packages and the two maintained rewrite branches still have the one-file drivers. The [driver guide](../kernel-drivers/docs/rewrite-driver-architecture/README.md) and the
[architecture comparison](../kernel-drivers/docs/driver-architecture-comparison.md) describe the
refactored drivers since 2026-12-30. All other documents here describe the published ones; the
new build checks and test list are on the branch `rewrite-arch-docs` of this repository and land with
the drivers. Its other documents are older than those on `main`.

## Result

Each driver was one C file of about 24,000 lines. Now each is a directory with one file for each
subject, and a test file beside most of them. The interface to userspace is the same.

| | MPP before | MPP after | RGA before | RGA after |
|---|---:|---:|---:|---:|
| Driver code, lines | 16,423 | 13,056 | 12,889 | 10,860 |
| Longest function, lines | 315 | 66 | 293 | 69 |
| Functions over 80 lines | 27 | 0 | 18 | 0 |
| KUnit cases | 111 | 148 | 155 | 189 |

### Why

The drivers worked: the state before this change
[passed conformance on the board](2026-12-28-rewrite-6-18-alpha-first-board-boot-production-conformance.md)
the day before. But the
[review of 2026-12-20](2026-12-20-rewrite-driver-critique-recovery-ownership-rule-duplication.md)
had shown that they were too hard to change safely. The same rule stood in several places, and a
job that ended could take many paths. What was simplified:

- **One way for a job to end.** A job stays in the slot of its core until the core has stopped.
  Whoever comes first, the interrupt, the watchdog, an IOMMU fault, a close or an unbind, ends it.
  The records that proved who was allowed to do so are gone.
- **One place for each resource.** What a run has mapped, powered or switched on is recorded where
  it is held, and one function gives it back.
- **RGA requests in four steps:** find the buffers, check the request, choose a core, and work out
  the registers. Code that writes registers no longer reads the request from userspace.
- **Hard CCU alone in one file.** It can be removed by deleting three files and a few lines in
  thirteen others, which was tried. The owner decided to keep it until it has been
  [tested on the board](../kernel-drivers/mpp/docs/hard-ccu-test-plan.md).

### How it was checked

- **Against the old code.** The same random calls went to the old and the new driver on simulated
  hardware, and the results, register accesses and their order were compared, in the final checks with 12,288
  sequences for each driver. The RGA code that works out registers was compared on more than 280
  million random requests. Every difference was traced to a change made on purpose. Those that
  matter outside the driver are listed below.
- **KUnit** in a virtual machine. On 2026-12-30 all 337 cases passed with KASAN and lockdep
  on the final joined branch, on Linux 6.18.71, without a kernel report. Each driver passed
  the same way on the 7.4 line before the two were joined.
- **A last review of each whole driver** by readers who had not written it: 65 findings.
  50 are fixed, 7 were left with a reason, and 8 needed the owner. One of those 8, using
  the DMA API for user memory, is done.
- **Planted faults.** A reviewer who had not written the change broke the new code on purpose, in
  several hundred places over all steps, and looked at what the tests noticed. Where they noticed
  nothing, a test was added if one was possible. A few faults still go unnoticed; most need a real device.
- **Threads.** Many threads submitted, cancelled and closed RGA requests at once, under KASAN and
  lockdep.
- **Real address translation.** The way RGA3 gets user memory in one piece was also run against an
  emulated Arm SMMUv3: buffers from 2 KiB to 9 MiB arrive whole, and a failure half way is undone.
- Builds without warnings, with sparse, and without the tests. The KASAN build for the board
  has two, about stack size in test functions (see below). Both drivers were loaded and
  unloaded as modules 50 times, under KASAN and lockdep.

One thing is unexplained. Three times a run of the simulation reported a stalled CPU in the guest
(RCU stall), twice together with a warning from a self-test of the kernel
(`rcu_tasks_verify_work_fn()`). In the third case the host was heavily loaded, and the guest with
the old driver reported it as well. No function of the drivers was in the parts of the traces that
were read, and repeats were clean. The cause was not found.

### What changed in behaviour

For programs:

- **One decode stream may use both decoder cores at once** ([exact on the
  board](2026-12-31-refactored-rewrite-drivers-first-board-run.md#overlapping-frames)).
- Rare errors have other numbers: running out of memory while importing a buffer is now reported
  as such, and an RGA request that is closed while it moves to another core ends with `-EFAULT`.
- If several acquire fences of an RGA request fail, the first one in the request counts.
- A dma-buf of size 0 is refused.
- A job that reaches an MPP core which has failed ends with `-EIO`; before it was `-ENODEV`.

For scripts and people reading logs:

- MPP debugfs: the counter `quarantine_count` and the section `# clusters` are gone. Reading
  `state` can fail with `-EBUSY` while an encoder job starts or ends. The interrupt column is 0
  when the core is off.
- RGA debugfs appears before the first core has been probed.
- When a core does not stop, the messages of both drivers contain the word `retrying` and the
  error. On such a core, unbind and shutdown wait as before.

Inside:

- Shutting down a decoder pair ends its jobs at once with `-ESHUTDOWN`. Before, some of them were
  still started. Apart from the overlap and from hard CCU, this is the only place where MPP writes
  registers differently.
- After it has reset a core because of a decode error, the driver no longer waits for the bus to
  become idle. The reset has already stopped it.

### Bugs found and fixed

In code that runs today. The owner decided on 2026-12-30 not to carry these fixes back to the
published drivers; they come with the refactored ones. The exception is the
[encoder fix](2026-12-30-kernel-lines-on-6-18-71-and-7-4.md#the-encoder-fix), which both have.

- **A buffer had two addresses.** The two decoder cores share one address space, but the driver
  mapped a buffer once for each core. The cores recognise a common reference frame by its address,
  so the later frame did not wait for the earlier one. The fix (`fab77cd87173`) records that address
  registers read back on an RK3588 differed for every reference that came from the other core. This
  is a likely cause of the
  [corruption](2026-08-07-rewrite-mpp-same-session-dual-core-dispatch-race.md) that led to the
  limit of one decode job per session. A buffer is now mapped once per address space, and the limit
  is gone from the code. On the board the picture is
  [right with overlapping frames](2026-12-31-refactored-rewrite-drivers-first-board-run.md#overlapping-frames).
- After a core had been removed, a cached import could keep an address that was no longer valid.
- A failed probe of an MPP core freed a structure before the IOMMU fault handler that uses it was
  removed.
- RGA left an interrupt line masked, or unmasked on a dead core, after some failed recoveries.
- On the mainline line, RGA did not wait for the end of cache maintenance before a start, when it
  had mapped user memory itself. Since Linux 7.1 the driver had to do this. It could also not be
  linked as a module. RGA now leaves both the addresses and the cache maintenance to the DMA API
  (`dma_iova_link()`), and needs no export from `dma-iommu.c` any more.
- Unloading the RGA module did not wait for work that was still waiting for a fence.
- A system suspend could fail a frame that was just being started. Such a frame now waits for
  resume.
- An AV1 frame could be reported as finished, and good, before the hardware was done.
- An interrupt of the AV1 output compressor was not acknowledged while a job was ending.
- A signal pending in one process could fail another process's RGA job.
- A close that waited for a dead RGA core blocked the unbind of the healthy ones.

In hard CCU, which no board uses: an interrupt could be lost, a fault handler could read a register
of a core in reset, the coordinator could be told to use cores that were not switched on, a start
that found no core left could block every later one, and a forced stop could take the decoder out of
use until reboot. The refactor itself added one more, a missing check when a core and its
coordinator are set to different modes; its review found it.

In the checks: one KUnit case could not fail. One static check had reported success without
running, and three of four pattern rules had never been read by their tool. The old source audits
are replaced by one short rule table, `rewrite-layering-check.py`, on the documentation branch.

## Boundary

- **The checks above did not use an RK3588.** The simulation has no real clocks, resets, caches or
  IOMMU. It runs one thread, never suspends, and its cores always stop.
- The [board run](2026-12-31-refactored-rewrite-drivers-first-board-run.md) covers bit-exact output, decoding speed and
  unbind under load. Suspend, and recovery after a real timeout or IOMMU fault, are still to be
  measured.
- Hard CCU has never run on hardware, before or after.
- Several known defects are still there, among them the loss of AV1 until reboot after one error.
  They are in the [consolidation plan](../kernel-drivers/docs/rewrite-consolidation-plan.md).

## Open questions for the owner

- **RGA release fences.** An RGA job takes the reservation lock of its DMA-BUFs before it can
  signal its fence. Linux's rules for fences forbid that: whoever waits for the fence while
  holding the lock stalls. Should the fence signal before the buffers are unmapped, or should
  mappings be kept?
- **RGA2 reset.** A core whose reset before a start times out stays in service and fails job
  after job. May that path use the full recovery, which can take the core out of service?
- **Error code.** An unsupported RGA request that waits for a fence ends with `-ENODEV`, as if
  the hardware were gone. May it be `-EOPNOTSUPP`?
- **Upstream habits.** Who is named as maintainer, and is a device tree binding wanted?

## The kernel for the board test

Built on 2026-12-30 with the `rewrite-debug` flavor of `build-kernel.sh`, from the final
commit. Booted on 2026-12-31 ([result](2026-12-31-refactored-rewrite-drivers-first-board-run.md)).

| Item | Value |
|---|---|
| Build hash | `P9377-Cad24` |
| Release | `6.18.71-video-rewrite-kasan-rockchip64` |
| Embedded source | `(g3a94f0ec108f)` |
| Checked in the package | `KASAN`, `PROVE_LOCKING`, `DMA_API_DEBUG`, both drivers and both KUnit suites built in |
| Image in memory | 114 MiB; the board's load map has room for 188 MiB |
| Build log | no error; two warnings, both for test functions whose stack frame is over 2,048 bytes under KASAN (`rga_ioctl_kunit.c`: 2,176, `rga_job_kunit.c`: 2,096) |
| Build time | 386 minutes, on a busy and hot board |

Compared with the last KASAN build, `P7e7d-Cad24`, the configuration lists more security
modules in `CONFIG_LSM`. That comes from Armbian's configuration, not from the drivers.

## Verification gate

On one boot of that kernel, then again on a release kernel:

1. The KUnit gate passes, with the documentation branch's list of 148 + 189 cases.
2. The [conformance run](../kernel-drivers/tests/conformance.md) passes every required case, and
   the librga outputs equal those of 2026-12-28.
3. H.264 and HEVC streams with overlapping frames decode bit-exact in many repeats, under load too.
4. Unbind and rebind of each core, and suspend and resume, while jobs run.
5. A short RGA copy in a loop is not slower than before.

On 2026-12-31, on the KASAN kernel, 1, 2 and 3 passed, and so did the unbind part of 4, for three
of the cores ([result](2026-12-31-refactored-rewrite-drivers-first-board-run.md)). Suspend, 5, and everything on a release kernel are open.
