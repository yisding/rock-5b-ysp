# Clean-room rewrite drivers — `mpp-rewrite` & `rga-rewrite`

A second, independent implementation track: **public-API-only reimplementations
of the `/dev/mpp_service` and `/dev/rga` userspace ABIs**, written against the
ABI knowledge documented in [uAPI guide](./dev-uapis.md) rather than by carrying
the BSP code. This is the *opposite* strategy to the conservative forward-port
([forward-port guide](../../kernel-versions/docs/vendor-forward-port.md), which keeps ~87% of the vendor code
byte-identical, [vendor delta](./vendor-delta.md)): no BSP `.c` file is compiled,
adapted, or copied into these drivers, and every kernel interface is a public
one — devm-managed MMIO/IRQ/clock/reset discovery, public
`dma_buf_attach`/`map` for fd imports, the public DMA API
(`dmam_alloc_coherent`) for RCB scratch instead of the BSP's fixed-IOVA SRAM
reservation, runtime PM, and plain threaded IRQs.

How the drivers work is in the [architecture guide](rewrite-driver-architecture/README.md).
This page compares them with the forward port and records what they support and where the
code is.

### What "clean-room" does and does not mean here

**It is not a Chinese wall, and the code does not pretend otherwise.** These
drivers were written by someone reading the BSP as a behavioural reference, and
they cite it: comments name the BSP as the source of a constant or a rule, for
example `rga2_regs.h` "RK3588 RGA2E envelope (BSP rga_hw_config.c rga2e_data)".
Register offsets, bit positions, and the
fd-translation table contents are functional facts about the silicon that any
correct driver must reproduce, and several match the vendor headers exactly.

What the track does claim, and what an audit can check:

- **No vendor expression was copied.** Subtracting identifiers the shared UAPI
  headers force, the identifier intersection with the vendor RGA implementation
  is one explicitly attributed macro name plus the filename citations. No vendor
  accessor macros, no copied function names, no copied comment prose.
- **Derivations are attributed inline** rather than presented as originally
  derived.
- **Every kernel-facing interface is public**, which is the property that makes
  the track maintainable across kernel versions and is the actual point of it.

> **Qualified 2026-12-20 by** the
> [driver critique](../../findings/2026-12-20-rewrite-driver-critique-recovery-ownership-rule-duplication.md#4-two-headline-claims-are-overstated).
> The third claim holds for MMIO, IRQ, clock, reset, dma-buf and runtime PM. It
> does not hold for the IOMMU: the drivers call functions this branch adds to
> `rockchip-iommu.c` and `vsi-iommu.c`, for faults and for the restore after a
> reset. Until 2026-12-29 RGA also allocated IOVA by hand, through an export added
> to `dma-iommu.c`; it uses the public `dma_iova_*` functions now
> ([decision D4](./rewrite-consolidation-plan.md#decisions-for-the-owner)).

The accurate one-line description is *"an independent implementation written
against the BSP source as a behavioural reference, with no vendor expression
copied and derivations attributed inline."* The phrase "clean-room" survives
in this repo as the **name of the track**, distinguishing it from the
BSP-derived forward port; it is not a provenance assertion. Earlier revisions of
this page said the BSP `.c` files were "not used at all", which the code's own
comments contradict — see
[round 3](../../findings/2026-08-01-rewrite-driver-review-round-3.md) §13.

> **Status: advanced bring-up, not yet the replacement.** MPP covers the RK3588
> userspace ABI that current programs use. RGA covers the part of the ABI that
> librga, FFmpeg, GStreamer and display code use. On 2026-12-28 the release build
> of the 6.18 line passed every required conformance case on the board
> ([finding](../../findings/2026-12-28-rewrite-6-18-alpha-first-board-boot-production-conformance.md)).
> On 2026-12-29 both drivers were
> [split into many files and refactored](../../findings/2026-12-29-rewrite-drivers-split-and-refactored.md).
> **The refactored drivers have not run on the board yet.** Location and pins are in §6.

<a id="current-comparison-2026-08-11"></a>

## Current comparison

The forward port is the broader and better measured path. The rewrite is the narrower
path that is easier to maintain; what is uncertain about it is how it behaves when real
hardware goes wrong. The [architecture comparison](./driver-architecture-comparison.md)
shows both in charts.

| | Forward port (`mpp/`, `rga3/`) | Rewrite (`mpp-rewrite/`, `rga-rewrite/`) |
|---|---|---|
| Goal | Keep Rockchip's behavior and move the BSP stack to Linux 6.18. | Keep the userspace contract of the ROCK 5B; replace the inside with public kernel interfaces and one owner per resource. |
| Code | Rockchip 6.1 BSP, ~87% unchanged, plus a hardening series. | Independent. |
| Hardware | Broad: RKVENC2/RKVDEC2, RGA2/RGA3, AV1, and helper code for older chips. | RK3588 only: RKVENC2/RKVDEC2, AV1, RGA2/RGA3. No JPEG, no older VDPU/VPU blocks. |
| ABI | The vendor ABI with its history. | What current `mpp-rockchip`, `librga`, FFmpeg and GStreamer use, written down in two `ABI.rst` files. Everything else gets an explicit error. |
| State and lifetime | Global managers for services, requests and memory hand work to each core. | A file owns its handles and jobs. A job holds references to all buffers it uses. A core holds the job it is working on. For each driver one function ends a job, whatever the reason. |
| DMA and IOMMU | Compatibility shims and vendor mapping code, hardened step by step. | Public dma-buf and DMA API, plus a few functions this branch adds to the IOMMU drivers. RGA maps a buffer for one run, while the core is powered. MPP maps when a buffer is imported. |
| Kernel versions | 6.18, with `compat/` glue. | The driver directories are identical on 6.18 and mainline. 6.18 has booted on the board; mainline has not. |
| Source | Many C files and headers; behavior crosses global managers and callbacks. | One file per responsibility; each `.c` file opens with what it owns and which lock protects it. A [layering check](../tests/rewrite-layering-check.py) keeps it that way. |
| Tests in the kernel | None. | KUnit suites beside most files ([manifest](../tests/rewrite-kunit-manifest.tsv)), run in a KVM guest by the build gate and on the board by the debug kernel. |
| Evidence on the board | Broad: conformance, bit-exact output, sanitizers, unbind tests, performance. | Conformance passes with bit-exact H.264, HEVC, VP9 and AV1 decode, before the refactor and in a release build ([finding](../../findings/2026-12-28-rewrite-6-18-alpha-first-board-boot-production-conformance.md)). Unbind under load, long runs and performance are untested. [Status track 4](../../status.md#dashboard) is current. |
| Role today | What ships, and the reference to compare with. | Candidate successor. |

So this is not old code against clean code. It is breadth and experience against
containment and ease of maintenance. The forward port wins on supported hardware and on
measured results. The rewrite wins on portability, on refusing what it cannot do, and on
code that can be checked.

Neither removes the risk of the other. Bugs of the forward port under KASAN and hostile
close or reset tests came from global ownership, which is what the rewrite changed. But
defects of the rewrite in recovery, device-tree resources and shared interrupts showed that
a clearer design does not replace a test on the board.

The two have learned from each other. The rewrite took over fixes for 10-bit layout, import
spans, fence and close races, slice polling and recovery. That makes the forward port a good
reference to compare with. Keep it as the default until the rewrite passes the same media
tests, the hostile recovery tests, the performance limit and a long run.

Kconfig makes the two tracks **mutually exclusive per device node**:
`ROCKCHIP_MPP_REWRITE` depends on `!ROCKCHIP_MPP_SERVICE` and registers
`/dev/mpp_service` in its place; `ROCKCHIP_RGA_REWRITE` depends on
`!ROCKCHIP_MULTI_RGA && !VIDEO_ROCKCHIP_RGA` and registers `/dev/rga`. The rewrite binds
the forward port's device-tree nodes: `rockchip,rkv-encoder-v2-core`,
`rockchip,rkv-decoder-v2`, both CCU compatibles, `rockchip,av1-decoder`, and the RGA2/RGA3
compatibles including mainline's `rockchip,rk3588-rga`.

AV1 on the RK3588 has a hardware block of its own (Verisilicon VPU981) with its own IOMMU
and a second block for compressed output. Both the forward port and the rewrite drive it
behind `/dev/mpp_service`. The Hantro V4L2 path to the same block is another userspace ABI.
See [RK3588 AV1 decode](../av1/docs/av1-rk3588.md) and the
[AV1 rewrite assessment](../av1/docs/av1-rewrite-assessment.md).

FFmpeg and GStreamer register more codecs than the rewrite can run: H.263, MJPEG, MPEG-1/2/4
and VP8 also appear in their lists. That is discovery in userspace, not a promise of the
kernel.

| Codec path | Rewrite | Why |
|---|---|---|
| H.264, H.265 and VP9 decode | supported, bit-exact on the board on 2026-12-28 | RKVDEC2 |
| H.264, H.265 encode | supported, on the board on 2026-12-28 | RKVENC2 |
| AV1 decode | supported, bit-exact on the board on 2026-12-28 | separate block |
| VP8, MPEG-1/2/4, H.263 decode | not supported | libmpp uses older VDPU blocks for them, which the rewrite does not bind |
| MJPEG | not supported | separate JPEG hardware; a non-goal |

Each driver has an **`ABI.rst`** beside its code. It lists what is implemented, what is
recognized but refused, and what is out of scope, and it is the authority. §2 and §3 say
only what it does not: the reasons.

---

## 1. Size, shape, and upstream-RGA comparison

The codec side of
`/dev/mpp_service` is mostly a register-job conveyor: userspace MPP/HAL code
builds codec-specific register images, while the kernel validates the message
stream, translates fd references to IOVAs, writes registers, handles IRQs and
timeouts, and copies readback registers to userspace. The kernel does not encode
H.264/H.265 policy or build codec recipes.

The `/dev/rga` ABI is more semantic. Userspace asks for blit/fill/scale/
color-convert/rotate/alpha operations with real image formats, strides, planes,
rectangles, fences, compression modes, and core masks. The kernel must normalize
those requests, choose an RGA2/RGA3-capable core, map buffers against that core's
DMA device, and emit the command words itself.

The hardware model is therefore the same as in the vendor driver: copy the request, find
the buffers, choose a core, write the commands, wait for an interrupt. The difference is who
owns what, and what is left out: `rga_drvdata`, scheduler policy, the global `rga_mm`, the
debug and procfs machinery, support for older chips and the walking of page tables.

### Size today

Lines of the driver without its tests:

| Date | MPP | RGA | What had just happened |
|------|----:|----:|---|
| 2026-07-01 | 3,197 | 6,721 | first commit |
| 2026-08-07 | 12,546 | 14,736 | AV1 merged, fixes from review |
| 2026-08-11 | 16,910 | 15,851 | ownership refactor |
| 2026-12-20 | 17,402 | 16,465 | see below |
| 2026-12-23 | 16,423 | 12,889 | [reduction](../../findings/2026-12-23-rewrite-drivers-reduced-vm-checked.md) |
| 2026-12-29 | 13,395 | 10,902 | [split and refactor](../../findings/2026-12-29-rewrite-drivers-split-and-refactored.md) |

The maintained forward port, measured on 2026-12-20, has 17,633 lines for the same MPP
hardware and 22,431 for RGA. Neither side contains tests in these numbers. Hard CCU, which
the shipped device tree does not use, is about 1,700 of the MPP lines
([decision D1](rewrite-consolidation-plan.md#decisions-for-the-owner)).

Two things shaped the size. The ABI is a fixed cost: most of the RGA driver is validation,
layout, mapping and command words, whatever the design inside. And until December each defect
added a guard, a state or a counter, and nothing was removed.

### Size accounting at the 2026-12-20 tip

This is the measurement from which the reduction started. Measured at `rk3588-rewrite-6.18@ab169b790c70` from Git objects. "Production"
is each driver's C file outside its main embedded KUnit block; the few
test-only hooks elsewhere in the file are not subtracted. The forward-port
figures count `*.c` and `*.h`: for MPP the RK3588 core plus AV1
(`mpp_common`, `mpp_service`, `mpp_iommu`, `mpp_rkvenc2`, `mpp_rkvdec2`,
`mpp_rkvdec2_link`, `mpp_av1dec` and `mpp_debug.h`), and for RGA all of
`rga3/`. This is source accounting, not an object-size or complexity
measurement.

| Driver | Rewrite production | Rewrite KUnit | Forward-port copy on the rewrite branch | Maintained forward port `rk3588-video-6.18@a19115942524` |
|--------|-------------------:|--------------:|----------------------------------------:|-----------------------------------------------------------:|
| MPP | 17,402 | 9,193 | 16,630 | 17,633 |
| RGA | 16,465 | 12,520 | 21,090 | 22,431 |

The MPP rewrite is 4.6% larger than the older forward-port copy and 1.3%
smaller than the maintained one. The RGA rewrite is 21.9% and 26.6% smaller.

By 2026-12-20 the code for ownership and recovery, with the declarations of its objects, had
grown to about 7,000 of the MPP lines, three times the size of the three codec backends. The
[critique of that day](../../findings/2026-12-20-rewrite-driver-critique-recovery-ownership-rule-duplication.md)
has the details. In July, before the ownership refactor, the drivers were 37 to 49 percent
smaller than the forward port.

### RGA architecture: forward port vs rewrite

Both drivers own `/dev/rga`, consume the same request shapes, bind the same
RK3588 RGA2/RGA3 nodes, and ultimately perform the same silicon-mandated stages:
copy and normalize a request, resolve buffers, choose a core, emit a command
buffer, start hardware, and wait for an interrupt. The redesign is in how state
and lifetime flow through those stages.

The forward port is a **global BSP subsystem with pluggable backends**:

```text
open
  -> lightweight session identity
  -> request in the global pending-request manager
  -> request expanded into N independent jobs
  -> global policy chooses a scheduler/core for each job
  -> global rga_mm resolves buffers
  -> backend-ops table generates RGA2/RGA3 registers
  -> per-core todo_list + running_job
  -> IRQ looks the request up by id and updates completion counters
```

In the rewrite, a file owns its handles, and one job goes through the driver as one object:

```text
open
  -> session: buffer handles, request ids, unfinished jobs
  -> submit builds a job: copied tasks, references to all imports, fences
  -> acquire fences are waited for one after the other
  -> the job is queued on the least busy core that can run its current task
  -> run: power on, map the buffers, finish the plan, write commands, arm deadline, start
  -> interrupt, deadline, fault or abort takes the job out of the core's slot
  -> run ends: unmap, free commands, power off
  -> next task is queued, or the job completes and its fence signals
```

| Object | Forward port | Rewrite |
|--------|--------------|---------|
| Global state | `rga_drvdata` owns schedulers, the memory manager, pending requests, sessions, fence context and debugger | `struct rk_rga_service` has the list of cores, the list of open files and the counters |
| Session | mostly process identity and a reference count | owns buffer handles, request ids and its unfinished jobs |
| Request | in a global list of pending requests | only an id; every submit brings its own tasks |
| Imports | in the global `rga_mm`, tied to one scheduler | belong to the session; each job has its own references; no device address |
| Job | refers to a request by number and gets resources through global managers | owns its tasks, imports, fences and result |
| One task on one core | `rga_job` is one task | `struct rk_rga_run`, part of the job: plan, mappings, command words, deadline, what the interrupt said |
| Hardware | entry in a global array, with `todo_list` and `running_job` | `struct rk_rga_hw`: its queue, `active` (the job that has the core), and its locks |

#### Multi-task request model

The forward port's `rga_request_commit()` loops over the task array and creates
one independently scheduled `rga_job` per task. Eligible tasks can land on
different cores and run concurrently; the request completes when its
finished-plus-failed count reaches the task count.

The rewrite keeps `tasks[]` and `current_task` in one job. Completion advances
the index and queues that same job again, perhaps on a different RGA2 or
RGA3 core for the next task. Tasks in one request therefore run serially under
one completion/release fence. This makes ordering and lifetime explicit, at the
cost of less cross-core parallelism for independent tasks packed into one
request.

This is **per-request serialization**, not global RGA serialization. Three
levels that userspace and the two drivers all call a "job" are worth separating:

- an **operation/task** is one `struct rga_req` (for example one resize);
- a userspace **request/job** is one `imbeginJob()` ... `imendJob()` container,
  potentially holding several tasks;
- a hardware **job** is the unit occupying one RGA core until an interrupt.

For two independent tasks in one userspace request, the execution shapes are:

```text
Forward port                         Rewrite

request {A, B}                       request {A, B}
  A -> RGA3 core 0 ----+               A -> best core -> IRQ
  B -> RGA3 core 1 ----+-> fence             |
                                             +-> B -> best core -> IRQ -> fence
```

The rewrite can move task B to a different core after A finishes, but core
mobility is not overlap. While A is active, however, a task from an unrelated
request can run on another core:

```text
request 10, task A -> RGA3 core 0
request 11, task X -> RGA3 core 1       (concurrent under either driver)
request 10, task B -> selected only after A completes
```

The observable difference therefore depends on the userspace calling shape:

| Calling shape | Forward port | Rewrite | Lost parallelism? |
|---------------|--------------|---------|-------------------|
| One task in one request | one hardware job | one hardware job | No |
| Several separate async one-task requests | requests can occupy different cores | requests can occupy different cores | No |
| Independent tasks packed into one request | one schedulable job per task | one task at a time from the parent job | Yes |
| Dependent tasks packed into one request | can overlap in the 6.18 oracle | execute in array order | Rewrite ordering is desirable |
| Tasks all forced to one core, or eligible on only one core | serialize at that core | serialize in the parent job | Usually no |

#### Does the serialization match current userspace?

For the current YSP media stack, mostly yes. The fixed librga tree
`a6322179c944` uses `rga_single_task_submit()` for the ordinary `imresize`,
`imcrop`, `imcvtcolor`, `improcess`, copy, rotate, blend, fill, mosaic, and
related single-operation APIs (`im2d_api/src/im2d.cpp:935-1503,1553-1573`).
With no positive job handle, `rga_task_submit()` issues one legacy sync/async
ioctl; only the explicit Task API appends the generated `rga_req` to
`job->req[]` and later sends `job->task_count` through
`RGA_IOC_REQUEST_SUBMIT` (`im2d_api/src/im2d_impl.cpp:3028-3049,3192-3253`).

The main current consumers have the same one-task-per-request shape:

| Consumer | Kernel-visible submission shape | Where its parallelism comes from |
|----------|---------------------------------|----------------------------------|
| ffmpeg-rockchip `scale_rkrga`, `vpp_rkrga`, `overlay_rkrga` | one `c_RkRgaBlit()` per frame operation (`libavfilter/rkrga_common.c:1266-1300`) | separate async frame requests; default `async_depth=2`, configurable through 4 (`vf_vpp_rkrga.c:481`) |
| JeffyCN GStreamer MPP conversion | one synchronous `c_RkRgaBlit()` per conversion (`gst/rockchipmpp/gstmpp.c:254`) | separate pipeline threads/instances, not a multi-task RGA request |
| Ordinary IM2D applications and the surveyed RKNN/camera/display helpers | individual resize/convert/crop/blit calls | separate calls, threads, frames, or explicit async fences |
| YSP's maintained multi-task smoke cases | rectangle-array and copy-chain jobs explicitly set `IM_JOB_FLAGS_EXEC_SEQUENTIAL` | serialization is requested; the copy chain is genuinely dependent and the rectangle case exercises the flag |

FFmpeg is the most important practical example. It submits asynchronous frame
operations and keeps a FIFO of release fences. At the default depth, frame N
and frame N+1 are separate kernel jobs and remain eligible for the two RGA3
cores concurrently under the rewrite. An overlay pre-processing blit is
explicitly synchronous before the final asynchronous composite because those
operations are dependent. The rewrite does not turn this into a globally
single-job pipeline.

The current source survey found no production Linux-media consumer that makes
multi-operation Task-API batches its normal throughput path. The exceptions in
the library and sample surface are narrower:

- `imcfa()` may submit a LUT update followed by CFA processing and explicitly
  creates the request with `IM_JOB_FLAGS_EXEC_SEQUENTIAL`; the dependency needs
  the rewrite's ordering.
- `immakeBorder()` uses ordinary, non-sequential Task-API jobs for up to four
  constant fills, or for top/bottom and then left/right copy pairs. Tasks within
  each phase normally touch independent regions and are a real, though
  specialized, opportunity for the forward port to overlap work.
- `imfillTaskArray()`, `imrectangleTaskArray()`, and `immosaicTaskArray()` can
  pack many independent regions into one request, as can an application's own
  `imbeginJob()`/`*Task()`/`imendJob()` sequence. Official librga drawing and
  splice samples exercise these shapes even though the main FFmpeg/GStreamer
  paths do not.
- A custom ML preprocessor that batches independent images or crops into one
  Task-API job would expose the difference directly. The public RKNN/RKNPU
  examples surveyed for this project instead use individual resize/convert
  calls.

#### Sequential flag mismatch

Current librga defines `IM_JOB_FLAGS_EXEC_SEQUENTIAL` as bit 6. Its 2.2.10
developer guide tells applications with task-to-task dependencies to pass that
flag to `imbeginJob()` so the tasks execute in order. That implies the default
job may contain independent tasks that are safe to overlap.

The original 6.1 and 6.6 BSP drivers do not implement the bit either. Rockchip
added the first implementation found in this audit later on `develop-5.10`, in
`02e0554b1e66` (`video: rockchip: rga3: support hardware batching`). That
implementation defines kernel-side `RGA_REQUEST_FLAGS_EXEC_SEQUENTIAL` as the
same bit 6, submits the flagged task array as one ordered hardware command
batch, and leaves unflagged tasks independently schedulable. Its follow-up
`0c1499fbace4` fixes slave-mode execution after master mode.

Of the drivers compared in July 2026, only the reconciled forward port exactly matches that
contract on 6.18:

| Driver | Default job | `IM_JOB_FLAGS_EXEC_SEQUENTIAL` job |
|--------|-------------|------------------------------------|
| BSP 6.1 `b4ef083dc0c3` / BSP 6.6 `1ba51b059f25` | fans every task out as an independent `rga_job` | still fans out; the bit is stored but never interpreted |
| Rockchip 5.10 `bfa51d2ab081` | fans unflagged tasks out independently | one ordered hardware command batch |
| Forward-port `18fae9957686` | fans every task out as an independent `rga_job` | still fans out; its header does not define bit 6 and regular request commit never interprets it |
| Reconciled local forward port `8d78edbe910c` | fans unflagged tasks out independently | one ordered hardware command batch, including the required master/slave follow-up |
| Rewrite | runs tasks one after another | also runs them one after another, so the order is right |

The published forward-port pin favors the performance semantics of an
independent batch but can violate the new dependency flag; the reconciled local
branch fixes that mismatch. The rewrite favors safe ordering but does not honor
the performance distinction for an unflagged independent batch. Storing the
request flags without using bit 6 is not full ABI behavior in either direction.
This is a BSP-carried compatibility bug rather than a regression introduced by
the forward port. See
[the three-branch BSP comparison](./bsp-6.1-6.6-comparison.md#why-rockchip-510-is-the-newest-rga-donor)
for the larger set of 5.10-only RGA changes and the recommended port order.

#### When the difference can matter

For two large independent tasks eligible on the two RGA3 cores, the idealized
batch latency changes from roughly `max(time(A), time(B))` in the forward port
to `time(A) + time(B)` plus an IRQ/requeue boundary in the rewrite. A compatible
mix of RGA2 and RGA3 work can expose another overlap opportunity. Real scaling
will be lower than the core count when both operations compete for DDR
bandwidth. For very small rectangles, command preparation, mapping, power, IRQ,
and requeue overhead may dominate, although the absolute delay may still be
small.

The loss is therefore most credible for large independent images, many
independent drawing regions, or explicit batched preprocessing. It should not
affect ordinary single-operation calls, dependency chains, work forced to one
core, or FFmpeg-style concurrency made from separate asynchronous requests.
There is no paired forward-port/rewrite hardware timing in this repository yet,
so this is a source-level conclusion rather than a measured claim.

Userspace can retain parallelism today by submitting independent operations as
separate `IM_ASYNC` one-task requests and waiting on their separate fences. The
complete kernel-side design would preserve the rewrite's parent ownership and
aggregate release fence while:

1. keeping the current `current_task` progression when request bit 6 is set;
2. creating independently schedulable child jobs for an unflagged request;
3. completing the parent only after every child succeeds or fails; and
4. draining all children through the same close, timeout, fault, and removal
   ownership rules.

That would restore current librga's ordering/performance distinction, but it
also reintroduces the multi-child completion and teardown state that the
rewrite's serial parent deliberately avoided.

#### Scheduling and backend abstraction

The forward port has a traditional BSP framework split: `rga_policy.c` picks a scheduler for
the request, each `rga_scheduler_t` has a `todo_list` and a `running_job`, and
`struct rga_backend_ops` has the functions of one engine generation. `rga2_reg_info.c`,
`rga3_reg_info.c` and `rga_hw_config.c` cover many chips.

The rewrite asks both engines whether they can run a task and queues it on the least busy
core that can, within the core mask of the request. On equal load it prefers RGA3. Code that
is not about one engine calls through `struct rk_rga_engine`. That is a table of functions
too, but it covers the two engines of the RK3588 only, and what an engine cannot do is
refused with `-EOPNOTSUPP` before anything runs.

#### Mapping and command words

The forward port's `rga_mm` handles dma-bufs, virtual and physical addresses, internal buffers
and several MMU modes. It chooses a scheduler before it maps.

The rewrite refuses physical addresses. An import keeps the dma-buf or the pinned pages; the
mapping for the chosen core belongs to the run and exists only while the core is powered.
User pages that the DMA API would split get one address range from the driver
([RGA userptr and IOMMU](../rga/docs/userptr-iommu.md)). The code that writes command words
reads only the finished `struct rk_rga_plan` and cannot fail. A handle can be released while
the hardware still uses the buffer: the job has its own reference.

#### Fences and close

In the forward port the request owns the release fence, and each finished job looks up its
request to count. In the rewrite the job owns its fence. Close marks the session as closing,
cancels jobs that wait for a fence, removes queued jobs, stops running ones, waits until none
is left, and then releases handles. The number of a release fence is copied to userspace
before the file is installed, so an error there cannot close a descriptor that another thread
has just reused.

#### When a run ends badly

The forward port keeps the BSP's state bits, `running_job`, soft reset and lookup of requests.
In the rewrite whoever takes the job out of the slot of the core ends the run; everybody else
finds the slot empty. An interrupt or a deadline counts only if it belongs to the present run.
If the reset cannot show that the engine stopped, the job stays in the slot with its
mappings, commands and power, and the core gets no more work. The
[guide](rewrite-driver-architecture/03-rga-driver.md#47-when-something-goes-wrong) has the
cases.

| Forward port | Rewrite |
|----------------------------|-----------------------|
| supports many chips; proven on hardware | RK3588 only; less experience on hardware |
| tasks of one request can run on several cores at once | tasks of one request run in turn, which makes order and fences simple |
| physical, virtual and dma-buf addresses, BSP MMU modes | dma-buf and user memory; physical addresses refused |
| BSP debugger | counters, a list of the last refused requests, and KUnit |

Rockchip's later `develop-5.10` work on RGA was compared separately; see
[the reconciliation](../rga/docs/rewrite-5.10-reconciliation.md).

### Upstream-style V4L2 RGA3 in `../rock-5b/kernel/linux`

The separate upstream-oriented RGA support compared on 2026-07-02 was the sibling
`../rock-5b/kernel/linux` checkout on branch `rk3588-rewrite-mainline` at commit
`180ee72a9a80`, now reachable in the public `linux-rock5b/rk3588-rewrite-mainline`
history. The relevant tree is `drivers/media/platform/rockchip/rga/`, about
3,168 lines.

That driver is **not** a smaller `/dev/rga` replacement. It is a mainline-style
V4L2 mem2mem driver (`/dev/videoX`) with `V4L2_CAP_VIDEO_M2M_MPLANE |
V4L2_CAP_STREAMING`, `VB2_MMAP | VB2_DMABUF` queues, and RK3588 binding through
`rockchip,rk3588-rga3` -> `rga3_hw`. For RGA3, the command path programs one
source window (`WIN0`) to the writeback path (`WR`): scale, format/stride/CSC,
addresses, command buffer, master-mode start, and frame-done IRQ. It deliberately
exposes only the first RGA3 core until multicore scheduling lands.

Besides multicore, the current RGA3 V4L2 path is missing these vendor/librga
capabilities:

- No `/dev/rga` ABI or `librga` compatibility: no Rockchip buffer handles,
  request create/config/submit ioctls, core masks, multi-task requests, or
  explicit `sync_file` ioctl surface.
- No RGA3 rotate/flip/background-color controls. The generic V4L2 controls exist
  only behind feature flags, and `rga3_hw.features = 0`.
- No second input (`WIN1`), pattern/overlay composition, or Porter-Duff alpha
  blend surface. The RGA3 command code explicitly uses only `WIN0` because two
  inputs are not supported there yet.
- No RGA3 color fill, pattern fill, ROP, color key, OSD, mosaic, dither, or
  neural-network/quantize helpers from the vendor/librga feature surface.
- No compressed or tiled layouts: no AFBC/RFBC/FBC/tile decode or encode.
- Narrower format coverage: no 10-bit YUV, no YUV444, no planar YUV on RGA3,
  and several RGB formats are input-only.
- Incomplete crop/compose semantics for RGA3. The V4L2 selection API stores crop
  and compose rectangles, but the RGA3 command generator currently uses only the
  source crop width/height and full output size; it does not program source
  offsets or arbitrary destination placement.
- Thin error and recovery handling: the RGA3 IRQ path clears interrupts and
  returns frame-done status, but does not yet provide vendor-style error-bit
  diagnosis, timeout recovery, or reset policy.

So the upstream V4L2 driver is small because its current contract is narrow:
one-source scale/convert/blit through V4L2. It is the right mainline direction,
but it is not close to the vendor `/dev/rga`/`librga` feature surface yet.

## 2. What the MPP ABI needs, and why

`mpp-rewrite/ABI.rst` is the contract. These are the facts behind it that cost time to
find out.

| Area | What a compatible driver must do |
|------|---|
| Batches | libmpp sends all jobs of an ioctl first and polls afterwards. Jobs are therefore submitted before any poll of the same ioctl runs. Up to 64 messages. |
| `MPP_CMD_SET_SESSION_FD` | One ioctl can carry jobs of several sessions. A bad file descriptor is reported in its own entry (`mpp_bat_msg.ret`), not by the ioctl. |
| Hardware ID | libmpp chooses its register layout by the value of `MPP_CMD_QUERY_HW_ID`. The driver reads register 0 at probe and refuses a core with another ID, because all its tables are for VEPU580, VDPU381 and the RK3588 AV1 block. |
| Order of the cores | A core takes its number from its device-tree alias. `rockchip,core-mask` says which bits of the CCU registers belong to a decoder core. Wrong values fail at probe. |
| `/proc/mpp_service/supports-cmd` | libmpp asks for commands only if this file exists. |
| Client type | Binding is final for a session: the same type again is fine, another one gives `-EBUSY`. |
| Translation table | Its elements are `u16`. The built-in table of address registers always applies as well, so leaving a register out cannot smuggle an address past the driver. |
| Buffer addresses | The codecs have 32-bit address registers. A buffer must be one gapless range in the first 4 GiB of the IOMMU's space. Cores in one IOMMU group share one mapping: the two decoder cores pair a reference with the frame still producing it by address. |
| End-exclusive limit | libmpp has always programmed the encoder's "end of bitstream buffer" register one byte past the buffer. Refusing that breaks every encode. |
| Registers left out of a write | A core keeps the values of the last job. Address and format registers are therefore always written from the job's own image. |
| `MPP_CMD_SET_ERR_REF_HACK` | Sent by libmpp while it probes the H.264 decoder. It must be accepted and ignored. |
| RCB scratch memory | The BSP uses SRAM at fixed addresses. The rewrite uses coherent memory, sized from `rockchip,rcb-iova`. |
| Polling | A nonblocking poll of an unfinished job returns `-EAGAIN` and keeps the job. The last slice of a frame is reported together with the end of the job, never before. |
| Reset and close | A running frame is not interrupted: they wait up to a second for it. On AV1 a reset cannot show that the block stopped, so this wait is what keeps a killed program from taking the decoder away from everyone. |

Two device-tree modes exist for the pair of decoder cores. SOFT is the default and what the
Rock 5B uses: the driver picks a core for each frame. In HARD the CCU gives frames to the
cores itself. It is implemented, isolated in one file, and has never run on the board; the
[test plan](../mpp/docs/hard-ccu-test-plan.md) says how to change that.

Refused: `MPP_IOC_CFG_V2`, `MPP_FLAGS_SECURE_MODE`, and libmpp's unused batch-server shape.
There are no sync-file fences in this ABI.

---

## 3. What the RGA ABI needs, and why

`rga-rewrite/ABI.rst` is the contract, with the tables of supported formats and operations.
See also Part B of the
[userspace library guide](../../vendor-libraries/docs/how-the-userspace-libs-work.md).

- **The version selects the features.** librga expects RGA2E `3.2.63318` and RGA3
  `3.0.76831` from `RGA_IOC_GET_HW_VERSION`. With another value it silently picks another
  table of capabilities. The driver reads the version register at probe and refuses a core
  with any other value.
- **Both generations of ioctls must exist**: `RGA_GET_VERSION` and `RGA2_GET_VERSION`, and
  `RGA_IOC_GET_HW_VERSION` and `RGA_IOC_GET_DRVIER_VERSION`. The typo is part of the ABI.
  `RGA2_GET_VERSION` returns a positive value on success.
- **`RGA_CACHE_FLUSH`, `RGA_FLUSH`, `RGA2_FLUSH`, `RGA_GET_RESULT` and `RGA2_GET_RESULT`**
  do nothing and succeed.
- **Buffers** are dma-bufs or user memory, by handle or directly in the request. A direct
  address up to `INT_MAX` means a file descriptor. Physical addresses are refused.
- **Address range.** RGA2 reaches 32 bits. RGA3 has 40-bit streaming DMA and 32-bit command
  memory.
- **Register window of RGA3.** The BSP device tree gives RGA3 `0x1000` bytes, which overlap
  the IOMMU's registers. That works only because the BSP driver does not reserve them. The
  rewrite needs the `0x200` window of mainline
  ([device-tree guide](./device-tree.md#rga3-coreiommu-resource-ownership)).
- **Reset lines** are asserted, held and released by hand. `reset_control_reset()` does not
  work here: the Rockchip reset provider has no such operation.
- **`RGA_IOC_REQUEST_CONFIG` checks and keeps nothing.** Every submit brings its own tasks.
- **Errors of the request ioctls** are `-EFAULT`, as in the BSP. The real reason is in the
  `events` file in debugfs.
- **Acquire fences.** If `feature.user_close_fence` is 0, the kernel closes the file
  descriptor of the fence; older userspace relies on it. A descriptor of 0 means "no fence".
- **Core masks** are honored: RGA3 `0x1` and `0x2`, RGA2 `0x4` and `0x8`. A mask that names
  only a core that is absent is refused, not sent elsewhere.
- **librga swaps width and height of the destination for 90 and 270 degrees** before it calls
  the kernel, and always sends a clip window. Both must be understood.
- **Limits.** RGA3 needs windows of at least 68x2 pixels and scales between 1/8 and 8. RGA2
  needs 2x2, scales between 1/16 and 16, and writes at most 4096x4096. These come from the
  vendor's table, not from measurements.
- **Sleep.** Work accepted before a suspend that becomes ready meanwhile waits and starts at
  resume.

Not supported: physical addresses; RFBC and AFBC32x8; per-channel rotation; patterns other
than alpha overlay; and the other combinations that `ABI.rst` lists.

**Which programs use it.** Surveys on 2026-07-04 and 2026-07-06 of public code beyond FFmpeg,
GStreamer and librga's own samples found mainly image preparation for neural networks (RKNN):
resize, crop and color conversion with file descriptors or user memory. Android camera and
display code uses more, but is no target here. No Linux media program was found that needs
RFBC, per-channel rotation or physical addresses. The
[survey](../rga/docs/userspace-consumers.md) has the list, and
[`conformance.md`](../tests/conformance.md) the cases that cover it.

---

## 4. New uAPI facts (cross-folded into dev-uapis.md)

Three BSP ABI facts were learned during the rewrite and encoded in the
`include/uapi/linux/rk-mpp.h` extension (part of the §6 commit — **not** in
`patches/rk3588-rkvenc2-01…`, see [source-tree pins](../../docs/source-trees.md) §7):

| Name | Value | Fact |
|------|-------|------|
| `MPP_CMD_SET_ERR_REF_HACK` | `MPP_CMD_CONTROL_BASE + 4` | issued by current `mpp-rockchip` userspace for **VDPU382 H.264 capability probing**; a compatible kernel must accept it as **copy-in/discard** (rejecting it breaks probing) |
| `MPP_FLAGS_REG_OFFSET_ALONE` | `0x00000010` | the **true BSP name** for the flag dev-uapis.md knew as `REG_NO_OFFSET` (kept as an alias) — it marks the split between plain fd register values and separate offset records |
| `MPP_FLAGS_POLL_NON_BLOCK` | `0x00000020` | non-blocking poll request flag, previously undocumented in this repo |

[uAPI guide](./dev-uapis.md)'s CONTROL-command table and `MPP_FLAGS_*` list
carry these with back-pointers here.

---

## 5. Mainline-master bring-up DT (post-6.18)

The rewrite is also being brought up against **current mainline master**
(v7.2-rc1 era — the dev checkout sits at `665159e24674`), which is where it
differs most interestingly from the 6.18 DT story
([device-tree guide](./device-tree.md)): mainline now ships its own
`vdec0`/`vdec1` `video-codec@fdc38000`/`@fdc40000` nodes (V4L2
`rockchip,rk3588-vdec`), so the decoder can be **converted in place** exactly
like Armbian's `media-0001` path (armbian-packaging.md) — no inline decoder nodes needed.
The local mainline rewrite branch's DT diff: +105 lines `rk3588-base.dtsi`,
+107 lines `rk3588-rock-5b.dtsi`:

- **Encoder + CCUs inline in `rk3588-base.dtsi`** (as in patch 02): `mpp_srv`,
  virtual `rkvenc_ccu`, `rkvenc0/1` @ `fdbd0000`/`fdbe0000` (SPI 101/104,
  MMUs SPI 99+100 / 102+103), MMIO `rkvdec_ccu@fdc30000`, all
  `status = "disabled"`; board dtsi enables them.
- **`rkvenc0`/`rkvenc1` aliases in `base.dtsi`**, commented *"The MPP
  compatibility driver derives core ids from these aliases"* — same
  `of_alias_get_id` contract as the forward-port (device-tree.md §Aliases are
  mandatory).
- **Decoder via `&vdec0`/`&vdec1` overrides in the board dtsi**: retype
  `compatible` to `rockchip,rkv-decoder-v2`, replace `reg` with the vendor
  `regs`/`link` split (`fdc38100`+`fdc38000`, `fdc40100`+`fdc40000`), add the
  vendor properties (`core-mask`, `taskqueue-node = <9>`,
  `task-capacity = <16>`, `rcb-*`, `rockchip,sram = <&vdecN_sram>`), alias
  `rkvdec0 = &vdec0` / `rkvdec1 = &vdec1`, and inherit `interrupts`,
  `iommus`, `power-domains`, and the SRAM pools from mainline's own nodes —
  the post-6.18 variant of device-tree.md's convert-in-place.
- Wiring: `drivers/video/{Kconfig,Makefile}` gain a `rockchip/` subdir that
  contains **only** the two rewrite drivers (no BSP port on master).

**Interrupt reconciliation (board-verified 2026-07-01).** Mainline master pins
`vdec0` = `GIC_SPI 95`, `vdec0_mmu` = 96, `vdec1` = 97, `vdec1_mmu` = 98
(`rk3588-base.dtsi:1400-1457` at the master pin). On the running board (kernel
`6.18.37-current-rockchip64` #7, combined forward-port kernel,
convert-in-place DT), `/proc/interrupts` shows — recalling GIC_SPI *n* = hwirq
*n*+32:

```
GICv3 127 Level fdc38100.video-codec            → GIC_SPI 95  (rkvdec core 0) ✓
GICv3 129 Level fdc40100.video-codec            → GIC_SPI 97  (rkvdec core 1) ✓
GICv3 128 Level fdc38700.iommu, fdc40700.iommu  → GIC_SPI 96  (SHARED by both decoder MMUs)
```

The core IRQs confirm vanilla-kernel.md's previously-UNVERIFIED SPI 95/97. The MMU
observation is the surprise: the running (media-0001-derived) DT has **both**
decoder MMUs on SPI 96 as a shared line, whereas current mainline master gives
`vdec1_mmu` its own SPI 98. Both apparently work (the rockchip-iommu handler
reads per-instance status), but which is TRM-correct is **UNVERIFIED** —
confirm against the TRM before treating either as canonical.

---

<a id="6-status--citable-location"></a>

## 6. Status and where the code is

| | |
|------|---|
| Code | `drivers/video/rockchip/mpp-rewrite/` and `rga-rewrite/`: one `.c` file per responsibility with its `_kunit.c` beside it, `ABI.rst`, `Kconfig`, `Makefile`. The [guide](rewrite-driver-architecture/README.md) lists the files. |
| Last tips on the board | 6.18 `f83a72ab6867` on `v6.18.68`, as the PPA alpha of 2026-12-24. All required conformance cases passed on 2026-12-28, without sanitizers ([finding](../../findings/2026-12-28-rewrite-6-18-alpha-first-board-boot-production-conformance.md)). The mainline tip with the same drivers, `72739c352be9` on `v7.4-rc3`, has only run in a KVM guest. |
| After the refactor | Branch `rewrite-arch`, on top of the mainline tip. Checked against the old drivers with simulated hardware and with KUnit in a KVM guest. **Not yet run on the board** ([finding](../../findings/2026-12-29-rewrite-drivers-split-and-refactored.md)). |
| Pins | [Source-tree pins](../../docs/source-trees.md) §8. |
| Packages | [6.18 alpha](../../packaging/ppa/kernel-rewrite-alpha-6.18/README.md). |
| Open | Overlapping decode on the board; a KASAN run of the refactored drivers on the board; unbind under load; long runs; performance; hard CCU; anything on the mainline line. The [validation plan](./rewrite-validation-plan.md) and [status track 4](../../status.md#dashboard) have the order. |

The history before that is in the findings:

| Date | What happened |
|---|---|
| 2026-07-26 to 08-05 | [First full KUnit boots](../../findings/2026-07-26-rewrite-kunit-failure-root-causes.md) and their repair |
| 2026-08-07 | [Decode corruption](../../findings/2026-08-07-rewrite-mpp-same-session-dual-core-dispatch-race.md) with two frames of one session on both cores |
| 2026-08-08 to 08-11 | Ownership refactor ([what became of it](rewrite-ownership-refactor-plan.md)) |
| 2026-11-22 | [Rebase and driver review](../../findings/2026-11-22-rewrite-6-18-64-7-4-rc3-rebase-and-driver-review.md) |
| 2026-11-24 | [KUnit in a KVM guest](../../findings/2026-11-24-rewrite-kunit-kvm-gate-and-shared-hw-fixture-constructor.md) becomes part of the build gate |
| 2026-12-15 to 12-19 | RGA request checks that refused what librga sends: [clip window](../../findings/2026-12-15-rewrite-rga-clip-gate-rejected-librga-rotate-and-fill.md), [rotation](../../findings/2026-12-16-rewrite-rga-direct-fd-preflight-rejected-preswapped-rotate.md), [more](../../findings/2026-12-17-rewrite-rga-review-gate-mismatches.md) |
| 2026-12-20 | [Critique](../../findings/2026-12-20-rewrite-driver-critique-recovery-ownership-rule-duplication.md), from which the [consolidation plan](rewrite-consolidation-plan.md) came |
| 2026-12-22, 12-23 | [Second](../../findings/2026-12-22-rewrite-bug-hunt-fixes-and-ownership-subtraction.md) and [third](../../findings/2026-12-23-rewrite-third-review-iotlb-and-overlay-placement.md) review, [reduction](../../findings/2026-12-23-rewrite-drivers-reduced-vm-checked.md) |
| 2026-12-28 | [First run of a release build on the board](../../findings/2026-12-28-rewrite-6-18-alpha-first-board-boot-production-conformance.md) |
| 2026-12-29 | [Split and refactor](../../findings/2026-12-29-rewrite-drivers-split-and-refactored.md) |

---

## 7. What is left before it can replace the forward port

The [validation plan](./rewrite-validation-plan.md) orders the remaining tests by risk: kernels
with sanitizers, comparison with the forward port, planted faults and recovery, fuzzing, and
the list that must be green in the end. The
[consolidation plan](./rewrite-consolidation-plan.md) has the open design questions and the
decisions the owner has to make.

See also the [uAPI guide](./dev-uapis.md), the [device-tree guide](./device-tree.md),
[forward-port status](./forward-port-status.md) and [`status.md`](../../status.md).
