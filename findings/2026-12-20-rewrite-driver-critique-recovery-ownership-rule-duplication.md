# Rewrite driver critique: input handling holds up; recovery, ownership bookkeeping and duplicated RGA rules are the weak parts

> Scope: clean-room rewrite MPP and RGA drivers (status track 4), production
> code only, plus the kernel changes outside the two driver directories that
> the drivers depend on
> Source: `rk3588-rewrite-6.18@ab169b790c70305eecf5dc3a2bf00d25be0299ea` on
> `v6.18.68@a3c82e3f4eda` — `drivers/video/rockchip/mpp-rewrite/mpp_rewrite.c`,
> `drivers/video/rockchip/rga-rewrite/rga_rewrite.c`, and the branch diff
> against `v6.18.68` under `drivers/iommu/` and `include/`. Anchors are
> function names with an approximate line at that commit.
> Date: 2026-12-20
> Trust: SOURCE-INSPECTED for every register row marked *rechecked*; a row
> marked *reported* was found by one review pass and not rechecked;
> INFERRED for consequences drawn from the code; HYPOTHESIS where a row says
> so; DESIGN for the follow-up. Nothing was built, booted or run for this
> finding.

> **Updated 2026-12-22 by** [the second review](2026-12-22-rewrite-bug-hunt-fixes-and-ownership-subtraction.md):
> M2, M6, M8, M11, M12, R3, R4, R9 and R10 are fixed, R8 in part, and M13 is
> withdrawn. The text below describes the drivers at `ab169b790c70`.
> **Updated 2026-12-23 by** [the third review](2026-12-23-rewrite-third-review-iotlb-and-overlay-placement.md):
> M10 is fixed and R15 in part.
> **Updated 2026-12-23 by** [the reduction](2026-12-23-rewrite-drivers-reduced-vm-checked.md):
> R12 is fixed and R5 in part.
> **Gate, updated 2026-12-30:** `recovery-stress`
> [passed on 2026-12-20](2026-12-17-rewrite-rga2-scattered-userptr-fuzz-crashes-board.md#opt-in-stages-on-p7e7d-cad24),
> and a release configuration
> [booted on 2026-12-28](2026-12-28-rewrite-6-18-alpha-first-board-boot-production-conformance.md),
> with KUnit still built in. Corrupt-stream decode has not run.

## Result

Six review passes read all of the production code in both drivers (about 17,400
lines of MPP and 16,500 lines of RGA outside the embedded KUnit regions). None
found a user-triggerable memory-safety defect in the drivers' own logic. The
weaknesses are elsewhere, and they are structural:

1. **Recovery fails into hangs and permanent loss, not errors.** The policy
   "never release under unproven DMA" is implemented as unbounded waits and a
   quarantine with no exit. None of it has executed on hardware.
2. **The ownership model carries more state than it enforces.** Several
   fields, states and reference counts are written but never read, or restate
   another fact, and the one structural race found sits inside that machinery.
3. **RGA encodes each request rule several times.** Validators and emitters
   each re-decode the raw request. Five mismatches of the kind that broke
   librga rotation in December are still in the source.
4. **Two headline claims are overstated.** The drivers are not built on public
   kernel interfaces alone, and they are not smaller than the vendor code they
   replace.
5. **The tests check the model more than the driver.** KUnit asserts internal
   state; every defect found in December came from real userspace or the
   fuzzer.
6. **Hostile-client limits are missing.** Neither driver bounds what one
   opener can retain.

The [consolidation plan](../kernel-drivers/docs/rewrite-consolidation-plan.md)
proposes the response: exercise recovery on the board before changing it, make
every failure end in an error, then remove duplicated rules and unread state.

## What holds up

These were looked for specifically and came up clean:

- Size, offset and span arithmetic on user-supplied values is overflow-checked
  in both drivers.
- RGA bounds every plane extent against the import size, and the RGA2
  page-table fill checks capacity on every write.
- Import, job and fence reference counts balance on the error paths traced.
- Release-fence fds are installed only after the copy to userspace succeeds,
  and the acquire-fence arm/cancel protocol is exactly-once.
- MPP frees its IRQs explicitly before devres frees the hardware object, and
  flushes fault work after unpublishing.
- The MPP fd-to-IOVA table has no raw register word that can carry an arbitrary
  base address.
  *Corrected 2026-12-30: not true for the encoder. The driver accepted a start
  mode in which the encoder takes its registers from memory, where the driver
  cannot check addresses. Both lines
  [refuse it now](2026-12-30-kernel-lines-on-6-18-71-and-7-4.md#the-encoder-fix).*

## 1. Recovery fails into hangs and permanent loss

| Behaviour | Anchor | Evidence |
|---|---|---|
| AV1 takes terminal isolation after every abnormal terminal, including a reset that succeeded. `recovery_failed` is only ever set true. | `rk_mpp_hw_stop_active()` (~:18420), `rk_mpp_hw_handle_reset_failure()` (~:17119), the AV1 match entry's `reset_requires_terminal_isolation` | Rechecked. Whether an ordinary corrupt stream raises the AV1 error bits on hardware is unmeasured. |
| The service-wide quarantine list only grows, and `rk_mpp_hw_remove()` retries every second while it is non-empty. One quarantine on any core therefore blocks the unbind of every MPP device. | `rk_mpp_activation_claim_quarantine()` (~:18809), `rk_mpp_activation_retry_quarantine()` (~:19338), `rk_mpp_hw_remove()` (~:26069) | Rechecked. |
| Probe unwind, remove and shutdown contain retry-forever `msleep(1000)` loops: five in MPP and six in RGA. | `rk_mpp_hw_probe()`, `rk_mpp_hw_remove()`, `rk_mpp_hw_shutdown()`, `rk_rga_session_abort_hw_jobs()`, `rk_rga_hw_shutdown()` | Two MPP loops rechecked; the counts are reported. |
| A failed RGA recovery reset parks the execution as a tombstone and never completes the job. A synchronous caller waits uninterruptibly. | `rk_rga_task_exec_retire_engine()` (~:5404), `rk_rga_job_queue_and_wait()` (~:26742) | The uninterruptible wait is rechecked; the tombstone path is reported. |
| An invariant failure is handled as `WARN_ON_ONCE` then `return false`, which leaks the job or leaves a poll that never wakes. After the first warning, later leaks are silent. | `rk_mpp_job_complete()`, `rk_rga_job_free()` (~:6361) | Reported; the pattern is visible throughout. |

The validation plan already says of this machinery that
[none of it has run](../kernel-drivers/docs/rewrite-validation-plan.md#4-fault-injection-recovery-matrix-net-new-highest-value).
That is still true: the
[green conformance run](2026-12-17-rewrite-6-18-68-kasan-conformance-passes.md)
moved no timeout, fault or quarantine counter, and `recovery-stress` has not
run. The largest and most intricate part of the MPP driver is the least
exercised.

## 2. The ownership model is heavier than what it enforces

- **Lock and counter inventory.** MPP declares 17 lock fields (ten mutexes,
  four spinlocks, three raw spinlocks) and 67 atomic or reference-count
  fields.
- **Write-only state (rechecked).** `quarantine_ref_count`,
  `quarantine_generation`, `activation->final_result`, the reset-domain
  `pulse`, `refusal`, `overlap`, `last_core_id` and `last_error` fields, and
  `hw->suspended` are assigned in production code and never read.
- **States with no distinct behaviour (reported).**
  `RK_MPP_ACTIVATION_RESOURCES_QUARANTINED` and
  `RK_MPP_ACTIVATION_CLOSURE_QUARANTINED` are assigned and never compared.
  `RK_MPP_RESET_DOMAIN_QUARANTINED` is tested and never assigned.
- **A reference count that is not a lifetime.** `activation->refs` never frees
  at zero. Its only effect is the early `kfree` of a hard-CCU retry
  predecessor in `rk_mpp_activation_try_reclaim()`. That is where the
  structural race sits: `rk_mpp_activation_ref_put()` (~:16573) drops its
  reference and then passes the activation to `try_reclaim`, which dereferences
  it. The ordering is rechecked; the interleaving that frees it in between is a
  HYPOTHESIS and needs a retried hard-CCU job.
- **The same holds in RGA (reported).** Every `rk_rga_task_exec_ref` also holds
  a job reference and execution storage is freed only with the job, so
  `exec->refs` never controls lifetime.
- **Three counts of one fact.** Runtime-PM usage, `power_count` and
  `regs_live_count` all record "this core is powered". Clock enable and reset
  deassert run in `rk_mpp_hw_power_on()` (~:18124) on every power-on, outside
  the runtime-PM callbacks; the comment there explains that the unconditional
  deassert is what needed a reset-domain lock and a contention counter.
- **The terminal tail is hand-expanded (reported).** The review counted 21
  `rk_mpp_hw_restore_or_quarantine()` call sites, 12 `finish_terminal` and 12
  `stop_and_recover`. Two divergences are reported:
  `rk_mpp_rkvenc2_thread()` drains interrupt status after recovery may have
  drained power, and the RKVDEC2 submit error path lacks the hard-IRQ drain the
  other two backends have.
- **Hard CCU concentrates the cost.** The device tree selects soft CCU
  (`rockchip,ccu-mode = <1>`), and
  [hard CCU has no hardware result](../kernel-drivers/iommu/docs/rewrite-hard-ccu-finding.md).
  Retry successor activations, retry tokens, group closure records and the
  cluster power lease exist for hard CCU, and three register rows below (M6,
  M10, M14) are hard-CCU only.

## 3. RGA encodes each request rule several times

`rk_rga_task_plan_copy_semantics()` (~:23355) copies 31 raw request fields into
the plan, and the emitters decode them again. The review counted 12 to 13
production call sites of `rk_rga_img_layout()`, four decoders of the rotate
fields, and four passes of validation for a single task. The mismatches that
follow are the predictable result:

| Mismatch | Anchor | Evidence |
|---|---|---|
| A bilinear downscale of 16x or more passes the scale gate and is refused at emit (for example 1280 to 80). | `rk_rga2_check_scale_axis()` (~:22905) against `rk_rga2_scale_factor()` (~:24165) | Rechecked. |
| The RGB565 dither-flag exemption added by `3e378a24c358` reaches only the plain blit path. ROP, quantize, alpha-bitmap and OSD demand an exact flag word. | `rk_rga2_dither_flags_allowed()` (~:9585) against `rk_rga2_validate_rop()`, `_quantize()`, `_alpha_bitmap()`, `_osd()` | Rechecked on the kernel side. Whether librga sends that flag on those paths is unverified. |
| A 10-bit source crop is accepted on the format's `x_div`, while the emitter's byte offset `x * 10 / 8` is exact only for multiples of four. | `rk_rga2_validate_image()` (~:22880) against `rk_rga2_image_offsets()` (~:23915) | Emitter arithmetic rechecked; the `x_div` value of two is reported; the pixel effect is a HYPOTHESIS. |
| In-place ROP with a 90-degree rotate tests overlap on the wire rectangle, not the canvas rectangle the engine writes. | `rk_rga2_rop_bitblt_allowed()` (~:9637) | Reported. |
| The rotate nibbles are OR-ed on RGA2 and XOR-ed on RGA3, so one encoding gives a mirror on one core and identity on the other. Both validators accept it. | `rk_rga2_decode_transform()` (~:9401) against `rk_rga3_rotate_flags()` (~:9090) | Reported. Inherited from the vendor decoders. |

Memory safety is not at stake here, because mappings are sized from the layout
and not from a validator verdict. The cost is wrong refusals and wrong pixels
returned with success.

## 4. Two headline claims are overstated

**"Every kernel-facing interface is public."** The branch carries, outside the
two driver directories:

- 562 added lines in `drivers/iommu/rockchip-iommu.c`, with ten exported
  `rockchip_iommu_*` hooks, of which the rewrite calls three (restore, and
  setting and synchronising the fault handler);
- eight exported `vsi_iommu_*` hooks in `drivers/iommu/vsi-iommu.c`, of which
  the rewrite calls seven;
- `iommu_dma_get_iova_domain()`, added to `drivers/iommu/dma-iommu.c`, which
  hands out the DMA layer's private IOVA allocator.

That is eleven non-public entry points the rewrite calls. The forward port on
the same branch uses the rest.

RGA uses the last one to allocate IOVA by hand and call `iommu_map_sg()` on the
domain the DMA API owns (`rk_rga_iommu_iovad()` ~:2710,
`rk_rga_alloc_iommu_iova()` ~:2750). It also includes `linux/dma-map-ops.h`,
calls `arch_sync_dma_for_*`, and writes `dev->bus_dma_limit`
(`rk_rga_set_iommu_dma_limit()` ~:2474). MPP attaches its own isolation domain
to a group the DMA API owns (reported, ~:17319). The 2026-11-22 rebase hit one
conflict on each kernel line, and both were in `rockchip-iommu.c`, which is
where this coupling lives.

**Lower maintenance cost through smaller, clearer code.**

| | Rewrite production lines | Forward-port copy on the rewrite branch, RK3588-relevant | Maintained forward port `rk3588-video-6.18@a19115942524` | Mainline driver for the same block |
|---|---|---|---|---|
| MPP | 17,402 | 16,630 | 17,633 | 10,936 (`rkvdec`, different ABI) |
| RGA | 16,465 | 21,090 | 22,431 | 3,147 (`rga`, different ABI, narrower features) |

MPP production code was 12,546 lines on 2026-08-07 and 16,910 on 2026-08-11:
the ownership refactor added 4,364 lines in four days without adding a
feature. The
[size accounting](../kernel-drivers/docs/rewrite-drivers.md#size-accounting-at-the-2026-12-20-tip)
has the full history and a split of where the lines are.

The rewrite also carries 21,713 lines of embedded KUnit and a 6,509-line
regular-expression source auditor whose baseline of about 2,300 rows is
re-pinned on every driver commit.

The rewrite keeps the vendor ABI as well, in which userspace supplies register
images. MPP translation bounds the base address of each buffer
(`rk_mpp_import_iova_at_offset()` ~:4020, `rk_mpp_find_iova_import_locked()`
~:4068) but not the extent the engine will touch, which the picture geometry
decides. The driver already bounds extent for RCB and AV1 AFBC buffers. Whether
an under-sized picture buffer is contained by the IOMMU is unmeasured.

## 5. The tests check the model more than the driver

- The MPP suite never calls the ioctl entry point and assigns internal fields
  directly about 370 times. The two suites hold about 4,700 assertions, most
  on internal state.
- On first execution, all seventeen failures were stale fixtures and none was
  a driver defect
  ([first-execution finding](2026-11-23-rewrite-kunit-first-execution-fixture-repair-and-case-audit.md)).
- Every defect found in December came from running real userspace or the
  fuzzer: the
  [clip gate](2026-12-15-rewrite-rga-clip-gate-rejected-librga-rotate-and-fill.md),
  the
  [direct-fd preflight](2026-12-16-rewrite-rga-direct-fd-preflight-rejected-preswapped-rotate.md)
  and the
  [RGA2 base fetch](2026-12-17-rewrite-rga2-scattered-userptr-fuzz-crashes-board.md).
- KUnit hooks change production control flow: `rk_rga_job_current_exec()`
  (~:1524) substitutes fixture storage for a missing execution, and
  `rk_rga_emitter_require_plan()` (~:23510) rebuilds a plan that production
  treats as immutable. Every board run so far used the KUnit-enabled debug
  kernel, so the release configuration has not booted at this tip.
- `rk_rga2_prepare_img_mmu()` (~:6025) returns before installing the sink
  guards when no plane needs the RGA2 MMU, so physically contiguous buffers run
  unguarded.
- `rk_mpp_av1_afbc_required_span()` (~:23313) raises `WARN_ONCE` from the
  validation ioctl when its two header-size models disagree. Its comment says
  two reviewers reached opposite conclusions and a board run should decide.

## 6. Hostile-client limits are missing

- MPP increments `session->active_job_count` in
  `rk_mpp_job_queue_current_locked()` (~:16251) and never compares it to a
  limit. Jobs stay retained until they are reaped.
- RGA has no bound on requests, imports or in-flight asynchronous jobs per
  opener (reported; `ABI.rst` records that there is no quota).
- The RGA user-memory pin budget is one service-wide counter
  (`rk_rga_charge_userptr_pages()` ~:1895, reported), so one opener's pins
  count against every other opener.
- No per-session allocation uses `__GFP_ACCOUNT` (reported).
- RGA pins every user buffer with `FOLL_WRITE | FOLL_LONGTERM`
  (`rk_rga_import_userptr()` ~:27593, rechecked). The vendor driver pins a
  legacy source read-only, so a read-only source mapping that works there fails
  here.

On this board both device nodes are `root:video 0660` with an ACL.

## Defect register

"Phase" refers to the
[consolidation plan](../kernel-drivers/docs/rewrite-consolidation-plan.md#phases).

| ID | Anchor | Defect | Evidence | Phase |
|---|---|---|---|---|
| M1 | `rk_mpp_hw_stop_active()` | AV1 is isolated for the rest of the boot after any abnormal terminal | Rechecked; hardware reach unmeasured | 1, 2 |
| M2 | `rk_mpp_hw_remove()` | One quarantine blocks every MPP unbind | Fixed in `507e184024bc` / `daa37009535d`: tests only devices sharing the owner's cluster or IOMMU group | 2 |
| M3 | probe unwind, remove, shutdown | Retry-forever loops (five) | Two rechecked | 2 |
| M4 | `rk_mpp_job_queue_current_locked()` | No bound on retained jobs per session | Rechecked | 2 |
| M5 | `rk_mpp_av1_afbc_required_span()` | `WARN_ONCE` reachable from the validation ioctl | Fixed in `1197604321b6` / `dd79c1db9003`: a one-time info message | 2 |
| M6 | `rk_mpp_activation_ref_put()` | Activation dereferenced after its reference is dropped; hard CCU only | Fixed in `507e184024bc` / `daa37009535d`: the reclaim step is deleted; attempts are freed with the job | 2 or 4 |
| M7 | `rk_mpp_import_iova_at_offset()` | Translation bounds the base, not the extent | Rechecked; effect HYPOTHESIS | 1 |
| M8 | activation, reset domain, `rk_mpp_hw` | Write-only fields and unobservable states | Fixed in `507e184024bc` / `daa37009535d`: the fields and two of the states are deleted | 4 |
| M9 | `rk_mpp_job_complete()` | The DONE debug event is recorded after the selected core is released, so it names no core | Fixed in `1197604321b6` / `dd79c1db9003`: recorded while the core is held | 2 |
| M10 | `rk_mpp_cluster_rebuild_locked()` | Coordinator and reset domain are cleared and refilled under `hw_lock` while readers hold other locks; hard CCU only | Fixed in `a9d3ac5bc556` / `41f574e8b421`: built first and published once. Not hard CCU only: every member shares the pointers | 4 |
| M11 | `rk_mpp_rkvenc2_thread()` | Interrupt status drained after recovery may have gated the clocks | Fixed in `507e184024bc` / `daa37009535d`: status is drained only when the core was not reset | 2 |
| M12 | `rk_mpp_execute_jobs()` | Commands executed during batch collection run again when the syscall restarts | Fixed in `507e184024bc` / `daa37009535d`: such an ioctl returns `-EINTR` | 2 |
| M13 | `rk_mpp_trans_fd_to_iova()` | Late errors leave the new mappings on the session | Withdrawn 2026-12-22: the mappings are the session's import cache, as `ABI.rst` documents and the vendor driver does | 2 |
| M14 | `rk_mpp_cluster_start_ccu_job()`, `rk_mpp_rkvdec2_restart_ccu_job()` | Stale core-work mask against the power lease; a failed trylock aborts every dependent; hard CCU only | Reported; HYPOTHESIS | 4 |
| R1 | `rk_rga2_check_scale_axis()` | Bilinear downscale of 16x or more accepted, then refused at emit | Fixed in `1197604321b6` / `dd79c1db9003`: the gate applies the emitter's limit | 3 |
| R2 | `rk_rga2_dither_flags_allowed()` | RGB565 dither exemption covers one path of five | Fixed in `1197604321b6` / `dd79c1db9003` on the kernel side; librga's use of the bit on those paths is still unverified | 3 |
| R3 | `rk_rga2_validate_image()` | 10-bit source crop alignment disagrees with the emitter | Fixed in `ddf0d6815450` / `9d24fab1e724`: RGA2 refuses a start that is not a multiple of four | 3 |
| R4 | `rk_rga2_rop_bitblt_allowed()` | In-place ROP with rotate checks the wrong rectangle | Fixed in `ddf0d6815450` / `9d24fab1e724`: tests the canvas rectangle | 3 |
| R5 | `rk_rga2_decode_transform()` | Rotate decode differs between RGA2 and RGA3 | One decoder since `81015bc04741` / `fb63eeb3ad54`; the two engines still differ in what a mirror given in both nibbles means (D5) | 3 |
| R6 | `rk_rga_import_userptr()` | Every user buffer is pinned for write | Rechecked | 2 |
| R7 | `rk_rga_charge_userptr_pages()` | Service-wide pin budget; no per-opener limits | Reported | 2 |
| R8 | `rk_rga_job_queue_and_wait()` | Uninterruptible wait on a job a failed reset never completes | Partly fixed in `ddf0d6815450` / `9d24fab1e724`: a fatal signal ends the wait; the job itself is still not completed | 1, 2 |
| R9 | `rk_rga_job_queue_on_hw()` | Dispatch runs after the only hardware reference was handed to the job; also at the requeue and reroute sites | Fixed in `ddf0d6815450` / `9d24fab1e724`: the dispatcher holds its own reference | 2 |
| R10 | `rk_rga_ioctl_blit()` | The kernel-owned acquire fd is closed before an interruptible wait, so a restarted syscall sees a closed or reused fd | Fixed in `ddf0d6815450` / `9d24fab1e724`: returns `-EINTR` once an fd was closed | 2 |
| R11 | `rk_rga2_prepare_img_mmu()` | Sink guards skipped for contiguous buffers | Rechecked | 2 |
| R12 | `rk_rga_job_current_exec()`, `rk_rga_emitter_require_plan()` | KUnit hooks alter production control flow | Fixed in `60665303421b` / `c9ee983c60db` and `1b53cb5768b8` / `5c8d8f9882f7`: fixtures build jobs the way the driver does | 5 |
| R13 | `rk_rga_hw_suspend()`, MPP suspend | Suspend returns `-EBUSY` instead of quiescing | Reported | 2 |
| R14 | `rk_rga_alloc_iommu_iova()` | IOVA path depends on DMA-layer internals | Rechecked | 5 |
| R15 | RGA3 and RGA2 CSC mode, packed 4:2:2 offsets | `yuv2rgb_mode` and packed 4:2:2 evenness are not validated | Evenness fixed in `b573acf08150` / `76154c22f404` for packed 4:2:2 on both core types; the CSC mode is still not validated | 3 |

## Boundary

- This is a reading of one commit. Nothing was compiled, booted or run, and no
  register row has a reproducer.
- A row marked *reported* rests on one review pass. Treat it as a lead, not a
  defect, until the function is read again or the behaviour is observed.
- No row here establishes hardware behaviour. In particular the AV1 isolation
  consequence, the 10-bit crop pixel effect and the translation-extent question
  each need a board measurement.
- The mainline branch was not read separately. Its driver files are recorded as
  byte-identical to the 6.18 tip in
  [source-tree pins](../docs/source-trees.md); the IOMMU provider differs by
  context.
- The KUnit regions were sampled for character, not reviewed.
- Performance was not assessed. No paired release-configuration measurement
  against the forward port exists.
- The review did not look at `ABI.rst` for completeness or at device-tree
  bindings.

## Verification gate

The smallest results that would move this finding, in order:

1. Run the existing `recovery-stress` stage and a corrupt-stream decode per
   codec on the booted `rewrite-debug` kernel, and record for M1, M2 and R8
   whether the predicted behaviour appears.
2. Boot a release-configuration build of the same tip and rerun conformance,
   which closes the R12 gap and gives the first paired performance figure.
3. Read each *reported* row's function again and mark it rechecked or
   withdrawn.

The reproducer for M7, and any program that demonstrates M4 or R7, belongs in
the private `rock-5b-security` repository; record only the outcome here.
