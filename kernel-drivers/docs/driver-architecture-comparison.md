# BSP-derived forward port vs clean-room rewrite — architecture comparison

The two ROCK 5B media-driver tracks expose the same device files but make very
different internal tradeoffs. The **BSP-derived forward port** preserves
Rockchip's MPP and RGA subsystem architecture while adapting and hardening it
for Linux 6.18. The **clean-room rewrite** keeps the current userspace contract
but replaces the global BSP machinery with session/job ownership and public
kernel APIs.

For why the BSP looks as it does, what other chips would cost, and how mainline
and maxline fit in, see the
[design-choices finding](../../findings/2026-12-30-rk3588-media-driver-design-choices.md);
for missing RGA features, the
[RGA scope finding](../../findings/2026-12-30-rewrite-rga-scope-against-the-bsp.md).

This document compares architecture, not just feature lists. The forward port was read at
`rk3588-video-6.18@12a7da02bea83` (2026-07-26). The rewrite was read at `3a94f0ec108f`, after its
[split and refactor](../../findings/2026-12-29-rewrite-drivers-split-and-refactored.md).
**That version is on a branch of its own, `rewrite-arch-6.18`, and in no kernel package.** It has had [one run on the board](../../findings/2026-12-31-refactored-rewrite-drivers-first-board-run.md),
under KASAN, and passed conformance. The published rewrite has the
same interface and the same hardware model, but one C file per driver and more bookkeeping
for each run ([what differs](./rewrite-driver-architecture/README.md#which-drivers-this-guide-describes)).
Unless they say otherwise, board results below belong to the published version.

The [current comparison](./rewrite-drivers.md#current-comparison-2026-08-11) has scope and
status. The [forward-port driver guide](./how-the-drivers-work.md) and the
[rewrite architecture guide](./rewrite-driver-architecture/README.md) explain the code.

## 1. Same external contract, different design centers

Both tracks sit below the same applications and userspace libraries:

```mermaid
flowchart TB
  apps["FFmpeg · GStreamer · GRD · direct tests"]
  libs["librockchip_mpp · librga"]
  abi["/dev/mpp_service · /dev/rga"]
  choose{"kernel build selects<br/>one implementation"}
  bsp["BSP-derived forward port<br/>vendor architecture + compatibility/hardening"]
  rewrite["clean-room rewrite<br/>public APIs + explicit ownership"]
  codec["RKVENC2 · RKVDEC2 · VPU981 AV1"]
  rga["RGA2 · RGA3"]

  apps --> libs --> abi --> choose
  choose --> bsp
  choose --> rewrite
  bsp --> codec
  bsp --> rga
  rewrite --> codec
  rewrite --> rga
```

They cannot run side by side for the same hardware in one boot. Their Kconfig
options are mutually exclusive because each pair binds the same device-tree
nodes and registers the same device files.

The common silicon pipeline is also unavoidable:

```text
copy request → validate → resolve buffers → choose core → build/patch commands
             → power/clock → start DMA → IRQ/timeout/fault → read back → complete
```

The architectural disagreement is about who owns state at each stage, how long
that ownership lasts, and what happens when normal completion races close,
reset, fault recovery, or device removal.

| Design question | BSP-derived answer | Rewrite answer |
|-----------------|--------------------|----------------|
| What is preserved? | The broad vendor subsystem and historical ABI behavior. | The observed current ROCK 5B ABI and hardware behavior. |
| Where does state live? | Global service/request/memory managers plus per-device scheduler state. | In the session of the open file, in a job with copies of everything it needs, and in the core that runs the job. |
| How is kernel drift handled? | Compatibility headers and narrow adaptations around BSP assumptions. | Public kernel APIs, with the same driver sources replayed on 6.18 and current mainline. |
| How is unsupported behavior treated? | Usually inherited because the vendor surface is carried wholesale. | Classified in `ABI.rst` and rejected explicitly when no safe implementation exists. |
| What is the main source of confidence? | Vendor history plus extensive board and production testing. | Tests without hardware and code that is easy to check. The published version passes the same conformance set on the board since December 2026. |

## 2. MPP codec architecture

MPP is primarily a register-job transport. Userspace's codec HAL builds the
H.264/H.265/VP9 register recipe; the kernel validates it, replaces buffer fds
with device addresses, schedules it, starts the selected core, and returns
register readback.

### 2.1 BSP-derived MPP

The BSP MPP architecture is a service framework with specialized hardware
backends:

```mermaid
flowchart TB
  fd["open /dev/mpp_service"]
  session["mpp_session<br/>client type · task count · dma cache"]
  collector["MPP_IOC_CFG_V1 collector<br/>message array → requests"]
  service["global mpp_service<br/>device/session registries"]
  taskq["mpp_taskqueue<br/>pending/running work"]
  select{"backend / core routing"}
  enc["mpp_rkvenc2<br/>VEPU580 · DCHS"]
  dec["mpp_rkvdec2 + link<br/>VDPU381 · soft/hard CCU"]
  av1["mpp_av1dec<br/>VPU981 + VSI-IOMMU"]
  iommu["mpp_iommu<br/>session import cache · IOVA patching"]
  irq["hard IRQ<br/>latch status"]
  worker["worker thread<br/>readback · finish task"]
  wake["session poll/wakeup"]

  fd --> session --> collector
  service --> session
  collector --> taskq --> select
  session --> iommu
  iommu --> select
  select --> enc
  select --> dec
  select --> av1
  enc --> irq
  dec --> irq
  av1 --> irq
  irq --> worker --> wake
```

Important properties:

- `INIT_CLIENT_TYPE` binds a lightweight open session to a concrete MPP
  backend and taskqueue.
- The service, backend, taskqueue, and DMA cache are separate objects. This
  makes the code modular, but the lifetime of one request crosses several
  managers.
- Imported dma-bufs are cached at session scope and mapped for the relevant
  device/domain. Register translation tables identify which user register
  values are buffer fds that must become IOVAs.
- Encoder cores coordinate through the VEPU580 DCHS channels. Decoder cores use
  the RKVDEC2 CCU and link-table machinery, normally in software-dispatch mode.
- The current forward port and rewrite both include separate RKMPP AV1
  backends. AV1 is not part of RKVDEC2. The rewrite's VPU981/VSI path
  decodes bit-exactly on the board since 2026-12-14, before the refactor. Its AFBC
  output runs but has not been compared, and fault recovery is untested.
- Close may hand a live session to deferred cleanup while outstanding task
  owners drain. This preserves broad BSP behavior but makes retirement order a
  cross-subsystem concern.

### 2.2 Rewrite MPP

The rewrite copies each piece of work into a job of its own:

```mermaid
flowchart TB
  fd["open /dev/mpp_service"]
  session["rk_mpp_session<br/>imports · accepted jobs"]
  parse["mpp_ioctl.c<br/>check flags and commands · copy data"]
  job["rk_mpp_job<br/>register image · imports · result"]
  image["mpp_image.c<br/>put in addresses · check"]
  queue["mpp_sched.c<br/>one queue"]
  slot["slot of a core<br/>at most one job"]
  enc["mpp_rkvenc2*.c<br/>encoder pair"]
  dec["mpp_rkvdec2.c<br/>decoder, soft CCU"]
  av1["mpp_av1*.c"]
  done{"interrupt · timeout · fault ·<br/>close · unbind<br/>one of them claims the job"}
  finish["rk_mpp_hw_retire()<br/>power off · job done · waiter wakes"]
  keep["not proved that the core stopped<br/>job and buffers stay in the slot"]

  fd --> session --> parse --> job --> image --> queue --> slot
  slot --> enc & dec & av1 --> done
  done --> finish
  done --> keep
```

- Everything a job needs is copied. A later message cannot change a job that was collected
  before.
- A job holds references to its session, its core and all its buffers while it runs.
- Interrupt, timeout, fault, close and unbind do not each finish a job in their own way. One
  function decides who may end it, and one function ends it.
- Each run has a deadline and a number. A timer or a fault left over from an earlier run does
  nothing.
- If a reset cannot show that the core stopped, the core is cut off from memory or keeps the
  job with its buffers. It gets no more work.

Hard CCU, where the hardware hands frames to the cores by itself, is a separate file that the
rest of the driver calls in one place.

### 2.3 MPP object-ownership contrast

```mermaid
flowchart LR
  subgraph BSP["BSP-derived ownership"]
    bs["session"] --> bd["session DMA cache"]
    bs --> bt["task"]
    bsvc["global service"] --> bdev["backend device"]
    bq["taskqueue"] --> bt
    bdev --> bq
    bt -. completion crosses .-> bsvc
  end

  subgraph RW["rewrite ownership"]
    rs["session"] --> ri["imports"]
    rs --> rj["accepted jobs"]
    rj --> ri
    rj --> rh["its core"]
    rh --> rslot["slot: the job that runs"]
    rslot --> rc["one function ends it"]
  end
```

The BSP model is not “unowned”; it is **manager-owned**. The rewrite is
**object-owned**. Manager ownership is convenient for broad routing and
debugging, but correctness depends on consistent ordering among several global
containers. Object ownership makes one job's lifetime easier to audit, at the
cost of more references, more explicit state transitions, and stricter
admission checks.

### 2.4 Multicore scheduling is similar at the silicon boundary

Both architectures must implement the same RK3588 coordination:

| Path | BSP-derived forward port | Rewrite |
|------|--------------------------|---------|
| RKVENC2 | Taskqueue selects a core; DCHS IDs link dependent work across the two VEPU580 cores. | The job goes to the core with the least work. The driver gives each running frame its own DCHS number. |
| RKVDEC2 soft CCU | Shared queue; software finds an idle VDPU381 core while the CCU owns common hardware state. | The driver picks a core for each frame; every running decode keeps both cores powered. |
| RKVDEC2 hard CCU | Vendor link tables and CCU dispatch machinery. | Written again with public DMA functions, in a file of its own; off by default and [never run on the board](../mpp/docs/hard-ccu-test-plan.md). |
| Contention | Vendor queueing/task state decides when a core becomes available. | Accepted work remains on an internal queue rather than returning `-EBUSY`. |

The rewrite changes software containment more than scheduling theory. It does
not remove DCHS, CCU, link tables, shared DMA visibility, or the need to reset a
whole dependency group after some decoder failures.

## 3. RGA image-engine architecture

RGA is more semantic than MPP. The kernel receives image formats, planes,
strides, rectangles, transforms, blending, compression modes, priorities,
fences, and core masks, then generates RGA2 or RGA3 command words itself. This
is why the RGA implementations remain large even when the ownership model is
simplified.

### 3.1 BSP-derived RGA

```mermaid
flowchart TB
  fd["open /dev/rga"]
  session["lightweight session<br/>process identity + refcount"]
  ioctl["legacy blit or modern request ioctl"]
  reqmgr["global pending-request manager<br/>IDR + completion counters"]
  request["rga_request<br/>N user tasks + fences"]
  jobs["N independent rga_job objects"]
  mm["global rga_mm<br/>imports · mappings · MMU modes"]
  policy["global policy<br/>capability + load"]
  sched0["RGA3 core 0 scheduler<br/>todo_list + running_job"]
  sched1["RGA3 core 1 scheduler<br/>todo_list + running_job"]
  sched2["RGA2 scheduler<br/>todo_list + running_job"]
  ops["backend ops<br/>RGA2/RGA3 register generation"]
  irq["IRQ finds request by ID<br/>updates request completion"]
  fence["signal release fence<br/>wake sync waiter"]

  fd --> session --> ioctl --> request --> reqmgr
  request --> jobs
  jobs --> mm --> policy
  policy --> sched0
  policy --> sched1
  policy --> sched2
  sched0 --> ops
  sched1 --> ops
  sched2 --> ops
  ops --> irq --> reqmgr --> fence
```

The design is a broad multi-generation subsystem:

- A request is globally discoverable by ID and expands into independently
  schedulable jobs.
- `rga_mm` accepts the vendor's wide buffer model and associates imports and
  mappings with sessions/schedulers.
- A global policy layer chooses among RGA2 and both RGA3 cores using capability
  and load.
- Backend operation tables isolate RGA2 and RGA3 register generation from
  request and memory management.
- Debugfs/procfs and policy machinery observe global state conveniently.
- Completion returns from a per-core `running_job` through the global request
  manager so multi-job request counters and fences can be updated.

This supports broad behavior and lets tasks in one request use different
cores, but it also creates several retirement paths: request completion,
submission failure, acquire-fence callback, timeout, session close, and driver
shutdown can meet the same global objects. The forward-port hardening series
has fixed real double-drop, use-after-free, and teardown-order defects in these
intersections.

### 3.2 Rewrite RGA

```mermaid
flowchart TB
  fd["open /dev/rga"]
  session["rk_rga_session<br/>buffer handles · request ids · unfinished jobs"]
  job["rk_rga_job<br/>copied tasks · imports · fences · result"]
  fence["rga_fence.c<br/>wait for acquire fences"]
  select{"least busy core<br/>that can run the task"}
  q0["queue RGA3 core 0"]
  q1["queue RGA3 core 1"]
  q2["queue RGA2"]
  run["rk_rga_run<br/>power on · map · plan · commands · start · deadline"]
  stop["one event takes the job<br/>out of the slot"]
  finish["rk_rga_run_end()<br/>unmap · free · power off"]
  next{"another task?"}
  complete["fence signals<br/>job leaves the session"]
  dead["core did not stop:<br/>it is dead and keeps the job"]

  fd --> session --> job --> fence --> select
  select --> q0 & q1 & q2 --> run --> stop --> finish --> next
  next -->|yes| select
  next -->|no| complete
  stop --> dead
```

What the rewrite does differently, on purpose:

- Buffer handles and request ids belong to the open file, not to a global list.
- A request id is only a number. Every submit brings its own tasks, and the job copies them.
- Tasks of one job run one after another, each perhaps on another core. Two tasks of the same
  request never run at the same time.
- The core is chosen before a buffer is mapped, so the mapping belongs to the core that uses
  it, and it exists only while that core is powered.
- What an engine cannot do is refused at submit. The code that writes command words reads only
  the finished plan and cannot fail.
- Physical addresses are refused.

### 3.3 RGA request-model tradeoff

```mermaid
flowchart LR
  subgraph B["BSP: fan out"]
    br["one request"] --> bj1["job 1"]
    br --> bj2["job 2"]
    br --> bj3["job 3"]
    bj1 --> bc0["core 0"]
    bj2 --> bc1["core 1"]
    bj3 --> bc2["core 2"]
    bc0 --> bcount["global request counter"]
    bc1 --> bcount
    bc2 --> bcount
  end

  subgraph R["rewrite: serial handoff"]
    rr["one submitted job"] --> rt1["run of task 1"]
    rt1 --> rc0["a core"]
    rc0 --> rt2["run of task 2"]
    rt2 --> rc1["perhaps another core"]
    rc1 --> rt3["run of task 3"]
    rt3 --> rdone["job completion"]
  end
```

The BSP model can expose more intra-request parallelism. The rewrite model
reduces completion aggregation and fence-ordering complexity. Whether that
serialization matters in production is a performance question, not something
source inspection can answer; the rewrite still owes the paired production
timing gate.

## 4. Buffer, DMA, and IOMMU architecture

Both drivers are DMA drivers: the object lifetime is only safe if no hardware
or IOMMU path can still reach the memory when the final reference is dropped.

```mermaid
flowchart TB
  subgraph BU["BSP-derived buffer route"]
    bfd["userspace fd / VA / physical-style ABI"] --> bmm["session/global memory manager"]
    bmm --> bcache["cached import/mapping"]
    bcache --> bsched["scheduler/core association"]
    bsched --> biova["IOVA or vendor MMU representation"]
    biova --> bhw["hardware"]
  end

  subgraph RU["rewrite buffer route"]
    rfd["userspace dma-buf fd or userptr"] --> rimport["session import<br/>identity + provenance"]
    rimport --> rjob["job retains import"]
    rjob --> rexec["task execution"]
    rexec --> rdev["select exact DMA device"]
    rdev --> rmap["execution-owned mapping<br/>role + copyback owner"]
    rmap --> riova["validated IOVA"]
    riova --> rhw["hardware"]
  end
```

| Concern | BSP-derived architecture | Rewrite architecture |
|---------|--------------------------|----------------------|
| dma-buf reuse | Session/global caches avoid remapping. | MPP maps a buffer once per session and IOMMU group. RGA keeps the import and maps it for each run. |
| Core selection vs mapping | Mapping and scheduler association are mediated through the global memory subsystem. | The core is chosen before the buffer is mapped. |
| Scattered userptr | Vendor memory/MMU modes support a broad historical surface. | Normal DMA mapping is tried first; RGA3 may build a driver-owned contiguous IOVA span through the public IOMMU API. |
| Literal addresses | Broad vendor behavior, with later hardening around apertures and physical imports. | Literal IOVAs must be proven inside a retained session mapping; raw physical imports are rejected. |
| Decoder peer visibility | Vendor shared-domain/CCU model. | Hard-CCU admission verifies that every possible executing peer sees the same DMA/IOMMU domain. |
| Fault attribution | Vendor-derived fault and recovery plumbing, hardened in the forward port. | The callback finds the core that faulted and marks the run it was working on. A work item then ends that run and no other. |

The rewrite's central invariant is:

```text
no hardware-visible address without provenance
no provenance without a retained import
no mapping without a chosen core (RGA)
no final put until DMA is stopped or isolated
```

That stronger local proof reduces the number of implicit assumptions. It also
rejects some workloads the BSP accepts and requires more topology validation at
probe and admission time.

## 5. Completion, recovery, and races

Normal IRQ completion is the easy case. The dangerous case is several terminal
paths arriving together.

### 5.1 BSP-derived completion

```mermaid
sequenceDiagram
  participant HW as hardware core
  participant IRQ as backend IRQ
  participant S as scheduler/taskqueue
  participant M as global request/service manager
  participant U as userspace waiter

  HW->>IRQ: done/error interrupt
  IRQ->>S: latch status, identify running task
  S->>M: retire task / update request
  M->>M: counters, lists, imports, fence state
  M-->>U: wake poller or signal fence
```

Close, reset, timeout, shutdown, and IRQ paths must all follow compatible global
manager ordering. The hardening tail makes several retire operations
idempotent or serialized, but it retains this basic topology.

### 5.2 Rewrite completion claim

```mermaid
flowchart TB
  irq["interrupt"]
  timeout["timeout"]
  fault["IOMMU fault"]
  close["close, reset"]
  remove["unbind"]
  claim{"one claim function:<br/>does this event concern<br/>the job in the slot?"}
  lose["do nothing"]
  stop{"did the core stop?"}
  finish["free what the run had<br/>complete the job, or next task"]
  keep["job stays in the slot<br/>core gets no more work"]

  irq & timeout & fault & close & remove --> claim
  claim -->|no| lose
  claim -->|yes| stop
  stop -->|yes| finish
  stop -->|no| keep
```

Three ideas are easy to mix up, and the rewrite keeps them apart:

1. A **reference** says that an object still exists.
2. A **claim** says who may end the job. It is one function per driver.
3. What is **noted for the run**, its deadline, its number in MPP, the interrupt or fault seen in
   RGA, says that an event belongs to this run and not to the one before.

The published rewrite has many more objects for this: attempts, tokens, records of proof,
tombstones. They work, but they are most of what a reader has to learn. In the refactored
one they are gone
([what became of them](rewrite-driver-architecture/07-ownership-refactor-case-study.md#15-december-what-became-of-it)).

## 6. Session close and device removal

### 6.1 BSP-derived teardown

```mermaid
flowchart LR
  close["file close"] --> live{"task/backend still live?"}
  live -->|no| deinit["deinitialize session now"]
  live -->|yes| detach["detach session to cleanup worker"]
  detach --> drain["drain taskqueue/backend owners"]
  drain --> caches["release DMA caches and session state"]
  deinit --> caches
```

This is compatible with the vendor framework's distributed task ownership.
Its main cost is that the object being closed can remain reachable through
backend and manager structures after the file operation returns.

### 6.2 Rewrite teardown

```mermaid
flowchart LR
  close["file close"] --> gate["mark session closing<br/>reject new tracking"]
  gate --> pending["cancel waits for fences<br/>remove queued jobs"]
  pending --> active["end running jobs"]
  active --> handoff["wait until no job is left"]
  handoff --> ids["release handles and request ids"]
  ids --> free["drop final session reference"]
```

Removal applies the same principle one level higher:

```text
off the list of cores → end its jobs → wait until nobody holds a reference
                      → release interrupts, clocks and memory
```

The rewrite therefore makes teardown easier to state as an invariant. The BSP
path has broader operational history, while the rewrite still needs hostile
unbind/rebind and close/reset board evidence to prove its source-level model.

## 7. Source structure and test architecture

```text
BSP-derived MPP                   rewrite MPP
├── mpp_common.[ch]              ├── mpp_ioctl.c, mpp_session.c, mpp_poll.c
├── mpp_service.c                ├── mpp_job.c, mpp_image.c, mpp_import.c
├── mpp_iommu.[ch]               ├── mpp_sched.c, mpp_run.c
├── mpp_rkvenc2.c                ├── mpp_power.c, mpp_reset.c, mpp_irq.c, mpp_iommu.c
├── mpp_rkvdec2.[ch]             ├── mpp_rkvenc2*.c, mpp_rkvdec2*.c, mpp_av1*.c
├── mpp_rkvdec2_link.[ch]        ├── a *_kunit.c beside most of them
├── mpp_av1dec.c                 └── ABI.rst
├── compat/
└── hack/

BSP-derived RGA                   rewrite RGA
├── rga_drv.c                    ├── rga_ioctl.c, rga_resolve.c, rga_import.c
├── rga_job.c                    ├── rga_job.c, rga_fence.c
├── rga_mm.c                     ├── rga_sched.c, rga_run.c, rga_core.c
├── rga_policy.c                 ├── rga_map.c, rga_userptr.c, rga_dma.c
├── rga_fence.c                  ├── rga_format.c, rga_req.c
├── rga2_reg_info.c              ├── rga2*.c, rga3*.c
├── rga3_reg_info.c              ├── a *_kunit.c beside most of them
├── debugger / IOMMU helpers     └── ABI.rst
└── include/
```

| | BSP-derived forward port | Rewrite |
|-----------------|--------------------------|---------|
| Lines of driver code, without tests | MPP 17,633, RGA 22,431 (December 2026) | MPP 13,056, RGA 10,860 |
| Lines of tests in the driver | none | MPP 10,894, RGA 13,326 |
| ABI | documented outside the driver, and in vendor headers | `ABI.rst` beside each driver |
| KUnit cases | none | MPP 149, RGA 193 |
| How it is verified | conformance on the board, sanitizer builds, hostile reproducers, production | the same suites on the board, after KUnit in a virtual machine and a comparison on simulated hardware |

The two layouts look alike now. The difference is what a file may do. In the rewrite each
file owns some state, and others ask it through functions; for example, in MPP only `mpp_reset.c`
moves a reset line. A [layering check](rewrite-driver-architecture/05-observability-and-testing.md#93-the-layering-check) tests a table of
such rules. In the forward port a job crosses several global managers.

### 7.1 What is still open

- **Hardware.** The refactored drivers ran on the board once, in a debug build, and passed
  conformance and [unbind under load](../../findings/2026-12-31-refactored-rewrite-drivers-first-board-run.md). With neither version has a
  timeout, failed reset or IOMMU fault been provoked there on purpose, and neither has been tested
  for suspend or long runs.
- **RGA2 and memory above 4 GiB.** A piece larger than 256 KiB fails with `-EIO` on RGA2, and the
  task is then offered to RGA3. One that only RGA2 may run fails in the published drivers. The
  refactored ones give RGA2 a copy, as the forward port does; that is
  [tested only in a virtual machine](../../findings/2026-08-08-rewrite-rga2-dmabuf-staging-design.md#what-was-built-2027-01-01).
- **Design.** What to do when a stop cannot be proved, and limits per open file, are
  [decisions D2 and D3](rewrite-consolidation-plan.md#decisions-for-the-owner) of the owner.

The [design lessons](rewrite-driver-architecture/04-design-lessons.md#61-what-owns-what) say
which object owns what, and the
[case study](rewrite-driver-architecture/07-ownership-refactor-case-study.md) how it got there.

## 8. Pros and cons

### 8.1 BSP-derived forward-port architecture

| Pros | Cons |
|------|------|
| Preserves the widest vendor hardware and ABI surface, including RKMPP AV1 and historical RGA modes. | Carries compatibility glue, legacy-SoC code, private assumptions, and resync work into every new kernel line. |
| Modular backend, scheduler, memory, debugger, and register-generation files. | A single operation crosses several global managers, so ownership and retirement order are harder to prove locally. |
| Mature scheduling and command recipes inherited from the silicon vendor. | Global request/session/memory state has produced real close, IRQ, refcount, and teardown races. |
| Strongest empirical evidence: conformance, bit-exact output, KASAN, root gates, and production performance. | No comparable embedded KUnit suite; pure parser/error-path invariants depend more on audit and external reproducers. |
| Best compatibility oracle for existing Rockchip userspace. | Broad permissive behavior can preserve unsafe or unused ABI paths that a narrower design would reject. |
| Lower immediate deployment risk. | Higher long-term kernel-integration and audit cost. |

### 8.2 Rewrite architecture

| Pros | Cons |
|------|------|
| Public kernel APIs and near-identical driver sources across 6.18 and current mainline reduce forward-maintenance coupling. | No JPEG or legacy VPU blocks, no physical addresses, and not all of the vendor's RGA profiles. |
| A job and the core that runs it own everything that matters, so close and unbind can be checked by reading few files. | What to do when hardware does not stop is still the hardest part of both drivers. |
| Fail-closed ABI, address-provenance, topology, hardware-ID, and reset checks reduce silent unsafe behavior. | Strict rejection can expose compatibility gaps only when real userspace reaches them. |
| One claim and one ending per driver remove a class of bugs that the BSP had. | A clearer design has not prevented defects of its own in recovery, device-tree resources and shared interrupts. |
| KUnit suites, layering rules and written ABI contracts make assumptions checkable. | None of them proves register recipes, interrupt wiring or what a reset does to DMA. |
| Small files, one responsibility each. | No board run since the refactor. Before it, conformance and short fuzz runs passed; there is no performance, long-run or unbind record at all. |
| Better long-term candidate if hardware parity is demonstrated. | Higher immediate qualification risk. |

## 9. Decision matrix

| Goal | Better architecture today | Reason |
|------|---------------------------|--------|
| Ship a working ROCK 5B media stack | BSP-derived forward port | It is the only broadly hardware- and production-validated implementation. |
| Preserve every vendor/legacy behavior | BSP-derived forward port | Its scope is intentionally wider. |
| Minimize kernel-version coupling | Rewrite | Public APIs and the same source on 6.18/current mainline reduce compatibility surface. |
| Audit one job's attempts and recovery | Rewrite | One claim and one ending for each run keep the proof in one file. |
| Navigate the code by responsibility | Rewrite | Each file opens with what it owns and which lock protects it. |
| Execute parser/register-emission/error invariants without the board | Rewrite | KUnit and the written ABI contracts provide that layer. |
| Establish behavioral truth on real RK3588 silicon | BSP-derived forward port | Its output and performance are already measured; it remains the differential oracle. |
| Long-term replacement after parity | Rewrite, conditionally | Its maintenance model is preferable only after equivalent hardware, recovery, performance, fuzz, and soak evidence exists. |

## 10. Bottom line

The BSP-derived architecture optimizes for **behavioral continuity**. It keeps
the vendor's broad subsystem, hardware knowledge, and proven paths, then repairs
them incrementally. Its main weakness is distributed global ownership, which
makes races and future kernel integration expensive to reason about.

The rewrite optimizes for **containment and maintainability**. It narrows scope,
ties results to copied jobs and hardware resources to one run on one core, uses
public APIs, and treats unsupported or unprovable states as errors. Its main
weakness is experience: the published version passes the same conformance set since December
2026, but lacks the forward port's time in use, and the refactored one has yet to run.

The sound transition strategy is therefore not an early winner-take-all choice:

```mermaid
flowchart LR
  ship["ship forward port"] --> oracle["capture artifacts, counters,<br/>fault and performance baselines"]
  oracle --> compare["run identical rewrite suites"]
  compare --> equal{"bit-exact + recovery + perf<br/>+ fuzz + soak equivalent?"}
  equal -->|no| fix["fix rewrite or document deliberate gap"] --> compare
  equal -->|yes| promote["promote rewrite as default"]
  promote --> retain["retain forward history as<br/>silicon/compatibility oracle"]
```

Use the forward port because its behavior is proven. Develop the rewrite because
its ownership and kernel-integration model is better suited to long-term
maintenance. Promote it only when those architectural advantages and equivalent
hardware evidence exist at the same time.

## 11. Quality comparison with upstream media and vendor drivers

First written on 2026-08-11, shortened and corrected on 2026-12-29. The upstream drivers read
for it were `rockchip/rkvdec`, Hantro, Wave5, Venus, MediaTek vcodec, Allegro and Amphion in
the Linux 7.2-rc5 time frame. They are examples of how a driver should be built, not of the same
features. These are judgments.

| | Rewrite | BSP-derived forward port | Mature upstream media drivers |
|---|---|---|---|
| Structure of the source | good | fair | very good |
| Userspace interface | careful implementation of a risky private ABI | weak | excellent |
| Lifetime and recovery | good on paper, unproven on hardware | fair; crosses global managers | good, helped by common frameworks |
| Features | broad but incomplete | best for the RK3588 | narrower |
| Tests without hardware | excellent for this kind of driver | weak | modest |
| Experience on hardware | little | much | much |
| Following new kernels | good | costly | best |
| Public review | none by subsystem maintainers | little | strongest |
| Ready for upstream | no | no | they are there |

### 11.1 Where the rewrite is stronger than the vendor driver

- One owner for each job and each core, instead of several global managers.
- The boundary to userspace: unknown flags, wrong sizes, unsupported operations, addresses
  that no mapping proves, and wrong hardware ids are refused before the hardware sees them.
- When something cannot be proved, the driver loses a capability; it does not go on with a
  guess.
- Tests: suites beside most files, written contracts, counters, and comparison of outputs.

The dated [assessment of the BSP](../../findings/2026-07-16-rockchip-bsp-driver-quality.md)
records what was found there.

### 11.2 Why upstream media drivers rarely have so many unit tests

They do not need as many. V4L2, vb2, media requests and mem2mem own the lifetimes that the
rewrite has to own itself, and those are tested once for all. Maintainers ask for
`v4l2-compliance` and real streams. Much of the risk is in firmware, DMA, interrupts and reset,
where a fake proves little. At the version read there was no KUnit suite anywhere under
`drivers/media`.

The rewrite has more to test on its own: a private message parser, buffer identity, address
checks, core choice, fences, timeouts, and the command words of RGA. The
[KUnit page](rewrite-kunit.md) has the rules for these tests.

### 11.3 Why mature upstream drivers still set a higher bar

The private ABI is the ceiling. `/dev/mpp_service` takes register images and `/dev/rga` a large
private structure. However careful the driver is, it needs its own parser, buffer cache,
scheduler, polling, fences and recovery. Stateless decoders such as `rkvdec` and Hantro use
typed controls, requests and vb2 buffers, and that removes whole classes of private code. The
rewrite cannot have this and remain a drop-in for libmpp and librga. A V4L2 driver would be
another design, not a cleanup.

Other points against it: it needs functions in the Rockchip and VSI IOMMU drivers that no
IOMMU maintainer has reviewed; it changes device-tree nodes of the board and adds procfs files
for old userspace; and review by its own author's tools is no substitute for independent review.

The mainline RGA driver has about 3,000 lines because it does one thing, scale and convert one
image. Its size says nothing about what a complete `/dev/rga` needs.

### 11.4 How mature it is

Reviews in July, November and December 2026 each found a dozen or more real defects, some of
them caused by the fixes before. The first dual-core decode on the board made the whole system
hang in July ([finding](../../findings/2026-07-29-rewrite-soft-ccu-dual-core-wedge.md)): clock and
power of a sibling core, which no unit test models. That was repaired, and on 2026-12-28 a release build
passed conformance. The refactor of 2026-12-29 starts that count again from simulation.

The tests had faults too: fixtures that broke the live driver, and expectations computed with
the code under test. That is why the refactor planted faults in the drivers and looked at
whether a test notices.

### 11.5 Decision

The forward port stays what ships, and the reference to compare with. The rewrite becomes the
better driver when the refactored code has passed conformance, byte-exact comparison, hostile
recovery, fuzzing, performance and a long run. Until then the fair description is:

> The rewrite is much better engineered at the kernel boundary than the original BSP, and
> promising as the long-term downstream driver. As a delivered driver it has not reached the
> quality of mature upstream drivers.

## 12. Current mainline and maxline Rockchip codec audit (2026-07-30)

The rewrite review also exposed useful questions to ask of the standard V4L2
Rockchip codec paths. A fresh source audit produced seven bounded correction
groups for current mainline or Hantro code, a deeper timeout-recovery concern
that needs hardware evidence before changing, and several lifetime blockers in
the not-yet-merged maxline multicore series.

This section is the public engineering record: what the inspected code does,
why it is suspect, and what would prove a correction. Upstream submission
sequencing is deliberately not recorded here; repository policy assigns that
material to the private `rock-5b-security` repository.

> **The diagnoses below survived re-review; three of the patches written from
> them did not.** A 2026-08-02 adversarial read of
> [`patches/mainline-codec-fixes/`](../patches/mainline-codec-fixes/README.md)
> against the same mainline source found that the Hantro unwind patch
> self-deadlocks, the `sizeimage` patch rejects geometry the driver advertises
> instead of clamping it, and both DMA-mask patches are no-ops because the
> platform streaming mask is already 32-bit. Read §12.4 and §12.5 in particular
> as correct problem statements whose obvious implementation is wrong; the
> mechanisms are in
> [the series self-review](../../findings/2026-08-02-mainline-codec-fix-series-self-review.md).

### 12.1 Exact scope and the encoder naming trap

| Input | Pin inspected |
|-------|---------------|
| Torvalds mainline | `origin/master@3708dd9488440e35a165aee2bb2a1a7b1d0d5777` (2026-07-30) |
| Media integration | `media/next@a52e6f7923c17a672135b485ffd96fbd72f46267` (2026-07-17) |
| Maxline public integration | `rk3588-maxline-public@f12fb0acf7bb923c5958e9430edd0dae93400951` |
| Maxline WIP integration | `rk3588-maxline-wip@74b24e96da6245ef951ec34de481b7b8a2b91d34` |
| Maxline VDPU381 VP9 donor commit | `6f0159ae61a89d4e4eee2e4f0170c351bf7543fa` |

The source was separated into a clean external worktree
(`linux-maxline`, since removed), with the public integration
checked out and the WIP state retained as a separate branch. The reconstruction
recipe and all pins live in
[`docs/source-trees.md`](../../docs/source-trees.md#13-current-mainline-media-and-maxline-codec-audit-trees).

“Mainline Rockchip encoder” does **not** mean the RK3588 VEPU580/RKVENC2
H.264/H.265 block studied by the BSP and rewrite tracks. Neither the official
tree nor maxline contains such a driver. The relevant mainline RK3588 media
paths are:

| Hardware/path | Mainline driver and scope |
|---------------|---------------------------|
| VEPU121 | Verisilicon Hantro, using `rk3568_vepu_variant`; JPEG encode only |
| VDPU381/VDPU383 | `drivers/media/platform/rockchip/rkvdec`; stateless H.264 and H.265 |
| VPU981 | Verisilicon Hantro; stateless AV1 decode |
| Legacy Hantro blocks | JPEG encode and SoC-dependent MPEG-2/VP8/H.264 decode |

Therefore the rewrite's VEPU580 DCHS, slice FIFO, dual-core producer retirement,
and private MPP-register ABI findings do not map to an existing mainline
encoder. They remain design requirements for a future VEPU580 driver rather
than fixes to the Hantro JPEG encoder.

The inspected `media/next` already carries other independent RKVDEC/Hantro
corrections:

| Commit | Correction |
|--------|------------|
| `f0b9d7e5be061` | tighten extended HEVC SPS RPS control dimensions |
| `052c5ed5a1d96` | guard an HEVC inter-RPS prediction index underflow |
| `c37aca64206fa` | propagate `platform_get_irq()` errors |
| `28ceb7eb73c90` | use `DIV_ROUND_UP()` for CTB counts |
| `7504c2463632a` | add missing Hantro media-entity cleanup |

Literal source comparison against that integration pin found none of the
issues below corrected there.

### 12.2 Mainline RKVDEC capture-format state and size arithmetic are unsafe

`rkvdec_try_capture_fmt()` calls `rkvdec_fill_decoded_pixfmt()`, which stores
the proposed image size in `ctx->colmv_offset`. That makes
`VIDIOC_TRY_FMT` stateful: a speculative format query with different dimensions
can change the colmv address used by a later decode even though userspace never
committed that capture format. The derived offset must instead be returned
separately and stored only by capture `S_FMT` or an internal committed-format
reset.

VDPU381 and VDPU383 advertise H.264 dimensions up to `65520 × 65520` and H.265
dimensions up to `65472 × 65472`. `rkvdec_fill_decoded_pixfmt()` then:

1. asks `v4l2_fill_pixfmt_mp()` to fill a `struct
   v4l2_plane_pix_format`, whose `sizeimage` member is `u32`;
2. saves that value as the colmv offset; and
3. adds the variant's colmv allocation to the same `u32`.

The V4L2 helper's stride, plane-size multiplication, and composite-plane sum
also use `unsigned int`. The driver checks each queued capture plane only
against this already-truncated `sizeimage`. Axis bounds alone therefore do not
prove that the byte span represented by the format is representable.

For a concrete valid-step example, an NV12 `46400 × 46400` VDPU381 H.264
capture needs:

```text
NV12 frame = 1.5 × width × height = 3,229,440,000 bytes
colmv      = 0.5 × width × height = 1,076,480,000 bytes
true total                          = 4,305,920,000 bytes
u32 result after addition          =    10,952,704 bytes
```

The negotiated allocation can thus be about 10.4 MiB while the programmed
geometry describes slightly over 4 GiB of frame plus colmv storage. Depending
on the IOMMU and adjacent mappings, the result can be an IOMMU fault or DMA
beyond the accepted capture buffer.

The robust boundary is the **derived byte span**, not an arbitrary 8K width
cap. Long, thin pictures such as `8440 × 1056` demonstrate why a product/format
check is more accurate than rejecting every axis above a familiar display
resolution. A correction needs a `u64` or checked-arithmetic calculation for
all component planes plus colmv, followed by rejection when the exact
`sizeimage` cannot be represented. The colmv helper itself must not overflow
before its result is widened.

> **Corrected 2026-08-02: "rejection" is the wrong verb at the ioctl boundary.**
> The overflow analysis holds, but `VIDIOC_TRY_FMT` and `VIDIOC_S_FMT` are
> required to adjust a format the driver cannot accept, not to fail — and the
> geometry in question is published by the driver's own
> `rkvdec_enum_framesizes()`, so returning `-EINVAL` makes the driver
> inconsistent on its own interface and fails `v4l2-compliance`. The checked
> arithmetic belongs where it is; what follows it is a **clamp** to the largest
> representable size for the requested pixel format, which also makes
> `enum_framesizes` honest. Rejection remains correct only where no adjustment
> is possible. The patch written from this subsection rejects; see
> [the series self-review](../../findings/2026-08-02-mainline-codec-fix-series-self-review.md).

Useful proof consists of a small pure-helper boundary table:

- the largest representable square-ish NV12 case;
- the next aligned dimension, rejected;
- a legal long/thin case, retained;
- the 10-bit and 4:2:2 formats, whose byte limits differ; and
- `TRY_FMT`/`S_FMT` plus `v4l2-compliance` confirmation that userspace sees the
  same accepted boundary and that `TRY_FMT` cannot alter a committed colmv
  offset.

This is a proportional use for a small KUnit or ordinary helper test. It does
not justify importing the rewrite's whole private-ABI suite.

### 12.3 Mainline RKVDEC holds an enable reference on every clock

Commit `6a846f7d72c7b` changed probe to
`devm_clk_bulk_get_all_enabled()`. That helper obtains **and enables** all
clocks until devres teardown. Runtime resume separately calls
`clk_bulk_prepare_enable()`, and runtime suspend calls
`clk_bulk_disable_unprepare()`.

Consequently runtime suspend removes only the runtime reference. The probe
reference remains, so autosuspend cannot actually gate the clocks. The bounded
ownership correction is to obtain the clocks without enabling them and leave
runtime PM as the sole enable owner.

The functional smoke test is insufficient because decoding still works with
the leak. The discriminating check is the relevant clock counts in
`/sys/kernel/debug/clk/clk_summary` before decode, while active, and after the
autosuspend interval.

### 12.4 RKVDEC and Hantro set only the coherent DMA mask

Both probe paths call:

```c
dma_set_coherent_mask(dev, DMA_BIT_MASK(32));
```

Their hardware address registers are 32-bit, but vb2 capture/output queues
accept imported DMABUFs. vb2 dma-contig maps those attachments with streaming
DMA APIs, which use `dev->dma_mask`, not `dev->coherent_dma_mask`. A coherent
mask alone therefore does not establish the comment's claimed invariant that
the most-significant address bits are zero.

Each driver needs the streaming and coherent masks set consistently, normally
through `dma_set_mask_and_coherent()`. This is two driver-local corrections,
not one cross-driver patch. A 32-bit Rockchip IOMMU aperture can hide the
mistake on common boards, so the useful validation is an imported-DMABUF test
with the IOMMU disabled or with memory placement that would expose an
unconstrained streaming mask.

> **Corrected 2026-08-02: there is no live defect here.** The API observation
> above is accurate — vb2 does map imported DMABUFs through the streaming API
> and `dev->dma_mask` — but for these two platform devices that mask is already
> constrained before probe runs.  `setup_pdev_dma_masks()`
> (`drivers/base/platform.c`) defaults both `dma_mask` and `coherent_dma_mask`
> to `DMA_BIT_MASK(32)`, and `of_dma_configure_id()` (`drivers/of/device.c`)
> only ever ANDs them narrower. `dma_set_mask_and_coherent(dev,
> DMA_BIT_MASK(32))` therefore changes nothing, and the patches written from
> this subsection are no-ops asserting a regression that never happened. The
> generalization was applied without tracing the mask's actual provenance on
> this device class; see
> [the series self-review](../../findings/2026-08-02-mainline-codec-fix-series-self-review.md).

### 12.5 Hantro `device_run()` leaks acquired execution resources on errors

Hantro's `device_run()` obtains runtime PM and then enables prepared clocks.
Both a clock-enable failure and a codec backend's `run()` failure jump directly
to `hantro_job_finish_no_pm()`, which completes buffers but intentionally does
not balance either resource.

The backend error boundary also crosses request-control and watchdog ownership.
An error can follow `hantro_start_prepare_run()`, while request controls remain
installed, or `hantro_end_prepare_run()`, after request controls were completed
and the watchdog was scheduled. The current generic error path neither
completes the first state nor cancels the second.

The VPU981 AV1 backend has an additional double-completion path: its
`prepare_error` label calls `hantro_end_prepare_run()` and
`hantro_irq_done(..., VB2_BUF_STATE_ERROR)`, then returns an error to
`device_run()`, whose generic path completes the same mem2mem job again. A
synchronous backend error needs one completion owner.

The failure states require separate unwind ownership:

| Last successful acquisition | Required unwind before buffer completion |
|-----------------------------|-------------------------------------------|
| none; runtime resume failed | none |
| runtime PM only | runtime-PM put |
| runtime PM plus enabled clocks | disable clocks and runtime-PM put |

This affects the shared Hantro core and therefore includes the RK3588 VEPU121
JPEG encoder and VPU981 AV1 decoder. The bounded correction tracks whether
request controls are installed, cancels any staged watchdog, balances clocks
and runtime PM according to the last successful acquisition, and leaves all
synchronous run-error completion to `device_run()`. Fault injection before and
after both prepare helpers should prove exactly one buffer/job completion, one
request-control completion, no remaining watchdog, and PM/clock counts returned
to baseline.

> **Implementation trap, recorded 2026-08-02.** "Cancels any staged watchdog"
> must not become `cancel_delayed_work_sync()`. `hantro_watchdog()` re-enters
> `device_run()` through `v4l2_m2m_schedule_next_job()`, so a synchronous
> cancel on the run-error path waits for the work item that is currently
> calling it, and the same path is reachable from the non-threaded IRQ handler.
> Mainline's non-sync `cancel_delayed_work()` in `hantro_irq_done()` is the
> interrupt-versus-watchdog completion-ownership protocol, not an oversight —
> whatever replaces it has to answer who owns the job when the cancel loses the
> race. The patch written from this subsection got this wrong; see
> [the series self-review](../../findings/2026-08-02-mainline-codec-fix-series-self-review.md).

### 12.6 RKVDEC destroys a provider-owned SRAM pool on probe failure

RKVDEC obtains optional RCB SRAM with `of_gen_pool_get()`. That is a borrowed
pool owned by the SRAM provider; it is not transferred to the codec consumer.
If subsequent V4L2 initialization fails, RKVDEC nevertheless calls
`gen_pool_destroy()` on it.

Destroying the shared provider object can invalidate the provider's own
reference and any other consumer. The consumer error path should simply stop
using the borrowed pool. The useful error-path test forces failure after SRAM
lookup and verifies that the provider and a second pool lookup remain valid.
The ownership mistake entered with the RCB/SRAM support represented by commit
`e5640dbb991c4`.

### 12.7 Timeout recovery is variant-wrong and lacks a generation proof

The common RKVDEC watchdog writes legacy `RKVDEC_IRQ_DIS` to offset `0x004`.
That matches the old RKVDEC register layout, but the newer variants place
interrupt control elsewhere:

| Variant | Relevant interrupt-control location |
|---------|-------------------------------------|
| Legacy RKVDEC | `RKVDEC_REG_INTERRUPT = 0x004` |
| VDPU381 | `VDPU381_REG_IMPORTANT_EN = 0x02c` |
| VDPU383 | link-window `VDPU383_LINK_INT_EN = 0x048` |

The watchdog then completes the current mem2mem job without a
variant-specific quiesce/reset operation or synchronization against a late
interrupt. The shared IRQ entry obtains the current context and dispatches to a
variant handler without first proving it is non-NULL and still belongs to the
timed-out activation. A late completion can therefore encounter no current
context or a replacement job.

This maps directly to the rewrite's most valuable recovery lesson:

```text
allocation lifetime is not completion ownership
current slot is not proof of activation identity
timeout completion is unsafe until DMA and IRQ sources are quiesced
```

A cosmetic NULL check would avoid only one symptom. A real correction needs
variant-specific interrupt disable/reset semantics, IRQ synchronization, and
an exact activation/generation ownership rule. Because those operations are
hardware-specific, the audit classifies this as a source-confirmed design gap
whose exact correction remains unverified. Timeout fault injection and a
forced late IRQ are required before changing the recovery sequence.

### 12.8 The maxline multicore series has shared-lifetime blockers

Maxline is not another name for mainline. Its public branch integrates
not-yet-merged RK3588 patchsets, including RKVDEC multicore work, while its WIP
branch adds the VDPU381 VP9 donor commit. Defects in those commits should be
folded into the series while it is still under development; they are not
defects in Torvalds' single-core driver.

#### Cross-core runtime PM can power down an active sibling

Each core is a separate platform device and jobs take a runtime-PM reference on
the selected core's device. However, every platform device stores the same
shared `struct rkvdec_dev` as drvdata, and each runtime callback loops over
**all** registered cores' clocks.

If core A becomes idle, suspending device A can disable core B's clocks while
device B still has its own active PM reference and hardware job. This is the
same ownership error as the rewrite soft-CCU wedge: a local lifetime transition
mutates a shared sibling without owning the sibling's state.

Each per-device callback must operate only on that device's core. Any genuinely
shared clock or power resource needs a coordinator-level reference whose
critical section covers the whole dependent operation.

#### Streamoff frees codec state before hardware is proven idle

The maxline `rkvdec_stop_streaming()` calls the codec-specific `stop()` hook and
only then calls `vb2_wait_for_all_buffers()`. Codec stop hooks free coherent
H.264/H.265/VP9 tables and `ctx->priv`.

The multicore dispatch path can report the mem2mem scheduling job finished
while the selected core still owns the hardware work. Ordinary mem2mem
cancellation therefore no longer proves that the hardware and IRQ path have
released the codec state. Streamoff needs to cancel/quiesce and wait for every
in-flight core activation before any codec-private DMA storage is freed.

#### Probe and unbind do not have a stable cluster owner

The series treats the first matching DT node as the owner of a shared,
devm-allocated cluster:

- `core_count` is incremented before clocks, MMIO, IOMMU, IRQ, and runtime-PM
  acquisition succeeds, so probe defer/failure consumes a slot;
- the fixed `cores[2]` storage is indexed without a count bound;
- a secondary core can probe before the selected first core has published the
  shared object, without an explicit `-EPROBE_DEFER` contract; and
- removing any child performs shared V4L2 cleanup, while removing the first
  child's devm allocation can leave another child pointing into freed state.

The cluster needs a real lifetime owner—component/auxiliary coordination or an
equivalent explicit parent—with per-core registration committed only after
successful acquisition and rolled back on every failure.

#### Failed empty-domain allocation leaves an `ERR_PTR`

The multicore code checks `iommu_paging_domain_alloc()` with `IS_ERR()` but
does not clear the stored pointer. Remove later treats every non-NULL value as
a domain and frees it. Official mainline already clears the pointer on this
failure; the maxline series regressed that behavior and should retain the
mainline error-state invariant.

The common watchdog/late-IRQ concern from §12.7 becomes more dangerous with
per-core raw `curr_ctx` pointers. Multicore IOMMU recovery also detaches and
reattaches a core around a shared global domain; peer execution must be part of
the exclusion proof rather than assumed harmless.

### 12.9 The VDPU381 VP9 WIP commit is not internally consistent

WIP commit `6f0159ae61a89` adds 1,303 lines in one change and says the hardware
supports VP9 through `7680 × 4320`, but its format table advertises
`65472 × 65472`. That unnecessarily inherits and amplifies the capture-size
overflow in §12.2.

The register programming also contains a direct scale-axis error:

```c
regs->vp9_param.reg92.vp9_aref_hor_scale = hscale;
regs->vp9_param.reg93.vp9_aref_ver_scale = hscale; /* should use vscale */
```

Only the alternate-reference vertical path is wrong; last and golden
references use `vscale`. A VP9 frame whose altref dimensions differ vertically
is the discriminating hardware vector.

The same file derives `aligned_pitch`, `y_len`, `uv_len`, `yuv_len`, pixel
counts, and motion-vector base addresses through `unsigned int` arithmetic.
Those expressions must be checked or bounded consistently with the advertised
format limits before the code can safely program buffer offsets. The commit
also carries Android `Change-Id` metadata and inconsistent formatting, but
those are review-shape issues, not functional evidence.

### 12.10 What the rewrite taught that transfers—and what does not

| Rewrite lesson | Mainline/maxline application |
|----------------|------------------------------|
| Validate derived byte spans, not just independent fields | Directly exposes RKVDEC `sizeimage` and VP9 WIP arithmetic overflow |
| One owner balances every acquired PM/clock/DMA/control/watchdog resource | Exposes RKVDEC's probe/runtime clock double ownership and Hantro's incomplete and duplicate failure completion |
| A consumer must not free provider-owned infrastructure | Exposes the borrowed SRAM `gen_pool` destruction |
| A per-core lifetime transition must not mutate an unowned sibling | Exposes maxline's all-core runtime callbacks |
| Finishing a software scheduling slot does not prove DMA has stopped | Exposes maxline streamoff ordering and mainline timeout recovery |
| A retained pointer does not say which run it belongs to | Motivates generation-aware late-IRQ handling |
| Unit-test deterministic policy; prove silicon behavior on hardware | Supports a tiny arithmetic/error-unwind suite, not a transplant of the rewrite's suites |
| Private register-job ABI validation | Does not transfer to V4L2 request drivers, which reuse typed controls, vb2, requests, and mem2mem ownership |
| VEPU580 DCHS/slice-FIFO invariants | No current mainline VEPU580 encoder exists to patch |

The result is not that the rewrite is “better than mainline.” The common media
framework removes large amounts of private machinery that the rewrite must
test itself. The useful conclusion is narrower: the rewrite review produced
several general DMA, power, ownership, and recovery invariants, and applying
those invariants to current upstream-style code found concrete defects that
framework reuse does not automatically prevent.

### 12.11 Prepared mainline correction evidence

The seven mainline-only corrections are preserved as mail-formatted patches in
[`patches/mainline-codec-fixes/`](../patches/mainline-codec-fixes/README.md).
They were prepared from
`3708dd9488440e35a165aee2bb2a1a7b1d0d5777` on branch
`mainline-rkvdec-hantro-fixes-ready`, whose audited tip is
`c28b6586f74f7fb37c071174b66a445cf4ce0884`. No maxline or other
not-yet-merged-driver change is present.

The evidence closes source-shape and compile gates only:

- strict `checkpatch.pl` reported zero errors, warnings, and checks for every
  commit and exported patch;
- the dependent two-patch format correction and each independent remaining
  patch apply cleanly to the recorded base; and
- an arm64 `defconfig` plus `COMPILE_TEST=y`, the RKVDEC and Hantro modules,
  Rockchip Hantro support, and `W=1` built both aggregate driver objects.

This does **not** close runtime correctness. Format-boundary negotiation,
autosuspend clock counts, imported-DMABUF addressing, each failed-run stage, and
provider-owned SRAM survival retain the discriminating hardware tests described
above.
