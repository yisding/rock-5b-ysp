# Why the rewrite drivers needed so many bugs and iterations

> Scope: `kernel-drivers` — the history of `mpp-rewrite` and `rga-rewrite` from July to December 2026
> Source: git history of `rk3588-rewrite-6.18` and of the local refactor at `5abd2673c33f`; the findings linked below
> Date: 2027-01-01
> Trust: **CODE-INSPECTED** for history and counts, **INFERRED** for the reasons, **DESIGN** for what to do differently

This continues the [retrospective of 2026-08-01](2026-08-01-rewrite-driver-retrospective.md).
That one named the right mistake, "wrong implementation order". What followed
repeated it.

## Result

Most of the work went into code that nobody had run on the board. Mistakes that a
first run would have shown in an hour were found months later, by reading, one at
a time.

| Date | Event |
|---|---|
| 2026-07-01 | First commit: 10,756 lines |
| 2026-07-02 | 161 commits in one day |
| 2026-07-16 | The status page still says that no rewrite kernel has run on the hardware |
| 2026-07-26 | First recorded board run. It crashes before any media test, and both RGA3 cores fail to start |
| 2026-08-01 | Retrospective: qualify on the board first, then add features |
| 2026-08-08 to 11 | 4,364 production lines added to MPP in four days, [without a feature](2026-12-20-rewrite-driver-critique-recovery-ownership-rule-duplication.md) |
| 2026-11-23 | The unit tests run for the first time outside the board. [17 failures, all in the tests themselves](2026-11-23-rewrite-kunit-first-execution-fixture-repair-and-case-audit.md) |
| 2026-12-14 | That August code [boots for the first time](2026-12-14-rewrite-6-18-debug-kernel-first-board-boot.md) |
| 2026-12-17 | [First run in which every required case passes](2026-12-17-rewrite-6-18-68-kasan-conformance-passes.md) |
| 2026-12-23 | 33,790 production lines [become 29,312](2026-12-23-rewrite-drivers-reduced-vm-checked.md) |
| 2026-12-29 | [Split and refactored](2026-12-29-rewrite-drivers-split-and-refactored.md); about 24,200 production lines today |

Six review rounds confirmed about a hundred defects. They have few causes:

1. **One rule in many places.** Eight of the eleven defects of August's third
   round were known fixes, missing at a second place. Interrupt, timeout, fault,
   close and unbind each ended a job in their own way.
2. **Refusing what was not understood.** The RGA driver refused every rotation
   because of a clip window that the vendor driver never reads. That alone cost
   twelve required cases, and recorded vendor requests would have shown it.
3. **Breadth before use.** Hard CCU is about 3,600 lines and has never run.
4. **Tests that repeat the author's belief.** A test built on a made-up device
   passes as long as the device is made up in the same way as the driver.
5. **The hardware itself.** Some facts are in no manual: that a reset on one core
   can hang the bus while its neighbour powers up, or what the IOMMU keeps in its
   cache. No order of work avoids these. Running early finds them sooner.

The forward port is not proof that copying is free. It carries 109 patches.

## Why most of August's ownership machinery is gone

It was built to stop cause 1. It gave every attempt to run a job an object with
states, counted references, claim tokens and records of its ending. The five
endings stayed, each now with better tools. One function that all five call made
the tools unnecessary. The slot of the core already said "running", so the object
was a second copy of the same fact, and keeping the two in step was work of its own.

The goal stayed: a job and its buffers have one owner until the hardware has
provably stopped. The [case study](../kernel-drivers/docs/rewrite-driver-architecture/07-ownership-refactor-case-study.md)
goes through each mechanism and what replaced it.

## What to do differently

1. Record the vendor driver's traffic and replay it before writing a parser.
2. Bring one thin path to the board under KASAN: one decoder core, one format.
   Add the next only when that one passes.
3. Write one function that ends a job, and split the files by subject, from the
   first day.
4. Support what programs send. Refuse the rest, and count the refusals.
5. Set up the [KVM guest for the unit tests](2026-11-24-rewrite-kunit-kvm-gate-and-shared-hw-fixture-constructor.md)
   in the first week, and plant mistakes in the driver to see whether the tests
   notice.
6. When reviews keep finding the same kind of mistake, change the structure, not
   the one place.

Worth keeping: strict checks of what userspace sends, clear ownership, the forward
port as a reference, "stopped" and "usable again" as two separate answers, and a
fixed priority when a fault and a timeout meet.

## Boundary

The reasons are a judgement from the record, not a measurement. Commits and lines
say nothing about quality by themselves. The refactored drivers have had one board
run; suspend, real timeouts and faults, and a long run under load are
[still open](2027-01-01-rewrite-recovery-suspend-and-the-av1-gap.md).
