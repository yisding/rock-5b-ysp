# Rewrite-driver consolidation plan (measure, bound, subtract)

> **Status:** Proposed 2026-12-20. On 2026-12-23 the owner asked for the
> reductions that a virtual machine can check, ahead of the order below: most of
> Phase 3 and the test moves of Phase 5 are done, and MPP lost what needs no
> board result
> ([finding](../../findings/2026-12-23-rewrite-drivers-reduced-vm-checked.md)).
> Phases 0–2 have not started. The register rows that
> needed neither a board result nor an owner decision were fixed on 2026-12-22
> ([finding](../../findings/2026-12-22-rewrite-bug-hunt-fixes-and-ownership-subtraction.md))
> and 2026-12-23
> ([finding](../../findings/2026-12-23-rewrite-third-review-iotlb-and-overlay-placement.md)). Decisions D1–D5 below
> are the owner's and gate Phases 2–5.
>
> **Canonical gap:** the
> [2026-12-20 driver critique](../../findings/2026-12-20-rewrite-driver-critique-recovery-ownership-rule-duplication.md),
> read at `rk3588-rewrite-6.18@ab169b790c70`. Its defect register (M1–M14,
> R1–R15) is the work list; this page owns the order and the exit evidence.
> Current qualification state stays with [status track 4](../../status.md).
>
> **Trust:** DESIGN. What has been implemented has run only in a KVM guest.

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

1. **Run before refactoring.** The recovery code has never executed on
   hardware. Rewriting it first would be rewriting blind, and two policy
   questions (D2, and what AV1 needs after an error) can only be answered by
   watching the hardware.
2. **Bound before subtracting.** Bounding failures is a small change with a
   user-visible effect, and it makes the injection matrix safe to loop without
   a reboot after each quarantine.
3. **RGA before MPP.** The duplicated RGA rules are producing live defects on
   ordinary requests. The MPP machinery is dormant until something faults.
4. **File motion last.** There is no value in moving code that Phases 3 and 4
   delete.

Phases 3 and 4 are independent of each other and may run in either order.

## Decisions for the owner

| ID | Question | Recommendation | Why | If decided the other way |
|---|---|---|---|---|
| D1 | Keep hard CCU in the rewrite? | Remove it. | The device tree selects soft CCU, the vendor defaults to soft, and [hard CCU has no hardware result](../iommu/docs/rewrite-hard-ccu-finding.md). Retry successors, retry tokens and group closure records exist for it, and register rows M6, M10 and M14 are hard-CCU only. The cluster power lease stays: soft CCU also needs every sibling core powered. | Hard CCU needs its own board qualification before Phase 4, and M6 is fixed in Phase 2. |
| D2 | What happens when DMA stop cannot be proved? | Retain what the engine may still touch, return an error, never block the caller, never widen beyond the device. | The current retry-forever loops turn an unproved stop into a hung unbind, a hung reboot or an unkillable process. Retaining memory is the safe part of the policy; waiting is not. | The loops stay, and Phase 2 only scopes quarantine to the device and makes waits killable. |
| D3 | How are per-opener limits sized? | Fixed per-session caps, set from measured high-water marks with margin, and a per-opener pin budget. | No limit exists today. `RLIMIT_MEMLOCK` is the conventional charge for long-term pins, but its usual default is probably smaller than one 4K frame; measure before choosing it. | Charge `RLIMIT_MEMLOCK` and document the limit userspace must raise. |
| D4 | Who owns the RGA3 IOVA space? | Decide after the Phase 5 experiment. Prefer the DMA API alone. | The hand-rolled IOVA path needs an export from `dma-iommu.c` that hands out the DMA layer's private allocator. | Own a paging domain outright and map every buffer through it. |
| D5 | Which rotate encodings are accepted where RGA2 and RGA3 decode them differently? | Accept the encodings the recorded librga, GStreamer and FFmpeg traffic contains; refuse the rest. | Today one encoding gives a mirror on one core and identity on the other, and the scheduler picks the core. | Keep per-core vendor semantics and refuse such requests unless the caller forces a core. |

## Phases

| Phase | Exit evidence | Dependencies | State |
|---|---|---|---|
| 0. Baseline | A line-coverage map of both driver files per conformance and fuzz stage; one release-configuration boot with conformance and a paired performance figure against the forward port; D1–D5 recorded. | A booted `rewrite-debug` build of the current tip. | Planned. |
| 1. Run recovery as built | A board result for every row of the [recovery matrix](rewrite-validation-plan.md#4-fault-injection-recovery-matrix-net-new-highest-value); each of M1, M2, M7 and R8 marked reproduced, not reproduced or unreachable. | Phase 0. | Planned. |
| 2. Bound every failure | The Phase 1 matrix rerun in a loop with the hung-task detector armed: every row ends in an error code, no wait is unbounded, and unbind then rebind returns after an injected quarantine. | Phase 1, D2, D3. | Planned. |
| 3. RGA decodes once | Corpus replay equal before and after, except a listed set of intended verdict changes; no policy refusal remains in an emitter; conformance and both fuzz cores green on the board. | Phase 2. | Code done 2026-12-23, checked in a KVM guest with random requests in place of the corpus; the board runs are open. |
| 4. MPP subtracts | The Phase 2 loop and bit-exact decode green on the board; the metrics below at their targets. | Phase 2, D1. | Planned. |
| 5. Tests, files, IOMMU surface | A release build with no test-only branch in production code (done 2026-12-23); the public-interface statement in [`rewrite-drivers.md`](rewrite-drivers.md) names the exact provider surface. | Phases 3 and 4, D4. | Planned. |

### Phase 0 — baseline (no driver change)

- Boot the current tip's `rewrite-debug` build and rerun the default
  conformance set. This is already the [track 4](../../status.md) next gate.
- Build with a gcov profile of the two driver objects and record which
  production lines conformance, `ioctl-fuzz-kasan` and `iommu-stress` reach.
  The unreached lines are the denominator for everything after: recovery, hard
  CCU, and the RGA features no consumer issues.
- Boot a release-configuration build (no KUnit, no KASAN) of the same tip. Run
  conformance and the paired comparators with `PERF_MAX_RATIO`. No such boot
  exists: the PPA alpha that passed conformance on 2026-12-28 has KUnit built in
  ([finding](../../findings/2026-12-28-rewrite-6-18-alpha-first-board-boot-production-conformance.md)), and the KUnit-enabled build runs different RGA control flow (R12).
- Add high-water gauges for retained MPP jobs per session and RGA requests,
  imports and pinned pages per opener, so D3 is sized from data. This is the
  only driver change in the phase.

### Phase 1 — run recovery as built

The only source additions are injection knobs, using the kernel
fault-injection framework behind `CONFIG_FAULT_INJECTION`, exposed under each
driver's debugfs directory:

| Knob | Path it forces |
|---|---|
| Swallow one completion interrupt | Watchdog timeout and reset |
| Fail the reset pulse | Quarantine |
| Fail the IOMMU restore after reset | Quarantine through the restore branch |
| Fail the RGA soft-reset poll | RGA tombstone and retained power (R8) |

The same hook replaces the KUnit-only `kunit_recovery_reset_result` field, so
the guest and the board use one mechanism.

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
removes AV1 until reboot (M1); one quarantine blocks every later MPP unbind
(M2); a failed RGA soft reset leaves an unkillable synchronous caller (R8).

### Phase 2 — bound every failure

- **Scope quarantine to the device.** `rk_mpp_hw_remove()` waits only on its
  own device's quarantined activations.
- **Replace the eleven retry-forever loops** (D2). The proof ladder already
  exists: reset succeeded, then IOMMU isolation, then power domain reported
  off. The change is what happens when every rung fails: log once, count it,
  keep the pins, mappings and command storage, and return. That requires the
  hardware object to stop being devres memory, so a retained reference cannot
  dangle; allocate it normally and free it from its reference-count release.
- **Shutdown is bounded.** A reboot proceeds regardless.
- **Synchronous waits are killable** (R8). A killed waiter hands its job to
  the session, which already owns asynchronous jobs until close.
- **AV1 after an error** (M1). If Phase 1 shows the engine idle at an error
  interrupt across repeated injected errors, with no later fault or stray
  interrupt, drop terminal isolation for that case and keep it for timeout and
  IOMMU fault, where the engine may still be running.
- **Silent leaks get a counter.** Each `WARN_ON_ONCE` whose failure branch
  leaks a job increments a debugfs counter. The AV1 header-model `WARN_ONCE`
  (M5) becomes a rate-limited debug event, since an ioctl can reach it.
- **The `state` file must work when the driver is stuck.** It currently
  returns `-EBUSY` when its trylock fails.
- **Per-opener limits** (M4, R7, D3) and `GFP_KERNEL_ACCOUNT` for per-session
  allocations.
- **Small confirmed fixes**: read-only pins for read-only sources (R6); a
  hardware reference held across dispatch (R9); sink guards for contiguous
  buffers by always enabling the RGA2 MMU (R11); the DONE event's core (M9);
  the encoder thread's status drain after power-down (M11); syscall restart
  (M12, R10); `rk_mpp_trans_fd_to_iova()` rollback (M13); suspend that waits
  out the in-flight job (R13). M6 belongs here only if D1 keeps hard CCU.

### Phase 3 — RGA decodes once

Build the oracle first:

1. A debug-only capture records, per task, the raw `rga_req` bytes and a
   descriptor of each import (type, size, alignment class). Capture the
   conformance suites, the librga samples and the fuzz seeds on the current
   tip.
2. A generated table replays that corpus through validate, plan and emit in
   the KVM KUnit guest, with fixture imports built from the descriptors. The
   recorded output is the verdict, the eligible-core mask and the emitted
   command words.
3. Replay on the commit before and the commit after each refactor step, and
   diff.

This replay would have caught the December clip and preflight defects, because
its inputs are what librga sends, not what the author expected it to send.

Then refactor:

- Decode each task once into one normalised operation: one rotate decode,
  rectangles in canvas orientation, one layout per plane, one feature enum,
  scale factors computed and stored.
- Validators consume the operation and apply a per-operation allow-list.
  Emitters consume the operation and the chosen profile only. After plan
  build, an emitter has no policy refusal left.
- Validate each task once at submit and keep the per-backend verdict, instead
  of revalidating every task on every core selection.
- Fix R1–R5 and R15 as listed, intended verdict changes in the replay diff.

### Phase 4 — MPP subtracts

- **Remove hard CCU** (D1): retry successors, retry tokens, group closure
  records and the coordinator descriptor chain. With
  one attempt per job, the activation's separate reference count goes too,
  along with M14. Early reclaim (M6) is already deleted and M10 is fixed.
- **Delete write-only fields and unobservable states** (M8). Done on 2026-12-22
  for the fields; `RESOURCES_QUARANTINED` and `CLOSURE_QUARANTINED` remain.
- **One terminal function.** Error interrupt, timeout, IOMMU fault, abort,
  remove and shutdown call it; the hand-written unlock ladders go.
- **One power count** (optional, last). Move clock enable and reset deassert
  into the runtime-PM callbacks and flip the hard-IRQ `regs_live` flag there.
  That removes `power_count`, the unconditional deassert on every power-on,
  and the lock and counters that guard it. This area produced the
  gated-register wedges, so it runs only with the Phase 2 loop green.
- Then apply the [minimal hard-IRQ plan](rewrite-minimal-hard-irq-plan.md):
  with one terminal function the hard handler can be reduced to acknowledge
  and stage, and `PROVE_RAW_LOCK_NESTING` re-enabled.

### Phase 5 — tests, files, IOMMU surface

- Move each KUnit region out of the middle of its translation unit into a
  test file included at the end under the Kconfig symbol.
- Remove the KUnit hooks from production control flow (R12) by having
  fixtures build executions and plans the way production does.
- Retire KUnit cases whose only assertions are on fields Phases 3 and 4
  deleted. Keep the parser, span, emit-golden and public-entry lifecycle
  cases, and add ioctl-level MPP cases, of which there are none.
- Freeze the regular-expression ownership auditor's rule set. As a construct
  becomes singular, delete the rules that guarded its duplicates.
- **IOMMU surface** (R14, D4). Test whether giving shadowed boundary pages
  whole-page scatterlist entries keeps `dma_map_sgtable()` contiguous. If it
  does, delete the hand-rolled IOVA path and the `dma-iommu.c` export. This is
  an untested idea from the review.
- Correct the public-interface statement in `rewrite-drivers.md` to name the
  provider surface that remains.

## Metrics

| Measure | 2026-12-20 | 2026-12-23 | Target |
|---|---|---|---|
| Recovery-matrix rows with a board result | 0 of 8 | 0 of 8 | 8 of 8 after Phase 1 (7 if D1 removes hard CCU) |
| Retry-forever loops (reported count) | 11 | not recounted | 0 after Phase 2 |
| Per-opener limits | none | none | jobs, requests, imports, pins after Phase 2 |
| Rotate-field decoders in RGA | 4 | 1 | 1 after Phase 3 |
| Policy refusals in RGA emitters | present (49 error returns reported) | 0 | 0 after Phase 3 |
| `rk_mpp_hw_restore_or_quarantine()` call sites | 21 | 21 | inside one terminal function after Phase 4 |
| Write-only fields in register row M8 | 9 | 0 | 0 after Phase 4 |
| KUnit hooks in RGA production control flow | 6 sites | 0 | 0 after Phase 5 |
| Non-public IOMMU entry points the rewrite calls | 11 | 11 | named in the doc; one fewer if the Phase 5 experiment works |
| Production lines, MPP + RGA | 33,867 | 29,312 | lower after each of Phases 3, 4 and 5 |

## Relationship to the existing plans

| Plan | Effect |
|---|---|
| [Validation plan](rewrite-validation-plan.md) | Unchanged and still owns the production-readiness gate. Phase 1 here is its fault-injection phase pulled forward; Phase 0 supplies its coverage map. |
| [Ownership refactor plan](rewrite-ownership-refactor-plan.md) | Its Phase 6 file split becomes Phase 5 here. "Complete MPP cluster authority" is moot if D1 removes hard CCU. "Uniform independently allocated attempts" is replaced by Phase 4. Its invariant that unproved DMA stop retains resources is kept; D2 changes only the waiting. |
| [Bug-resistance plan](rewrite-bug-resistance-plan.md) | W1 (type-carried invariants) and W2 (guard upgrade) pause until Phase 4, since they would decorate state that Phase 4 deletes. W3 (simulated hardware edge) is needed only for paths the board cannot be made to take. W5 and W6 are unchanged. |
| [Minimal hard-IRQ plan](rewrite-minimal-hard-irq-plan.md) | Sequenced after the single terminal function in Phase 4. |
| [KUnit rationalization plan](rewrite-kunit-rationalization-plan.md) | Historical; Phase 5 continues its direction. |

## Dependencies and risks

- **Each phase spends the baseline.** A green run does not carry across a
  driver change; every phase reruns its own gates on a fresh debug build, and
  both kernel lines take each change with byte-identical driver files.
- **Injection can wedge the board.** See the Phase 1 precaution. One board
  means these runs are serial.
- **Subtraction can remove something the hardware needs.** That is why Phase 1
  comes first and why the coverage map, not reading, decides what is dead.
- **Hard CCU may turn out to matter for throughput.** D1 is reversible from
  history, but only if a measurement asks for it; the Phase 0 performance
  figure is the first data point.
- **The corpus is only as wide as the consumers run.** Requests no recorded
  consumer issues stay covered by the hand-written emit goldens.
- **This is a sixth plan.** When Phase 5 closes, fold what remains into the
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
- Every row of the critique's defect register is fixed, withdrawn, or carried
  into the validation plan with a reason.
- `rewrite-drivers.md`, the architecture guide and status track 4 describe the
  resulting code, and this page is removed.
