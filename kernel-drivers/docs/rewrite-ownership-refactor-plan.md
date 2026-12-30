# Rewrite-driver ownership refactor plan

This is an implementation plan for evolving the existing `mpp-rewrite` and
`rga-rewrite` drivers toward the ownership model described in the
[rewrite-driver retrospective](../../findings/2026-08-01-rewrite-driver-retrospective.md).
It is deliberately not a second clean-room rewrite. The goal is to preserve the
working ABI, hardware backends, and accumulated tests while moving the most
failure-prone state into objects that make invalid cross-path combinations hard
to express.

The priority is **ownership before convention**:

1. make shared reset, CCU, DMA/IOMMU, activation, and per-task execution state
   real owners;
2. route every writer and terminal event through those owners;
3. only then make request-to-command ordering structural with validated plans
   and sealed register images; and
4. postpone broad file moves, naming cleanup, and test rationalization until
   the ownership graph has stopped changing.

> **Tip update — 2026-12-30:** the maintained tips are
> `rk3588-rewrite-6.18@41f06bffdc94` on `v6.18.71` and
> `rk3588-rewrite-mainline@e396a4eaa55f` on `v7.4`. Since 2026-12-22 there is no early
> reclaim and no `RECLAIMABLE` state: attempts are freed with their job. The audits
> stand at 2,196 ownership and 109 writer signals. KUnit and conformance passed on
> the board ([KASAN](../../findings/2026-12-17-rewrite-6-18-68-kasan-conformance-passes.md),
> [release build](../../findings/2026-12-28-rewrite-6-18-alpha-first-board-boot-production-conformance.md)).
> The Phase 6 file split exists only on
> [unpublished branches](../../findings/2026-12-29-rewrite-drivers-split-and-refactored.md).
> The [consolidation plan](rewrite-consolidation-plan.md) sets the order now.

> **Tip update — 2026-12-16:** the maintained tips were
> `rk3588-rewrite-6.18@3ea94dbd2e7294bd20a0dbe5124610c8a3a10b6b` on `v6.18.68`
> and `rk3588-rewrite-mainline@a7a0bc318c437c7f145f22e41b3d06be40d97a8c` on
> `v7.4-rc3`. Both lines took one request-preflight fix that un-swaps librga's
> 90/270-degree destination window. No ownership signal changed: 2,326
> signals/tree and 118 writer signals; only the source-head pins moved.

> **Tip update — 2026-12-15:** the maintained tips were
> `rk3588-rewrite-6.18@78374112cfe35e7e8e99765a9c31a5addd84a00c` on `v6.18.68`
> and `rk3588-rewrite-mainline@c51f2e7c0a91fb35ffe6abfa23b225eca12c31dc` on
> `v7.4-rc3`. The 6.18 line was rebased with identical diffs, and both lines
> took one request-validation fix that accepts librga's clip windows. No
> ownership signal changed: the audit still passes at 2,326 signals/tree and
> the writer inventory at 118; only the baselines' source-head pins moved.

> **Tip update — 2026-11-24:** the maintained tips are now
> `rk3588-rewrite-6.18@c7aab336874b70bf311746755a771f80d0cf8da4` on `v6.18.64`
> and `rk3588-rewrite-mainline@8dd8071bbab6b126d26f50e2b7161ab6f0eaf1cf` on
> `v7.4-rc3`. Two new commits per line move probe's device-independent
> hardware-object initialisation into `rk_mpp_hw_state_init(hw, coordinator)`
> and build every MPP KUnit hardware fixture through it. Driver behaviour and
> the ownership model below are unchanged. The source manifest stays at 111
> MPP plus 152 RGA cases, the ownership audit still passes at 2,326
> signals/tree, and fixture debt is 310/tree; the baselines are re-pinned, and
> the only content change is six ownership rows whose owning function is now
> `rk_mpp_hw_state_init` instead of `rk_mpp_hw_probe`. Both suites pass in a
> KVM guest on 6.18 (263/263, lockdep alive at the end); nothing was packaged
> or booted on the board, and the commits are not yet on the `linux-rock5b`
> fork. See the
> [KVM gate and shared-constructor finding](../../findings/2026-11-24-rewrite-kunit-kvm-gate-and-shared-hw-fixture-constructor.md).
>
> **Tip update — 2026-11-23:** the maintained tips moved to
> `rk3588-rewrite-6.18@94b3d97d6a12da018d6b97c554ce90e34549ab51` on `v6.18.64`
> and `rk3588-rewrite-mainline@1bcfb8514376e8a37b3916709d927e56aed84781` on
> `v7.4-rc3`. The four commits per line touched only the KUnit regions plus
> one KUnit-only guarded field and helper in the RGA plan path, so the
> ownership model below was unchanged. The source manifest became 111 MPP plus
> 152 RGA cases, the ownership audit still passed at 2,326 signals/tree, and
> fixture debt was 310/tree. Both suites passed under QEMU emulation on 6.18
> (263/263); nothing was packaged or booted. See the
> [first-execution finding](../../findings/2026-11-23-rewrite-kunit-first-execution-fixture-repair-and-case-audit.md).
>
> **Tip update — 2026-11-22:** the maintained tips moved to
> `rk3588-rewrite-6.18@a6fa1f5455071773c98eaf136233f2865bf26636` on `v6.18.64`
> and `rk3588-rewrite-mainline@b153bd9195151906c1b7910962536ba0bdd4d800` on
> `v7.4-rc3`, through two rebases and twenty driver-review fix commits. The
> ownership model below is unchanged. The source manifest was then 112 MPP plus
> 156 RGA cases, the ownership audit passed at 2,326 signals/tree, and fixture
> debt at 313/tree; only the `normal` build profile was rerun. See the
> [rebase and review finding](../../findings/2026-11-22-rewrite-6-18-64-7-4-rc3-rebase-and-driver-review.md).
>
> **Status at the boundary-hardening tips — 2026-08-11:** the maintained tips were
> `rk3588-rewrite-6.18@d9cbcf21cda1c047c053447a48a908dcb6e4c5d6` and
> `rk3588-rewrite-mainline@b6335efd8f98bedabf426a80d224f85a266c8ea4`.
> They retain the source-complete Phase 4/5 checkpoints at
> `149a9ecd38f78daec7a2c6f8c6010e55ea8ad252` and
> `280181e634a3a10a3a4f1659fe7c7287f7ee3760`, then harden the immediately
> surrounding ABI, admission, resource-accounting, fault, reclamation, and
> suspend/resume boundaries.
> Phase 4 gives every RGA hardware task a typed, generation-retained execution
> owner for its core, mappings, MMU tables, command allocation, USERPTR
> copyback, timing, IRQ/fault/timeout edges, and retirement state. One engine
> destroys a stopped execution or retains its exact resources in quarantine;
> only the whole-job orchestrator advances tasks, selects fallback, completes,
> and signals the fence. Phase 5 seals MPP register images before backend
> validation/dispatch, separates command and result storage, converts every
> implemented RGA emitter to an immutable validated task plan, and makes
> owner-specific publication helpers arm the watchdog and publish ownership
> before issuing START. The exact source manifest is 109 MPP plus 152 RGA
> cases, the ownership audit passes at 2,313 signals/tree, and fixture debt
> passes at 306/tree. All eight warning-fatal profiles and the dedicated
> test-disabled ABI-mutation gate pass on both exact heads. Strict checkpatch
> over each boundary-hardening delta reports zero errors, warnings, and checks;
> the byte-identical MPP/RGA source SHA-256 values are
> `349709b66254d6f3c1aeb7b5023e4fc2836d3a7dbedadfe287d14ac5d5344c7a` and
> `86100ff095475551ea043f6b89160b621183a649b865c599718d2194937f6619`.
> Source and compile evidence do not replace current-tip boot, runtime KUnit,
> sanitizer, media, differential-output, or recovery qualification.
>
> **Checkpoint history through Phase 3J:** Phase 1 is source-complete, all six Phase 2
> source items are implemented, Phase 3A embedded the first MPP
> current-attempt record, Phase 3B binds the per-session RKVDEC dispatch
> lease to that exact embedded address, Phase 3C moves the retained
> selected-core reference into it, Phase 3D stores the active and timeout
> slots as exact activation pointers, and Phase 3E routes every active-slot
> detach through one reasoned claim owner. Phase 3F replaces in-place hard-CCU
> retry reuse with distinct retained successor storage, and Phase 3G retains
> typed group/core retirement evidence for the exact predecessor. Phase 3H
> extends the ref-owning claim token through recovered terminal paths and
> transfers an exact restore refusal into a service quarantine tombstone at
> `rk3588-rewrite-6.18@1784358650e3c41abbd5154cbd1737da07d968de` and
> `rk3588-rewrite-mainline@e71d368cc48374638eafbfdf1e9c6864cabbd118`. Their tracked
> rewrite/Kconfig/ABI/uAPI files are byte-identical. Phase 1 funnels reset
> backends, both active slots, RKVDEC dispatch and power leases,
> publication/start, MPP outcome publication, and RGA execution-map retirement;
> run-lock and final-lease assertions freeze their current contracts. Phase 2
> replaces the reset-domain mutex pointer with a stable service-owned
> identity/member object and routes complete single-target power deassert and
> recovery pulses through its state and nonzero epoch. A service-owned
> `rk_mpp_cluster` records member topology, a borrowed
> coordinator, singular construction reset authority, and derived DMA-group
> count. The existing hard-CCU participant pulse now validates its already
> reference-pinned coordinator/cores through that view and records the entire
> physical sequence as one non-interleavable reset-domain epoch. A refcounted
> cluster power lease replaces the job's fixed powered-core array and follows
> the existing coordinator chain without cycling member power. Cluster methods
> now own the running list, link relinks, completion/resend snapshots, and
> soft/hard CCU arm and publication mechanics. Single-core reset, soft-CCU
> reset, idle fault, and hard-CCU group reset now return typed
> quiesced/reusable results. Group recovery deduplicates the reference-pinned
> participants' DMA groups, refreshes each once, and refuses resend when any
> group is not reusable. Every START now publishes a bounded register lease;
> hard IRQ records its reset epoch and direct-core active generation, reset or
> final register-power loss revokes it, and the IRQ thread refuses absent or
> stale records. Coordinator per-job power and descriptor admission remain
> unchanged. Phase 3A moves the active generation and absolute watchdog
> deadline out of `rk_mpp_hw` into an embedded `rk_mpp_activation`, while the
> hardware slot and timeout target intentionally remain job-pointer adapters.
> Phase 3B replaces the session/job boolean pair with one non-refholding
> `session->rkvdec_dispatch_owner` pointer. Access and mutation remain under
> `srv->sched_lock`, foreign release cannot clear another activation's lease,
> and final job release fails closed rather than freeing storage still named by
> the session. The pointer is current-storage identity, not a retained attempt:
> hard-CCU retry still rewrites the same embedded record in place.
> Phase 3C removes the duplicate `rk_mpp_job::hw` storage: selection and
> drop remain the only ref-changing writers, install asserts the selected
> core matches the active hardware, and retry preserves that exact pointer.
> Phase 3D replaces `rk_mpp_hw::active_job` and `timeout_job` with
> `active_activation` and `timeout_activation`. Each non-NULL slot retains the
> same independent containing-job reference it held before; take transfers
> that reference and restore transfers it back. The saved timeout generation
> remains mandatory because hard-CCU retry rewrites the same embedded
> activation address in place.
> Phase 3E adds provisional `UNINSTALLED` / `SLOTTED` / `CLAIMED` metadata
> and one reasoned claim helper as the only active-slot detach. Exact identity
> and generation checks precede mutation, a pending IOMMU fault keeps its
> existing priority over IRQ, timeout, and CCU-done claims, and reset/stop
> failure restores the same slot, reference, generation, and deadline to
> `SLOTTED`. This records today's first-claim behavior without ranking final
> errors or changing the session-abort outcome path.
> Phase 3F gives the job an embedded first activation, a current pointer, and a
> retained list. Every committed hard-CCU retry publishes a separately
> allocated successor across current, dispatch, and active ownership in one
> transaction; the predecessor freezes as `SUPERSEDED/RETRY_REPLACED` and
> remains allocated until final job release. Each retained activation owns its
> selected-core reference. This closes same-address retry reuse, but logical
> supersession still occurs before per-core stop/recovery to preserve existing
> behavior and is not proof of quiescence or final retirement.
> Phase 3G copies the completed hard-CCU group recovery into the superseded
> predecessor, carries an exact pointer/generation token through per-core
> recovery, and records that result before moving the predecessor from pending
> supersession to `RETIRED`. The group result proves old descriptor/DMA
> quiescence; the core result separately gates successor reuse.
> Phase 3H makes a nonempty active-claim token own the containing-job reference
> detached from the active slot. Recovered error-IRQ, timeout, fault, abort/close,
> remove/shutdown, reset-error, and hard-CCU dependent paths move `CLAIMED` to
> `RETIRED` only with typed direct-core or group-plus-core proof. If exact
> restore refuses the token, its reference and generation move to a
> service-owned `QUARANTINED` tombstone with distinct diagnostic, core, and
> group failure evidence. The tombstone retains resources and dispatch,
> closes selected-core and owned-CCU admission, blocks remove, and survives
> shutdown until reboot.
> Phase 3I records one immutable typed clean-terminal observation before
> retiring each exact clean claim at
> `rk3588-rewrite-6.18@395644689db8f` and
> `rk3588-rewrite-mainline@38768c5cff419`: `NOT_PUBLISHED` for pre-doorbell
> start rollback, `IRQ_ACCEPTED` for the accepted direct completion, or
> `CCU_DONE_ACCEPTED` for the accepted descriptor completion. RKVDEC
> `BUS_IDLE` status is retained only as advisory evidence, never quiescence or
> reuse authority. Recovered proof stays separate, impossible finisher
> identity quarantines, and the legacy `CLAIMED` fallback is gone. AV1
> untrusted-stop failure deliberately retains `SLOTTED` active ownership so
> remove/shutdown can retry it.
> Phase 3J at
> `rk3588-rewrite-6.18@7481df21ca2b1481a3c4b4d222e3ebed28692544`
> and
> `rk3588-rewrite-mainline@4a632e00c4cd729cb7aa473686bed3ccd2bb271c`
> adds a base reference bias to each activation and replaces the external
> job-pointer adapters with typed `{activation, generation}` references.
> Active, claim, timeout, retry, and quarantine owners pair each activation
> reference with its containing-job reference and use explicit clone, move,
> and put semantics. Dispatch/current/list identities remain borrowed and
> backend resources remain job-shaped.
> `RECLAIMABLE`, activation-aware resource drain, and terminal arbitration
> remain later Phase 3 work. Phase 3J ownership passes at 2,251 signals/tree,
> fixture debt passes at 306/tree, and the source manifest is 105 MPP plus 152
> RGA cases. All eight warning-fatal final-head profiles pass across both kernel
> lines, including both IOMMU providers, both rewrite objects, and the Rock 5B
> DTB. The dedicated test-disabled policy/ABI gate passes on both heads: both
> rewrite KUnit options resolve disabled, the same providers/objects/DTB compile
> warning-fatally, and the deliberate MPP ABI mutation fails at compile time.
> The repository handoff gate passes; runtime results remain pending. There is still no general MPP
> outcome/`RECLAIMABLE` engine, `rk_rga_task_exec`, or `rk_rga_acquire_set`.
> The MPP source SHA-256 is
> `815ccaf6daa20a88592f1b9ba4860a29aeb35e2a26cae7554ade714420e29ee4`;
> strict checkpatch is 0/0/0 over 1,976 lines/tree. The final-source 6.18
> KUnit-enabled object is 6,559,584 bytes at SHA-256
> `8bd96a7ccb3fa60cfa23203055a0404b3f26d4dbd3e93a0b28224748cb7e337d`;
> the test-disabled object is 2,287,288 bytes at SHA-256
> `4c7d90ba06743683c5b291e9b8d0dbfc910673cbf4c2a371f251de9c0ce98286`.
> All runtime evidence is pending.
>
> The predecessor Phase 1 source `ab69ece998642` is packaged as inspected
> `rewrite-debug` package P692f with stamp `(gab69ece99864)`, but it remains
> uninstalled and unbooted. On 2026-08-08 the operator explicitly authorized
> source-only Phase 2 work without waiting for that qualification. This changes
> sequencing only: no boot, runtime KUnit, decoder, RGA, reset-contention, or
> recovery claim transfers to the new tips.

The plan was derived from `linux-6.18-rkvenc` branch
`rk3588-rewrite-6.18@8042f13c54591` on 2026-08-01 and was rechecked for
structural applicability against the patch-equivalent `19634f4eebba` rebase on 2026-08-04. Function names
below are anchors, not line-number claims. No kernel was changed, compiled, or
booted while originally writing this plan; the later build result above only
establishes the unrefactored current tip.

## Result

Do not replace the current drivers wholesale. Refactor them around two smaller
runtime units:

- an MPP **activation**, admitted and recovered by an explicit hardware
  cluster; and
- an RGA **task execution**, which owns the selected hardware, mappings,
  command buffer, and one trip through the active slot.

Those objects now address the latent-risk areas directly. MPP's reset domain
owns stable identity, membership, single-target state and cluster-validated
group-pulse epochs; each activation owns its exact retry/resource/terminal
lifetime and consumes a sealed register image. RGA separates whole-request
orchestration from typed per-task executions, and emitters consume immutable
validated plans rather than raw requests. Coordinator-wide hardware semantics,
RGA2 large-segment staging, and runtime qualification remain explicit later
gates rather than ownership exceptions.

The desired ownership graph is:

```text
MPP service
├── cluster (CCU membership, admission, group power, recovery, quarantine)
│   ├── reset domain (all reset operations and reset epochs)
│   ├── DMA group (domain attachment, refresh epochs, terminal isolation)
│   ├── coordinator
│   └── member cores
└── session
    └── job (accepted user transaction and result)
        └── activation (one admitted hardware lifetime)
            ├── session dispatch lease
            ├── cluster/power lease
            ├── selected core and active generation
            ├── immutable register image
            └── timeout/fault/retirement state

RGA service
├── hardware cores
└── session
    ├── import capability (buffer identity, provenance, pins)
    └── configured request
        └── submitted job (whole-request result and fences)
            ├── acquire set
            └── task execution (one task on one selected core)
                ├── execution mappings
                ├── command image
                └── activation/timeout/fault/retirement state
```

The boxes are not an instruction to allocate everything separately. Several can
begin as embedded structs inside the current job so the migration changes
ownership before it changes allocation or lifetime.

## Why object ownership comes first

Recent fixes repeatedly repaired a convention at one call site while leaving a
structural twin behind:

- an MPP register image was revalidated, then changed by a later RCB write;
- DCHS lifetime serialization reached most terminal paths but missed another;
- RGA IRQ completion advanced a multi-task job correctly while recovery did
  not;
- one RGA3 emitter normalized rotated geometry while its sibling consumed the
  wire representation; and
- five MPP reset paths did not perform the IOMMU refresh done by two other
  paths.

Another ordering checklist would improve review but would not remove the
choice from each path. An owner can. If only a reset-domain method may touch a
reset control, no new caller can forget the shared-domain exclusion. If the
active slot contains an activation and only its transition engine can retire
it, IRQ, timeout, fault, abort, and remove cannot grow independent cleanup
tails. If an emitter receives an immutable validated task plan, it cannot
reinterpret raw geometry.

## Current objects and the seams to change

### MPP

| Current object | Useful ownership already present | State that is still at the wrong altitude |
|---|---|---|
| `rk_mpp_service` | hardware registry, scheduler queue, diagnostics, reset-domain and shadow-cluster registries, and the ref-owning quarantine-tombstone list | DMA groups, DCHS global state, and topology are recorded but not yet composed into one admission/recovery ownership model; quarantine is reboot-only rather than reclaimable |
| `rk_mpp_reset_domain` | stable node identity, member lifetime, mutex, single-target operations, one cluster-validated epoch for each hard-CCU group pulse, and typed single/group effect/epoch results | quarantine authority remains with the service; the IRQ register lease (checkpoint 6C) is held by `rk_mpp_hw` |
| `rk_mpp_cluster` | stable CCU identity, unbounded member lifetime, borrowed coordinator, core/type summary, singular reset authority, derived DMA relationship count, hard-CCU reset-participant validation, member power-lease identity, coordinator running-list/link ownership, soft/hard arm/START publication, and typed single/group reuse gating | descriptor admission, quarantine policy, and complete activation lifetime remain outside cluster ownership |
| `rk_mpp_cluster_power_lease` | refcounted exact member-core power/hardware references; the activation resource record transfers it coherently across a hard-CCU retry and releases it once | coordinator register power remains a separate hardware-level concern |
| `rk_mpp_dma_group` | IOMMU group, normal/isolation domains, member list, terminal isolation, and serialized per-group refresh used by hard recovery | no retained refresh epoch or admission authority |
| `rk_mpp_activation` | embedded first-attempt storage plus distinct retry successors, selected-core and typed external references, generation/deadline, exact dispatch identity, reasoned closure/quarantine state, order-independent outcome arbitration, attempt-bounded CCU/link/DCHS/power/timing resources, coherent retry handoff, terminal drain, and `RECLAIMABLE` retirement | quarantine intentionally retains its exact resources until reboot; broader cluster admission and recovery policy remain separate |
| `rk_mpp_hw` | private MMIO, clocks, IRQ, queue, typed active/timeout activation references paired with containing-job references, ref-owning active-claim owner, backend dispatch pinning, typed retirement, and monotonic activation-generation allocation | also acts as coordinator, reset client, group-recovery participant, and IOMMU-fault owner |
| `rk_mpp_job` | accepted message set, retained imports, register image, public result, embedded first activation, and the stable logical CCU list node | slice-stream aggregation and coordinator register power remain logical-job or hardware concerns; attempt-bounded resources no longer live here |

The current reset-domain and cluster objects prove reset transaction ownership,
not that the whole cluster migration is finished. `rk_mpp_hw_power_on()` and
`rk_mpp_hw_reset_active()` invoke complete single-target operations, while
hard-CCU coordinator stop validates its existing participant snapshot and owns
one group epoch. The fixed powered-core array is gone: the resource record
of the activation holds the cluster lease and the coordinator's power mark, and
a hard-CCU retry takes over the whole record. Single-core and hard-CCU group reset effects are coupled to IOMMU
refresh and expose separate retirement/reuse decisions; the group path
deduplicates the already reference-pinned participants' DMA groups before it
permits resend. Descriptor admission, a retained refresh epoch, and quarantine
authority remain outside this typed result.

### RGA

> **Update 2026-12-30:** this table is the state before [Phase 4](#phase-4),
> source-complete since 2026-08-11. In the published driver `rk_rga_task_exec` owns the
> hardware, the mappings and the command memory of one task, the active slot of `rk_rga_hw`
> points at that execution, `rk_rga_acquire_set` owns the acquire fences, and pinned user
> memory counts against `userptr_pin_limit_mb` (1024 MiB for the service, no limit per opener).

| Current object | Useful ownership already present | State that is still at the wrong altitude |
|---|---|---|
| `rk_rga_session` | per-open imports, requests, jobs, close barrier | little should move out; this is already the correct user-ownership boundary |
| `rk_rga_import` | retained buffer identity, provenance, pages and refcount; selected-device USERPTR mapping state was removed on 2026-08-06 | long-term USERPTR pin accounting remains absent, and execution maps are still fields of the broad job rather than a distinct execution object |
| `rk_rga_request` | configured request and retained inputs | mutable raw tasks remain the representation later validators and emitters inspect |
| `rk_rga_job` | submitted lifetime, session link and final result | owns all tasks, all mappings, current-task hardware, command allocation, acquire callbacks, release fence, timing and recovery state |
| `rk_rga_hw` | private MMIO, clocks, reset, queue and active slot | active slot points at the whole multi-task job rather than the current execution unit |

`rk_rga_job` is the key seam. Its mappings and command buffer are created for
the current task and cleared before advancing, but the type does not express
that narrower lifetime. Every completion path must remember which fields are
per-job and which are per-task.

## Target MPP owners

### `rk_mpp_cluster`: shared hardware is a resource, not a convention

Create one cluster per validated CCU topology. It owns:

- the coordinator and member-core set;
- admission while recovery or member removal is in progress;
- the continuous coordinator arm-to-START critical section;
- group power leases and the set of cores covered by each lease;
- shared descriptor/link membership;
- reset-domain and DMA-group links;
- recovery generation and quarantine reason; and
- membership changes during probe, remove, suspend, and resume.

The cluster need not assume that CCU, reset, generic-power, and IOMMU groupings
are identical. RK3588 topology may give one cluster links to several owners.
Probe must validate those relationships and reject an ambiguous combination;
it must not merge objects solely because two device-tree nodes happen to share
an ancestor.

Move these responsibilities behind cluster methods:

```c
int rk_mpp_cluster_acquire(struct rk_mpp_activation *activation);
int rk_mpp_cluster_arm_and_start(struct rk_mpp_activation *activation);
enum rk_mpp_recovery_action
rk_mpp_cluster_recover(struct rk_mpp_activation *activation,
                       enum rk_mpp_stop_reason reason);
void rk_mpp_cluster_release(struct rk_mpp_activation *activation);
void rk_mpp_cluster_remove_member(struct rk_mpp_cluster *cluster,
                                  struct rk_mpp_hw *hw);
```

These names are illustrative. The contract matters: callers request an
operation; they do not take `ccu->run_lock`, walk siblings, or maintain
raw member-core power arrays themselves.

The first migration targets now route through
`rk_mpp_cluster_power_lease_acquire()`, `rk_mpp_cluster_arm_soft_ccu()`,
`rk_mpp_cluster_start_ccu_job()`, and the cluster running-list/link helpers. A
group power lease replaces the job's fixed array of powered cores. The lease
records exactly which runtime-PM references were acquired and releases them
once, regardless of completion reason.

### Finish expanding `rk_mpp_reset_domain` into the reset authority

The object now owns stable membership and single-target operations even while
the physical `struct reset_control` remains stored on a member core. Finish the
authority by adding the cluster-owned group paths that remain:

- coordinator/group stop and terminal isolation methods;
- a cluster result that relates the reset epoch to DMA refresh/isolation;
- quarantine publication and refusal semantics after topology validation; and
- an IRQ-safe register-lease view tied to the completed reset epoch.

After migration, no production code outside the reset-domain implementation
may call `reset_control_assert()` or `reset_control_deassert()` for MPP. This
is more important than the exact state enum: one authority must see every
writer, including group power-on and force-stop paths.

Hard IRQ cannot take the domain mutex. It should not perform reset-sensitive
MMIO by sampling an informal condition either. Publish a small IRQ-safe
`reset_epoch`/`registers_live` snapshot under the existing raw lock, let the
hard handler claim and acknowledge only when the snapshot is valid, and defer
all reset-dependent work to the thread. This closes the residual architecture
question left after the reset-domain lock removed the measured wedge.

### Keep `rk_mpp_dma_group` distinct and make recovery use it

The DMA group is already a first-class object and should not be collapsed into
the CCU cluster. Extend its API with:

- a domain/attachment generation;
- one refresh method returning whether translations were restored;
- a transition to terminal isolation that is idempotent;
- a member-removal barrier; and
- diagnostics that identify the reset and activation generation which caused
  the refresh.

Reset must return an explicit effect, not just `0`:

```c
enum rk_mpp_reset_effect {
        RK_MPP_RESET_NONE,
        RK_MPP_RESET_TRANSLATIONS_LOST,
        RK_MPP_RESET_TERMINALLY_ISOLATED,
};
```

The cluster recovery method consumes that effect and cannot publish a recovered
core until the DMA group has refreshed the IOMMU or terminally isolated the
group. This makes the five reset-without-refresh paths converge structurally.
It also gives hardware self-reset status a place in the model: the backend may
report that translations were lost even when software did not issue the reset
pulse.

Migrate `rk_mpp_hw_refresh_iommu()`, `rk_mpp_dma_group_isolate()`,
`rk_mpp_hw_stop_active()`, `rk_mpp_rkvdec2_reset_soft_ccu_job()`, timeout,
abort, CCU drain, and IOMMU-fault recovery through this contract. A source gate
must reject a reset-success path that reaches re-admission without a refresh,
power-cycle proof, or isolation result.

### `rk_mpp_activation`: one admitted hardware lifetime

Embed an activation in `rk_mpp_job` first. It owns:

- a reference to the accepted job, selected core, cluster and DMA group;
- the active generation and absolute watchdog deadline;
- the RKVDEC session-dispatch lease acquired by the scheduler for this attempt;
- power and group leases;
- DCHS/CCU/link participation acquired for this run;
- IRQ and fault snapshots associated with the generation;
- `PREPARED`, `PUBLISHED`, `RUNNING`, `RETIRING`, `RETIRED`, `QUARANTINED`,
  and `RECLAIMABLE` state; and
- the one terminal result claimed for the activation.

An activation is one hardware **attempt**, not one logical job across retries.
The scheduler acquires the session-dispatch lease under its admission lock before
removing an RKVDEC job from the queue and transfers that lease to the activation.
Normal retirement releases it only after the exact hardware generation has left
the active slot and all DMA-capable backend participation is quiescent. An abort
may release it only after proving that the dispatch cannot still start or own
hardware. Reset or stop failure transfers the lease to quarantine instead of
reopening the session. Encoder jobs do not acquire this lease, and independent
decoder sessions remain eligible for different cores.

Retry creates a fresh activation with a new monotonic generation and a new
deadline; it never moves an old activation through a `RETRYING` state. Before
the old activation becomes `RECLAIMABLE`, it transfers the session lease under
the admission lock directly to the new attempt or to a typed retry-handoff owner
that keeps the session closed while embedded storage drains. There is no
release/reacquire window in which a later same-session job can overtake the
retry. If a backend needs an old attempt to remain addressable for delayed work,
allocate attempts separately or retain the embedded storage until every
asynchronous reference drains.

The active and timeout slots now store activation pointers behind slot helpers.
IRQ, timeout, IOMMU fault, session abort, unbind, and shutdown go through one
reasoned claim owner, and one completion tail publishes the result (Phase 3,
item 4).

The transition engine then performs the slow work:

```text
claim activation + reason
  -> quiesce backend and auxiliary IRQs
  -> recover cluster/reset domain
  -> refresh or isolate DMA group
  -> choose retry, fail, or quarantine
  -> if retry and quiesced: transfer the session lease to the new attempt/handoff owner
     and release only old-attempt resources after quiescence
  -> else if final and quiesced: release mappings/link/DCHS/power/session leases
  -> else: transfer every DMA-reachable resource and lease to quarantine
  -> publish job state and wake poll/fence waiters
  -> release hardware and kick the scheduler
```

Backend hooks may read status, stop a core, rebuild a descriptor, or prepare a
retry. They return decisions and hardware facts to the engine; they do not own
the common tail.

This is the right home for the current generation and absolute-deadline fields.
It also replaces the need for each path to remember DCHS release, CCU power
transfer, session-dispatch release, timeout cancellation, IOMMU refresh, and
scheduler wakeup separately.

### Quarantine owns what cannot safely be released

Quarantine is an owner, not merely a terminal enum. A quarantined activation or
task execution transfers its exact slot/generation identity, command or register
image, execution mappings, imported-buffer and scratch references, DMA-group or
domain references, power/cluster participation, and any session-dispatch lease
that still excludes successor work into a refcounted tombstone. No destructor
may free DMA-reachable storage merely because the userspace job has been failed.

The transition engine may signal the user-visible job after that transfer is
complete, but close, cancel, remove, and unbind must not bypass the tombstone.
Admission remains disabled for the affected session, core, cluster, or device as
appropriate. Resources become releasable only after a later positive stop/reset
and translation-isolation proof; otherwise the tombstone intentionally survives
until reboot. Debugfs counters must distinguish live, released-after-proof, and
reboot-only quarantines, and the removal gate must prove that no callback or
worker can reach freed driver state through a retained tombstone.

### Builder and sealed MPP image

Do this after the cluster and activation migrations. Split the current
`rk_mpp_reg_image` conceptually into:

- a mutable builder that accepts register writes, fd translations, offsets,
  RCB placement, and backend fixups; and
- a sealed image exposed as `const` to submission and readback code.

The seal operation is the only transition between them. It validates the final
codec selector and every address-like word against retained imports or
kernel-owned scratch. Any DCHS, CCU, RCB, or slice patch that must happen near
START is either represented as a kernel-owned late-patch capability consumed
inside `cluster_arm_and_start()`, or must occur before sealing. Raw request
fields and mutable register pointers must not reach backend submission.

## Target RGA owners

### Keep import identity separate from execution mapping

Treat `rk_rga_import` as a session capability. It owns:

- the immutable buffer type and identity;
- dma-buf or userptr provenance;
- retained dma-buf/pages and checked logical extents; and
- the reference that lets accepted requests outlive the ioctl and close race.

It should not directly own a single selected hardware device. Move each
device/domain attachment and IOVA into a refcounted `rk_rga_exec_map`. The map
is owned by one task execution, or by an explicitly cached map object keyed by
`(import, device, domain generation)` if measurements justify caching. Hardware
remove invalidates cached maps through their own registry without changing the
identity or pin lifetime of the import.

The 2026-08-06 USERPTR power-order fix completes the ownership half of this
target without introducing a new type: imports now retain only logical
identity/backing, and `rk_rga_job_mapping` owns every selected-core USERPTR or
DMA-BUF execution view. Mapping begins after core power-on and teardown finishes
before power-off. Extracting that state into `rk_rga_exec_map` remains a type
and retirement-engine cleanup, not a prerequisite for the corrected lifetime.

Do not hold `rga->import_lock` while pinning pages or building an IOMMU mapping.
Create the candidate privately, take the lock only to recheck removal and
publish it, then discard or retain the candidate. Add locked-memory accounting
or an explicit documented resource policy for long-term userptr pins before
calling that path production-ready.

### Preserve request and job, but make them narrow

> **Superseded 2026-12-23:** `rk_rga_request` is gone. Every submit brings its
> own tasks, so a request is only an ID and `CONFIG` keeps nothing.

`rk_rga_request` remains the configured, reusable session object. After a
successful configuration it should expose immutable accepted inputs; a
reconfiguration builds a replacement and swaps it under the session lock.

`rk_rga_job` remains one submitted request and owns:

- the session reference and whole-request result;
- task sequence and current task index;
- priority/synchronous behavior;
- acquire-set and release-fence result; and
- the link used by close to wait for every submitted request.

It should no longer own selected hardware, execution mappings, command memory,
active generation, IRQ snapshots, or per-task timing.

### `rk_rga_task_exec`: one task, one selected core, one retirement

Add a refcounted task-execution object, initially embedded in `rk_rga_job` and
reused only after it reaches `RECLAIMABLE`. `RETIRED` means that its result is
decided; it is not proof that delayed IRQ, timeout, fault, or acquire/copyback
work has dropped the object. Every asynchronous edge carries both an execution
reference and its monotonic generation cookie. The object owns:

- one validated task plan;
- eligible hardware mask and selected `rk_rga_hw` reference;
- every execution map and RGA2 MMU table for that task;
- command allocation and immutable emitted image;
- userptr device/CPU synchronization and copyback obligation;
- power reference, active generation, timeout deadline, IRQ/fault status and
  measured hardware time; and
- one transition from active through `RETIRED` to either `RECLAIMABLE` or
  `QUARANTINED`.

As with MPP, a retry or fallback is a new execution attempt and generation, not
reinitialization of a `RETIRED` object. The old attempt reaches `RECLAIMABLE`
only after its active slot, timers, callbacks, work items, and backend references
are gone. Generation wrap must be treated as an explicit drain/reinitialize
event rather than allowing an old asynchronous event to acquire a new attempt.

Change `rk_rga_hw::active_job` to `active_exec`. Then
`rk_rga_hw_finish_job_locked()`, `rk_rga_hw_recover_active()`, timeout, IOMMU
fault, session abort, and remove all claim and retire an execution. Only the
job orchestrator handles the result:

```text
execution retired successfully
  -> drain asynchronous references to RECLAIMABLE
  -> destroy execution resources
  -> advance current_task
  -> build/select/queue next execution

execution retired with failure
  -> drain asynchronous references to RECLAIMABLE or transfer to quarantine
  -> if reclaimable: destroy execution resources
     else: leave them owned by the quarantine tombstone
  -> complete whole job and signal release fence
```

The common engine therefore cannot forget multi-task advancement: it returns a
retired execution to exactly one job-level continuation rather than spelling
that continuation in IRQ and recovery paths.

The main migration anchors are `rk_rga_job_prepare_hw_mappings()`,
`rk_rga_job_emit_cmd()`, `rk_rga_hw_start()`,
`rk_rga_hw_finish_job_locked()`, `rk_rga_hw_recover_active()`,
`rk_rga_job_advance_task()`, and `rk_rga_job_clear_mappings()`.

### `rk_rga_acquire_set`: callback lifetime as an object

The existing callback protocol is currently sound but difficult to review
because waiter pointers, arrays, pending counts, queued-work state, and abort
flags live across the job. Put them in one acquire-set object which owns:

- fence references and callback records;
- the zero-crossing/pending count;
- the work item and its queued reference;
- the single cancellation/result transition; and
- the reference returned to the job when all fences are ready.

Callbacks refer to the acquire set, not directly to a broad job. Close and
cancel ask the set to resolve once, then the job consumes the result. This is a
containment refactor, not a reason to redesign the proven `xchg()` protocol.

### Validated task plan and command image

After task-execution ownership is stable, replace the raw `struct rga_req`
hand-off with an immutable `rk_rga_task_plan`. It contains normalized
wire/canvas rectangles, layouts, formats, exact buffer roles and extents,
feature approvals, rotation/mirror representation, eligible hardware mask, and
the backend profile derived by the validator that succeeded.

RGA2/RGA3 emitters accept only that plan plus execution maps. No emitter may
read a raw UAPI task or infer a feature from raw flags. Emission produces an
immutable command image owned by the task execution. This phase removes the
rotation and validator/emitter twin class after the lifetime refactor has made
the execution boundary explicit.

The plan and execution-map type must also preserve the known RGA2 staging
boundary. Each role records whether it is direct-mapped or staged, the original
and execution extents, copy-in requirements, copyback requirements, and the
owner of staging storage. This does not preselect the fix for the current 1 MiB
SWIOTLB segment limitation; it prevents that later fix from bypassing task
ownership or inventing a second teardown path.

### Publish and start is one linearized owner operation

Sealing an image is necessary but does not publish it to hardware. Each backend
gets one typed `publish_and_start()` owner operation with this contract:

1. mappings, power/cluster leases, and an immutable image are complete;
2. the exact object pointer and generation are installed in the active slot and
   the state becomes `PUBLISHED`;
3. IRQ ownership and the absolute watchdog for that generation are armed;
4. all coherent descriptor/command stores are ordered with the DMA barrier
   required by the architecture and backend;
5. the state becomes `RUNNING` before the doorbell so an immediate IRQ observes
   a runnable generation; and
6. the MMIO start/doorbell write is the final operation.

An error before the doorbell retires the published generation through the same
engine; no caller clears the slot or tears down mappings privately. Backends may
specialize the required DMA/MMIO barrier, but they may not expose a raw start
write to callers. Source audit must reject every RKVDEC/RKVENC/RGA START or
doorbell write outside these owner operations.

## One transition engine per active object

MPP activation and RGA task execution should follow the same rule even if they
do not share C code:

1. a small slot lock protects only pointer, generation, IRQ snapshot, and claim;
2. the winning trigger moves the object to `RETIRING`, while eligible concurrent
   triggers merge typed reason bits and immutable hardware snapshots;
3. a sleepable engine owns stop/reset/refresh and all slow teardown;
4. the engine publishes exactly one retry, final result, or quarantine; and
5. object destruction happens only after callbacks, worker references, and the
   active slot are gone.

The reason set is not first-writer-wins. While the engine drains IRQs and proves
quiescence, exact-generation adapters may add evidence. Before releasing any
resource or publishing a user result, the engine closes reason collection at a
documented snapshot point and applies one common policy:

| Evidence at the snapshot | Outcome precedence |
|---|---|
| stop, reset, or translation isolation is unproved | quarantine; dominates every user-visible result |
| IOMMU fault, fatal hardware error, or reset failure | hardware failure; dominates DONE, timeout, and cancellation |
| watchdog expiry without stronger evidence | timeout failure; dominates a later uncorroborated DONE |
| remove, shutdown, session abort, or explicit cancel | the corresponding terminal cancellation/removal result |
| clean DONE with none of the above | success |

A DONE snapshot captured before a cancellation claim may complete successfully;
the reverse ordering cancels. Encode that ordering in the slot claim sequence,
not wall-clock timestamps. Evidence arriving after the snapshot is diagnostic
unless it proves that DMA quiescence was falsely assumed, in which case it may
still escalate the object to quarantine but never downgrade a fault to success.
KUnit must exercise every pairwise trigger order, including DONE+ERROR,
DONE+timeout, timeout+fault, cancel+DONE, remove+IRQ, and fault+shutdown.

Triggers are adapters:

| Trigger | Adapter may do | Adapter must not do |
|---|---|---|
| hard IRQ | bounded claim/ack/status snapshot, wake thread | reset, free, signal, copy back, map/unmap |
| threaded IRQ | claim exact generation and submit completion reason | implement a private completion tail |
| timeout | claim only the deadline's generation | extend a restored deadline or retire a replacement |
| IOMMU fault | identify affected active generation(s), stage work | refresh under live DMA or guess the owning core |
| close/cancel | disable admission and request abort | free resources still owned by a slot/callback |
| remove/shutdown | detach admission, drain workers, request quarantine | bypass the transition engine because the device is leaving |

State transitions should be checked with `WARN_ON_ONCE()` and counters in
debug builds. They should not silently coerce an unexpected state into success.

## Locks follow the owners

Write a lock table next to the new internal object declarations and enforce it
with `lockdep_assert_held()` in owner methods. A workable hierarchy is:

| Lock class | Protects | Rules |
|---|---|---|
| service topology mutex | registries and membership publication | never held across pinning, DMA mapping, runtime PM, reset, or worker drain |
| scheduler/admission mutex | queued work, scan order, and session-dispatch lease transfer | never held across backend submit, transition-engine work, or waiter wakeup |
| session/job mutex | session-visible job registry, result, and whole-request sequencing | never acquired from a hardware IRQ adapter; hand state to the engine/orchestrator instead of nesting across waits |
| cluster transition mutex | CCU admission, group power, group recovery | only cluster methods take it; no ioctl parser or emitter does |
| DMA-group transition mutex | domain membership, refresh epoch, and isolation/quarantine result | never nests inside an import/map registry lock or live-DMA map construction |
| hardware run mutex | one core's sleepable start/retire operation | never substitutes for a cluster/reset-domain invariant |
| reset-domain mutex | reset-control operations and reset state | innermost sleepable leaf; no allocation or callbacks |
| active-slot spinlock | active pointer, generation, claim and status snapshot | bounded; no MMIO requiring clocks to stay live unless the IRQ-safe register lease is held |
| IRQ raw lock | a bounded registers-live/aux-MMIO lease | no allocation, callback, refcount destructor, or unbounded loop |
| acquire-set spinlock | callback records, pending zero-crossing, cancel/result claim | callbacks take only this lock; no job/session/hardware lock acquisition or destructor |
| import/map mutex | one import or cached-map registry | never held across page pinning or a whole candidate map build |

This table is a target to validate with lockdep, not permission to mechanically
nest every row. If hardware forces a reverse acquisition, change the object
API so one owner hands off state rather than adding an exception comment.
Write the actual partial-order edges beside the table, including which pairs are
deliberately non-nesting, and assign lockdep class keys to repeated per-core,
per-cluster, per-session, and per-acquire-set instances. Transition engines and
worker drains must assert that no scheduler, session, acquire-set, or import/map
lock is held before sleeping.

## Refactor sequence

Every step below is a sequence of small commits. Feature additions are frozen
from phase 1 until the ownership and hardware gates for phase 5 pass.

### Phase 0 — freeze a source-bound baseline

- Pin the exact 6.18 and mainline rewrite tips and prove the tracked driver,
  UAPI, ABI, Kconfig, and test manifests are byte-identical where intended.
- Record build, KUnit, boot, normal workload, reset-contention, recovery, and
  differential-oracle results separately. A known failure is acceptable only
  when it is deterministic, bounded, attributed, and outside the invariants the
  next phase will preserve. Intermittent silent corruption, unexplained DMA or
  IOMMU faults, an unproved stop, and an unbooted exact tip are blockers rather
  than acceptable red baselines.
- Generate inventories of every direct reset-control call, active-slot write,
  session-dispatch lease write, power-reference field, power transition, raw
  PM/clock operation, `power_count` write, IOMMU refresh/isolation call and raw
  backend operation, job lifecycle/outcome write and publication,
  IRQ/fault/watchdog snapshot write, watchdog-arm entry, activation-timing and
  terminal/admission-state write, MPP/RGA terminal entry, RGA task-advance
  call, execution-map owner/release primitive, command-buffer writer/release,
  raw start/doorbell or IRQ-ack write, and raw task emitter.
- Freeze the expected debug counters and event fields used by hardware gates.

Acceptance: the same immutable source archive reproduces both builds and every
known baseline result has an evidence path. Ordinarily, an exact source tip
must boot before Phase 1 and pass the red/green same-session H.26x loop plus the
solo RGA3 vpp and overlay-chain replays. On 2026-08-08 the operator explicitly
deferred install and reboot qualification, so Phase 1 source-only write funnels
and assertion-only contract checks could land provisionally after
mirrored-source identity, strict checkpatch, and the device-free gates. The
exact current tips pass the focused warning-fatal `normal`, `test-disabled`,
KASAN/fault-injection `memory`, and KCSAN/lockdep `race`
provider/rewrite-object/DTB builds; the 6.18 tip also produced a full inspected
`rewrite-debug` package set with no rewrite or frame-size warning. On
2026-08-08 the operator explicitly overrode the Phase 2 sequencing gate for
source-only construction work. The deferred boot, KUnit-runtime, and hardware
gates remain mandatory before qualification or any runtime behavior claim.
If either corruption persists, land and qualify its narrow fix before advancing
beyond provisional funnels.

### Phase 1 — create write funnels without changing behavior

- Wrap every MPP reset call in a reset-domain operation, even while the wrapper
  initially delegates to the current implementation.
- Put active-slot reads/writes behind typed helpers for both drivers.
- Put RKVDEC session-dispatch acquire/transfer/release behind one lease API.
- Put every hardware start write behind a temporary `publish_and_start()` funnel
  that records the active generation and performs the existing barrier/order.
- Put MPP power lease acquisition/release, IOMMU refresh/isolation, and RGA
  execution-map teardown behind singular APIs.
- Assert the existing run-lock contracts at active publication, hardware start,
  IOMMU refresh, and RGA backend-start funnels; warn if final MPP destruction
  inherits a published/listed/powered CCU lease.
- Freeze every terminal/admission-state, IRQ/fault/watchdog snapshot,
  activation-timing, outcome, and terminal-entry mutation. Do not put them
  behind a stateless job wrapper: introduce the real transition API only with a
  retained, generation-tagged activation/task-execution object that can define
  snapshot closure.
- When a real embedded-object view is introduced, add assertions that its old
  and new fields agree. Keep the assertions until the last old-field user is
  removed; do not create shadow fields solely to manufacture this check.

Acceptance: source-audit allowlists show no unreviewed direct writer outside
the current owning module/section. Qualification must then prove compiled
behavior and hardware counters unchanged. The source-only Phase 1 boundary
remains provisional until the deferred exact-tip boot and hardware gates pass.
The operator-authorized Phase 2 source work must retain that boundary explicitly
and may not be described as runtime qualification.

### Phase 2 — make MPP reset and cluster ownership real

1. Expand `rk_mpp_reset_domain` with members, state and epoch.
2. Construct `rk_mpp_cluster` during topology validation and attach cores,
   coordinator, reset domain and the derived per-member DMA relationships.
3. Replace `job->rkvdec_ccu_powered_cores[]` with a cluster power lease.
4. Move CCU arm/start, job-list/link ownership and group admission into cluster
   methods.
5. Move software reset, hardware self-reset classification, IOMMU refresh and
   quarantine into one cluster recovery result.
6. Make hard IRQ respect the IRQ-safe reset/register lease and leave all slow
   work to the thread.

Checkpoint 1 is present at `53a7fa1acbc0` / `ba8e11de18a8`: the stable
reset-domain registry, membership lifetime, single-target state/epoch, and
complete power-deassert/recovery-pulse methods are implemented. It is only the
single-target part of item 1. The existing hard-CCU multi-member pulse still
uses the contained backend leaves and publishes no domain epoch; migrating it
before cluster construction would permit interleaving or misstate the affected
topology.

Checkpoint 2 is present at `e854cacd64c21` / `130fb983eeaf3`: the service now
constructs a stable, read-only cluster membership view after reset/DMA/core
validation and retains it through hardware drain. This completes the
construction portion of item 2 only. At that checkpoint, existing list walks
and all admission, power, reset, IOMMU, abort, and recovery decisions remained
unchanged; it supplied the topology boundary consumed by checkpoint 3 below.

Checkpoint 3 is present at `e41bdb50a9ab7` / `1c91ffc853f7a`: force-stop keeps
the old participant selection and physical line order but performs it through
one cluster-validated reset-domain transaction and one epoch. Topology mismatch
refuses before any reset write; an injectable backend test proves success,
partial failure, balance, and exact order. Failure callbacks deliberately run
after the complete physical pulse and outside the innermost domain mutex.

Checkpoint 4 is present at `129a49a2bec96` / `f03e5cd9f44d3`: a refcounted
cluster lease replaces `job->rkvdec_ccu_powered_cores[]`, validates the
selected members' cluster backpointers, and moves unchanged to the next listed
job before the old owner retires. Final release preserves power-off-before-ref
drop order. Coordinator per-job power and all selection, admission, reset, and
IOMMU policy remain unchanged at that checkpoint; checkpoint 5 supplies the
mechanical CCU arm/START and running-list/link funnel.

Checkpoint 5 is present at `805a216a1e8d1` / `4cb7913f84669`: cluster
validation now precedes new soft/hard publication, and cluster methods own
every coordinator running-list add/remove, link relink, done/resend snapshot,
reset-participant collection, soft arm/START, and hard descriptor publication.
The existing recovery/run/spin lock nesting and exact watchdog/barrier/MMIO
order remain unchanged. Item 4's ownership funnel is complete except for group
admission policy, which deliberately stays with the later typed recovery
result.

Checkpoint 6A is present at `e99b3da2f3318` / `63bbb63bec44d`: every
single-core reset and idle-IOMMU-fault path returns a typed effect, epoch,
quiescence, and reuse decision. Reset success refreshes translations before
reuse; refresh failure closes admission and attempts terminal isolation; and
soft CCU reconnect MMIO occurs only for a reusable result. Hard-CCU group reset
is intentionally left for checkpoint 6B because its one epoch affects a
reference-pinned set of cores and possibly several DMA-group views.

Checkpoint 6B is present at `43fca8a3d80cf` / `91bac563e4a5d`: hard-CCU
group reset returns the same typed recovery contract, constructs a deduplicated
set from the already reference-pinned coordinator and core participants, and
refreshes each affected DMA group exactly once before permitting resend. Any
topology, reset, or refresh failure keeps reuse false and falls back to the
existing terminal-isolation cleanup. Descriptor admission is intentionally
unchanged.

Checkpoint 6C is present at `ab9f6e2d2023f` / `5890133da0c46`: each direct
core START publishes the current reset epoch and activation generation as an
IRQ-safe register lease; hard-CCU physical members publish the reset epoch
with generation zero because the coordinator chain owns their descriptors.
Reset and final register-power loss revoke the lease before MMIO becomes
unsafe. Hard IRQ snapshots and records only a live lease, and the threaded
handler rejects missing, consumed, reset-stale, or generation-stale status
before claiming the slot. RKVENC slice FIFO and wakeup work consequently run
after that check in the thread. This completes Phase 2 item 6 without creating
the retained activation or terminal-reason owner reserved for Phase 3.

Acceptance requires more than KUnit: repeat the reset-contention gate with both
cores resetting; normal single- and multi-stream decode; kill/close/reset
stress; timeout and IOMMU-fault injection; suspend refusal; unbind/rebind; and
clean ramoops/dmesg. `iommu_refresh_count` must agree with the reset effects the
new owner reports, including the paths that previously reset without refresh.

### Phase 3 — migrate MPP active lifetime and retirement

Checkpoint 3A is present at `7548afe6a8b1b` / `af89363ffa5ed`: the job now
embeds `rk_mpp_activation`, and the hardware allocator assigns its current
nonzero generation under `hw->lock`. The same object owns the absolute
watchdog deadline and explicit validity bit, so cancel/re-arm cannot extend an
attempt and `rk_mpp_hw` no longer carries a deadline mirror. The active and
timeout slots remain retained job pointers, and hard-CCU retry deliberately
replaces the embedded record in place to preserve pre-engine behavior. This is
a representation/ownership destination, not yet an authoritative lifecycle
state, retained attempt, or terminal transition engine.

Checkpoint 3B is present at `7b9a4fe4e3eb` / `8439e3abc142`: the scheduler's
split session/job dispatch booleans are gone. One pointer in the session names
the exact embedded activation while `srv->sched_lock` is held; acquire and
release are the only writers, a sibling release is a no-op, and final job
release refuses to free still-owned storage. The pointer carries no reference
and is never dereferenced. It deliberately survives in-place hard-CCU retry,
so it does not yet provide immutable generation retention or terminal state.

Checkpoint 3C is present at `a72abb9809fc` / `2ea836184b5f`: the retained
selected-core pointer moved from `rk_mpp_job` into `rk_mpp_activation` without
changing selection, refcount, queue, completion, abort, or destructor order.
`rk_mpp_job_select_hw()` and `rk_mpp_job_drop_hw()` remain the only
ref-changing writers; final destruction retains the same fallback put after
CCU/link teardown. In-place retry preserves the pointer. The still job-owned
`rkvdec_ccu` schema and its complete reader/writer surface are hard-frozen for
the later coherent CCU/link/power migration.

Checkpoint 3D is present at `e3a24baa7ee7` / `738f910e645b`: the active and
watchdog-target slots now store the exact embedded activation address. Each
non-NULL slot still owns one independent reference to the containing job;
active take transfers that reference, restore transfers it back, and timeout
replacement/cancel retains the old get/put balance. The timeout's copied
generation remains separate because in-place retry keeps the same activation
address while changing its generation and deadline. Existing terminal callers
remain job-shaped adapters, so this is not retained retirement or arbitration.

Checkpoint 3E is present at `969b91ce7d4b` / `8f67fb6fc7d9`: one
`rk_mpp_hw_claim_active_locked()` helper is the only production active-slot
detach. It validates exact activation identity and optional generation before
recording a trigger reason and moving `SLOTTED` to `CLAIMED`; a pending IOMMU
fault preserves its existing priority over IRQ, timeout, and CCU-done claims.
Restore moves the same activation back to `SLOTTED` without changing its
reference, generation, or deadline. Retry remains an in-place `SLOTTED`
generation replacement. The claim reason records the current winner; it does
not rank final errno values, delay session-abort publication, retain an old
attempt, or make `CLAIMED` equivalent to `RETIRED`.

Checkpoint 3F is present at `3e6d682519a02` / `e72aaf3244fbf`: the job owns
one embedded first activation, a `current_activation` pointer, and a retained
list of every attempt. A hard-CCU retry allocates a distinct successor and
atomically transfers current, dispatch, and active identity while holding the
existing recovery/run/session/scheduler/hardware lock chain. The predecessor
becomes `SUPERSEDED/RETRY_REPLACED`; its generation and deadline are frozen,
and stale timeout work keeps the containing job alive until its exact old
pointer/generation claim drains. Every committed activation owns one selected
hardware reference, which completion/destruction drops by walking all retained
storage. Supersession remains a logical pre-stop replacement, not a quiescence,
retirement, or reclaimability result.

Checkpoint 3G is present at `74c1b98def888` / `dd3a88cd5629`: each committed
hard-CCU retry predecessor copies the already successful group recovery and
later records the exact per-core recovery through a stack-local
pointer/generation token. A bare `SUPERSEDED` activation remains unreleasable;
only complete group/core evidence moves it to `RETIRED`. This is a narrow retry
predecessor proof, not general terminal retirement, quarantine, or resource
reclamation.

Checkpoint 3H is present at `1784358650e3c41abbd5154cbd1737da07d968de` /
`e71d368cc48374638eafbfdf1e9c6864cabbd118`: a nonempty active-claim token now
owns the exact containing-job reference detached from the active slot. Recovered
terminal paths store typed direct-core or hard-CCU group/core proof before
moving `CLAIMED` to `RETIRED` and releasing that reference. Exact restore
refusal instead transfers the reference and token generation to a
service-owned `QUARANTINED` tombstone, preserves distinct diagnostic/core/group
failure evidence, keeps resources and the RKVDEC dispatch lease, closes
selected-core and owned-CCU admission, blocks remove teardown, and survives
shutdown until reboot. Clean IRQ/`CCU_DONE` and pre-doorbell `START_FAILURE`
retain the Phase 3G legacy release boundary. This is not `RECLAIMABLE`, general
clean retirement, or final outcome arbitration.

Checkpoint 3I is present at `395644689db8f` / `38768c5cff419`: pre-doorbell
start rollback records `NOT_PUBLISHED`, accepted direct completion records
`IRQ_ACCEPTED` plus hardware status, and accepted descriptor completion records
`CCU_DONE_ACCEPTED` plus descriptor status before moving the exact claim to
immutable `RETIRED`. RKVDEC `BUS_IDLE` checked/status fields are advisory
observations only. Recovered-terminal proof remains a separate closure route;
identity mismatch quarantines rather than accepting a foreign finisher, and no
legacy `CLAIMED` release remains. AV1 untrusted-stop failure intentionally
keeps the activation `SLOTTED` with active ownership for remove/shutdown retry.
This checkpoint does not drain resources, make `RETIRED` reclaimable, or
arbitrate the public job outcome.

Checkpoint 3J is present at
`7481df21ca2b1481a3c4b4d222e3ebed28692544` /
`4a632e00c4cd729cb7aa473686bed3ccd2bb271c`: each activation has a base
reference bias, and every dereference-capable external owner carries a typed
`{activation, generation}` reference paired with its containing-job reference.
Active, timeout, claim, retry, and quarantine paths use paired get/clone,
move, and put semantics. Pre-publication retry refusal leaves the predecessor
active and puts the unpublished successor pair; successful A→B publication
moves the predecessor pair through the retry token, and later finish refusal
transfers that exact pair to quarantine. Current,
dispatch, and activation-list identities remain borrowed. The base bias is not
released early, backend resources remain job-shaped, and this checkpoint adds
neither resource drain nor `RECLAIMABLE`.

Phase 3 is complete at `77b60c9250ccccd8aa77c4b4426b7921e870a03d` /
`0a645ea1df04225661e9611174abe3ca1451b07f`. One activation-owned resource
record now contains the CCU, link-table, DCHS, cluster-power, and timing leases
for exactly one attempt. Hard-CCU retry moves that complete record to the
successor while holding the coordinator and selected-core locks; the
predecessor becomes `HANDED_OFF` rather than retaining a partial lease.
Terminal reasons and their results are accumulated and resolved by a stable
priority policy, so pairwise arrival order cannot change the public result.
One completion tail finalizes that policy, drains resources, releases the exact
selected-core and session-dispatch identities, and is the sole successful
`DONE` publisher. Reclaim takes the session lock before the scheduler lock,
requires retirement, drained or handed-off resources, no external activation
references, no selected core, and no dispatch ownership, then drops the list
and base bias; embedded storage stays in the job and allocated retry storage is
freed. Quarantine retains its references and resources by construction.

1. Embed and initialize `rk_mpp_activation` in the current job.
2. Move generation, absolute deadline, selected hardware, and exact
   session-dispatch identity into it. CCU/DCHS/link and power ownership remain
   later coherent migrations.
3. **Implemented by checkpoint 3D.** Change the hardware active and timeout
   slots from job to activation together, keeping adapter helpers for old
   callers and preserving both independent containing-job references.
4. **Implemented.** IRQ, timeout, fault, abort, close, remove and shutdown route
   through one reasoned claim owner. Terminal reasons accumulate with an
   explicit stable priority, and the selected result is independent of arrival
   order.
5. **Fresh retry storage implemented by checkpoint 3F; predecessor retirement
   proof implemented by checkpoint 3G; recovered-terminal proof and
   restore-refusal quarantine implemented by checkpoint 3H; exact clean
   terminal observation implemented by checkpoint 3I; typed external
   activation/job lifetime pairs implemented by checkpoint 3J; final drain and
   reclaim implemented by the Phase 3 completion checkpoint.** Attempt-bounded
   resources move coherently on retry, terminal drain precedes
   `RECLAIMABLE`, and the base bias/list membership are released only after all
   external owners have drained.
6. **Implemented.** Duplicate successful terminal tails are gone; the source
   audit proves every active completion reaches the central engine and that it
   alone publishes `DONE`.

Design the activation for rkvdec2 retry and group recovery from the beginning;
do not prove a simplified type on rkvenc2 and then add bypass fields for CCU.

Acceptance: generation-replacement and pairwise reason-arbitration KUnit tests,
DCHS and slice cases, CCU retry tests, session-dispatch abort/reset races,
fault/timeout/abort races under KASAN+KCSAN+lockdep, and hardware recovery with
no job/power/import/callback counter leak. Forced stop/reset failure must retain
the expected tombstone and dispatch lease rather than reporting a false leak-free
success.

<a id="phase-4"></a>

### Phase 4 — split RGA task execution from the whole job

**Source-complete at the 2026-08-11 checkpoint.**

1. **Implemented.** Embed `rk_rga_task_exec` and move selected hardware, mappings, MMU table,
   command allocation, userptr sync state, timing, generation and IRQ status.
2. **Implemented.** Give every async edge an execution reference plus generation cookie and add
   the `RETIRED` to `RECLAIMABLE` drain boundary.
3. **Implemented.** Change the hardware slot to a typed execution reference.
4. **Implemented.** Make one retirement engine destroy or quarantine the execution and return
   one result to the job orchestrator.
5. **Implemented.** Let only the orchestrator advance `current_task`, create retries/fallbacks,
   complete the job, and
   signal the release fence.
6. **Implemented.** Import capabilities are split from device/domain execution
   maps, and mapping work no longer runs under the global import lock.
7. **Implemented as an ownership model.** Direct and staged execution-map and
   copy-owner states are explicit. The RGA2 1 MiB staging algorithm remains a
   separate feature gate and was not smuggled into this refactor.
8. **Implemented.** Encapsulate acquire callbacks in `rk_rga_acquire_set`
   without changing their zero-crossing protocol.

The direct/staged model records copy-in/copyback ownership without yet selecting
the RGA2 1 MiB staging implementation.

Acceptance: multi-task success and every-task-position failure through IRQ,
timeout, fault, cancel, close and unbind; RGA3-to-RGA2 fallback; userptr
head/tail copyback; mapping failure at each allocation point; acquire abort at
each callback-arming point; immediate IRQ after doorbell; delayed old-generation
IRQ/timeout/fault after a successor starts; and zero live map/pin/fence/job
counters after each run. Quarantine-injection cases instead require an exact,
accounted tombstone whose resources remain pinned until isolation proof or reboot.

### Phase 5 — make validation and emission one-way

- **Implemented.** Introduce the MPP builder/seal boundary and reject every post-seal write.
- **Implemented.** Introduce `rk_rga_task_plan`; convert one measured copy/scale/convert profile
  end to end before broad feature families.
- **Implemented.** Convert emitters by semantic family and delete raw-task access as each family
  moves.
- **Implemented.** Replace the temporary start funnels with owner-specific MPP activation and RGA
  execution `publish_and_start()` operations.
- **Implemented for source and device-free evidence.** Preserve independently
  specified golden command/register expectations, add an immutable-plan replay
  check, and require byte-identical tracked sources across the two forward-port
  bases. The real output-artifact differential remains a runtime qualification
  gate rather than a claim inferred from source identity.

Acceptance: no MPP backend receives a mutable register image; no RGA emitter
receives `struct rga_req`; source audit rejects both regressions. The open
byte-exact FBC/AFBC and real-hardware geometry questions remain hardware gates,
not conclusions inferred from a new type. Immediate-completion injection must
prove an IRQ cannot observe an unpublished image, unarmed timeout, or stale slot.

### Phase 6 — split files and rationalize tests

Only now split translation units by the owners that actually emerged. Move the
embedded KUnit blocks in pure code-motion commits and verify unchanged named
case manifests and source-audit signal counts. Then remove shadow fields,
temporary adapters, duplicate helpers, stale lock comments, and consumer-named
tests that exercise the same normalized recipe.

Use the as-built ownership boundaries rather than introducing a new generic
framework. The initial split should approximately isolate:

- MPP UAPI/job construction, imports, activation lifetime, cluster/reset/DMA
  recovery, RKVENC2, RKVDEC2/CCU, AV1/VSI, and diagnostics;
- RGA UAPI/session/request handling, imports and execution mappings, immutable
  task planning, execution/retirement, scheduling/fences, RGA2 emission, RGA3
  emission, PM/recovery, and diagnostics; and
- KUnit suites in test translation units matching the production owner they
  exercise.

The first commits are code motion only. They must preserve symbol behavior,
the 112-MPP/155-RGA named manifest, ownership and fixture-debt signal counts,
warning-fatal object builds, and the exact-tip runtime baseline recorded before
the move. Backend-specific semantics should remain explicit: file size alone
is not a reason to manufacture one broad abstraction over MPP, RGA2, and RGA3.

This phase is intentionally later than the retrospective's counterfactual
“split tests first” advice. In a fresh rewrite, early separation is cheaper. In
this existing 40,000-plus-line implementation, a large move before the object
boundaries settle would increase conflicts and obscure the ownership diffs the
refactor is meant to review.

### Phase 7 — qualify before resuming feature work

Run the complete production-readiness ladder in
[`rewrite-validation-plan.md`](rewrite-validation-plan.md): both kernel bases,
KUnit, public-ABI conformance, differential pixels/bitstreams, recovery matrix,
hostile lifecycle tests, KASAN/KCSAN/lockdep, performance, and soak. Keep AV1
DMA-retirement, hard CCU, gated-clock MMIO, and byte-exact compressed-layout
questions explicitly gated until board evidence closes them.

## Post-Phase-5 architecture assessment and improvement queue

The Phase 1–5 direction is sound. Do not replace it with another wholesale
rewrite. The logical-job/physical-attempt split, typed asynchronous references,
generation checks, central retirement, immutable recipes, separate result
storage, and fail-closed quarantine address the failure classes that motivated
this work. Future changes should reduce exceptions to those rules rather than
reintroducing manager-owned lifetime or parallel terminal tails.

Preserve these invariants:

- one logical MPP job may create several non-overlapping physical activations;
- one logical RGA request may create several non-overlapping task executions;
- IRQ, timeout, fault, cancel, close, and removal converge on one retirement
  policy for the exact attempt;
- generation rejects an event from a predecessor but never substitutes for a
  reference or terminal proof;
- MPP images and RGA plans become immutable before ownership publication and
  START, while hardware observations use separate result storage;
- unproved DMA stop retains mappings, command storage, power, references, and
  admission exclusion in quarantine; and
- reset domains, DMA groups, and CCU clusters remain distinct physical
  relationships even when a cluster operation composes them.

### Priority and decision order

| Priority | Improvement | Decision boundary |
|----------|-------------|-------------------|
| 1 | Qualify the exact boundary-hardening tips before changing their architecture | Establish a board-backed regression baseline; this is a checkpoint, not permission to inherit results across later changes. |
| 2 | Complete Phase 6 source/test separation | Pure code motion along the owners that now exist; no behavior or generic-framework redesign. |
| 3 | Complete MPP cluster authority | Required remaining ownership work: admission, coordinator power, descriptor membership, recovery composition, and quarantine scope. |
| 4 | Normalize activation/execution allocation and references | Optional simplification after the split; adopt only if it materially reduces the proof surface without weakening fail-closed behavior. |
| 5 | Separate an MPP logical register plan from each activation's device-specific image | Larger scheduling/mapping redesign; require a demonstrated affinity, recovery, or throughput benefit. |
| 6 | Restore parallel unflagged RGA task batches | Compatibility/performance feature; require paired evidence that per-request serialization matters. |

### Exact-tip checkpoint before Phase 6

Before code motion or another ownership change, package, install, and boot the
exact current tips. (On 2026-12-17 and 2026-12-28 the then current tips passed KUnit,
lockdep under KASAN, conformance and the librga comparison; the rest is open.)
Require every KUnit case in the manifest, a fatal-free lockdep
interval, terminal-reason and old-generation event permutations, acquisition
failpoints, fallback/copyback, retirement/quarantine balance, and the byte-exact
MPP/RGA artifact differential. Record source/package identity, counters, logs,
and the still-open sanitizer/media/recovery boundary.

Freeze that record as the before/after oracle for Phase 6. The checkpoint does
not replace the complete Phase 7 production ladder; it prevents a later code
move or ownership change from being compared only with an older pre-refactor
boot.

### Complete the MPP cluster control plane

`rk_mpp_cluster` is currently a stable topology and operation funnel, while
the coordinator's `ccu_recovery_lock` remains the provisional transition lock.
Coordinator register power remains per-job, and the stable CCU list node
remains in `rk_mpp_job` even though the current activation owns the matching
descriptor resources. Finish the migration with one cluster-level admission
and operation state machine:

```text
AVAILABLE -> RUNNING -> RECOVERING -> AVAILABLE
                                  \-> QUARANTINED
            \-> REMOVING
```

The cluster should own:

- admission while recovery, suspend, quarantine, or member removal is active;
- coordinator and exact member-core power as one refcounted run lease;
- descriptor admission, link membership, and the continuous arm-to-START
  critical section;
- a recovery generation plus the exact affected-member and DMA-group view;
- composition of reset-domain effect with DMA refresh or terminal isolation;
  and
- member-, coordinator-, or cluster-scoped quarantine publication and refusal.

Do not merge the reset domain or DMA groups into the cluster. A cluster run or
recovery method composes their typed results while each owner continues to
describe its own physical relationship. An activation should ultimately hold
one cluster run lease instead of coordinating member power, coordinator power,
descriptor/list membership, and recovery locks through separate conventions.

Acceptance requires that callers request cluster operations rather than walk
siblings or take coordinator locks directly; one failed recovery cannot
re-admit any affected member without reset effect plus translation refresh or
isolation proof; and the existing soft/hard-CCU retry, abort, remove, suspend,
and quarantine matrices remain green.

### Consider uniform independently allocated attempts

Both drivers embed the first physical attempt in the logical job and allocate
successors separately. That made the ownership migration incremental, but it
also leaves two storage policies. Typed references retain both an attempt and
its containing job. Both drivers keep every attempt until whole-job release, which
avoids eager-free races among lockless final puts; until 2026-12-22 MPP reclaimed
earlier, under the session and scheduler locks.

After the source split and cluster work, evaluate allocating every activation
and task execution independently:

- each attempt has one conventional refcount and release callback;
- it holds the containing-job reference required by delayed callbacks;
- the job owns one explicit attempt reference and drops it only after terminal
  retirement and handoff;
- active, IRQ, timeout, fault, retry, and quarantine owners clone or move the
  same typed attempt reference; and
- the RKVDEC session dispatch lease becomes an owning typed ticket rather than
  a borrowed activation pointer protected by final-release refusal.

The intended benefit is uniform destruction: remove embedded-versus-successor
branches, list/base bias, `refcount != 1` conventions, and special eager-reclaim
checks. This is not an urgent correctness fix. Keep the current model if the
replacement needs sleeping finalizers, introduces an ownership cycle without a
singular break point, or increases the number of terminal transitions. Prove
allocation-failure, concurrent-final-put, retry/fallback, quarantine, and job
destruction behavior before accepting the change.

### Consider activation-owned MPP image materialization

The current normal fd-backed MPP path chooses hardware, creates device-specific
DMA mappings, patches IOVAs, and seals the job image before scheduler dispatch,
while the activation owns the selected physical run. A cleaner but larger
future split would be:

```text
logical job
  -> immutable register plan + buffer identities/binding recipes

physical activation
  -> selected core + device/domain mappings
  -> materialized sealed register image
  -> hardware run and result
```

That model would allow normal jobs to select a core at dispatch, make mapping
and command-image lifetime match the activation, and make a cross-core retry
materialize a fresh device-correct image instead of relying on early affinity.
Explicit-IOVA mode remains deliberately affinity-pinned: its retained mapping
provenance constrains the eligible device and is not made portable by a new
type.

Do not undertake this change for aesthetic symmetry. First measure whether
early core binding causes material head-of-line delay, mapping churn, or
recovery complexity. Preserve one-way validation by sealing each materialized
image before backend validation/publication, retain a device-independent
golden plan for differential tests, and compare dispatch fairness, mapping
counters, pixels/bitstreams, and failure behavior against the current model.

### Restore the RGA sequential/independent batch distinction only with evidence

The current RGA rewrite serializes every task in one userspace request. This is
safe for dependencies and matches the major FFmpeg/GStreamer/ordinary IM2D
calling shapes, but it does not distinguish an unflagged independent Task-API
batch from `IM_JOB_FLAGS_EXEC_SEQUENTIAL`. If paired hardware measurements show
a relevant loss, preserve the current parent ownership while changing only the
scheduling shape:

- a sequential request retains the current `current_task` orchestrator;
- an unflagged request creates independently schedulable child task
  executions, each with its own selected core, mappings, command image,
  generation, and retirement;
- the parent owns the aggregate result, cancellation generation, child count,
  and one release fence;
- first failure closes new child admission, while already-active children
  still drain or quarantine through the common retirement engine; and
- the parent signals only after every child is terminal and all required
  copyback is visible.

This must not restore global request lookup or give children independent final
fence/close/remove tails. Require a paired single-request versus separate-async
measurement with output hashes, per-core counters, release-fence timing, and
DDR-bandwidth context before deciding the extra state is justified.

### Non-goals and sequencing guardrails

- Do not add another rewrite layer or broad global manager around the new
  owners.
- Do not infer that MPP, RGA2, and RGA3 need one backend abstraction merely
  because their current translation units are large.
- Do not merge reset, power, CCU, and IOMMU topology into one false object;
  compose their results in the operation owner.
- Do not add an execution-mapping cache before performance evidence and a
  device/domain-generation invalidation contract exist.
- Do not make quarantine reclaimable merely to clear counters. A later reaper
  may release resources only after positive reset/stop, callback drain, and
  translation-isolation proof.
- Do not carry the exact-tip checkpoint across Phase 6, cluster changes,
  lifetime normalization, late MPP materialization, or parallel RGA batches;
  each accepted change re-runs its affected gates.

Recommended order: record the exact-tip runtime checkpoint; perform Phase 6 as
pure code motion; complete cluster authority; decide whether uniform attempt
allocation actually reduces proof complexity; then let measured scheduling and
performance evidence decide activation-owned MPP images and parallel unflagged
RGA batches. Run the full Phase 7 ladder after the required architecture work,
and qualify any optional improvement against the last accepted baseline rather
than treating source clarity as inherited hardware evidence.

## Source-audit rules worth making mechanical

Extend the existing source audit so these become build/repository failures:

- MPP `reset_control_*` outside the reset-domain implementation;
- MPP CCU member walks or coordinator `run_lock` outside cluster code, and
  cluster-power-lease fields outside typed lease helpers;
- MPP active-slot assignment outside activation helpers;
- MPP session-dispatch lease mutation outside scheduler/activation helpers;
- MPP reset success followed by re-admission without a recorded refresh,
  power-cycle proof, or isolation outcome;
- writes through an MPP sealed-image pointer;
- MPP or RGA start/doorbell MMIO outside `publish_and_start()`;
- active-object state, terminal-reason, or generation mutation outside slot and
  transition helpers;
- RGA active-slot assignment outside task-execution helpers;
- RGA execution mapping or command cleanup from the whole-job destructor;
- activation or task-execution reinitialization before `RECLAIMABLE`;
- teardown of DMA-reachable mappings, commands, imports, power, or dispatch
  leases from a quarantined object without a stop/isolation proof;
- RGA `current_task++` outside the job orchestrator;
- an RGA emitter accepting `struct rga_req` or reading raw request flags; and
- fence callbacks pointing directly at a broad job after acquire-set migration.

Text search is not a formal proof, but it is an inexpensive guard against the
exact missed-twin class. Keep the allowlist small enough that a reviewer can
read every exception.

## Latent-risk map

> **Update 2026-12-30:** the second column is a record of 2026-08-01. Phases 2 to 5 have
> closed the source gaps it names for IOMMU refresh, cluster power, retry and quarantine
> ownership, and RGA task recovery, and pinned user memory has a limit for the whole service.
> The defects known today are in the
> [2026-12-20 critique](../../findings/2026-12-20-rewrite-driver-critique-recovery-ownership-rule-duplication.md).

| Risk area | Evidence boundary on 2026-08-01 | Owner that should absorb it | Gate before moving on |
|---|---|---|---|
| sibling reset/deassert and gated-register MMIO | measured wedge fixed by domain lock; hard-IRQ architecture remains a residual concern | reset domain + cluster + IRQ-safe register lease | repeated two-core reset contention and UART/ramoops-clean recovery |
| decoder self-reset and missing IOMMU refresh twins | hardware semantics measured; five software reset paths found without refresh; exact restore need remains hardware-sensitive | cluster recovery + DMA group reset effect | counters correlate reset effects to refresh/isolation; post-error decode remains correct |
| CCU/DCHS power and retirement twins | several fixed call-site omissions; member-core group power now has one refcounted lease, but that lease and coordinator power still attach to legacy jobs | cluster power lease + activation | soft/hard CCU retry/abort/remove matrix, DCHS multi-core stress |
| same-session RKVDEC overlap | ordered overlap still corrupted kernel #8; current narrow fix holds a session token through hardware retirement | session pointer now names exact current activation storage and follows a fresh hard-CCU retry successor; quarantine ownership remains later | exact-tip H.26x red/green loop, reset-session race, and independent-session dual-core proof |
| post-validation MPP register writes | RCB instance fixed; recurrence is structurally possible while image stays mutable | sealed image owned by activation | source gate: no post-seal writer; byte-exact oracle |
| RGA multi-task recovery | one omission fixed by a common helper; current job still mixes task and request lifetime | task execution + job orchestrator | fail each task position through every terminal trigger |
| coherent command publication before START | source defect fixed with an RGA `dma_wmb()`; runtime causality for current corruption remains open | activation/execution `publish_and_start()` | immediate-IRQ injection plus exact-tip RGA3 vpp/overlay red-green replay |
| retry, delayed callback, and quarantine ABA | Phase 3F gives retry a distinct retained address and freezes predecessor identity, but terminal tails still lack typed retirement/quarantine ownership | closure result + retirement engine + quarantine tombstone | delayed old-attempt event matrix and forced unproved-stop retention |
| RGA userptr import serialization and pin budget | source-inspected global-lock window and missing locked-memory accounting | import capability + execution/cached map | concurrent import/release/remove stress and resource-limit tests |
| RGA2 large-segment staging | 1 MiB system-heap mapping exceeds the current SWIOTLB segment policy; implementation remains open | direct/staged execution map owned by task execution | copy-in/copyback fault matrix and exact pixels without a second teardown path |
| RGA validator/emitter geometry or feature mismatch | multiple twin fixes; three compressed-layout questions still need hardware | immutable validated task plan | golden commands plus real small/rotated/compressed pixel cases |
| acquire-fence close/cancel lifetime | current protocol reviewed clean but spans many fields and contexts | acquire set | callback-arm failure matrix, close/cancel/KCSAN stress |

## The first patch stack

A practical first series should stop before touching RGA validation or broad
file layout:

1. add generated writer/terminal/start/dispatch-lease inventories and baseline
   evidence pins, including the exact-tip booted red/green gates;
2. introduce MPP reset-domain operation wrappers with no behavior change;
3. expand the reset-domain object and migrate every direct reset writer;
4. construct cluster membership and expose read-only topology diagnostics;
5. introduce a refcounted cluster power lease and remove the job's powered-core
   array;
6. funnel CCU arm/START and running-list/link ownership through cluster
   methods without changing admission;
7. return reset effects and require DMA-group refresh/isolation before
   re-admission;
8. add the IRQ-safe reset/register epoch check;
9. funnel the existing session-dispatch token and every START write through
   typed owner helpers;
10. embed `rk_mpp_activation` and move generation/deadline/lease state;
11. convert the active slot, reason arbitration, and terminal triggers;
11. add fresh-attempt retry, `RECLAIMABLE`, and quarantine tombstones;
12. consolidate retirement and remove the old paths;
13. run and record the full MPP object/refcount plus board recovery gate; and
14. only then start the analogous RGA task-execution series.

Each numbered item may need several commits, but no commit should combine a
new object, a behavior fix, and broad code motion. When migration exposes a
latent defect, first add a reproducing test or counter, land the narrow fix,
then resume the ownership move. That keeps `git bisect` capable of distinguishing
an architecture regression from a newly discovered pre-existing bug.

## Definition of done

The ownership refactor is complete when all of these are true:

- every shared MPP reset, CCU power, recovery, IOMMU refresh, and quarantine
  transition has one object owner;
- every RKVDEC scheduler dispatch holds exactly one typed session lease until
  safe retirement or transfers it to quarantine;
- each MPP hardware slot contains one activation, and every terminal trigger
  reaches its single transition engine;
- each RGA hardware slot contains one task execution, while the job owns only
  whole-request sequencing, result, and fences;
- each retry/fallback creates a fresh monotonic attempt, and no activation or
  execution storage is reused before `RECLAIMABLE`;
- terminal reasons use the documented merge/snapshot/precedence policy, with no
  clean result able to hide stronger fault evidence;
- unproved stop/isolation transfers all DMA-reachable resources to an accounted
  quarantine tombstone instead of freeing them;
- buffer identity/pinning is independent of a selected RGA device mapping;
- RGA execution maps structurally represent direct versus staged ownership and
  copy-in/copyback obligations;
- no RGA global registry lock is held across page pinning or map construction;
- MPP submission consumes a sealed image and RGA emission consumes a validated
  plan;
- every backend publishes the exact active generation and complete image through
  one barrier-correct `publish_and_start()` operation before its doorbell;
- source-audit rules reject direct writers and raw-representation leaks;
- temporary mirror fields and adapters are gone;
- both rewrite branches remain mechanically replayed and byte-compared; and
- the complete hardware validation plan passes with no unexplained reset,
  mapping, power, callback, job, or fence counter delta.

This does not claim that better objects can replace hardware evidence. Their
value is narrower and important: they reduce the number of places where a
future hardware discovery or recovery fix must be applied from many similar
paths to one responsible owner.
