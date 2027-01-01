# Case study: two reworks of the same drivers

[← Source reading and review](06-source-reading-and-review.md) ·
[Guide home](README.md)

The two drivers were reworked twice, in August and in December 2026. The first
rework found the right question. The second threw away most of its answers. Both
halves are worth knowing before you add a mechanism to a driver.

This chapter is about design. What was checked, and that the result has not run
on the board yet, is in the
[finding of 2026-12-29](../../../findings/2026-12-29-rewrite-drivers-split-and-refactored.md).

## 14. August: give every run an owner

The drivers had good local habits: copied requests, counted buffers, generation
numbers. Bugs kept appearing all the same, and they had one shape. A rule was
fixed in one ending and forgotten in the next. Interrupt, timeout, fault, close
and unbind each had their own version of "end this job".

The rework gave names to things. It separated the job, which userspace knows,
from one attempt to run it. The attempt became an object with a state machine,
counted references that carried a generation number, a claim token, and records
of how it had ended. A script read the source and compared every write to an
important field with a list of about two thousand accepted lines.

Two ideas were right and are still in the code:

- **"Stopped" and "usable again" are two answers.** A core can be cut off from
  memory, which proves that it has stopped, and be useless from then on.
- **Priority instead of arrival.** When a fault and a timeout meet, a fixed order
  decides the result, not which CPU was faster.

## 15. December: what became of it

| Mechanism of August | Now |
|---------------------|-----|
| attempt object with states, one per run and per retry | the slot of the core. "A job in the slot" is the state |
| counted reference with generation number for each kind of event | the event is compared with the slot under its lock |
| claim token that is passed on | the flag `ending` in MPP; the job taken out of the slot in RGA |
| list of quarantined attempts | the job simply stays in its slot |
| records of proof how an attempt ended | the return value of the stop function |
| reset epochs and reset domains | one lock for all reset lines; the register window closes first |
| cluster object with power leases | the coordinator is held like a core; hard CCU has a file of its own |
| "one decode per session" ticket | gone from the code; buffers have the same address on both cores ([exact on the board](../../../findings/2026-12-31-refactored-rewrite-drivers-first-board-run.md#overlapping-frames)) |
| run-time check that nobody changes a checked register image | gone; it could never fail |
| per-backend start functions that repeat the last steps | `rk_mpp_hw_start()`, `rk_rga_run_go()` |
| script with a list of accepted source lines | [a short table of who may touch what](05-observability-and-testing.md#93-the-layering-check) |
| one file of 24,000 lines per driver | one file per subject |

## 16. What can be learned

**A state machine that mirrors another one is a liability.** The attempt object
said "running". So did the slot. Keeping the two in step took more code than
either. Before adding a state, ask which pointer or flag already says it.

**The bug was five endings, not a missing object.** The attempt object gave each
ending better tools and left five of them. One function that all five call made
the tools unnecessary.

**Late events need a comparison, not a reference.** A reference keeps the old job
in memory so that a late timer can look at it and find out that it is old. A
number compared under the slot's lock answers the same question, and the old job
can go.

**Failure that keeps everything needs no bookkeeping.** "Keep the job where it is,
with all that it holds" is one line. The list of quarantined attempts was a
second home for the same thing.

**Split files early.** The August plan put the split last, so that moving code
would not mix with changing it. In a file of 24,000 lines nobody could see which
part used what, and so the parts did not become clearer. Splitting first, with
no other change, made the wrong dependencies visible one by one.

**A check that freezes the code protects nothing.** The list of accepted lines had
to be renewed with each fix, so it was renewed without being read. A table that
fits on two pages can be read.

**Compare with the old code while you still have it.** The rework ran old and new
drivers side by side against simulated hardware with random calls. It found
differences nobody had thought of testing. Then ask the opposite question: which
planted fault does *no* test notice?

**Comparison does not find old bugs.** The two decoder cores had been given
different addresses for the same buffer in every version of the driver, so old
and new agreed. It was found by asking how the hardware can know what the other
core has not written yet.

## 17. Where to start a change

| You want to change | Start in | Keep |
|--------------------|----------|------|
| how an MPP job ends | `mpp_run.c` | one claim, one retire |
| which result wins | `rk_mpp_end_priority` in `mpp_job.c` | order of arrival must not matter |
| registers of a codec | its backend file | no codec knowledge above it |
| buffers and addresses | `mpp_image.c`, `mpp_import.c` | one address per buffer and DMA group |
| reset or isolation | `mpp_reset.c`, `mpp_iommu.c` | memory only after a proven stop |
| how an RGA run ends | `rga_run.c` | one claim, one end |
| RGA buffers | `rga_map.c`, `rga_userptr.c` | map and unmap with the core powered |
| what RGA accepts | `rga2_validate.c`, `rga3_validate.c`, then the emitter | the emitter cannot fail |
| fences, close | `rga_fence.c`, `rga_job.c` | exactly one owner completes a job |
| hard CCU | `mpp_rkvdec2_hard_ccu.c` | nothing leaks into other files |

---

[← Source reading and review](06-source-reading-and-review.md) ·
[Guide home](README.md)
