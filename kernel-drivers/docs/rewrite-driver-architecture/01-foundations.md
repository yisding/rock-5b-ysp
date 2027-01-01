# Ownership and Linux driver foundations

[← Kernel development primer](00-kernel-development-primer.md) ·
[Guide home](README.md) · [Next: MPP rewrite driver →](02-mpp-driver.md)

What both rewrite drivers have in common, before either piece of hardware comes
in.

## 1. The central lesson: a driver is about ownership

A first driver often looks like this:

```text
probe -> map registers -> write registers -> wait for interrupt -> done
```

Most of a real driver answers other questions:

- Who owns a userspace buffer after the ioctl has returned?
- Can an interrupt run while `close()` frees the session?
- What if the timeout of an old job fires after a new one has started?
- What if the hardware does not stop, even after a reset?
- What if a file descriptor number is reused during an ioctl?
- When may a fence signal, relative to unmapping the buffers?

Both rewrites have the same shape:

```mermaid
flowchart LR
    U["userspace"] --> S["session<br/>one open file"]
    S --> J["job<br/>copied, checked, counted"]
    J --> Q["queue"]
    Q --> SL["slot of a core<br/>one running job"]
    SL --> HW["start"]
    HW --> EV["interrupt, deadline,<br/>IOMMU fault, close, unbind"]
    EV --> CL["claim<br/>one of them wins"]
    CL --> EN["one way to end:<br/>stop, unmap, power off, complete"]
    EN --> U
```

Writing registers is one small step in the middle.

### 1.1 One submission from beginning to end

1. A process calls a library, for example to resize an image with `librga`.
2. The library calls `ioctl()` on `/dev/rga`. The argument points to a request in
   the memory of the process.
3. The kernel **copies** the request. It must not read userspace memory twice:
   another thread can change it between the check and the use.
4. The driver checks every count, offset, size, format and flag. It looks up the
   buffers and takes a reference to each.
5. It makes a **job**, the kernel's own record of the accepted work.
6. A scheduler picks a core that can do it and puts the job into a queue.
7. When the core is free, the job goes into the core's **slot**. From then on
   every event of this core is about this job.
8. The driver powers the core, writes registers or command words, writes the
   start bit, and only then sets a deadline.
9. The ioctl may have returned long ago. Job, buffers and session must therefore
   live on without it.
10. The hardware reads and writes memory by itself (**DMA**).
11. It raises an interrupt. A short handler reads the status; a thread (MPP) or a
    worker (RGA) that may sleep does the rest.
12. The thread takes the job out of the slot, makes sure that the hardware is
    done with the memory, releases it, and publishes the result.
13. When the last reference to the job is dropped, it is freed.

MPP follows the same outline with three differences: the request consists of
register values, userspace polls for the result instead of waiting for a fence,
and the job leaves the slot only after the hardware has stopped (§3.6).

| Term | Meaning here |
|------|--------------|
| **session** | what the kernel keeps for one open file |
| **job** | one accepted piece of work; lives longer than the ioctl |
| **queue** | jobs that wait for a core |
| **slot** | the one job a core works on now |
| **run** | one trip of a job through a core; a job with several tasks has several |
| **claim** | the decision who ends a run when several want to |
| **mapping** | a buffer made reachable for one device |
| **reference** | a counted claim that keeps an object from being freed |

### 1.2 Four lifetimes to keep apart

1. The **service** lives as long as the module: list of cores, counters, device
   node.
2. A **session** lives as long as an open file, and until its last job is gone.
3. A **job** lives from the ioctl until nobody refers to it any more.
4. A **core** lives from probe to remove: registers, clocks, interrupt, slot.

A file can be closed while its job runs. A core can be unbound while a file is
open. References and "close the door, then wait" bridge the gaps:

```text
process                        hardware
-------                        --------
submit a job
ioctl returns
close(fd)
  no new jobs from now on
  drop what still waits
  wait for what runs    <----  interrupt ends the job
  free the session
```

If `close()` freed the session at once, the interrupt would use freed memory. If
it waited without shutting the door first, it could wait for ever.

### 1.3 Late events

Timers, interrupts and fault callbacks can arrive after the job they were meant
for has ended and the next one has started. References do not help: the pointer
is valid, but it is the wrong job. Both drivers therefore ask, in one function
and under the lock of the slot, whether an event concerns what runs **now**:

- both note for each run when it is overdue. A timer left over from the last run
  finds a deadline that has not passed;
- MPP gives every run a number, and a fault brings the number it was noted for;
- RGA records in the run itself whether an interrupt or a fault was seen. A late
  event finds a fresh run with nothing recorded.

### 1.4 The trust boundary

Every ioctl argument is untrusted. The order is always the same:

```text
copy the fixed part
  -> check counts, flags, sizes; no arithmetic may overflow
  -> copy the variable part
  -> look up what it refers to, and take references
  -> check the whole operation
  -> hand it to code that runs later
```

"Untrusted" does not mean that the usual library is malicious. A bug in it, a
process that dies half way, a test and an attacker all come through the same
door.

There are two kinds of check. **Is it well formed?** Sizes fit, flags are known.
**Is it safe for this hardware?** The core supports the format, every plane lies
inside its buffer, every address belongs to a buffer the job holds. Both must
pass before the job is queued, and nobody may change the job afterwards.

---

## 2. Linux plumbing shared by both rewrites

Two kernel interfaces come together:

| View | Question | Lifetime |
|------|----------|----------|
| **platform driver** | Which cores exist, and where are their registers, clocks, resets, interrupts? | from probe to remove |
| **misc device** | What happens when a process opens, submits, waits, closes? | one session per `open()` |

Opening `/dev/rga` does not find or create a core. It makes a session that can
use the cores that probe has found.

### 2.1 Loading the module

Each driver sets up its service object, registers the platform driver, and then
the misc device. Registering the platform driver calls `probe()` for each
matching device tree node. Unloading goes backwards: first the device node
disappears, so no new files can be opened, then the cores go.

Both drivers are usually built in, so unloading is rare. Close, unbind, suspend,
shutdown and error recovery are not.

### 2.2 Device tree

The `compatible` string of a node selects a constant description:
`struct rk_mpp_hw_match` or `struct rk_rga_engine`. The other properties say
where this particular core is: registers, interrupts, clocks, resets, IOMMU.

MPP matches RKVENC2 and RKVDEC2 cores, the AV1 decoder, and the coordinators
(CCU) of encoder and decoder. RGA matches RGA2 and RGA3 cores.

Probe refuses what cannot work or cannot be made safe: a register block that is
too small, a missing clock or interrupt, an unknown hardware version, a core
whose coordinator is missing.

### 2.3 Probe and `devm_`

Probe acquires registers, interrupts, clocks, resets, the DMA mask, runtime PM
and the IOMMU's fault callback, and puts the core on the service's list **last**.
From that moment jobs can come.

`devm_*` functions release a resource when the device goes away. They do not
wait for a job or a work item that still uses it. Remove has to take the core
off the list, end its jobs, cancel its work, unregister its callbacks and wait
for the last reference. Only then may `devm` clean up.

### 2.4 Power

```text
pm_runtime_resume_and_get() -> clocks on -> registers usable
clocks off -> pm_runtime_put
```

MPP also releases the reset line before it turns the clocks on.

A register may be read only while the clocks are on. On the RK3588 anything else
stalls the bus, and the CPU hangs without a message. Runtime PM counts
references like everything else: each successful get needs one put.

### 2.5 Where code runs

| Context | May sleep | What it does here |
|---------|-----------|-------------------|
| ioctl | yes | copy, check, allocate, submit, close |
| hard interrupt | no | read and acknowledge the status, note it, wake the thread or queue the work |
| interrupt thread (MPP) | yes | end the run: read results, reset if needed, power off, complete |
| work item | yes | deadline, IOMMU fault, fences, scheduling; in RGA every end of a run |
| IOMMU fault callback | no | note the fault, start the work item |

An interrupt thread runs at real-time priority, by default on the CPU that takes the
interrupt, and on this board that is CPU 0 for all of them. While it runs, no ordinary
task gets that CPU. So it must be short. MPP's thread reads a few registers. RGA has to
unmap pictures and start the next task, which takes milliseconds, so it does that in a
worker. All workers of both drivers may run on any CPU. Lesson 6.6 says what happened
before that was so.

A hard interrupt cannot take a mutex, and nothing may sleep under a spinlock.
Hence two kinds of lock per core: spinlocks for the few fields an interrupt reads
(RGA has one, MPP three, §3.11), and a mutex, `run_lock`, for the long steps of
starting and ending a run.

### 2.6 Public kernel interfaces

The drivers use what the kernel exports to any driver: DMA-BUF, the DMA API,
IOMMU groups, runtime PM, clocks and resets, threaded interrupts, `dma_fence`
and `sync_file`. Beyond that they need a few small exports that their kernel
branches add: fault callbacks and "restore after a reset" from the two IOMMU
drivers of the RK3588.

---

[← Kernel development primer](00-kernel-development-primer.md) ·
[Guide home](README.md) · [Next: MPP rewrite driver →](02-mpp-driver.md)
