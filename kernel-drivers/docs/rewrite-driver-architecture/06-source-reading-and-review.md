# Source reading, review checklist, and glossary

[← Observability and testing](05-observability-and-testing.md) ·
[Guide home](README.md) · [Next: case study →](07-ownership-refactor-case-study.md)

## 10. A practical order for reading

The drivers are split into files with one subject each. The opening comment of
each file says what it is for and how it is locked; in MPP also what it does not
do. Reading only these comments takes ten minutes and gives you the map.

Which commit to read: the [rewrite evidence owner](../rewrite-drivers.md#6-status--citable-location)
and the [source map](../../../docs/source-trees.md#8-rewrite-driver-tree) name the
current ones.

### 10.1 MPP

1. `mpp.h`: the service, a core, and the two tables of hooks. Then `mpp_slot.h`.
2. One job on its way in: `rk_mpp_ioctl()` → `rk_mpp_collect_msgs()` →
   `rk_mpp_execute_jobs()` → `rk_mpp_job_select_hw()` →
   `rk_mpp_job_translate_reg_image()` → `rk_mpp_job_submit()`.
3. Onto the core: `rk_mpp_scheduler_work()` → `rk_mpp_hw_start_job()` → the
   `start` hook of a backend → `rk_mpp_hw_start()`. The AV1 decoder or the encoder
   are easier to begin with than the decoder with its coordinator.
4. The normal end: `rk_mpp_hw_irq()` → `rk_mpp_hw_handle_irq()` →
   `rk_mpp_slot_claim()` → `rk_mpp_hw_retire()` → `rk_mpp_job_complete()`.
5. Every other end: `rk_mpp_hw_end_job()`. Then who calls it.
6. The bad case: `rk_mpp_hw_stop_and_recover()` → `rk_mpp_hw_fail()` →
   `rk_mpp_hw_terminal_isolate()`.
7. `mpp_hw.c`: probe and remove make sense once you know what they protect.
8. `mpp_rkvdec2_hard_ccu.c` last, or never. Nothing else depends on it.

### 10.2 RGA

1. `rga_drv.h`: core, session, job, run, and `struct rk_rga_engine`.
2. In: `rk_rga_ioctl_blit()` (one task, the simplest) → `rk_rga_job_create()` →
   `rk_rga_job_submit()` → `rk_rga_sched_queue()`.
3. On the core: `rk_rga_sched_dispatch()` → `rk_rga_run_start()`.
4. Memory: `rk_rga_run_map()`, then `rk_rga_run_unmap()`.
5. The end: `rk_rga_irq_handler()` → `rk_rga_hw_end_work()` → `rk_rga_run_claim()` →
   `rk_rga_run_end()` → `rk_rga_sched_run_done()`.
6. The same work ends a run after a fault or at its deadline; close and unbind use
   `rk_rga_sched_abort()`.
7. One operation through one engine: `rk_rga3_validate()` and `rk_rga3_emit()` for a
   plain copy.

### 10.3 Finding things

```bash
cd drivers/video/rockchip
for f in mpp-rewrite/mpp_*.c; do echo "$f"; sed '1d;/\*\//q' "$f"; done  # opening comments
rg -n 'rk_mpp_hw_retire|rk_mpp_slot_claim' mpp-rewrite  # who ends jobs
rg -n 'rk_rga_run_claim|rk_rga_run_end' rga-rewrite     # the same for RGA
```

## 11. Questions to ask during review

For every change:

1. Is every count and size from userspace bounded before it is used to allocate,
   copy or add?
2. Is everything that is needed after the ioctl copied, and does the job hold a
   reference to what it uses?
3. Is it in the right file? If a scheduler needs to know the hardware, a hook or
   a property is missing.
4. Does the driver change a request after it was checked?
5. When START is written, can the interrupt handler already cope? Does the deadline
   start after it, and is it armed before anybody could end the job?
6. Which events can meet here? Does the loser do nothing?
7. Can an event for the last run hit this one?
8. If step four of six fails, who undoes the first three?
9. Has the hardware provably stopped before memory is released? What if it has
   not?
10. Is the core powered when a register is touched, and when a mapping is
    removed?
11. Can new work arrive while this waits for the old work to finish?
12. Does this wait for something that needs a lock held here?
13. Is the result announced only after the memory is ready?
14. Which test fails if this line is deleted?

## 12. Glossary

| Term | Meaning in these drivers |
|------|--------------------------|
| **ABI, uAPI** | the binary ioctl contract with userspace |
| **acquire fence** | something a job must wait for before it starts |
| **AFBC** | compressed frame format; the AV1 decoder has a separate block for it |
| **backend** | the files that know the registers of one codec |
| **CCU** | the unit that coordinates several codec cores |
| **soft CCU, hard CCU** | the driver chooses the core for each frame; or the CCU does, from a chain of descriptors |
| **claim** | the decision, under a lock, who ends the running job |
| **core** | one hardware engine that runs one job at a time |
| **dead, failed core** | a core that gets no more jobs until reboot or unbind |
| **DCHS** | handshake between the two encoder cores over rows of a frame |
| **device tree** | firmware data that describes the hardware |
| **`devm_*`** | resources that go away with the device |
| **DMA** | the hardware reads and writes memory without the CPU |
| **dma-buf** | a shared buffer; userspace sees a file descriptor |
| **DMA group** | the cores behind one IOMMU group; one address is valid for all of them |
| **generation** | number of a run (MPP); tells a late event from a current one |
| **import** | the driver's reference to a buffer; in MPP it includes the mapping |
| **IOMMU** | translates device addresses to memory |
| **IOVA** | a device address; means something only behind one IOMMU |
| **isolation** | the last resort of MPP: a core is given an empty translation table until reboot |
| **job** | one accepted piece of work |
| **KUnit** | the kernel's unit test framework |
| **link descriptor** | one frame's registers in memory, for hard CCU |
| **mapping** | a buffer made reachable for a device |
| **MMIO** | registers accessed like memory |
| **plan** | RGA: the checked form of a task, from which command words are made |
| **RCB** | scratch buffer for rows and columns at block edges |
| **reference count** | how many users an object has |
| **register window** | MPP: the time in which an interrupt handler may touch registers |
| **release fence** | signals when a job and its memory are done |
| **route B** | RGA: user pages linked into one address range that the driver reserved |
| **run** | one trip of a job through a core |
| **runtime PM** | the kernel's counting of who needs a device powered |
| **scatterlist** | list of the pieces of memory behind a buffer |
| **shadow page** | RGA: private copy of the page at the end of a user buffer |
| **sink page** | RGA2: a page behind the guard entries that catches stray accesses |
| **slot** | the one job a core runs |
| **soft reset, reset line** | the engine resets itself on a register write; the SoC resets the block from outside |
| **threaded interrupt** | the part of the handler that may sleep |

## 13. The model to keep

```text
Nothing reaches the hardware before it is copied, checked and held.

One job in the slot, one event that ends it, one function that ends it.

Memory is released after the hardware has stopped, and not a moment earlier.
If it does not stop, nothing is released.

A result is announced after its memory is ready.

Whoever takes something away shuts the door first and waits second.
```

The registers belong to the RK3588. These rules hold for almost any driver whose
hardware reads and writes memory on its own.

---

[← Observability and testing](05-observability-and-testing.md) ·
[Guide home](README.md) · [Next: case study →](07-ownership-refactor-case-study.md)
