# Observability and testing

[← Design lessons](04-design-lessons.md) · [Guide home](README.md) ·
[Next: source reading and review →](06-source-reading-and-review.md)

## 8. Observability

Architecture is easier to debug when transitions are countable.

MPP exposes `rk_mpp_rewrite` debugfs state including:

- submitted, scheduled, dispatched, started, completed, failed, and aborted
  job counts;
- per-core scheduling/start counts;
- total/max hardware time;
- IRQ/spurious IRQ counts;
- timeout, IOMMU fault, IOMMU refresh, reset, and recovery-failure counts;
- bound hardware/support masks;
- a recent-event ring with lifecycle and error events.

The stable userspace discovery surface remains under `/proc/mpp_service`:
`supports-cmd` plus its `support_cmd` alias enumerate command values, while
`supports-device` lists each currently usable AV1DEC, RKVDEC, and RKVENC type
and its nonzero validated hardware ID in the BSP text format. The device list
comes from the same live support state as the query ioctls; conformance
preflight uses it to reject a boot missing a required backend before workload
results can be misread.

The MPP `state` file is observational, not part of the workload ABI. Its
hardware-list and scheduler snapshots use `mutex_trylock()` and return
`-EBUSY` when either protected structure is changing. This keeps a diagnostic
reader from waiting forever if a preceding fatal path abandoned a service
mutex. Interactive tooling may retry; qualification preflight treats `EBUSY`
as a dirty-boot failure. Submit, scheduling, completion, and recovery retain
their normal blocking synchronization. An unbounded debugfs wait must not be
restored; a future guaranteed-under-load snapshot would need bounded retry or
copy-under-lock formatting.

RGA exposes `rk_rga_rewrite` state including:

- prepared, scheduled, dispatched, started, and completed counts;
- per-core scheduling/start counts and hardware time;
- IRQ/error/spurious counts;
- timeout, IOMMU fault/refresh, and recovery-failure counts;
- command allocations and power cycles;
- RGA2 parser/config errors;
- USERPTR IOMMU-route and shadow-page activity;
- unsupported-operation counts.

Counters should describe transitions, not merely ioctl traffic. A test can then
prove that it reached hardware by requiring `started_job_count` and hardware
time to increase, while also requiring timeout/fault counters to stay flat.

---

## 9. Testing architecture

The embedded KUnit suites test logic that does not require live RK3588 silicon.
The exact ordered case contract is the maintained
[`rewrite-kunit-manifest.tsv`](../../tests/rewrite-kunit-manifest.tsv), not a
number copied into this teaching chapter.

The [rewrite KUnit guide](../rewrite-kunit.md) documents their source
organization, fixture contract, debug-kernel autorun, exact-count KTAP parser,
kernel-log gate, and evidence-capture workflow.

The ownership refactor also added a different kind of test: the maintained
[`rewrite-ownership-source-audit.py`](../../tests/rewrite-ownership-source-audit.py)
rejects structural bypasses that a runtime test may never schedule. It checks,
among other invariants, that active-slot writes use the typed helpers, only the
RGA orchestrator advances tasks, only listed functions write an MPP register
image and backends receive it const, RGA
emitters do not accept raw requests, execution resources have one teardown
owner, and watchdog ownership is published before a doorbell. Its baseline is
an explicit reviewed allowlist, not a claim that text search proves concurrency
correctness.

The tests concentrate on boundaries that are difficult to reproduce reliably
on hardware:

- ABI structure sizes and command parsing;
- overflow and range validation;
- mapping/provenance/alias rules;
- core routing and topology;
- refcount and list ownership;
- fence callback/cancel races;
- timeout/fault generation matching;
- IRQ status decoding;
- reset/quarantine behavior;
- CCU/link/DCHS coordination;
- activation/task-execution transitions, terminal arbitration, and reclaim;
- acquire-set callback/cancel zero crossing;
- separation of result storage from the register image;
- immutable RGA plan replay and command emission;
- close/remove handoffs.

These tests form three complementary contracts:

| Contract | Best at catching | Blind spot |
|----------|------------------|------------|
| KUnit state/recipe cases | Wrong transitions, ref transfers, parsing, arithmetic, plan fields, and command words | Real IRQ/DMA/reset timing |
| Source audit | A newly introduced bypass writer, raw-request emitter, duplicate completion tail, or forbidden teardown site | Semantic correctness of an allowed helper |
| Hardware qualification | Actual MMIO, DMA visibility, reset, pixels/bitstreams, and race behavior | Rare paths not exercised by the chosen workload |

A new developer should normally update the owning KUnit case and source rule
with an ownership change, then still run the relevant board gate. Passing one
contract is not permission to skip the other two.

The evidence levels must not be collapsed:

| Level | Example | What it can establish | What it cannot establish |
|-------|---------|-----------------------|--------------------------|
| Source inspection | Review ownership and lock order | Intended invariants and obvious missing paths | That every race or hardware behavior matches the design |
| Compile/build gate | Build both drivers, provider, DTB, and KUnit objects | API compatibility and configuration coverage | That the tests ran or the board boots |
| KUnit execution | Boot and record the exact maintained manifest | Pure helper/state-machine behavior in the running kernel | Correct pixels, bitstreams, IRQ wiring, or real reset behavior |
| Hardware smoke | Run one encode/decode/blit per backend and inspect counters | Basic probe, power, MMIO, DMA, and IRQ function | Broad ABI compatibility or stress safety |
| Differential conformance | Compare outputs and behavior with the forward port | Compatibility across real applications and data paths | Exhaustive recovery/security behavior |
| Fault/race/soak gates | KASAN, KCSAN, failure injection, close/unbind stress, long runs | Evidence for rare lifetime and recovery paths | A mathematical proof that no defect remains |

The [rewrite conformance entry](../../tests/conformance.md) owns build
profiles, commands, exact result fields, and interpretation. A release-quality
record correlates source/configuration, package and boot identity, the exact
manifest, full kernel-log interval, suite commands/environment, counters,
artifacts, and before/after fatal scans. A successful compile is still only
compile evidence.

KUnit and compile-time tests cannot establish that register programming matches
silicon. On-board conformance must additionally exercise:

- real encode/decode/transform output;
- every physical core;
- AV1 VCD/VSI/AFBC admission, completion, and fault observation;
- DMA-BUF and USERPTR paths;
- synchronous and asynchronous fences;
- timeout/fault injection;
- session close under load;
- driver unbind/rebind where safe;
- counters proving hardware execution.

The [status next gate](../../../status.md#next-gates) owns the immediate
status-changing milestone. The [validation plan](../rewrite-validation-plan.md)
owns the complete production gate, including differential, fault, fuzz, soak,
and performance requirements. This chapter owns only why those evidence
classes are distinct.

---

[← Design lessons](04-design-lessons.md) · [Guide home](README.md) ·
[Next: source reading and review →](06-source-reading-and-review.md)
