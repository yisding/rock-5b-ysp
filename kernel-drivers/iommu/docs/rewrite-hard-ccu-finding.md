# Finding: RK3588 CCU mode is now honored; HARD remains unvalidated

**Date:** 2026-07-03 · **Updated:** 2026-12-29 · **Track:** clean-room rewrite (`mpp-rewrite`) · **Status:** code/topology mismatch fixed, needs hardware.

The rewrite MPP driver originally drove the RK3588 dual-core decoder in **HARD
CCU** mode, although the device tree of the board asks for **SOFT CCU**, the mode
that Rockchip uses. It now reads `rockchip,ccu-mode`, takes SOFT for a missing or
invalid value, and uses HARD only when the device tree says
`rockchip,ccu-mode = <2>`.

> **What happens next.** HARD has never run on the board. On 2026-12-28 the owner
> decided to keep it, isolate it, and test it before deciding whether it becomes
> the default or goes away
> ([decision D1](../../docs/rewrite-consolidation-plan.md#decisions-for-the-owner)).
> It is isolated now: `mpp_rkvdec2_hard_ccu.c`, chosen by one line. The tests are
> in the **[hard-CCU test plan](../../mpp/docs/hard-ccu-test-plan.md)**, which
> also lists every known difference from Rockchip's driver. This page keeps the
> background: what was wrong, the history of HARD in the vendor tree, and what
> HARD could gain.

Read [multicore-scheduling.md § 7](../../mpp/docs/multicore-scheduling.md#7-the-ccu-and-its-hardsoft-modes)
first — it establishes what SOFT/HARD are ("who owns the scheduling loop": CPU vs
the CCU) and notes that even Rockchip defaults to SOFT.

> **Provenance.** Vendor `file:line` resolve against the forward-ported
> `drivers/video/rockchip/mpp/`. Device-tree lines are in
> `arch/arm64/boot/dts/rockchip/` of the same tree. For the rewrite this page
> names functions; its source is described in
> [rewrite-drivers.md § 6](../../docs/rewrite-drivers.md#6-status--citable-location).
> The "HARD is unreliable" claim was first second-hand. The
> [vendor BSP git history](#vendor-bsp-history--was-hard-ever-on-primary-evidence)
> below now backs it with primary evidence: SOFT by default since HARD exists,
> about 5.5 times less maintenance, and a real HARD-only reset bug. That is not a
> measured proof that HARD is broken on current silicon.

---

## 1. The divergence

| | BSP forward-port (vendor) | Clean-room rewrite |
|---|---|---|
| Modes implemented | SOFT **and** HARD (`mpp_rkvdec2_link.c`) | SOFT default + HARD opt-in |
| Reads `rockchip,ccu-mode`? | Yes (`mpp_rkvdec2.c:1759`) | Yes |
| Default when unset/invalid | SOFT (`mpp_rkvdec2.c:1753`) | SOFT |
| What rock-5b DT requests | SOFT (`rockchip,ccu-mode = <1>`) | honored |
| What should run on the board | **SOFT** | **SOFT** |

**The device tree explicitly asks for SOFT:**

```
rk3588-base.dtsi:1548   /* 1: soft ccu  2: hw ccu */
rk3588-base.dtsi:1549   rockchip,ccu-mode = <1>;
rk3588-rock-5b.dtsi:141 &rkvdec_ccu { status = "okay"; };   # enables, no mode override
```

**The rewrite now chooses between the two from the same property:**

- `rk_mpp_rkvdec2_read_ccu_mode()` reads it from the coordinator's node and
  returns SOFT for anything that is missing or invalid.
- `rk_mpp_rkvdec2_init()` calls `rk_mpp_rkvdec2_hard_ccu_init()` only for HARD.
  Without that call there are no descriptors, and nothing in
  `mpp_rkvdec2_hard_ccu.c` runs.
- In SOFT the driver picks the core and starts it itself, as Rockchip's driver
  does.

### Shared-IOMMU prerequisite

HARD can dispatch a link table and its imported-buffer IOVAs to either decoder
core, so both cores must use one DMA domain. The rewrite now has both halves of
that safety contract:

- Rock 5B's `vdec1_mmu` names `vdec0_mmu` with
  `rockchip,shared-domain-owner`. The Rockchip provider returns the owner's
  singleton group, letting IOMMU core create and attach one normal default DMA
  domain and install ordinary DMA ops for both decoder masters.
- The rewrite compares the DMA domains of all cores of a coordinator. It does not
  offer HARD cores with different domains to a job, and a start with such a
  mixture fails with `-EXDEV`.

This removes the prior address-space blocker without making HARD the shipped
default. The board still selects SOFT, and HARD still needs the stress and
differential evidence below.

---

<a id="vendor-bsp-history--was-hard-ever-on-primary-evidence"></a>

## Vendor BSP history — was HARD ever on? (primary evidence)

Traced 2026-07-24 against `rockchip-kernel` branch `develop-6.1` (Rockchip's
official 6.1 BSP). **Conclusion: HARD was never the default, and the HARD path
was chronically under-maintained and hit a real recovery bug.** That upgrades the
former web-sourced "HARD is unreliable" hypothesis to git-grounded evidence,
though it stops short of proving HARD is broken on *current* silicon.

- **SOFT was the default from the moment HARD existed — there is no "flip to
  SOFT" event.** `c2f143006f0c` (2021-12-28) adds soft-ccu; the very commit that
  adds HARD, `e9490005011e` (2022-01-26, "rkvdec2: Add hard-ccu mode"), sets the
  probe default to `RKVDEC2_CCU_TASK_SOFT` (`mpp_rkvdec2.c:1747-1757`, comment
  "use task-level soft ccu default"), overridden only by an explicit *valid*
  `rockchip,ccu-mode`; an invalid value also normalizes back to SOFT.
- **The device tree never requested HARD.** The `rkvdec-ccu@fdc30000` node was
  introduced already carrying `rockchip,ccu-mode = <1>` (`0eead2352fed`,
  2022-09-08, "rkvdec add hw ccu mode for rk3588" — the title means it added the
  *node/capability*, not that it enabled HARD). No `develop-6.1` DT ever set
  `<2>`.
- **HARD received a fraction of SOFT's maintenance.** Commits touching the worker
  bodies over the tree's life: `rkvdec2_soft_ccu_worker` = **11**,
  `rkvdec2_hard_ccu_irq` = **2**. SOFT got dedicated reset hardening HARD never
  did — `db7cef2b18d8` (2022-01-14, "Disable irq when soft ccu reset"),
  `a8e9b2055a4e` (2022-02-21, "sip reset for soft-ccu") — and `8b15ae280af3`
  (2023-11-16, "optimize iommu faul handle for ccu flow") *adds* IOMMU-fault
  handling for the SOFT flow while only "optimizing" it for HARD.
- **The one HARD-specific bug is in exactly the fragile part — reset recovery.**
  `900dde95ad88` (2023-08-22, "fix task re-add running_list issue"): in the hard
  ccu worker, tasks resent to hardware on decoder reset could be **re-added to
  `running_list`** (list corruption). The fix moves
  `mpp_taskqueue_pending_to_run()` out of `rkvdec2_hard_ccu_enqueue()` — which is
  reused on the resend-after-reset path — into the worker's initial enqueue only.
  That is precisely the "if one core errors, wait for dual-core idle, reset both
  cores + CCU, re-run unfinished tasks" flow the add-commit described, and it
  is why the [test plan](../../mpp/docs/hard-ccu-test-plan.md) spends whole stages on recovery.

**Caveats.** The history search covered `develop-6.1` only (the cross-branch
`--all` search times out on this tree); the tips of `develop-5.10` and
`develop-6.6` also set `<1>`. HARD was written in January 2022 but committed only
on 2023-03-17, together with the device-tree node, so part of the maintenance gap
is simply that SOFT had been in the tree 14 months longer. No commit states
outright "default SOFT because HARD is unreliable" — the intent is inferred from
the default-from-birth choice, the maintenance asymmetry, and the reset bug, not
stated. After the 2023
fix HARD may well work; this evidence shows it was experimental and never
production-validated, which justifies keeping it opt-in until the
[test plan](../../mpp/docs/hard-ccu-test-plan.md) has been run.

---

<a id="evidence-added-2026-12-28"></a>

## Evidence added 2026-12-28 — what HARD would add, and why it stayed off

**Bottom line:** HARD adds dispatch efficiency and nothing else. The valuable part
of the CCU is the cross-core reference handshake, which SOFT already uses. Nobody
has publicly said why Rockchip leaves HARD off; the reasons below are inferred.

### The gain left for HARD is small

SOFT and HARD both let one core wait for reference data from the other, so both
can overlap frames of one stream
([the handshake](../../mpp/docs/multicore-scheduling.md#the-cross-core-reference-handshake)).
HARD only removes the interrupt and kernel-thread delay between frames.

An independent mainline experiment with SOFT-style dispatch gives a ceiling
(`REPORTED`, one 4K stream, bit-exact, not reproduced here;
[Arun Iyengar, 2026-11-14](https://ratatoskr.run/linux-media/2026/08/17392375/t)):

| Codec | One core | Both cores, SOFT dispatch | Speedup | Most HARD could add |
|---|---:|---:|---:|---:|
| HEVC | 130 fps | 227 fps | 1.75x | 15 % |
| H.264 | 67 fps | 121 fps | 1.81x | 11 % |

The last column assumes a perfect 2x and blames the whole shortfall on dispatch
(`INFERRED`). Some of it is time spent waiting for references, which HARD would
not remove. Small frames at high rates could gain more; nobody has measured that.

### Someone tried it, and it did not work

Detlev Casanova (Collabora) on the vendor kernel, 2024-06-17: "I tried to use the
HW mode with that kernel, but without success", and "As rockchip doesn't use it, I
don't think we should hope too much that it will work as expected"
([message](https://lists.infradead.org/pipermail/linux-rockchip/2024-June/047929.html)).
He gives no failure detail. A search on 2026-12-28 found no public report of HARD
working.

In the [same thread](https://lists.infradead.org/pipermail/linux-rockchip/2024-June/047935.html)
Nicolas Dufresne doubted that the CCU can serve several streams, because it reports
completion as a frame count. That is not a blocker: `rkvdec2_hard_ccu_dequeue`
reads a status word back from each descriptor and does not rely on the count.

### The vendor HARD path looks barely exercised

`SOURCE-INSPECTED` in `mpp_rkvdec2_link.c`, `develop-6.1` at `b4ef083dc0c3`:

- **Wrong variable.** `rkvdec2_hard_ccu_enqueue` loops over the cores but tests
  `mpp->disable` instead of `core->disable`. Disabling one core therefore does not
  keep HARD from using it. Our forward port already tests `core->disable`.
- **No cache setup.** TRM §5.6.5 step 2 says to configure and enable the MMU and
  cache first. SOFT configures and clears the decoder cache before every frame;
  the HARD path never touches those registers. This might explain the failed
  attempt above (`HYPOTHESIS`, untested). The rewrite's HARD path does configure
  the cache, on every participating core.

### HARD is also harder to live with

`INFERRED` from the same source:

- **Recovery replays a queue.** SOFT has at most one frame per core in flight. HARD
  hands the CCU a chain, so after an error the driver must reset both cores and the
  CCU, relink the unfinished descriptors and send them again. That is the path
  `900dde95ad88` had to fix.
- **The core is not known in advance.** SOFT patches each core's SRAM row-buffer
  addresses into the task once it has picked the core. HARD cannot, so it needs a
  fixed per-core layout (`rkvdec2_ccu_link_fix_rcb_regs`, TRM `sw_rcb_buffer_base_fixed`).

### What it means for the rewrite

- HARD cannot unlock a capability that SOFT lacks. Removing it would give up a
  possible small gain in dispatch efficiency, provided the SOFT path keeps its CCU
  setup.
- The larger gain for a single stream is in SOFT: overlapping the frames of one
  session. The rewrite did not do that until December, because the pictures came
  out wrong. A likely cause was found: the two cores saw the same reference frame
  at two addresses, so the hardware could not hold the later frame back. In the
  code each buffer now has one address for both cores, and the limit is gone. That
  is not yet tested on the board; see the
  [refactoring finding](../../../findings/2026-12-29-rewrite-drivers-split-and-refactored.md)
  and the older
  [dispatch-race finding](../../../findings/2026-08-07-rewrite-mpp-same-session-dual-core-dispatch-race.md).

---

## 2. What the tests can and cannot say

HARD has its own KUnit suite, in `mpp_rkvdec2_hard_ccu_kunit.c`. It covers the
descriptor layout, the links of the chain, which jobs are finished, the interrupt,
a stop with cores that do or do not stop, sending jobs again, and every way for a
chain to end. During the refactor, faults were planted in this code one at a time
to see whether a test notices, and cases were added for those that nobody noticed.

All of that runs on memory in place of registers. It says nothing about whether
the hardware walks a chain as we think it does. Two things need the board above
all:

1. **Adding to a running chain.** The rewrite changes the "next" pointer of a
   descriptor that the hardware may already have read. Rockchip's driver never
   does. If the pointer was read before the change, the new frame is lost and times
   out. This is V1 in the test plan and should be fixed before the first run with
   two frames.
2. **Recovery.** After an error the driver stops the chain, resets both cores and
   the coordinator, and sends what is left again. The one known HARD bug of the
   vendor was in this path.

An earlier version of this page held its own validation plan. It asked for a
switch at run time and for automatic fallback to SOFT. The
[test plan](../../mpp/docs/hard-ccu-test-plan.md) replaces it and explains why it
uses a device-tree overlay for one boot instead: bits of one mode can stay set in
the hardware when the mode changes without a power cycle.

**See also:**
[multicore-scheduling.md § 7](../../mpp/docs/multicore-scheduling.md#7-the-ccu-and-its-hardsoft-modes)
· [guide, chapter 2](../../docs/rewrite-driver-architecture/02-mpp-driver.md)
· [debug-kernel.md](../../docs/debug-kernel.md)
