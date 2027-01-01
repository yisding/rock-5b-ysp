# Multi-core decode: the scheduling problem

Why running the RK3588's **two** VDPU381 decoder cores at once is hard, where a
scheduler could live, what the kernel already does elsewhere, and what the CCU's
hard/soft modes actually mean for the mainline V4L2 model. This is the analytical
companion to [mainline-rkvdec-v4l2.md](../../../kernel-versions/docs/mainline-rkvdec-v4l2.md) (read that
first) and complements the **vendor** stack's already-solved multi-core treatment
in [how-the-drivers-work.md § 7](../../docs/how-the-drivers-work.md).

> **Anchors & provenance.** `file:line` for the V4L2 side resolve against the
> **mainline** tree (`rk3588-rewrite-mainline`, `drivers/media/v4l2-core/`,
> `.../rockchip/rkvdec/`). CCU claims come from the **vendor** tree
> (`rockchip-linux/kernel`, `develop-6.1`,
> `drivers/video/rockchip/mpp/mpp_rkvdec2*.c`). Web-sourced claims (the Collabora
> series, mailing-list direction) are cited in § 8; where something is **inferred**
> rather than read, it says so.

> **Corrected 2026-12-28.** Earlier versions said that neither CCU mode handles
> dependencies between frames, and that one stream therefore stays on one core.
> That was wrong. It came from tracing only the driver's dispatch code; the
> dependency handling is in the decoder's own registers. The vendor stack does
> overlap frames of one stream on both cores. §§ 3 and 7–10 now say so.

---

## 1. The problem, in one paragraph

The RK3588 has two identical VDPU381 cores. Running them in parallel is blocked by
**three** layered things, not one: (a) the V4L2 **mem2mem framework** is a
single-execution-unit scheduler, (b) the **ABI** constraint that you must not
expose one `/dev/videoN` per core, and (c) the **decoder-specific** fact that
frames within a stream depend on each other (the DPB), so overlapping two frames
of one stream needs a cross-core reference handshake. The hardware has one
(§ 7); mainline does not use it. The uAPI is *not* the blocker — the stateless request API
is agnostic to core count.

---

## 2. mem2mem is a single-execution-unit scheduler

**In plain terms.** The framework every V4L2 codec is built on can only ever have
**one** job running per device. It time-multiplexes many open contexts through a
single execution slot.

**Under the hood.** `struct v4l2_m2m_dev` holds a **single** `curr_ctx` pointer
(`v4l2-mem2mem.c:96`), not a pool. That pointer does triple duty:
1. **the busy gate** — `v4l2_m2m_try_run` bails `if (curr_ctx != NULL)` (`:257`),
   so at most one `device_run()` is outstanding;
2. **the IRQ back-reference** — drivers call `v4l2_m2m_get_curr_priv()` in their
   IRQ to learn who just finished (rkvdec does exactly this);
3. **the completion assertion** — `_v4l2_m2m_job_finish` requires
   `curr_ctx == m2m_ctx`, then sets `curr_ctx = NULL` (`:469-482`).

Everything else (`__v4l2_m2m_try_queue` `:293`, `schedule_next_job` `:448`,
`suspend` `:544`) keys off those. There is no core index, no slot count, no pool
anywhere in the framework. **To use N cores today, a driver must instantiate N
separate `v4l2_m2m_dev`s** — which is precisely the per-node ABI you don't want.

---

## 3. The load-bearing constraint: one job per stream, N streams in parallel

mem2mem will not run two jobs from the same context concurrently, and without
extra synchronization it would be unsafe to: frame N references frame N−1 via
the DPB. Jobs from *different* contexts are independent. This is a limit of the
framework, not of the silicon: the VDPU381 can hold back a reference read until
the other core has written the data (§ 7).

The framework already enforces one-job-per-context (a ctx carries `TRANS_QUEUED`,
`__v4l2_m2m_try_queue` refuses to re-queue it, `schedule_next_job` re-queues only
after completion). So `job_queue` holds at most one entry per context, and pulling
N distinct head entries yields N distinct contexts — **intra-stream ordering is
preserved for free.** Within the current framework this fixes the scope:
**parallelism is across sessions, not across frames of one session.**
Cross-session covers multiple decode instances, transcode and tabs. Overlapping
frames of one session additionally needs the CCU handshake and a mem2mem change
that lets a context's next job start early (§ 8). Parallelism *inside* a frame
(tiles/WPP) needs codec-aware dependency tracking that doesn't belong in a
generic scheduler.

The data path is already ready for this: references resolve by timestamp against
the shared CAPTURE queue, and CAPTURE buffers are device-global DMABUFs
([mainline-rkvdec-v4l2.md § 6c](../../../kernel-versions/docs/mainline-rkvdec-v4l2.md)).

---

## 4. Design space: where could the scheduler live?

Three options, in increasing invasiveness:

1. **In the driver, behind one node** — the driver keeps a free-core list and
   multiplexes; framework stays single-slot. *This is what ships in mainline
   today* (amphion does it; see § 5).
2. **In the mem2mem framework** — grow it a pool of slots. Most general (every
   multi-core driver benefits) but touches a load-bearing file.
3. **In userspace / a separate uAPI** — what Rockchip's downstream MPP does
   (`mpp_service` chardev load-balances across cores, non-V4L2). Mainline rejects
   this direction.

### The framework-slot sketch (option 2)

A strict superset at `num_slots == 1`:
- `curr_ctx` → `curr_ctx[N]`, add `num_slots`, `num_running`; ctx gains `cur_slot`.
- `try_run` becomes a fill-free-slots loop, and **`list_del`s the ctx on dispatch**
  (today the running ctx stays on `job_queue`; a slot loop would re-pick it).
- `_v4l2_m2m_job_finish` clears the ctx's slot via `cur_slot` (O(1)).
- new `v4l2_m2m_get_curr_priv_by_slot(dev, slot)` for **per-core IRQs** (the one
  genuinely new API — each core raises its own IRQ and needs core→ctx).
- `device_run(priv)` keeps its signature; the driver reads `cur_slot` to know
  which core to program.

### `job_ready` is *not* where core-selection goes

`job_ready(priv)` (`v4l2-mem2mem.c:361`, optional) is a **queue-time, core-
independent** gate: "does this stream have a runnable job?" (e.g. vim2m needs
`translen` buffers; wave5 walks a state machine). Core-selection is a **different,
dispatch-time** question: "can this stream run on *this core*?" — a `(ctx, core)`
predicate. Folding a slot arg into `job_ready` conflates two questions at two call
sites. If affinity ever matters (heterogeneous cores, per-core SRAM/IOMMU), add a
*separate* optional `job_eligible_on(priv, slot)`. But note it turns dispatch into
bipartite matching → head-of-line blocking + starvation policy. For **identical**
cores (RK3588) you omit it entirely and FIFO fairness holds — which is the whole
reason v1 should scope to identical cores.

---

## 5. Prior art: other multi-core schedulers in the kernel

The kernel has several "dispatch work across N hardware units" schedulers. Ordered
by closeness to this problem:

| Subsystem | Execution units | Dependencies? | Lesson |
|---|---|---|---|
| **DRM GPU scheduler** (`drivers/gpu/drm/scheduler/`) | `drm_gpu_scheduler` per engine; entity = context | **yes — dma_fence** | closest analog: `drm_sched_pick_best` load-balances across identical engines; fences model exactly the DPB dependency |
| **blk-mq** (`block/blk-mq.c`) | `blk_mq_hw_ctx`, `nr_hw_queues` | no | poster child of HW multi-queue; pluggable I/O schedulers = separate mechanism from policy |
| **crypto engine / QAT** | `crypto_engine` per unit; QAT rings | no | accelerator precedent; some drivers = one engine per queue (the N-single-slot workaround) |
| **dmaengine** (`drivers/dma/`) | `dma_chan` | no | the "own a unit" model — allocate a channel for the duration |
| **NIC multi-queue** (XPS/RSS) | TX/RX queues | no | pure identical-queue load-balance; affinity for locality |
| **padata** (`kernel/padata.c`) | CPUs | ordering only | parallelize then **re-serialize outputs to submission order** |

Takeaways for mem2mem: (1) **`drm_sched` already solves parallel-engines-with-
dependencies** — it's the one framework whose model maps 1:1 (engine=core,
entity=context, fence=DPB reference); (2) everyone separates **dispatch mechanism
from fairness policy** (blk-mq schedulers, `pick_best`, padata's serial stage) —
don't bake policy into `try_run`; (3) only `drm_sched` models per-stream ordering
as first-class, because everything else has independent work.

---

## 6. Amphion — the one in-tree multi-core-behind-one-node precedent

`drivers/media/platform/amphion/` genuinely schedules across same-type cores in
kernel, behind single dec/enc nodes: `vpu_dev` holds a `cores` list; each
`vpu_core` is a separate platform device; `vpu_core_find_proper_by_type()` picks
the **least-loaded** core; only two video nodes are ever registered. This is the
exact shape rkvdec wants. Caveat: amphion is **stateful** (firmware owns the DPB),
so it sidesteps the stateless dependency problem in-kernel. MediaTek vcodec also
dispatches across units, but they're **heterogeneous** LAT/CORE pipeline stages
(one node, subdev-per-stage, `vdec_msg_queue` handoff), not identical cores.

---

## 7. The CCU and its hard/soft modes

The RK3588 decoder has a real hardware coordinator, the **CCU** (Central Control
Unit, TRM v1.0 § 5.6.5 "VDPU381 CCU configuration flow", p. 676) — sitting in
front of the two cores. Two separate jobs are easy to conflate:

- **Reference handshake.** One core waits for reference data the other core has
  not written yet. Both modes use it.
- **Dispatch.** Something chooses which core gets the next frame. This is the
  only thing the mode changes.

There are **two modes**, the vendor's own enum, selected by the
`rockchip,ccu-mode` device-tree property (default = soft):

| Mode | Vendor enum | Who runs the dispatch loop |
|---|---|---|
| **Soft** | `RKVDEC2_CCU_TASK_SOFT` (`<1>`) | **software** (driver kthread) |
| **Hard** | `RKVDEC2_CCU_TASK_HARD` (`<2>`) | **the CCU hardware**, autonomously |

Grounded in the vendor source (`mpp_rkvdec2.c:1748-1757`, `1959-1972`;
`mpp_rkvdec2_link.c`):

- **SOFT** (`rkvdec2_soft_ccu_worker`/`_enqueue`/`_dequeue`): a kthread dequeues a
  task and *software* assigns it to an idle core and programs registers. The CCU
  is still on: the driver sets `RKVDEC_CCU_BIT_WORK_EN` and puts it in what the
  TRM calls "Cpu ctrl mode" (`SWREG16`, p. 535; hard is "Ccu auto ctrl mode").
- **HARD** (`rkvdec2_hard_ccu_enqueue`, `mpp_rkvdec2_link.c:2540`): the driver
  builds a **task table in memory**, hands its address to the CCU
  (`writel(task->table->iova, ... RKVDEC_CCU_CFG_ADDR_BASE)`), sets a **core
  bitmask** (`work_mode`, `RKVDEC_CCU_CORE_WORK_BASE`), flips each core to "control
  by ccu" (`RKVDEC_LINK_BIT_CCU_WORK_MODE`), and the CCU **autonomously** fetches
  and dispatches, raising one `rkvdec2_hard_ccu_irq` on completion. This is a
  hardware scheduler / linked-command-buffer engine (the same "link" mechanism
  whose register region surfaces in mainline vdpu383).

**So SOFT/HARD is exactly the "who owns the scheduling loop" axis** — confirmed in
silicon: SOFT = CPU owns dispatch (maps onto mem2mem); HARD = CCU owns dispatch
(mem2mem demoted to a submission queue, the blk-mq shape).

> **Traced (§ 7a): SOFT and HARD have the *same parallelism model*, differing only
> in the dispatch loop.** Both dispatch a **whole-frame task to one idle core**;
> two cores run two frames at once. SOFT: `rkvdec2_get_idle_core`
> (`mpp_rkvdec2_link.c:2041`) scans a `core_idle` bitmap, then
> `rkvdec2_soft_ccu_enqueue` (`:1976`) programs that one core. HARD:
> `rkvdec2_hard_ccu_prepare` (`:2435`) builds a per-task command **table** whose
> `tb_reg_next` field chains it into a hardware-walkable **linked list**;
> `rkvdec2_hard_ccu_enqueue` (`:2540`) hands the head IOVA to the CCU
> (`RKVDEC_CCU_CFG_ADDR_BASE`), sets the core-participation mask, and the CCU
> **autonomously** dispatches each linked task to an idle core (one IRQ per task,
> `ADD_MODE` to append). **Neither mode splits a frame across cores.** At most two
> *whole* tasks run at once (the "only 2 cores … break early" comment in
> `rkvdec2_hard_ccu_dequeue`, `:2366`). The driver's queues have no
> reference-ordering logic in either mode because the hardware does that part;
> see the next section. So HARD is **CPU-offload / autopilot dispatch, not a new
> capability** over SOFT.

### The cross-core reference handshake

Two frames of one stream can be decoded at the same time, one per core, even
though the second references the first. The evidence:

- **Registers** (TRM Part 1, pp. 470, 475–476). Each core reports how far its
  reconstructed pixels and motion vectors have got, with a safety margin
  (`SWREG27_CORE_SAFE_PIXELS`). `SWREG28_MULTIPLY_CORE_CTRL` says how a waiting
  core matches a reference to the frame producing it: by address or by picture
  order count, within a stream identified by `sw_film_idx`. `SWREG13` bit 1
  controls the timeout for "multicore pu/colmv offset req". The TRM lists these
  fields but never describes the mechanism in prose, so the reading is
  `INFERRED` from them and from the next three points.
- **Vendor kernel** (`SOURCE-INSPECTED`). In both modes the driver writes the
  session index into `sw_film_idx` (`rkvdec2_set_core_info`) and disables that
  request timeout. `rkvdec2_soft_ccu_worker` gives the oldest pending task to
  any idle core without asking whether its session is already running.
- **Vendor userspace** (`SOURCE-INSPECTED`). MPP `b0bfe6b0` gives each frame its
  own row buffers because "we have multi-frame running on different cores in one
  decoder session which enable fast mode". `fast_parse` is on by default and
  queues three tasks. VP9 on RK3588 is the exception at our MPP pin `a8b19653`.
- **Independent measurement** (`REPORTED`, not reproduced here). With SOFT-style
  dispatch and the CCU handshake on mainline, one 4K stream went from 130 to
  227 fps for HEVC and from 67 to 121 fps for H.264, bit-exact
  ([Arun Iyengar, 2026-11-14](https://ratatoskr.run/linux-media/2026/08/17392375/t)).

The handshake only pairs a consumer with a producer that has **already
started**. Starting frame N+1 while frame N is still queued corrupts output, as
our rewrite showed
([dispatch-race finding](../../../findings/2026-08-07-rewrite-mpp-same-session-dual-core-dispatch-race.md)).

What each stack does with one stream today:

| Stack | Cores used by one stream | Frames overlap? |
|---|---|---|
| Vendor MPP driver and our forward port, `fast_parse` on | both | yes |
| Our rewrite as published, since `8fdb00c973403` | both, taking turns | no: one dispatched decode job per session |
| Our refactored rewrite, in no package yet | both | yes, [exact on the board](../../../findings/2026-12-31-refactored-rewrite-drivers-first-board-run.md#overlapping-frames) |
| Mainline multicore series (§ 8) | one at a time | no: one job per context |

The rewrite serializes because corruption persisted after start order was
fixed. With the limit in place the repeat-decode gate
[passed all six December board runs](../../../findings/2026-08-07-rewrite-mpp-same-session-dual-core-dispatch-race.md#board-results-with-serialization).
The limit is a gap in the rewrite's use of the handshake, not evidence that the
hardware lacks it. The throughput
the rewrite gives up on a single stream has not been measured on our board.

A likely cause is known now. The rewrite maps each buffer once per *core*, so
the two cores see the same reference frame at two different addresses. The
handshake finds the producer of a reference by its address, so the reading core
finds none and runs ahead. Rockchip's driver maps every buffer through core 0 and
does not have the problem. The refactored driver maps a buffer once for both
cores, and the limit is gone there
([finding](../../../findings/2026-12-29-rewrite-drivers-split-and-refactored.md)).
Whether that is the whole cause, and what a single stream gains, only the board
can show.

### The two facts that decide the strategy

1. **Even Rockchip defaults to SOFT; HARD is effectively unvalidated.** This is
   no longer just "doesn't work as expected" per secondary sources — the vendor
   6.1 BSP git history (`rockchip-kernel` `develop-6.1`) shows HARD was
   default-off from the commit that introduced it, received ~5.5× less
   maintenance than SOFT (partly because SOFT landed 14 months earlier), and hit
   a real HARD-only reset bug
   (`900dde95ad88`, task re-added to `running_list` on decoder reset). Building
   on HARD depends on a path the vendor themselves avoid, on closed silicon. The
   clean-room rewrite now honors `rockchip,ccu-mode`, defaults to SOFT, and keeps
   HARD opt-in, but HARD still needs differential soak testing before it can be
   treated as a safe performance path. See
   [rewrite-hard-ccu-finding.md](../../iommu/docs/rewrite-hard-ccu-finding.md) for the vendor
   git evidence, the fixed divergence, remaining test-coverage gap, and validation/fuzz plan.
2. **Mainline's multicore series does SOFT's dispatch — without the CCU, and so
   without overlapping one stream's frames.** The
   vendor's `rkvdec2_attach_ccu` shares the IOMMU domain by attaching non-main
   cores to the main core's domain (`if core_id != 0 → attach main domain`). The
   Collabora series does the same high-level thing more explicitly in the V4L2
   driver: every core has its own Rockchip IOMMU hardware, but the cluster uses
   the first core's default domain as one shared IOVA address space. For
   **independent-stream** parallelism the CCU's coordination registers are
   optional — so mainline needs no CCU for the common case, which is why the
   Collabora series never mentions it.

**Corollary (corrected 2026-12-28):** the two halves of the CCU have very
different value.

- **The handshake is a capability mainline lacks.** It lets one stream use both
  cores at once, and SOFT mode is enough to get it. Neither mode splits a frame.
- **HARD adds only dispatch efficiency** on top: the CCU walks the list itself,
  so a core need not wait for an interrupt and a kernel thread between frames.
- **One 8K60 stream probably needs the handshake.** No reported one-core HEVC
  result reaches the equivalent rate; see [The 8K60 rating](#the-8k60-rating).

> **Corruption footnote.** The "running two cores concurrently corrupts memory"
> claim (earlier Collabora framing) is best read as an **IOMMU/IOVA** problem —
> the dedicated multicore-IOMMU patch is the fix, and there is **no** CCU/cache-
> coherency patch in the mainline series. The correction from the full thread is
> that the fix is **not** distinct per-core IOVA spaces: it is one shared domain,
> seeded from the first core's default DMA domain, attached to all per-core
> Rockchip IOMMUs so maps and TLB flushes reach every core. The RKMPP forward-port
> needs the same model, but as explicit CCU-owned state; see
> [mpp-ccu-iommu-plan.md](../../iommu/docs/mpp-ccu-iommu-plan.md).

### The 8K60 rating

Rockchip rates the decoders per codec (datasheet Rev 1.6 § 1.2.4; the TRM,
pp. 374–376, agrees on all but AV1, which was not compared):

| Codec | Rating |
|---|---|
| HEVC, VP9, AVS2 | 7680x4320 at 60 fps |
| H.264 | 7680x4320 at 30 fps |
| AV1 | 3840x2160 at 60 fps |

The product page says "H.265/H.264/AV1/AVS2 etc. multi video decoder, up to
8K@60fps", which drops the lower H.264 and AV1 limits.

A search on 2026-12-28 found no 8K60 decode with a stated method and frame
counts, and none has been run here. 8K60 has the pixel rate of 4K at 240 fps, so
4K HEVC results give an estimate (`REPORTED`, not reproduced here):

| Source | One core | Both cores | Both cores / 4 |
|---|---:|---:|---:|
| Arun Iyengar, parallel streams, mainline series | 105–129 fps | 202–206 fps | 51 fps |
| Arun Iyengar, one stream, with the CCU | 130 fps | 227 fps | 57 fps |
| Weihong Guan, parallel streams, mainline series | 196–206 fps | 360–362 fps | 90 fps |
| Seeed, one stream, MPP through GStreamer | – | 456 fps, core use not stated | 114 fps |

- **The pixel rate is reachable.** Seeed also ran four paced 4K60 streams for 60
  seconds with no late frame, and Lukas Splavec saw the same load keep each core
  about 65% busy on mainline.
- **One core is not enough** (`INFERRED`). The best one-core figure is 206 fps,
  or 51 at 8K. H.264 fits the same pattern: 67 fps on one core and 121 on two
  scale to 17 and 30, against a rating of 30.
- **It is a peak, not a guarantee.** Results differ by more than 2x with the clip
  and the stack. Scaling from 4K also ignores memory bandwidth and display.
- **On our kernels** (`INFERRED`), the published rewrite should fall short of 8K60
  on one stream because it never overlaps that stream's frames. The forward port does
  overlap them, so it has a chance, and so does the refactored rewrite: in a debug
  kernel it decoded one 4K stream at 298 fps (H.264) and 364 fps (HEVC), which scales to
  74 and 91 at 8K. VP9 is the exception on both, because our
  MPP pin turns `fast_parse` off for it. 8K itself was not measured.

Reviews with 8K files add little. CNX Software played 8K30 HEVC cleanly, but an
8K24 VP9 file froze at times. A Ugoos SK3 review ticks off many 8K60 files as
smooth without dropped-frame counts.

---

## 8. The real upstream direction (corrects an earlier framing)

The active RK3588 multi-core work (Collabora: Detlev Casanova, Nicolas Dufresne)
goes the **mem2mem** route, **not** drm_sched, and it runs cores **in parallel**,
not time-multiplexed. From the v1 `rkvdec` multicore cover letter:

> "The 2 cores are able to work in parallel, but only contexts are parallelized:
> 1 stream, that uses 1 context, will only be able to use 1 core as it usually
> needs previous frames already decoded to use as reference frames."

i.e. **different streams on different cores, and never two frames of one stream
at once** — exactly the § 3 model. That describes what the series does; the
hardware can do more (§ 7). The framework change is smaller than the slot-array sketch:
they **split `v4l2_m2m_buf_done_and_job_finish()` into a "done" and a "finish"
part** (`v4l2_m2m_buf_done_manual()`), so the driver can free the scheduler slot
and dispatch the next job while a previous one still executes, completing buffers
out-of-band from the per-core IRQ. `job_ready()` is the one-job-per-context guard.
Patch list: `buf_done_manual`, drop a `WARN_ON` in `job_finish`, RCB sizing,
multicore support, wait-for-buffers-before-stop, and a separate **multicore IOMMU
support** patch. **No CCU.**

Later revisions keep that scope. v2 (2026-08-10) replaced the done/finish split
with a shared mem2mem limit on parallel jobs and dropped the two-core limit; v3
was posted on 2026-12-11. In the v2 thread Arun Iyengar reported single-stream
decode on both cores through the CCU, on top of the series. It needs two further
mem2mem additions "so that the next job of a context can be scheduled while the
previous one is still decoding", and had not been posted as patches at the time.

Two corrections this supersedes: the earlier "time-multiplex to *prevent*
concurrency" framing (an older kernel-7.0-era stopgap) — the v1 series is
genuinely parallel; and "there's an active drm_sched-for-codecs discussion" —
there isn't one I could substantiate. drm_sched *is* being generalized (variable
run-queues; the `drivers/accel/` NPU users), but the **media** subsystem is
extending mem2mem, not adopting it.

---

## 9. What a CCU driver would mean for V4L2, and where it lands

Both modes do whole-frame-task → idle-core, so there is no "one job → N cores"
case. There is a "one stream → N cores" case, and it is the one that needs the
CCU:

| Goal | Mechanism | V4L2 impact |
|---|---|---|
| Many streams → both cores | software sched (**no CCU**) | none — the Collabora series delivers it |
| One stream → both cores, frames overlapped | SOFT dispatch + the CCU handshake | mem2mem must let a context's next job start before the previous one finishes |
| Either, but hardware-dispatched | HARD / CCU list-walker | **CPU-offload only**, no new capability; would still map onto mem2mem (each task = one `device_run` on one core), just with the CCU running the loop |

Because HARD mode is whole-task dispatch (not one-job-fans-to-N-cores), it does
**not** break `device_run` the way a true cooperative mode would. So a CCU driver,
if built, is a **uAPI-invisible execution backend** inside
`drivers/media/platform/rockchip/rkvdec/` — single `/dev/video` preserved,
stateless request API untouched, CCU below `device_run`. Precedents: amphion's
core-list, MediaTek's coordinator-subdev. Keep `v4l2-mem2mem` semantics untouched.
The variable-execution-units model gap I worried about earlier **does not
actually arise** for this silicon — there is no cooperative decode that eats all
cores for one job. (It would only matter for a *hypothetical* frame-splitting
mode, which the RK3588 CCU does not implement.)

**Recommended sequencing:** finish SOFT-equivalent independent-stream multi-core
(≈90 % there via the Collabora series, no CCU). The CCU handshake with software
dispatch comes next: it is what a single stream needs to go faster than one core.
HARD dispatch is an **optional CPU-offload optimization** on top of both — worth
it only if software-dispatch overhead proves to be a real bottleneck, and even
then gated on HARD mode's unvalidated-silicon risk. HARD is **not** a prerequisite
for any capability.

---

## 10. Open questions / honest caveats

- **RESOLVED (§ 7):** HARD vs SOFT = CPU-offload, not capability. Both hand out
  *whole-frame tasks* and neither splits a frame (traced through
  `rkvdec2_hard_ccu_prepare`/`_enqueue`/`_dequeue`/`_worker`). An earlier answer
  here also said there was no dependency gate; there is one, in the decoder
  registers rather than in the driver.
- **RESOLVED for the refactored rewrite (2026-12-31):** it decodes correctly with the
  frames of one session overlapping
  ([board result](../../../findings/2026-12-31-refactored-rewrite-drivers-first-board-run.md#overlapping-frames)).
  The likely cause of the earlier corruption, two addresses for one buffer (§ 7), is gone there.
  The published driver still has it, and the limit.
- The corruption mechanism (§ 7 footnote) is inferred from the patch shape.
- Vendor findings are from `develop-6.1`; other branches may differ.
- Framework-slot design (§ 4) is a sketch, not the path taken — the posted series
  first split done from finish and since v2 uses a shared limit on parallel jobs
  (§ 8).

## Sources

- rkvdec multicore v1 cover letter — <https://patchew.org/linux/20260409-rkvdec-multicore-v1-0-62b316abf0f7@collabora.com/>
- Collabora, "From Panthor to RK3588 … kernel 7.0" — <https://www.collabora.com/news-and-blog/news-and-events/from-panthor-to-rk3588-advancing-graphics-video-soc-support-linux-kernel-7.html>
- rkvdec multicore v2 thread, with the single-stream CCU result — <https://ratatoskr.run/linux-media/2026/08/17392375/t>
- rkvdec multicore v3 thread, with Weihong Guan's throughput table — <https://ratatoskr.run/linux-media/2026/12/18140179/t>
- RK3588 datasheet Rev 1.6 (2023-10-16) — <https://wiki.friendlyelec.com/wiki/images/e/ee/Rockchip_RK3588_Datasheet_V1.6-20231016.pdf>
- Rockchip RK3588 product page — <https://www.rock-chips.com/a/en/products/RK35_Series/2022/0926/1660.html>
- Seeed, 4K60 HEVC decode benchmark — <https://sensecraft.seeed.cc/ai-lab/en/projects/raspberrypi-rockchip-hevc-decode>
- 8K playback reviews — [CNX Software, Rikomagic DS08](https://www.cnx-software.com/2026/05/09/review-rikomagic-ds08-android-13-digital-signage-player/); [AndroidPIMP, Ugoos SK3](https://www.androidpimp.com/mini-pcs-media-players/ugoos-sk3-nvidia-shield-alternative/10/)
- RK3588 TRM Part 1, v1.0 (2022) — §5.4.3 (pp. 374–376), `SWREG13`/`27`/`28` (pp. 470, 475–476), CCU registers (pp. 532–537), §5.6.5 (p. 676)
- LWN, "media: rockchip: Add rkvdec2 driver" — <https://lwn.net/Articles/979108/>
- PINE64 wiki, Mainline Hardware Decoding (CCU TRM §5.6.5, soft/hard, 8K@30) — <https://wiki.pine64.org/wiki/Mainline_Hardware_Decoding>
- Vendor source — `rockchip-linux/kernel` `develop-6.1`, `drivers/video/rockchip/mpp/mpp_rkvdec2.c` + `mpp_rkvdec2_link.c`.
