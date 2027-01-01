# MPP rewrite driver

[← Foundations](01-foundations.md) · [Guide home](README.md) ·
[Next: RGA rewrite driver →](03-rga-driver.md)

## 3. MPP architecture

`librockchip_mpp` works out nearly all register values for a frame and hands
them to the kernel. The driver does not know what motion search or a slice
header is. Its work is to

- copy what userspace sent and check it;
- replace buffer file descriptors by addresses the hardware can use;
- run the job on a core that is free;
- return the registers userspace asked for;
- make sure that memory is not given back while the hardware may still use it.

The library is the expected caller, but any process can open the device. The
checks do not assume that the library was used.

All of it is in `drivers/video/rockchip/mpp-rewrite/`. Every `.c` file opens
with a comment of a few lines: what the file owns, which lock protects it, and
what it does **not** do. Read those first.

### 3.1 Layers and files

```mermaid
flowchart TB
    subgraph front["Userspace side"]
        IO["mpp_ioctl.c<br/>messages, batch"]
        SE["mpp_session.c<br/>open file"]
        PO["mpp_poll.c<br/>results, slices"]
    end
    subgraph job["One job, in memory"]
        JO["mpp_job.c<br/>life, result"]
        IM["mpp_image.c<br/>register image"]
        IP["mpp_import.c<br/>dma-buf to address"]
    end
    subgraph run["One job on one core"]
        SC["mpp_sched.c<br/>queue"]
        RU["mpp_run.c + mpp_slot.h<br/>start, watchdog, every ending"]
    end
    subgraph codec["What a codec does its own way"]
        BE["mpp_rkvenc2*.c<br/>mpp_rkvdec2*.c<br/>mpp_av1*.c"]
    end
    subgraph hw["What every core has"]
        PW["mpp_power.c<br/>clocks, register window"]
        RS["mpp_reset.c<br/>reset, proof of stop"]
        IR["mpp_irq.c<br/>interrupt lines"]
        MM["mpp_iommu.c<br/>DMA groups, isolation"]
        RI["mpp_regio.c<br/>image to registers and back"]
        TO["mpp_topology.c<br/>list of cores"]
    end
    IO --> SE & JO & IM & PO & SC
    IM --> IP
    SC --> RU --> BE
    BE --> RI & PW
    RU --> PW & RS & IR
    RS --> MM
    SC --> TO
```

Only the main calls are drawn. An interrupt comes in from below: `mpp_irq.c` calls
`mpp_run.c`.

| File | What it is for |
|------|----------------|
| `mpp_drv.c` | module init and exit, the one service object, `/dev/mpp_service` |
| `mpp_hw.c` | the platform driver: probe, remove, shutdown, system sleep |
| `mpp_topology.c` | list of cores, references to them, choosing one, marking one as failed |
| `mpp_ioctl.c` | reads messages, checks them, runs one command after another |
| `mpp_session.c` | an open file: create, reset, close |
| `mpp_import.c` | file descriptor to device address, cached per session |
| `mpp_image.c` | the register image of a job: copy in, put in addresses, offsets, row buffers (RCB: scratch memory for block edges) |
| `mpp_job.c` | a job from allocation to its result |
| `mpp_sched.c` | admission, the queue, handing a job to an idle core |
| `mpp_run.c`, `mpp_slot.h` | the job on a core: start, watchdog, and every way it can end |
| `mpp_regio.c` | register image to hardware, results back |
| `mpp_poll.c` | waits for a job, copies results out, encoder slice lengths |
| `mpp_irq.c` | interrupt entry; masks the lines around recovery |
| `mpp_power.c` | clocks, runtime PM, when registers may be touched |
| `mpp_reset.c` | reset lines, and whether a core has really stopped |
| `mpp_iommu.c` | which cores share an IOMMU group, faults, cutting a core off from memory |
| `mpp_rkvenc2.c`, `mpp_rkvenc2_dchs.c` | the encoder; the handshake between its two cores |
| `mpp_rkvdec2.c` | the decoder on one core, alone or under the soft CCU |
| `mpp_rkvdec2_link.c` | the decoder's link registers and the layout of a descriptor |
| `mpp_rkvdec2_hard_ccu.c` | hard CCU only: the chain of descriptors (§3.9) |
| `mpp_av1.c`, `mpp_av1_afbc.c` | the AV1 decoder and its output compressor |
| `mpp_debug.c`, `mpp_debugfs.c`, `mpp_procfs.c` | events, counters, `/proc/mpp_service` |

`*_regs.h` holds register offsets, `ABI.rst` the ioctl contract, `*_kunit.c`
the tests of the file next to it, and `mpp_fixtures_kunit.c` what the tests
share.

The files of one codec know registers. The files above them do not, apart from a
few single registers. The seam is `struct rk_mpp_backend_ops` in `mpp.h`: `init`,
`prepare`, `validate`, `start`, `stop`, `release`, `irq`, `progress`, `collect`,
and for a second interrupt line `aux_irq` and `quiesce_aux_irq`. There is no hook
for "end the job", because ending a job is the same for all of them (§3.6).

### 3.2 Objects

| Object | Made by | What it holds |
|--------|---------|---------------|
| `rk_mpp_service` | module init, one | list of cores, queue, DMA groups, counters, the reset lock |
| `rk_mpp_hw` | probe | one core, or the coordinator (CCU) of two cores (§3.8): registers, clocks, interrupts, IOMMU, its slot |
| `rk_mpp_slot` | probe, in `rk_mpp_hw` | the one job the core runs, its run number, its deadline, a pending fault |
| `rk_mpp_session` | `open()` | client type, imports, list of accepted jobs |
| `rk_mpp_import` | first use of a file descriptor | dma-buf, mapping, device address, and for which DMA group it is valid |
| `rk_mpp_job` | a batch of messages | register image, results, its core, state `STAGED` → `ACTIVE` → `DONE` |
| `rk_mpp_dma_group` | probe | the cores that share an IOMMU group and so see the same addresses; an empty translation table for the worst case (§3.7) |

A job holds its session, its core and the imports behind every address in its
image. Closing the file therefore cannot free memory under a running job. The
session's list holds a job too, until its result has been fetched or the session
is reset or closed.

The register image has two parts. `job->reg_image` is what userspace wants
written. One task writes it until the job is queued; from then on nobody
changes it. `job->reg_result` is what the hardware reported. Results never go
back into the image.

### 3.3 Life of one job

```mermaid
sequenceDiagram
    participant U as userspace
    participant I as mpp_ioctl.c
    participant Q as mpp_sched.c
    participant R as mpp_run.c
    participant B as backend
    participant H as hardware
    U->>I: MPP_IOC_CFG_V1, messages
    I->>I: copy, check, collect jobs
    I->>I: choose core, put in addresses
    I->>Q: rk_mpp_job_submit()
    Q-->>U: ioctl returns
    Q->>R: rk_mpp_hw_start_job()
    R->>B: ops->start
    B->>R: install job, power on
    B->>H: write registers
    B->>R: rk_mpp_hw_start()
    R->>R: open register window
    R->>H: START
    R->>R: arm watchdog
    H-->>R: interrupt
    R->>B: ops->progress, ops->collect
    R->>R: rk_mpp_hw_retire()
    R-->>U: job DONE, waiter wakes
    U->>I: poll message copies results out
```

**Collect.** The ioctl takes one or more fixed-size messages, each a command
with a pointer to its data. `rk_mpp_collect_msgs()` copies them one by one and
runs each through the table `rk_mpp_commands[]`. Register messages build a job;
nothing starts until the whole batch is read. An error half way leaves no
half-made job behind.

**Choose a core.** `rk_mpp_job_select_hw()` takes the core with the least work.
Cores that are equal take turns. This comes before the addresses, because an
address belongs to an IOMMU. A job that brings addresses of its own goes to the
core they were made for.

**Put in addresses.** `rk_mpp_job_translate_reg_image()` walks the registers
that carry buffers. One function, `rk_mpp_job_walk_codec_addresses()`, knows
which ones these are for each codec and format. Each file descriptor becomes a
device address, plus the offset userspace asked for, and the result must lie
inside the buffer. (One register may point just behind it: the upper limit of the
encoder's output.) The job keeps a reference to the buffer. If userspace sends
addresses itself, every one must lie in a buffer that this session has mapped. The
encoder could also fetch its registers from a table in memory. A job that asks for
that is refused with `-EINVAL`, because nobody has checked the addresses in there.

**Submit.** `rk_mpp_job_submit()` lets the backend complete and check the image.
Then it takes `hw_lock`, looks once more whether the core still takes jobs
(`-ENODEV` if not), and puts the job into the queue of the service. Removing a core
takes the same lock, so the job is either refused or found and ended by the removal.

**Start.** `rk_mpp_scheduler_work()` takes the oldest job whose core is idle.
Jobs of one session start in the order they were sent, on whichever cores.
`rk_mpp_hw_start_job()` is the only way onto a core. The backend writes the
registers, and `rk_mpp_hw_start()` does the last steps in an order that matters:
register window, write barrier, START, deadline and watchdog. From the moment of
START an interrupt can come, so the window must be open. The deadline comes after it,
so that the time the driver itself needs is not taken from the frame ([lesson 6.6](04-design-lessons.md#66-start-first-then-the-clock)). An AV1
frame that goes through the compressor has a start function of its own (§3.10).

The core keeps register values between jobs. So if a job leaves out a register that
the driver has checked, the driver writes the checked value all the same. Otherwise
the value of the last job would be used.

**Result.** A poll message waits until the oldest job of the session is done and
copies back the registers that the job had asked for.

### 3.4 The slot

Each core has one `struct rk_mpp_slot`. It answers "what does this core run?"
and belongs to `mpp_run.c` alone. Other files ask through functions.

- `job` holds a reference and stays until the hardware has provably stopped.
- `generation` is a new number for each run. A fault that was noted for an
  earlier run has the wrong number and does nothing.
- `deadline` is when the job is overdue. A timer that was armed for the job before
  finds a deadline that has not passed and does nothing.
- `ending` is set while someone ends the job. Anyone else then finds no job.

### 3.5 Interrupts and the register window

If a register is read while the clocks are off, the RK3588 bus stalls and the
CPU hangs without a message. An interrupt can arrive at any time. So the hard
interrupt handler needs to know, without sleeping, whether it may touch registers.

That is the **register window** in `mpp_power.c`. It opens right before START.
It closes before a reset line moves and before the last clock stops. The handler
holds `io.lock` while it looks at the window and uses the registers, and closing
the window takes the same lock.

The window also remembers the run it was opened for. A decoder core can stay
powered for its sibling's sake after its own job is over; an interrupt that
comes then is not about the next job.

The hard handler `rk_mpp_hw_irq()` lets the backend read and acknowledge the
status, and stores it. The thread `rk_mpp_hw_handle_irq()` does the rest, where
it may sleep.

### 3.6 How a job ends

An interrupt, the watchdog, an IOMMU fault, a close, a session reset, an unbind
and a shutdown can all want to end the same job at the same time.

```mermaid
flowchart TB
    IRQ["interrupt thread<br/>rk_mpp_hw_handle_irq()"]
    TMO["watchdog"]
    FLT["IOMMU fault work"]
    SES["close, session reset"]
    REM["remove, shutdown"]
    END["rk_mpp_hw_end_job()"]
    CLAIM{"rk_mpp_slot_claim()<br/>does this reason apply<br/>to what runs now?"}
    NONE["nothing to do"]
    RET["rk_mpp_hw_retire()"]
    STOP{"stop needed:<br/>did the core stop, or is it<br/>cut off from memory?"}
    DONE["power off, empty the slot<br/>rk_mpp_job_complete()"]
    KEEP["core marked failed<br/>slot keeps job and buffers"]
    TMO & FLT & SES & REM --> END --> CLAIM
    IRQ --> CLAIM
    CLAIM -- no --> NONE
    CLAIM -- yes --> RET --> STOP
    STOP -- "yes, or not needed" --> DONE
    STOP -- no --> KEEP
```

There is one rule for who may end a job, and it is in one function,
`rk_mpp_slot_claim()`:

- somebody else is ending it, or it is another job: no;
- the watchdog, and the deadline has not passed: no;
- the watchdog or the interrupt, and a fault is waiting: no, the fault says more;
- a fault for an earlier run: no.

There is one way for a job that ran to leave its core, `rk_mpp_hw_retire()`: stop
the core if it may still be working, power off, empty the slot, complete the job.

`rk_mpp_job_complete()` decides the result. Two reasons can meet, for example a
close and a timeout. A fixed order of priority picks the winner
(`rk_mpp_end_priority`: a fault first, a clean interrupt last), so the result
does not depend on which CPU was faster. Then the job gives back its core and what
the backend had borrowed, becomes `DONE`, wakes the waiter and lets the scheduler
look again. It keeps its buffers until the last reference to it is gone.

Close and session reset do not stop a healthy frame. They cancel the job and
give it up to one second, twice the watchdog. A reset in the middle of a bus
transfer is worse than a wait; on AV1 it would cost all users the decoder until
the next boot (§3.7).

A job that never reached a core is completed by whoever took it off the queue.

### 3.7 When something goes wrong

`rk_mpp_hw_stop_and_recover()` pulses the reset lines and then sets the IOMMU up
again, because on this SoC the reset may also clear the IOMMU that sits in the
codec. Every move of a reset line is made under one lock, `srv->reset_lock`. The
reason is the decoder: a job also powers the sibling core, and powering a core
takes it out of reset. Without the lock it could cut short a reset of the sibling.

The driver frees a buffer only when the core has stopped using it. If the reset
fails, that is not proved. For AV1, a reset that works does not prove it either
(`reset_requires_terminal_isolation`). The driver then cuts the core off from
memory: `rk_mpp_hw_terminal_isolate()` attaches an empty translation table, made
at probe, to the IOMMU group. It stays until reboot. Every core of that group is
lost, which for the decoder means both. But whatever they still do reaches no
memory, and the job can be completed.

`rk_mpp_hw_fail()` marks the core as soon as a reset has not proved that it
stopped, also when cutting it off then works. It gets no new jobs, and those that
wait for it end with `-EIO`.

If the core cannot be cut off either, the job stays in its slot with its buffers.
The driver has given back the power of the core by then, but that is no proof: a
sibling can power the shared domain again. Unbind and shutdown try again every
second and do not return before the core has stopped or is cut off.

An **IOMMU fault** arrives in the IOMMU's own interrupt handler. The callback in
`mpp_iommu.c` finds the core and only notes the fault in its slot; a work item
ends the job. While a fault is noted, nothing new starts on that core.

A start that fails is undone in one place, `rk_mpp_hw_undo_start()`. A backend's
`start` just returns the error.

**System suspend** does not end jobs. It first stops the scheduler, so nothing new
starts. If a core still has work, suspend returns `-EBUSY` and the system stays
awake. Jobs start again when the last core is back.

### 3.8 Two decoder cores and the order of frames

The RK3588 has two RKVDEC2 cores, and frames of one stream refer to earlier
frames. If frame 2 needs rows of frame 1 that are not decoded yet, the decoder
itself waits. It recognizes this by address: the row that frame 2 wants to read
is one that the other core is about to write.

This works only if both cores use the **same address for the same buffer**. Both
are behind one IOMMU group, so one mapping serves both. An import therefore
belongs to a DMA group and not to a core (`rk_mpp_import_visible_to()`).

Frames of one session may be on both cores at once. **This has not been tested on
the board yet.** The first versions allowed it and sometimes gave wrong pictures.
From August to December 2026 the driver did not allow it; the
[multicore document](../../mpp/docs/multicore-scheduling.md) says why.

The hardware can wait only for a frame that has started. So the queue keeps the
order within a session: no job starts while an older one of its session waits.

**Soft CCU** is what the ROCK 5B uses. The coordinator (CCU) shares resources
between the cores, and the driver still decides which core gets which frame.
Every running decode holds the power of all cores of the coordinator, and arming
the coordinator and starting the core is one step under the coordinator's
`run_lock`.

The two encoder cores have a handshake of their own, DCHS. A frame can wait for
rows of the frame before it while the other core still encodes that one.
Userspace numbers its frames from zero in every session, so
`rk_mpp_rkvenc2_dchs_patch()` gives each running frame a number that is free on
the hardware. `srv->rkvenc_dchs_lock` covers this from the choice of the number
to the start of the job, and the whole end of an encoder job.

### 3.9 Hard CCU: a part that can be taken out

With hard CCU the driver writes a chain of descriptors, and the coordinator hands
frames to cores by itself. That breaks two assumptions of the text above: the
core with the interrupt need not be the one whose slot holds the job, and
stopping one core means stopping the chain.

All of it is in `mpp_rkvdec2_hard_ccu.c`. The rest of the driver calls one
function of that file, `rk_mpp_rkvdec2_hard_ccu_init()`, and only if the device
tree says `rockchip,ccu-mode` is hard. That function installs two tables: other
backend hooks, and `struct rk_mpp_group_ops`, which stands for "one engine that
is spread over several cores". The common files call its hooks at a few places,
most of them in `mpp_run.c`, and skip them where the table is NULL.

Hard CCU is off by default and has never run on hardware. Whether to keep it is
decided after the [test plan](../../mpp/docs/hard-ccu-test-plan.md) has been
carried out.

### 3.10 AV1

The AV1 decoder is another design from another vendor. Three things differ:

- Its IOMMU is the VSI one, with its own driver. `mpp_iommu.c` has a table with
  one row per IOMMU driver. Before START the driver asks the VSI IOMMU whether a
  fault is left over, and keeps it awake, with its interrupt off, until START is
  written.
- Output may go through a compressor (AFBC) with its own interrupt. Its status
  is only noted; the frame is done when the decoder says so. START and switching on
  the compressor's interrupt have to happen under one lock, so such a frame uses
  `rk_mpp_av1_start_afbc()` and not `rk_mpp_hw_start()`.
- A reset does not prove that it stopped (§3.7). The driver resets the core after
  every frame that ends with an error or without the status "frame ready". So one
  such frame costs all users the AV1 decoder until the next boot.

### 3.11 Locks

Take them from the outside in. No path needs all of them:

```text
chain_lock                               hard CCU only
  run_lock of a core
    rkvenc_dchs_lock                     encoder only
    run_lock of the coordinator          decoder only
      reset_lock                         no other mutex inside
      dma_group_lock
        hw_lock
          session->lock
            sched_lock

session->explicit_map_lock               before hw_lock and session->lock

fault_lock -> io.lock -> irq.aux_lock, slot->lock
                                         also taken in interrupts; never sleep
                                         under them
```

| Lock | What it keeps still |
|------|---------------------|
| `chain_lock` | hard CCU: starting and stopping the chain of descriptors |
| `srv->hw_lock` | which cores there are and which are online |
| `session->lock` | session state, imports, list of jobs, state and result of a job |
| `session->explicit_map_lock` | the device that a session maps buffers for on request |
| `srv->sched_lock` | the queue |
| `hw->run_lock` | start and end of the job on this core |
| `srv->rkvenc_dchs_lock` | which encoder jobs take part in the handshake |
| `srv->reset_lock` | every move of a reset line |
| `hw->io.lock` | the register window and the stored interrupt status |
| `slot->lock` | the slot |
| `hw->irq.aux_lock` | the AV1 compressor's registers and state |
| `srv->dma_group_lock` | the DMA groups |
| `srv->fault_lock` | the list that the IOMMU fault callback searches |
| `srv->debug_lock` | the event ring; innermost |

---

[← Foundations](01-foundations.md) · [Guide home](README.md) ·
[Next: RGA rewrite driver →](03-rga-driver.md)
