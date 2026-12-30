# Rewrite ownership refactor plan (closed)

> **Status:** Closed 2026-12-29. Phases 1 to 5 were done in August 2026. Phase 6,
> the split into files, was done in December together with a second look at the
> objects that the first five phases had added; many of them are gone. Phase 7,
> qualification, belongs to the [validation plan](rewrite-validation-plan.md).
>
> **How the drivers work now:** the
> [architecture guide](rewrite-driver-architecture/README.md). What the two reworks
> teach: its [case study](rewrite-driver-architecture/07-ownership-refactor-case-study.md).

## What the plan was for

In July the same defect kept coming back in another place: one of several similar
paths for ending a job forgot a step. The plan was to give each shared thing (reset
lines, cores that belong together, a job on a core) one owner, and to send every
change through it.

It worked, but it brought much machinery. The review of
[2026-12-20](../../findings/2026-12-20-rewrite-driver-critique-recovery-ownership-rule-duplication.md)
found that much of it guarded only itself, and the
[December refactor](../../findings/2026-12-29-rewrite-drivers-split-and-refactored.md)
took that part away.

| Added by the plan | Today |
|---|---|
| A separate object for each run of an MPP job (`rk_mpp_activation`), with its own states, references and retry successors | Gone. The core has a slot with one job, a run number and a deadline. |
| An end reason that is merged, ranked and checked | `rk_mpp_slot_claim()` decides who may end the job, and `rk_mpp_end_priority()` ranks reasons. |
| Closure records and quarantine objects | Gone. If a core does not stop, the job stays in its slot and the core takes no more work. |
| A cluster object with power leases | Gone. A job holds the power of the sibling cores (`struct rk_mpp_core_hold`). |
| Reset domains with a state and an epoch | One mutex, and `mpp_reset.c` is the only file that moves a reset line. |
| A lease on the registers | The register window in `mpp_power.c`: open just before START, closed before a reset or before the clocks stop. |
| One dispatched decode job per session | Gone in the code. Not yet tested on the board. |
| A separate object for each RGA task attempt (`rk_rga_task_exec`) | `struct rk_rga_run`, a part of the job: one attempt on one core. |
| RGA emitters see a checked plan, not the request | Kept: `struct rk_rga_plan`. |
| Text rules that listed every writer of a field | Replaced by the split into files, `static`, `const`, and a small [layering check](../tests/rewrite-layering-check.py). |

## What stays true

- One place decides that a job has ended, whoever reports it.
- A run number tells an old event from a new one. It does not replace a reference.
- Memory that the hardware may still touch is not freed. If a stop is not proved,
  the driver keeps it.
- Reset lines, IOMMU groups and the decoder's coordinator are different things, even
  where one operation needs all three.
- Register images and RGA plans do not change after they were checked.

## Ideas that are still open

Neither is needed. Both need a measurement first.

- **Choose the core later.** MPP binds a job to a core when it is submitted. Binding
  at dispatch could use an idle core better. First show that early binding causes
  waiting.
- **Run independent RGA tasks of one request in parallel.** The driver runs the
  tasks of a request one after another. librga can say that they do not depend on
  each other. First show that this matters for a real program.

The rest of what is open is in the
[consolidation plan](rewrite-consolidation-plan.md): what to do when a core does not
stop, limits per opener, and who owns the RGA3 address space.
