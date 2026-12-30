# Rewrite-driver consolidation plan (measure, bound, subtract)

> **Status (2026-12-29):** The parts that need no board are done **in the code**: Phase 3,
> Phase 4 except for hard CCU, which stays for now by
> [decision D1](#decisions-for-the-owner), and Phase 5 except for the IOMMU surface. They were
> checked on simulated hardware and with KUnit in a KVM guest
> ([2026-12-23](../../findings/2026-12-23-rewrite-drivers-reduced-vm-checked.md),
> [2026-12-29](../../findings/2026-12-29-rewrite-drivers-split-and-refactored.md)).
> **Nothing of the refactor has run on the board.** Phases 0 to 2, which need the board, have
> not started. Decisions D2 to D5 are still open.
>
> **Canonical gap:** the
> [2026-12-20 driver critique](../../findings/2026-12-20-rewrite-driver-critique-recovery-ownership-rule-duplication.md),
> read at `rk3588-rewrite-6.18@ab169b790c70`. Its defect register (M1–M14,
> R1–R15) is the work list; this page owns the order and the exit evidence.
> Current qualification state stays with [status track 4](../../status.md).
>
> **Trust:** DESIGN. What has been implemented in Phases 3 to 5 has run only in a KVM guest.

## Objective

Make the rewrite drivers smaller and their failures legible, without losing the
board evidence earned in December:

- every recovery path has executed on the board, and each one ends in an error
  code and a device that is either usable or cleanly dead;
- every request rule in RGA is decoded once and consumed by both the validator
  and the emitter;
- state that nothing reads is gone, and so is the machinery that exists only
  for a configuration the board does not run;
- the tests exercise the driver at its boundaries: ioctl in, register words
  out, hardware outcome.

The earlier plans add mechanisms. This one runs what exists, then removes.

## Non-goals

- A second rewrite, or a change of userspace ABI.
- New features, formats or codecs.
- New ownership types, tokens, proof records, state enums or source-audit
  rules. From Phase 3 on, a change that adds one must remove at least one.
- Changing the production kernel. The forward port stays the default and the
  differential oracle throughout.
- Upstream submission planning, which lives in the private `rock-5b-security`
  repository.

## Why this order

```mermaid
flowchart LR
  p0["Phase 0<br/>baseline, coverage map,<br/>release-config boot"]
  p1["Phase 1<br/>run recovery as built<br/>(injection knobs only)"]
  p2["Phase 2<br/>bound every failure,<br/>per-opener limits"]
  p3["Phase 3<br/>RGA: decode once"]
  p4["Phase 4<br/>MPP: subtract"]
  p5["Phase 5<br/>tests, file split,<br/>IOMMU surface"]
  p0 --> p1 --> p2 --> p3 --> p5
  p2 --> p4 --> p5
```

1. **Run before refactoring.** Apart from kill and close under load, recovery has
   never run on the board, and two policy questions (D2, and what AV1 needs after an
   error) can only be answered by watching it. The owner later chose to refactor
   first. So the old drivers were made the reference in simulation instead:
   every step had to behave like them there. What simulation cannot see is
   still unknown, and Phase 1 now runs on the new code only.
2. **Bound before subtracting.** Bounding failures is a small change with a
   user-visible effect, and it makes the injection matrix safe to loop without
   a reboot after each quarantine.
3. **RGA before MPP.** The duplicated RGA rules are producing live defects on
   ordinary requests. The MPP machinery is dormant until something faults.
4. **File motion last.** There is no value in moving code that Phases 3 and 4
   delete.

## Decisions for the owner

| ID | Question | Recommendation | Why | If decided the other way |
|---|---|---|---|---|
| D1 | Keep hard CCU in the rewrite? | **Decided by the owner on 2026-12-28:** "Keep it, isolate it, and come up with a plan for us to test hard CCU so that we can make a decision as to whether to keep it (and maybe even turn it on by default) or remove it." | The recommendation had been to remove it: the device tree selects soft CCU, the vendor defaults to soft, and [hard CCU has no hardware result](../iommu/docs/rewrite-hard-ccu-finding.md). | It is isolated now: all of it is in `mpp_rkvdec2_hard_ccu.c`, and one line in `rk_mpp_rkvdec2_init()` chooses it. Removing it was tried and takes about 1,700 lines and a dozen small edits. The [test plan](../mpp/docs/hard-ccu-test-plan.md) leads to the second decision. |
| D2 | What happens when DMA stop cannot be proved? | Retain what the engine may still touch, return an error, never block the caller, never widen beyond the device. | The loops that retry for ever turn an unproved stop into a hung unbind, a hung reboot or a process that never exits. Retaining memory is the safe part of the policy; waiting is not. Three such loops are left. | The loops stay. |
| D3 | How are per-opener limits sized? | Fixed per-session caps, set from measured high-water marks with margin, and a per-opener pin budget. | No limit exists today. `RLIMIT_MEMLOCK` is the conventional charge for long-term pins, but its usual default is probably smaller than one 4K frame; measure before choosing it. | Charge `RLIMIT_MEMLOCK` and document the limit userspace must raise. |
| D4 | Who owns the RGA3 IOVA space? | **Decided by the owner on 2026-12-29:** "Yes go ahead and make the switch as its own commit." The DMA API owns it alone. | The driver took addresses from the DMA layer's private allocator, through an export of our own, and mapped the pages itself. The public `dma_iova_*` functions do the same, in 6.18 and in 7.4. The driver can now also be linked as a module, which it could not before. | Done in the code; the board run is open. The mainline line no longer needs the export. The 6.18 line keeps it for the forward port. |
| D5 | Which rotate encodings are accepted where RGA2 and RGA3 decode them differently? | Accept the encodings the recorded librga, GStreamer and FFmpeg traffic contains; refuse the rest. | Today one encoding gives a mirror on one core and identity on the other, and the scheduler picks the core. | Keep per-core vendor semantics and refuse such requests unless the caller forces a core. |

## Phases

| Phase | Exit evidence | Dependencies | State |
|---|---|---|---|
| 0. Baseline | A line-coverage map of both drivers per conformance and fuzz stage; one release-configuration boot with conformance and a paired performance figure against the forward port; D2–D5 recorded. | A booted `rewrite-debug` build of the current tip. | Planned. |
| 1. Run recovery | A board result for every row of the [recovery matrix](rewrite-validation-plan.md#4-fault-injection-recovery-matrix-net-new-highest-value); each of M1, M7 and R8 marked reproduced, not reproduced or unreachable. | Phase 0. | Planned. |
| 2. Bound every failure | The Phase 1 matrix rerun in a loop with the hung-task detector armed: every row ends in an error code, no wait is unbounded, and unbind then rebind returns after an injected quarantine. | Phase 1, D2, D3. | Planned. |
| 3. RGA decodes once | Corpus replay equal before and after, except a listed set of intended verdict changes; no policy refusal remains in an emitter; conformance and both fuzz cores green on the board. | Phase 2. | Code done on 2026-12-23 and 2026-12-29, compared with the old code on random requests in place of the corpus; the board runs are open. |
| 4. MPP subtracts | The Phase 2 loop and bit-exact decode green on the board; the metrics below at their targets. | Phase 2. | Code done on 2026-12-29, except that hard CCU stays (D1) and "one power count" was not tried; the board runs are open. |
| 5. Tests, files, IOMMU surface | A release build with no test-only branch in production code; the public-interface statement in [`rewrite-drivers.md`](rewrite-drivers.md) names the exact provider surface. | Phases 3 and 4, D4. | Code done on 2026-12-29; the board run is open. |

### Phase 0 — baseline (no driver change)

- Boot the current tip's `rewrite-debug` build and rerun the default
  conformance set.
- Build with a gcov profile of the two driver directories and record which
  production lines conformance, `ioctl-fuzz-kasan` and `iommu-stress` reach.
  The unreached lines are the denominator for everything after: recovery, hard
  CCU, and the RGA features no consumer issues.
- Boot a release-configuration build (no KUnit, no KASAN) of the same tip. Run
  conformance and the paired comparators with `PERF_MAX_RATIO`. No such boot
  exists: the PPA alpha that passed conformance on 2026-12-28 has KUnit built in
  ([finding](../../findings/2026-12-28-rewrite-6-18-alpha-first-board-boot-production-conformance.md)), and a kernel for production will not.
- Add high-water gauges for retained MPP jobs per session and RGA requests,
  imports and pinned pages per opener, so D3 is sized from data. This is the
  only driver change in the phase.

### Phase 1 — run recovery

The only source additions are injection knobs, using the kernel
fault-injection framework behind `CONFIG_FAULT_INJECTION`, exposed under each
driver's debugfs directory:

| Knob | Path it forces |
|---|---|
| Swallow one completion interrupt | Watchdog timeout and reset |
| Fail the reset pulse | Dead core, isolation of its IOMMU group |
| Fail the IOMMU restore after reset | Dead core whose job may end |
| Fail the RGA soft-reset poll | A dead RGA core whose job keeps buffers and power (R8) |

In MPP all reset lines are in `mpp_reset.c`, and in RGA every reset after an error goes
through `rk_rga_hw_reset_for_recovery()`, so each knob has one place. The
[hard-CCU test plan](../mpp/docs/hard-ccu-test-plan.md) needs the same knobs for its
last stages.

Then run, on the debug kernel:

- `rewrite-recovery-stress.sh`: kill and close, reset-opener, unbind and
  rebind;
- corrupt-stream decode for H.264 and HEVC with
  `rewrite-corrupt-stream.py`, and an equivalent payload corruptor for the
  VP9 and AV1 IVF inputs, which does not exist yet;
- the fail-nth ioctl mutator;
- suspend with an asynchronous RGA job pending;
- each injection knob, once and then in a loop.

Arm the hung-task and soft-lockup panic sysctls and confirm ramoops before
each injection run: a wedge in this code leaves no trace otherwise.

The translation-extent experiment for M7 runs from the private
`rock-5b-security` harness. Record only whether the IOMMU contained it.

Predictions from the source, to confirm or falsify: an AV1 error interrupt
removes AV1 until reboot (M1); after a failed RGA soft reset a signal ends the
wait of a synchronous caller, but the close that follows never returns, so the
process stays (R8).

### Phase 2 — bound every failure

- **Replace the loops that retry for ever** (D2). Three are left, each trying
  once a second: two in `mpp_hw.c`, for DMA that may still be running and for an
  IOMMU callback that could not be removed, and one in `rga_sched.c` for close,
  unbind and shutdown. The proof ladder already exists: reset succeeded, then
  IOMMU isolation, then power domain reported off. The change is what happens
  when every rung fails: log once, count it, keep the pins, mappings and command
  storage, and return. That requires the hardware object to stop being devres
  memory, so a retained reference cannot dangle.
- **Shutdown is bounded.** A reboot proceeds regardless.
- **Closing a file is bounded** (R8). A synchronous RGA wait can be killed
  already. The close after it is one of the loops above.
- **AV1 after an error** (M1). If Phase 1 shows the engine idle at an error
  interrupt across repeated injected errors, with no later fault or stray
  interrupt, drop terminal isolation for that case and keep it for timeout and
  IOMMU fault, where the engine may still be running.
- **Silent leaks get a counter.** Each `WARN_ON_ONCE` whose failure branch
  leaks a job increments a debugfs counter.
- **The `state` file must work when the driver is stuck.** It returns `-EBUSY`
  when one of its three locks is taken. An encoder job that hangs while it starts
  or ends holds one of them.
- **Per-opener limits** (M4, R7, D3) and `GFP_KERNEL_ACCOUNT` for per-session
  allocations.
- **Small confirmed fixes that are left**: read-only pins for read-only sources
  (R6); sink guards for contiguous buffers by always enabling the RGA2 MMU
  (R11); suspend that waits out the job that is running (R13).

### Phase 3 — RGA decodes once

Done in the code. A request goes through one line of steps: validate, plan, emit. Each
engine has one validator; it decides everything, and what it found out is handed on, so the
code that writes command words cannot refuse. Fields that both engines read alike, such as
rotation and strides, are decoded once in `rga_task.c`. The
[guide](rewrite-driver-architecture/03-rga-driver.md#46-from-a-request-to-command-words)
describes it.

Old and new code gave the same verdicts and command words for random requests. What is still
missing is the **corpus**: a recording of the requests that conformance runs, librga's samples
and the fuzzers really send, replayed in the KVM guest before and after a change. It would have
caught the December defects with clip windows and rotation, because its input is what librga
sends, not what the author expects it to send.

**D5 is open**: some rotate values mean a mirror on one engine and nothing on the other.

### Phase 4 — MPP subtracts

Done in the code:

- **One function ends a job.** Interrupt, timeout, IOMMU fault, abort, unbind and shutdown all
  come to `rk_mpp_hw_retire()`. If the DMA may still run, it leaves the job in the slot of the
  core. This also took M2 away: a core that will not stop holds up its own unbind only.
- **One attempt per job, and no object for it.** Tokens, proof records, retry successors,
  closure records and cluster objects are gone. A generation number tells an old event from a
  new one.
- **Hard CCU is alone in one file** (D1), chosen by one line.

Not done:

- **One power count** (optional). Move clock enable and reset deassert into the runtime-PM
  callbacks. That removes a counter and the lock that guards it. This area once made the board
  hang on registers without a clock, so it runs only with the Phase 2 loop green.
- The rest of the [minimal hard-IRQ plan](rewrite-minimal-hard-irq-plan.md).

### Phase 5 — tests, files, IOMMU surface

Done in the code: both drivers are split into files with one responsibility each, the tests of
a file stand beside it, and there is no test hook in the control flow. The regular-expression
auditors are replaced by a [layering check](../tests/rewrite-layering-check.py) with two small
tables: who may call whom, and who may touch what. MPP has cases that go through its ioctl.

The hand-rolled IOVA path of RGA is gone (R14, D4): `rga_userptr.c` uses `dma_iova_try_alloc()`,
`dma_iova_link()` and `dma_iova_unlink()`. It was checked against an emulated Arm SMMUv3 with
buffers from 2 KiB to 9 MiB, also with a failure half way through linking.

Open: a board run with `route_b/force_remap` set, which sends all user memory for RGA3 this way.

## Metrics

| Measure | 2026-12-20 | 2026-12-23 | 2026-12-29 | Target |
|---|---|---|---|---|
| Recovery-matrix rows with a board result | none | none | none | all after Phase 1 |
| Loops that retry for ever | 11 (reported) | not recounted | 3 | 0 after Phase 2 |
| Per-opener limits | none | none | none | jobs, requests, imports, pins after Phase 2 |
| Rotate-field decoders in RGA | 4 | 1 | 1 | 1 |
| Policy refusals in RGA emitters | present | 0 | 0 | 0 |
| Places that decide what happens to a job after a failed reset (MPP) | 21 | 21 | 1 | 1 |
| Write-only fields in register row M8 | 9 | 0 | 0 | 0 |
| KUnit hooks in RGA production control flow | 6 sites | 0 | 0 | 0 |
| Functions longer than 80 lines, MPP + RGA | – | 45 | 0 | 0 |
| Production lines, MPP + RGA | 33,867 | 29,312 | 24,297 | lower still if D1 removes something |

## Relationship to the existing plans

| Plan | Effect |
|---|---|
| [Validation plan](rewrite-validation-plan.md) | Unchanged and still owns the production-readiness gate. Phase 1 here is its fault-injection phase pulled forward; Phase 0 supplies its coverage map. |
| [Ownership refactor plan](rewrite-ownership-refactor-plan.md) | Closed. Its rule that a job keeps its buffers until the DMA is known to have stopped is kept; D2 changes only the waiting. |
| [Bug-resistance plan](rewrite-bug-resistance-plan.md) | Reduced to what is still open: invariant checks on the board, options of the long run, sequence fuzzing. |
| [Minimal hard-IRQ plan](rewrite-minimal-hard-irq-plan.md) | Small now: one lock in each driver, then turn the checker on. |
| [KUnit rationalization plan](rewrite-kunit-rationalization-plan.md) | Closed. |
| [Hard-CCU test plan](../mpp/docs/hard-ccu-test-plan.md) | Leads to the second half of D1. It needs the fault-injection knobs of Phase 1 for its last stages. |

## Dependencies and risks

- **Each phase spends the baseline.** A green run does not carry across a
  driver change; every phase reruns its own gates on a fresh debug build, and
  both kernel lines take each change with byte-identical driver files.
- **Injection can wedge the board.** See the Phase 1 precaution. One board
  means these runs are serial.
- **Subtraction can remove something the hardware needs.** The refactor was
  checked against the old code, not against hardware. The first board run of the
  new drivers is therefore the most important open test.
- **Hard CCU may turn out to matter for throughput.** The
  [test plan](../mpp/docs/hard-ccu-test-plan.md) measures it.
- **The corpus is only as wide as the consumers run.** Requests no recorded
  consumer issues stay covered by the hand-written emit goldens.
- **When Phase 2 and the IOMMU surface close,** fold what remains into the
  validation plan and remove this page.

## Public/private boundary

The M7 translation-extent experiment and any program that demonstrates the
missing limits (M4, R7) are reproducers and belong in the private
`rock-5b-security` repository. This page and the finding state that the
defects exist and record outcomes only.

## Definition of done

- Every recovery-matrix row has a looped board result on the final tips, with
  no unbounded wait and no kernel report.
- The metrics table is at its targets, with the measured values recorded.
- Conformance, both fuzz cores and bit-exact decode pass on a debug build and
  on a release-configuration build of the final tips, with a paired
  performance figure against the forward port.
- D1 to D5 are decided and carried out.
- Every row of the critique's defect register is fixed, withdrawn, or carried
  into the validation plan with a reason.
- `rewrite-drivers.md`, the architecture guide and status track 4 describe the
  resulting code, and this page is removed.
