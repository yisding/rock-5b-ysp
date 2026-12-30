# Rewrite bug-resistance plan

> **Status:** Partly done, partly overtaken. Written 2026-08-25, reduced
> 2026-12-29 to what is still worth doing. Three things are open: invariant checks
> on the board, sequence fuzzing, and soak options for the production kernel.
>
> **Canonical gap:** [status track 4](../../status.md) owns the order of work. The
> [validation plan](rewrite-validation-plan.md) owns the gates.

## Objective

Catch defects that a clear structure alone does not prevent, with a check that costs
little to keep.

## What became of the workstreams

| Workstream | State |
|---|---|
| W1. Types that carry the rule: separate types for each kind of run number, for reasons, for finished images | **Overtaken.** Of the many counters, one run number per MPP core is left. RGA needs none. End reasons are one enum. Backends get `const` images, and RGA emitters get a plan. |
| W2. Mechanical guards: writer lists, Coccinelle rules, sparse | **Replaced.** One [layering check](../tests/rewrite-layering-check.py) says which file may call which, and which file may touch what. Sparse is a profile of the [build gate](../tests/rewrite-build-gate.sh). The writer lists and the Coccinelle rules are gone: three of the four rules had never parsed. |
| W3. Simulated hardware | **Done differently.** The refactor compared old and new driver on simulated registers with random calls ([finding](../../findings/2026-12-29-rewrite-drivers-split-and-refactored.md)). KUnit covers interrupts, timeouts, faults and failed stops with fake cores. |
| W4. Checks on the running board | **Open**, below. |
| W5. Sanitizer options | **Done** for the debug kernel and the build gate. The production kernel options are open, below. |
| W6. Fuzzing over sequences of calls | **Open**, below. |

What the guards do not see: a wrong *order* inside the right file, and a memory
barrier that somebody deletes. KUnit covers much of the order. For barriers there is
only the comment beside them and the review.

## Open work

### Invariant checks on the board

One debugfs file, or a script over the existing ones, that reports **clean**,
**violated** or **could not look**, and never waits for a lock:

- a core with a job has a deadline that is not long past;
- a core without a job holds no power after the autosuspend time;
- counters add up: started jobs are completed, failed, or on a core;
- mappings and pinned pages belong to an import that exists.

Run it after every step of
[`rewrite-recovery-stress.sh`](../tests/rewrite-recovery-stress.sh). "Could not look"
passes, but is counted.

### Soak options for the production kernel

- KFENCE. It finds few defects per hour, but costs almost nothing.
- `INIT_ON_FREE_DEFAULT_ON`. If it is on, measure the forward port again with the
  same option before comparing speed.

[`debug-kernel.md`](debug-kernel.md) explains both.

### Fuzzing over sequences

The fuzzers here change one call at a time. Bugs in lifetimes need sequences: import,
submit, cancel, close, in changing order. Two parts:

- a syzkaller description with resources, on a KASAN and KCOV kernel;
- the same valid but unusual input on the forward port and on the rewrite, comparing
  the error code and the output.

The grammar and any program that crashes a kernel belong in the private
`rock-5b-security` repository. This needs the safety measures of the
[validation plan](rewrite-validation-plan.md): serial console, a board that may be
reset, and work saved beforehand.

## Non-goals

No new layer over the drivers, no change that userspace can see, and no new counter,
token or state whose only reader is the check itself.

## Dependencies and risks

All open work needs the board, after the refactored drivers have passed conformance
there. A check that reads driver state can itself be wrong; "violated" is a lead until
somebody has read the state.

## Definition of done

The recovery run records a verdict for each step, the production soak runs with the
two options, and the sequence fuzzer runs with coverage of the recovery code higher
than the conformance suite alone reaches.
