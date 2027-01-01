# Design and error-path lessons

[← RGA rewrite driver](03-rga-driver.md) · [Guide home](README.md) ·
[Next: observability and testing →](05-observability-and-testing.md)

## 5. Comparing the two designs

| Question | MPP | RGA |
|----------|-----|-----|
| What does userspace send? | register values | image operations |
| Who works out the commands? | mostly the library | the kernel |
| Queue | one for all cores | one per core |
| When is the core chosen? | before addresses are put in | when the job is queued, per task |
| What differs per hardware | `struct rk_mpp_backend_ops` | `struct rk_rga_engine` |
| Buffers | dma-buf, cached per session and DMA group | dma-buf or user pages, mapped anew for each run |
| Result | poll copies registers out | fence, or the ioctl waits |
| Several cores for one stream | decoder cores watch each other's rows; encoder handshake | tasks of one request run one after another |
| Slot | `hw->slot` | `hw->active` |
| Claim | `rk_mpp_slot_claim()` | `rk_rga_run_claim()` |
| The one ending | `rk_mpp_hw_retire()` | `rk_rga_run_end()` |
| Core that does not stop | cut off from memory, or keeps its job | keeps its job |
| Close | lets the running frame finish, at most one second | resets the engine |

The last row differs for a reason. A frame of video is short and a reset of the
AV1 decoder costs it until reboot, so waiting is cheap. An RGA engine recovers
well from a reset.

## 6. How to design a driver like this

### 6.1 What owns what

Write this table before the code. If a resource has no line, or a line has no
last column, the design is not finished.

| Resource | Owner | Given back when |
|----------|-------|-----------------|
| open file (session) | the file, and each of its jobs | file closed and last job gone |
| buffer (import) | the handle or cache, and each job that uses it | last of them gone |
| job | who created it, and who must complete it | both are done |
| core | probe, and each job that has chosen it | removed and last job gone |
| power, mappings, command words | the run | the hardware has stopped |
| place in the slot | the run | the hardware has stopped |

The last two rows carry the weight. "Has stopped" means proved: an interrupt that
says so, a reset that is known to end memory access, or no access to memory any
more. "We gave up waiting" is not a proof.

### 6.2 Five tools that are easy to confuse

| Tool | Question it answers | What it does not answer |
|------|---------------------|-------------------------|
| reference | May this be freed? | May I change it? |
| lock | May I look at or change it now? | Does it still exist after I let go? |
| run number, or state reset for each run | Is this event about the current run? | Is the object still allocated? |
| cancelling work | Can this callback still run? | Has somebody else ended the job? |
| fence, wait queue | May the next one go on? | Was the memory tidied up before? |

### 6.3 One way to end

Interrupt, deadline, fault, close and unbind all want to end the same job. Do not
write five endings that are alike. Write

```text
claim    under the lock of the slot: does my reason apply, and am I first?
stop     if the hardware may still be working
release  mappings, commands, power
complete result, fence, wake-up, next job
```

once, and let each of the five pass in a reason. A loser of the claim has nothing
to do. When every ending goes through one function, a fix there is a fix
everywhere. When each path had its own version, the same bug was found and
fixed in one path and lived on in the next.

### 6.4 The hardware that does not stop

Decide early what happens then, because it shapes the rest. Both drivers simply
do not finish: the job stays in its slot and keeps its buffers. (RGA keeps the
power on too. MPP gives it back, §3.7.) That needs no
extra object and no extra state, because "a job in the slot" already means "the
hardware may be using this". The core is marked, gets no new work, and unbind and
shutdown keep trying.

### 6.5 Two locks per core

A spinlock for what an interrupt reads: the slot, the noted status, the register
window. (MPP splits it in two: `slot->lock` for the slot, `io.lock` for the rest.) A
mutex for the steps that sleep: starting, stopping, unmapping. The interrupt notes;
the thread acts.

If you mask an interrupt line and wait for its thread, do it before taking the
mutex that the thread takes. RGA has no thread any more, and with it this rule went.

### 6.6 START first, then the clock

```text
job in the slot -> registers written -> window -> barrier -> START -> deadline and timer
```

After START an interrupt can come before the next line of C runs. What its handler needs
must be ready before, and that is the window. Put these steps into one function, so that
no backend can get them wrong.

The deadline used to come first, so that no start was ever unwatched. It sounds careful
and was a bug. On 2027-01-01 a worker set the deadline of a frame and then lost its CPU to
RGA's interrupt threads. 806 ms later it wrote START. The decoder needed 4.4 ms, but its
500 ms were long over. That frame was lucky. Other jobs were timed out and their pictures
damaged, very likely in the same way ([finding](../../../findings/2027-01-01-rewrite-clock-started-before-the-hardware.md)).

Nothing is unwatched in the new order either. Whoever ends a job needs `run_lock`, and the
one who starts it holds that until the timer is armed. Two questions help with every
timeout:

- Whose time does it measure? Between the two ends of the interval there should be nothing
  but the hardware.
- Who can take the CPU away in between? An ordinary task can lose it for as long as
  real-time threads want it, by default up to 0.95 s in every second.

### 6.7 Check once, then do not change

The checked form of a request is not modified afterwards. MPP: the register image
is written until the job is queued. RGA: the checks yield a profile. Each run puts
it into its plan, next to the request with device addresses, and the command words
are made from the plan alone. Results of the hardware go to a place of their own.
Otherwise "it was checked" is only a statement about the past.

### 6.8 Undo from marks, not from positions

A start has six or seven steps, and each can fail. A chain of `goto` labels has
to be right for each. The drivers set a field when a step is done, and one function
undoes what is set. In RGA the fields are `powered`, `cmd`, `view` and `attach`, and
the same function, `rk_rga_run_end()`, serves the failed start and the normal end. In
MPP they are `maybe_started` and `powered`; a failed start has a function of its own,
`rk_mpp_hw_undo_start()`.

### 6.9 Different parts in tables, not in `if`

"If this is an AV1 core" in the scheduler is a sign that a hook or a property is
missing. The hard-CCU mode of the decoder is the extreme case: a second way to
run the same cores. It is reached through two tables, so the rest of the
driver can be read without knowing it, and it can be deleted.

## 7. Error paths worth copying

**Publish last.** Fill in an object completely before it goes on a list or gets a
number that userspace can use.

**Take it off the list first.** When something goes away, remove it from lookup
under the lock, then release it without the lock.

**Shut the door before you wait.** Unbind marks the core as leaving, then ends its
jobs. The other way round new jobs could keep coming.

**Cancelling is not waiting.** `cancel_delayed_work()` returns while the callback
may still run. Before freeing what it uses, call the `_sync` form, and not under
a lock that the callback takes.

**Memory first, then the signal.**

```text
hardware stopped -> sync and copy back -> unmap -> store the result -> signal
```

Userspace takes a fence as a promise that the pixels are there.

**Keep errno meanings apart.** `-EINVAL`: the request is wrong. `-EOPNOTSUPP`: a
sensible request that this hardware cannot do. `-ENODEV`: no core. `-EIO`: the
hardware failed. `-ETIMEDOUT`: it did not answer (RGA says `-EBUSY` for this). Where the ABI forces everything
into one errno, as for RGA requests, record the real one in debugfs.

---

[← RGA rewrite driver](03-rga-driver.md) · [Guide home](README.md) ·
[Next: observability and testing →](05-observability-and-testing.md)
