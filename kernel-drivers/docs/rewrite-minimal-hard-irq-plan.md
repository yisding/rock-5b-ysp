# Minimal hard-IRQ plan (raw lock nesting)

> **Status:** Open, and much smaller than before. The refactor of December 2026
> did the encoder part and left one short lock per driver. Neither driver passes
> lockdep's raw-lock check yet.
>
> **Canonical gap:** the debug kernel runs with `PROVE_RAW_LOCK_NESTING` off,
> because its first report turns lockdep off for the rest of the boot.
>
> **Source read:** the refactored drivers on 2026-12-29. By reading only: nobody
> ran the check on them.
>
> **Background:** the
> [2026-07-30 soft-CCU finding](../../findings/2026-07-30-rewrite-soft-ccu-split-critical-section-h265-wedge.md)
> and the
> [first run of the suites](../../findings/2026-11-23-rewrite-kunit-first-execution-fixture-repair-and-case-audit.md),
> which printed the reports.

## Objective

A hard interrupt handler reads its registers, acknowledges, leaves the status for
the thread, and takes only raw locks. Everything else happens in the thread. Then
`PROVE_RAW_LOCK_NESTING` can be on in the debug kernel, and every boot proves the
rule.

Why it is worth doing:

- "Hard handlers take only raw locks" is easier to check than an argument for each
  place.
- The check costs all lockdep coverage after its first report. That is why the
  debug kernel and [`rewrite-kunit-qemu.sh`](../tests/rewrite-kunit-qemu.sh) turn
  it off (`KUNIT_QEMU_RAW_NESTING=1` turns it on for a guest run).

## The rule in Linux

What decides is `IRQF_ONESHOT` (also `IRQF_NO_THREAD` and `IRQF_PERCPU`). On a
kernel with forced interrupt threads, a handler *without* one of these flags is
moved to a thread, so lockdep lets it take a `spinlock_t`. A handler *with* one
stays in hard interrupt context everywhere.

A second source of reports does not depend on the context: taking a `spinlock_t`
while a raw lock is held is wrong everywhere.

| Handler | Flags | May take |
|---|---|---|
| `rk_mpp_hw_irq()`, every MPP core | `IRQF_ONESHOT` | raw locks only |
| `rk_mpp_hw_aux_irq()`, AV1 frame-buffer compressor | none | also a `spinlock_t`, but not under a raw lock |
| `rk_rga_irq_handler()` on RGA2 | `IRQF_ONESHOT` | raw locks only |
| `rk_rga_irq_handler()` on RGA3, line shared with its IOMMU | `IRQF_SHARED` | also a `spinlock_t` |

## What is left

### MPP: `slot->lock`

Both handlers hold the raw `io.lock` while they touch registers, so that nobody
turns the clocks off meanwhile. Under it they ask whether the register window
belongs to the job that runs now (`rk_mpp_hw_window_current_locked()`), and that
takes `slot->lock`, a `spinlock_t`. The functions in `mpp_run.c` that put a job in
the slot, claim it or take it out hold both locks in the same order.

The refactor made the fix easier. `slot->lock` belongs to `mpp_run.c` alone, and
its sections only read and write a few fields and take a reference. Before, the
same fields were under a lock with more than a hundred users, which nobody could
make raw.

1. Make `slot->lock` a raw lock. First check every section for a call that takes a
   `spinlock_t` or wakes somebody.
2. Look at `srv->fault_lock` too. The IOMMU fault callback holds it while it takes
   `slot->lock`, and the decision depends on the context of that callback.

**Exit evidence:** `KUNIT_QEMU_RAW_NESTING=1 rewrite-kunit-qemu.sh TREE` ends with
0 for the MPP suites on both kernel lines, lockdep still on at the end; decode
conformance on the board unchanged.

### RGA: `job_lock`

`rk_rga_irq_handler()` runs under `hw->job_lock`, a `spinlock_t`: the check that
the core has clocks, the look at the active job, reading and clearing the status.
`rk_rga_hw_note_fault()` takes it in the hard interrupt of the IOMMU. The same
lock covers the queue of the core, so making it raw is not a small change.

1. Give each core a small raw lock for what the handler needs: whether its
   registers may be touched, the active run, and the status for the thread.
2. Decide from the status register alone whether the interrupt is ours. The RGA3
   line is shared with its IOMMU.
3. Count and report in the thread.

This changes how an interrupt is claimed on a shared level line. Review it for: an
interrupt of the IOMMU while the core has no clocks, acknowledge against clock
off, claim against teardown, and storms of interrupts that belong to nobody.

**Exit evidence:** the same guest run passes for the RGA suites; librga, the demo
matrix and the shared-interrupt cases pass on the board.

### Encoder slices: a number is missing

The encoder's slice lengths, overflow handling and wake-ups are in the thread now,
and the hard handler only records the status. What nobody measured is the time
from the slice interrupt to the wake-up of the reader. Record p50 and p99 for
`mpi_enc_h264_slice` and `mpi_enc_h265_slice`, with no overflow counted.

### Then switch the check on

Remove `zz-rock5b-debug-locknest-prompt.patch` and the `PROVE_RAW_LOCK_NESTING`
entry in
[`ysp-debug-instrumentation.conf.sh`](../scripts/debug-kernel/ysp-debug-instrumentation.conf.sh).
Run the full conformance set and a soak on that kernel. The guest has no real
interrupts, so only this boot proves the handlers.

## Ruled out

- **A `spinlock_t` instead of the raw `io.lock`.** The core handlers stay in hard
  interrupt context, so this only moves the report.
- **Dropping `IRQF_ONESHOT`** to make the check quiet. The drivers rely on the line
  staying masked until the thread is done.

## Dependencies and risks

- MPP first: small, and the guest can check it completely.
- RGA after the refactored driver has a board result, so that a new failure has one
  possible cause.
- This is not needed for the board gate, and it is no reason to delay it.

## Public/private boundary

Nothing here is a vulnerability or an upstream plan.

## Definition of done

The debug kernel boots with the check on, both drivers' KUnit suites and the full
conformance set pass, and lockdep is still active at the end.
