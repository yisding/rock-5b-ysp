# RGA rewrite driver

[← MPP rewrite driver](02-mpp-driver.md) · [Guide home](README.md) ·
[Next: design lessons →](04-design-lessons.md)

## 4. RGA architecture

RGA copies, scales, rotates, converts and blends images. Its userspace library
does not send register values. It says "scale this NV12 image into that RGB
rectangle", and the kernel works out the commands for the hardware. That is why
this driver knows formats, strides, scaling limits and colour conversion, and
the MPP driver does not.

The RK3588 has two kinds of engine: one RGA2 and two RGA3 cores. They accept
different formats and sizes, use different command words and reach memory in
different ways. RGA3 sits behind an IOMMU. RGA2 has a small MMU of its own and
can address only 4 GiB.

All of it is in `drivers/video/rockchip/rga-rewrite/`. As in the MPP driver,
every `.c` file opens with what it owns and which lock protects it.

### 4.1 Layers and files

```mermaid
flowchart TB
    subgraph front["Userspace side"]
        IO["rga_ioctl.c<br/>file, handles, requests"]
        JO["rga_job.c<br/>life of a job"]
        FE["rga_fence.c<br/>fences"]
    end
    subgraph mem["Memory"]
        RV["rga_resolve.c<br/>address to import"]
        IP["rga_import.c<br/>dma-buf, pinned pages"]
        MP["rga_map.c<br/>mapped for one run"]
        UP["rga_userptr.c<br/>pages of a user buffer"]
        ST["rga_stage.c<br/>copy for RGA2"]
    end
    subgraph run["One task on one core"]
        SC["rga_sched.c<br/>core choice, queues"]
        RU["rga_run.c<br/>start, deadline, every ending"]
        CO["rga_core.c<br/>power, reset, dead core"]
    end
    subgraph rules["Pure rules"]
        TA["rga_req.c, rga_format.c"]
    end
    subgraph eng["Engines, behind struct rk_rga_engine"]
        E2["rga2*.c"]
        E3["rga3*.c"]
    end
    IO --> JO --> SC --> RU --> CO
    IO --> IP
    JO --> FE
    JO --> RV --> IP
    RU --> MP --> UP
    MP --> ST
    MP --> IP
    SC & RU & CO --> E2 & E3
    E2 & E3 --> TA
```

Only the main calls are drawn.

| File | What it is for |
|------|----------------|
| `rga_drv.c` | the module, `/dev/rga`, and probe, remove, sleep, shutdown of a core |
| `rga_ioctl.c` | open, close and every ioctl |
| `rga_job.c` | a job from creation to its result; ending the jobs of a closing file |
| `rga_fence.c` | the fence a job signals, and those it waits for |
| `rga_resolve.c` | which buffer each address of a request means |
| `rga_import.c` | dma-bufs and pinned user pages that userspace holds by handle |
| `rga_sched.c` | which cores can run a task, which one gets it, the queue of each core |
| `rga_run.c` | one task on one core, from start to end |
| `rga_map.c` | the buffers a run has mapped, on their way to the engine and back |
| `rga_userptr.c` | user pages as one run sees them: copies of the pages at the ends, and one address range for all of them |
| `rga_stage.c` | a copy, below 4 GiB, of a dma-buf that RGA2 cannot reach |
| `rga_dma.c` | what a mapped buffer must look like for an engine |
| `rga_core.c` | references, power, interrupt line and reset of a core |
| `rga_format.c`, `rga_req.c` | rules that both engines share; pure functions |
| `rga2.c`, `rga3.c` | registers of the engine, and its `struct rk_rga_engine` |
| `rga2_validate.c`, `rga3_validate.c` | can this engine run the task? |
| `rga2_emit.c`, `rga3_emit.c` | the command words |
| `rga2_format.c`, `rga3_format.c` | names of pixel formats, and which are supported |
| `rga2_mmu.c` | page tables for RGA2's own MMU |
| `rga_debugfs.c` | counters, and the last refused requests with their real errno |

`rga_uapi.h` is the ioctl layout, `ABI.rst` the contract behind it, and
`*_kunit.c` the tests of the file next to it. Two are different: `rga_kunit.c` is
what the tests share, and `rga_workloads_kunit.c` tests whole requests as FFmpeg,
GStreamer and others send them.

Code outside the engine files rarely asks "is this RGA2?". It calls a hook or
reads a property of `struct rk_rga_engine`, for example `scattered`: whether the
engine takes memory with gaps. The exceptions are about which core may run a task,
where both engines have to be asked.

### 4.2 Objects

| Object | Made by | What it holds |
|--------|---------|---------------|
| `rk_rga_service` | module init, one | list of cores, list of open files, counters |
| `rk_rga_hw` | probe | one core: registers, clocks, queue, and `active`, the job that has the core |
| `rk_rga_session` | `open()` | handles, request ids, unfinished jobs, `closing` |
| `rk_rga_import` | import ioctl, or a request with a plain address | a dma-buf or pinned pages; never changes; no device address |
| `rk_rga_job` | submit, or a check by `REQUEST_CONFIG` | tasks, fences, the result, and one `run` |
| `rk_rga_task` | part of the job | one image operation: the copied request, the imports it uses, and which cores can run it |
| `rk_rga_run` | part of the job | the current task on its core: plan, mappings, command words, deadline, what the interrupt said |
| `rk_rga_plan` | part of the run | the request as the engine will see it, with device addresses and what validation found out |

A job has **two references**. One belongs to whoever created it, the ioctl. The
other belongs to whoever has to complete it, and it moves along with the job:
from the wait for fences to a queue, into the slot of a core, to the queue for
the next task. So exactly one place completes the job.

### 4.3 Life of one job

```mermaid
sequenceDiagram
    participant U as userspace
    participant J as rga_job.c
    participant F as rga_fence.c
    participant S as rga_sched.c
    participant R as rga_run.c
    participant E as engine
    U->>J: ioctl: tasks, buffers, fences
    J->>J: copy, find buffers, check
    J->>F: acquire fences still open?
    F-->>J: all signalled
    J->>S: rk_rga_sched_queue()
    S->>S: least busy core that can run it
    S->>R: rk_rga_run_start()
    R->>R: power on, map, finish the plan
    R->>E: emit command words
    R->>R: forget old interrupts
    R->>E: start
    R->>R: arm deadline
    E-->>R: interrupt
    R->>R: rk_rga_run_claim(), rk_rga_run_end()
    R->>S: rk_rga_sched_run_done()
    alt another task
        S->>S: queue the job again
    else last task
        S->>J: rk_rga_job_complete()
        J-->>U: fence signals, waiter wakes
    end
```

**Create.** The old single-blit ioctls and the newer request ioctls build the
same job with `rk_rga_job_create()`. Everything is copied while the job is made;
nothing reads the request in userspace memory later. `rga_resolve.c` turns each
address (a handle, a file descriptor or a pointer) into an import, and puts the
identity of the import in place of the address in the copied request. A request id
is only a number. A `SUBMIT` uses it up as soon as the job could be built, also
if the job is then refused because no engine can run it.

**Check.** `rk_rga_job_find_cores()` asks each engine that the request allows
about every task. Each answers yes, or no with a reason. A task that no engine can
run fails the whole request before any of it runs, and the submit returns an error.
If an acquire fence is still open, the submit takes the job all the same; the job
then ends at once with `-ENODEV`, and an asynchronous caller learns that from the
release fence. What an engine cannot do is refused here, so the code that writes the
command words cannot fail. Only one thing is found out later, when the buffers are
mapped: whether the engine can reach them, for example whether an address is aligned
as it needs.

**Wait for fences.** A request can name fences that must signal first.
`rga_fence.c` waits for them one after the other with one callback. The callback
can run anywhere, so it only schedules a work item.

**Queue.** Each core has its own queue, sorted by priority. The job goes to the
least busy core that can run its task. If two are equal, RGA3 is preferred,
because RGA2 has to copy pages above 4 GiB. A job that is overtaken gains
priority, so none waits for ever.

**Run.** `rk_rga_run_start()` powers the core, maps the buffers, writes the
command words, starts the engine and arms the deadline. Each step leaves a mark
in the run when it is done. `rk_rga_run_end()` undoes whatever has a mark, for a
run that finished and for one that failed half way.

**Next task.** Tasks of one request run one after another, each as a run of its
own, perhaps on another core. The release fence signals after the last one, or
with an error after the first that fails; the rest is then not run.

### 4.4 How a run ends

```mermaid
flowchart TB
    EV["interrupt, IOMMU fault: at once<br/>otherwise: at the deadline"]
    WORK["rk_rga_hw_end_work()"]
    ABT["rk_rga_sched_abort()<br/>close, unbind, shutdown"]
    CLAIM{"rk_rga_run_claim()<br/>does the event concern<br/>the job in the slot?"}
    NONE["nothing to do"]
    RST{"error or abort: reset.<br/>Did the engine stop?"}
    END["rk_rga_run_end(stopped)<br/>unmap, free commands, power off"]
    BACK["core marked dead<br/>job goes back into the slot<br/>with all that it has"]
    DONE["rk_rga_sched_run_done()<br/>next task, or complete"]
    EV --> WORK
    WORK & ABT --> CLAIM
    CLAIM -- no --> NONE
    CLAIM -- yes --> RST
    RST -- "yes, or a clean end" --> END --> DONE
    RST -- no --> BACK
```

The slot is `hw->active`. Whoever takes the job out of it ends the run; everybody
else finds the slot empty. `rk_rga_run_claim()` also decides whether an event is
about this job at all: an interrupt or a fault was recorded for this run, or its
deadline has passed. At the deadline it looks at the engine once more, because the task
may be done and only its interrupt held up.

One work item, `hw->end_work`, waits for all of these. It is armed with the deadline,
and the interrupt and the fault hook send it off early. It runs at high priority on any
CPU. An interrupt thread would be the usual choice, and was ours, until three of them
kept CPU 0 from everybody else for most of a second ([lesson 6.6](04-design-lessons.md#66-start-first-then-the-clock)).

The order in `rk_rga_run_end()` matters. Unmapping copies data back where a
bounce buffer, a shadow page or a stage was used, and it needs the core powered,
because the IOMMU is in the same power domain. Only then does the power go off, and only then does
the job complete. A fence that signals before the copy would show old pixels.

### 4.5 Memory

An **import** says which memory userspace means and keeps it alive. A
**mapping** says at which address one core reaches it, for one run. The two are
kept apart because the cores see different address spaces, and because a mapping
may only be made and removed while the core is powered: the IOMMU keeps a cache of
recent translations (the TLB), and its driver skips emptying it when the power
domain is off.

**Direction.** A buffer that is only read is mapped only for reading. Otherwise
a bounce buffer would be copied back over data that somebody else had written.

**RGA3** needs one address range without gaps. The IOMMU normally gives that. For
user memory `dma_map_sgtable()` sometimes does not. `rga_userptr.c` then reserves
one range with `dma_iova_try_alloc()` when the run is mapped, and links the pages
into it with `dma_iova_link()` for as long as they are the engine's. Linking and
unlinking also do the cache maintenance. This is called "route B" in the
counters. A dma-buf never goes this way, because its exporter owns the mapping.

**RGA2** takes memory with gaps through a page table that `rga2_mmu.c` builds for
each run. The table has guard entries on both sides of the image that point to
"sink" pages. If the engine writes outside the image it hits a sink page, and the
driver notices after the run. A buffer without gaps needs no table and has no
guards.

**User pages** rarely begin or end on a cache line. The first and last page may
share a line with data the program is changing at that moment, and cache
maintenance could destroy it. The engine gets a private copy of such a page (a
shadow). If the engine was to write there, the bytes of the buffer that it changed
are copied back. All of that is in `rga_userptr.c`. While a run is mapped, the
pages belong either to the CPU or to the engine, and `on_device` in each mapping
says which.

**Memory above 4 GiB** is out of RGA2's reach. The kernel normally bounces it, but
one piece may have at most 256 KiB, and the system heap hands out pieces of 1 MiB.
Mapping such a buffer for RGA2 fails with `-EIO`. What happens next depends on
the core mask of the task:

- RGA3 may run it: the task moves there. RGA2 is taken out of the mask first, so
  this happens once.
- Only RGA2 may: the run takes pages of its own below 4 GiB (a *stage*), and
  the CPU copies the buffer into them before the start. After the end it copies
  back the cache lines that the engine has changed.

Three things about the stage are easy to get wrong:

- *Only what changed goes back.* The task may own a few rows of the buffer while
  another job writes the rest. Copying everything back would undo that job.
- *It does not ask how the run ended.* After an error the buffer holds what the
  engine had written by then, as without a stage.
- *It must not call `dma_buf_begin_cpu_access()`.* That also waits for fences that
  userspace has attached to the buffer, and the release fence of this very job
  can be one of them. The job would wait for its own end. So `rga_stage.c` asks
  only the exporter, which takes care of the caches.

If the copy back fails, the job fails, although the engine reported success.

### 4.6 From a request to command words

```text
rga_req           a copy of what userspace sent, with imports in place of
                  addresses; never changed after the job is made
  -> validate     yes or no, plus a profile: what the checks found out
  -> plan         the request with device addresses, and the profile
  -> emit         command words; cannot fail
```

`rk_rga2_validate()` and `rk_rga3_validate()` run twice: at submit to choose the
cores, and once more for the run, where the profile lands in the plan. The
emitters read only the plan. If you add a feature, teach the validator first.

Two rules surprise people:

- RGA3 can place only its top layer. The bottom layer, and with it the output,
  starts at the origin of the surface. When two images are blended into a third
  at an offset, the driver therefore has to choose which of the two becomes the
  bottom layer (`rk_rga3_choose_blend_layers()`), and RGA3 refuses the task if
  neither fits.
- An RGA2 "line reached" interrupt is not an end. The handler acknowledges only
  the line flags, so an end that arrives at the same moment is not lost.

### 4.7 When something goes wrong

After an error, a missed deadline or an IOMMU fault, the engine is reset by
`rk_rga_hw_reset_for_recovery()`. Three outcomes are possible. (If the deadline finds
that the engine had finished after all, the task keeps its real result, and a good one
needs no reset.)

| Reset | IOMMU came back | What happens |
|-------|-----------------|--------------|
| worked | yes | the job ends with an error, the core goes on |
| worked | no | the job ends with an error, the core is dead |
| failed | – | the core is dead, and the job **stays in the slot** with its mappings, commands and power |

A dead core (`rk_rga_hw_mark_dead()`) gets no new jobs. What waits for it fails
with `-EIO`, also jobs that still wait for a fence and that no other core could
run. Close, unbind and shutdown go on trying to stop the engine, once per second,
and do not return before it has stopped: the caller is about to free the memory
the engine may be writing to.

An IOMMU fault is reported in the interrupt of the IOMMU. The callback marks the
run and starts the recovery work at once.

### 4.8 Close, unbind and sleep

**Close** sets `session->closing` first. A job that is on its way to a queue looks
at that flag under the same lock that close uses to search the queue. Either
close finds the job, or the job sees the flag. Jobs that wait for a fence are
cancelled, running ones are stopped, and close waits until the list of
unfinished jobs is empty.

**Unbind** takes the core off the list, ends its jobs, and waits until nobody holds
a reference to it. Other cores go on.

**Sleep** is refused while the core is busy. A job whose fence signals during sleep
waits in the queue until resume. If resume fails, those jobs fail too, and the core
stays shut until a later resume works.

**Unloading the module** waits for two things. The first is the fence work: the
last job can be gone while its work is still returning. The second is the release
fences. Each one keeps the module loaded, also when another program still holds it
long after the job. Whoever drops the last one is still inside the driver for a
moment, so the module exit waits for that too (`synchronize_rcu_tasks()`).

### 4.9 Locks

Few locks are ever held together. Where they are, the order is:

```text
interrupt line masked (disable_irq)
  hw->run_lock
    reservation lock of a dma-buf   while the buffer is mapped or unmapped
    hw->job_lock                    also taken in interrupts

rga->hw_lock       -> hw->job_lock
rga->session_lock  -> session->job_lock -> lock of a fence
```

| Lock | What it keeps still |
|------|---------------------|
| `session->lock` | handles and request ids; held while a request becomes a job |
| `session->job_lock` | the list of unfinished jobs, `closing`, who still waits for a fence |
| `hw->run_lock` | start and end of a run and all that it has mapped |
| `hw->job_lock` | the queue, the slot, and what the interrupt recorded |
| `rga->hw_lock` | the list of cores |
| `rga->session_lock` | the list of open files |

The interrupt handler takes `job_lock` only. So whoever holds `run_lock` may mask the
line and wait for the handler, which every reset does.

---

[← MPP rewrite driver](02-mpp-driver.md) · [Guide home](README.md) ·
[Next: design lessons →](04-design-lessons.md)
