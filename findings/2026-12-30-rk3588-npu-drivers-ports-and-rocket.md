# The RK3588 NPU already has working vendor-ABI ports and open LLM runtimes; maxline can take rocket DVFS now

> Scope: RK3588 NPU: vendor RKNPU driver, RKNN/RKLLM, mainline `accel/rocket`,
> maxline (support-coverage row C16)
> Source: the repositories, patch series, and kernel trees pinned under
> [Pins](#pins), read on 2026-12-29 and 2026-12-30
> Date: 2026-12-30
> Trust: SOURCE-INSPECTED (kernel trees, commit lists, parts of the ports) /
> MEASURED (patch trial on a scratch copy; which driver is bound on the board) /
> UNVERIFIED (every speed and "works on" claim, copied from the projects) /
> INFERRED (how an NPU driver would meet the MPP and RGA rewrites)

## Result

- **Do not port or rewrite the vendor NPU driver from scratch.** Since the
  [July scoping](2026-07-24-rknpu-forward-port-scoping.md) other people have
  published several ports for current kernels, and one rewrite on top of
  `rocket`.
- **RKLLM may not be needed.** Two open runtimes run LLMs on the RK3588 NPU
  without Rockchip's libraries. One of them uses mainline `rocket`.
- **`rocket` is actively maintained.** Mainline has 24 fixes since 6.18 that
  also went to 6.18 stable, and no new RK3588 feature. Frequency scaling is
  still a proposal, so the NPU stays at 200 MHz on both kernel lines here.
- **The reason maxline gives for deferring rocket DVFS is out of date.** The
  groundwork it waits for is in Linux 7.4, and Armbian's version of the series
  applies to our maxline tree without a rejected hunk.

Nothing here has been run on this board. `rocket` is loaded on the running
6.18.68 kernel and has bound all three cores.

## Drivers that run Rockchip's closed libraries on newer kernels

| Project | What it is | Tested on, per its authors |
|---|---|---|
| [`marfrit/rkopnu`](https://github.com/marfrit/rkopnu) | Fork of `rocket` with the vendor `rknpu` ioctls on top: shmem GEM, `drm_sched`, mainline device-tree nodes | ROCK 5 ITX and CoolPi CM5; prefill level with the vendor stack (51.5 and 51.6 tok/s); a 30B MoE model at 4.6 tok/s |
| [`lurenJBD/rk3588-rknn-core`](https://github.com/lurenJBD/rk3588-rknn-core), packaged by [`rknpu-mainline-dkms`](https://github.com/lurenJBD/rknpu-mainline-dkms) | Vendor driver 0.9.8, heavily reworked: mainline binding, one IOMMU domain per open file, devfreq, fences, a test suite | Orange Pi 5 Plus, Linux 7.2.5 |
| [`antonioacg/rknpu-rk3588`](https://github.com/antonioacg/rknpu-rk3588), based on [`w568w/rknpu-module`](https://github.com/w568w/rknpu-module) | DKMS port of the vendor driver, with a device-tree overlay; no IOMMU by default | Orange Pi 5 Pro, Linux 6.18.22 |
| [`QNAP-android-internal/rknpu-mainline`](https://github.com/QNAP-android-internal/rknpu-mainline) | Minimal vendor port aimed at `librkllmrt`; no IOMMU, devfreq, or fences | IEI WAFER-RK3588, Linux 7.1-rc4 |
| [`heliosrun/linux-rknpu-rk3588`](https://github.com/heliosrun/linux-rknpu-rk3588) | Vendor port with NixOS packaging; fixed 200 MHz, no IOMMU | Linux 7.2 build |

What they teach:

- **The mainline device tree can stay.** `rkopnu` and `rk3588-rknn-core` bind
  mainline's three `rockchip,rk3588-rknn-core` nodes. The July scoping assumed
  that the vendor ABI needs the vendor's single `rknpu` node. Choosing between
  the two stacks can then mean loading another module, with `rocket`
  blacklisted.
- **`librknnrt` accepts an opaque value in `obj_addr`.** The vendor driver
  returns a kernel pointer there and trusts it on submit. Both projects return
  the GEM handle instead and look it up per open file.
- **After a soft reset the NPU's IOMMU must be programmed again.** The vendor
  driver detaches and re-attaches the same domain. On mainline that does
  nothing, so translation stays off
  ([`rknpu-rk3588` #6](https://github.com/antonioacg/rknpu-rk3588/issues/6)).
  Our `rockchip_iommu_restore()` exists for the same case in MPP and RGA.
- **One combined NPU IOMMU node is a trap.** The same report describes a hard
  lock-up when the IOMMU was resumed while the power domains of cores 1 and 2
  were off. Mainline's one IOMMU per core avoids that.
- **RKLLM itself is less proven than RKNN.** The first two projects report
  results with `librknnrt`, not `librkllmrt`. On the Orange Pi 5 Pro
  `rkllm_init` failed with the default 256 MB CMA pool, because without an
  IOMMU the driver needs contiguous memory
  ([#4](https://github.com/antonioacg/rknpu-rk3588/issues/4)); #6 is the open
  proposal that turns the IOMMU on. [`kiln`](https://github.com/gahingwoo/kiln)
  runs RKLLM on mainline 7.1.3, but on RK3576.

## LLM runtimes without Rockchip's libraries

| Project | Kernel driver | Notes |
|---|---|---|
| [`gahingwoo/charsiu`](https://github.com/gahingwoo/charsiu) | mainline `rocket` | Loads GGUF files. Listed as a third-party project in [Radxa's ROCK 5B docs](https://docs.radxa.com/en/rock5/rock5b/app-development/ai/charsiu). Wants Armbian edge 7.3.9 or newer for DVFS |
| [`happyme531/open_rknpu2_lm_infer`](https://github.com/happyme531/open_rknpu2_lm_infer) | vendor `rknpu` 0.9.6 or newer | Claims 10.7 against 5.8 tok/s for RKLLM on Qwen3-4B decode |
| [`gregordinary/ggml-rocket`](https://github.com/gregordinary/ggml-rocket) with [`rocket-userspace`](https://github.com/gregordinary/rocket-userspace) | mainline `rocket`; vendor `rknpu` through [`rknpu-submit`](https://github.com/gregordinary/rknpu-submit) | Backend for llama.cpp and whisper.cpp; prompts on the NPU, decode on the CPU |

**The CPU is a serious competitor.** In charsiu's own table for Qwen3-0.6B,
llama.cpp on the four A76 cores decodes 53.9 tok/s against 41.0 on the NPU
(int4 on both sides). The NPU reads the prompt about twice as fast.

Most of these projects are a few months old and have one main author, and some
state that they are largely AI-written. Review any driver before shipping it.

## Mainline `rocket` since 6.18

Commits that touch `drivers/accel/rocket`, by unique subject, without treewide
conversions and scheduler-argument churn:

| Tree | State |
|---|---|
| 6.18.68, the running kernel | 14 fixes on top of 6.18 |
| 6.18.71 | 10 more: reset against a running interrupt, core suspend after a reset, read fences on input buffers, allocation checks, clocks requested by name |
| 7.4-rc3, base of `rk3588-rewrite-mainline` | lacks 13 commits that 7.4 has |
| 7.4, base of maxline | all of the above |
| After 7.4 | six more small fixes, among them checks of the buffer handle counts |

So the missing fixes arrive with an ordinary base update. The uAPI has not
changed since 6.18 apart from comments.

Read fences on input buffers matter for sharing: other drivers that look at the
buffer's reservation object can now see that the NPU is still reading it.

Proposals on the list at this date:

| Series | State | Relevance |
|---|---|---|
| DVFS for the RK3588 NPU | v2 of 2026-09-22; [tested on an RK3588 laptop](https://lists.infradead.org/pipermail/linux-rockchip/2026-December/082616.html) on 2026-12-14; v3 announced there | MobileNetV1 13.46 → 6.79 ms from 200 to 800 MHz |
| [One program's independent jobs on several cores](https://lists.infradead.org/pipermail/linux-rockchip/2026-December/081707.html) | v1, design under discussion | models with parallel branches |
| Teardown with a job on the NPU | v4 | robustness |
| RK3576 support | v19 | not this board |
| RK3568 support | v13 | not this board |

## What the patchsets add

| Patchset | `rocket` work beyond mainline |
|---|---|
| Our maxline, `maxline-public-20261221.1` | The five-patch series for standalone DPU/PPU tasks. Still v1 of February 2026. A maintainer [asked in July](https://lkml.iu.edu/2607.0/11701.html) which program can test it. It extends the uAPI |
| Armbian edge, 7.3 | DVFS v2, RK3576 v18, the RK356x port, and "Keep the IOMMU domain attached across jobs" |
| Collabora `rockchip-devel` | nothing extra |

The IOMMU patch matters on RK3588 too, although it comes from the RK356x port.
`rocket` attaches and detaches the domain for every job; with the patch,
charsiu reports 46.2–46.5 instead of 41.0 tok/s on Qwen3-0.6B.

### Trial: rocket DVFS on the maxline tree

[`manifest.yaml`](../kernel-versions/maxline/manifest.yaml) deferred the series
because it needs `rocket_device::max_cores` and the core-slot rework "from the
unmerged RK3576 series". Those parts are now upstream: `max_cores` is in 7.3
and 7.4, and 7.4 has the two "search every core slot" fixes, "number the cores
by devicetree position", and "request the core clocks by name", which are
patches 1, 2, 3, and 5 of the series.

The driver, binding, and device-tree files of `maxline-public-20261221.1` were
copied to a scratch directory and patched there:

| Input | Result |
|---|---|
| The v2 mailbox, patch by patch | 6, 7, and 11 apply. 3 is already in. 1, 2, and 5 are upstream in another form. 4 and 9 have rejected hunks. 8 needs fuzz. 10 depends on 9 |
| Armbian's `rk3588-npu-dvfs-v2.patch` | all 20 file patches apply with no rejected hunk, up to fuzz 3 |
| Armbian's IOMMU patch, on top (dry run) | 2 of 5 hunks in `rocket_job.c` are rejected |

This proves that the text fits, not that it compiles. Fuzz 3 needs a review of
where each hunk landed.

Cautions from the test report:

- With the `simple_ondemand` governor one single process stayed at 200 MHz. The
  speed may have to be set by hand.
- With another NPU driver, powering the NPU off at a raised clock reset that
  board. The series restores 200 MHz first. 900 MHz, 1 GHz, thermal
  throttling, and system suspend were not tested.

## How an NPU driver would meet the MPP and RGA rewrites

A vision pipeline is MPP decode, RGA resize and conversion to RGB, NPU.
Text-only LLMs touch neither MPP nor RGA.

| Meeting point | Consequence |
|---|---|
| Buffers | DMA-BUFs. `rocket` maps only buffers it allocated itself and has no import path, so a zero-copy pipeline has to write into buffers exported by the NPU driver. No posted patch adds import. RGA2 reaches only the low 4 GB; RGA3 does not have that limit |
| `rockchip-iommu.c` | One file for all three. A change for the NPU needs the MPP and RGA checks again, and the other way round |
| Fences | RGA takes and returns `sync_file` fences. MPP has none, so the program waits for the frame. The vendor NPU driver has fences behind a Kconfig option that is off by default. `rocket` uses implicit fences on its own buffers; the RGA rewrite does not add its release fence to a DMA-BUF's reservation object |
| Memory bandwidth | Shared by all. LLM decode is limited by it, so 4K decoding on both cores will probably cost tokens per second |

What carries over from the rewrites is one owner per core, one way to end a
job, a deadline for each job, restoring the IOMMU after a reset, and the KUnit
and QEMU setup. Two things differ: the vendor NPU ABI already sits on DRM, so
GEM and `drm_sched` can be used directly, and one vendor job may ask for all
three cores.

The vendor library can also import physical addresses
(`rknn_create_mem_from_phys()`). It accepts DMA-BUF file descriptors as well,
so [refusing them in RGA](2026-12-30-rewrite-rga-scope-against-the-bsp.md#physical-addresses)
costs the NPU path nothing.

## Boundary

- No NPU workload has run on this board, with any driver.
- The survey covers what GitHub search, two mailing-list archives, and
  patchwork showed on these two days. It is not complete.
- The ports were judged by their descriptions and by reading how they handle
  `obj_addr`. None was reviewed as a whole.
- The effect of NPU load on decoding, and the reverse, is not measured.

## Follow-up

1. Add Armbian's DVFS port to a maxline branch, review the fuzzy hunks, and
   compile it. Prefer v3 if it has been posted by then.
2. Port the IOMMU patch by hand.
3. Boot that kernel and run charsiu with the clock pinned. That would be the
   first C16 evidence.
4. Only if RKNN or RKLLM is needed: start from `rkopnu` or `rk3588-rknn-core`,
   and test it together with MPP and RGA load.

## Pins

| Input | Commit |
|---|---|
| `marfrit/rkopnu` | `121adcbbbbbb` |
| `lurenJBD/rk3588-rknn-core`, `rknpu-mainline-dkms` | `a6bcdb120b8a`, `5aa7c9702d5e` |
| `antonioacg/rknpu-rk3588`, `w568w/rknpu-module` | `deaea9e0b935`, `d54da0ea6c2e` |
| `QNAP-android-internal/rknpu-mainline`, `heliosrun/linux-rknpu-rk3588` | `5a72678f43dd`, `c68eb2b18931` |
| `gahingwoo/charsiu`, `kiln` | `adc058aa41ac`, `41309b74aad1` |
| `happyme531/open_rknpu2_lm_infer` | `a7f617eeae72` |
| `gregordinary/ggml-rocket`, `rocket-userspace`, `rknpu-submit` | `462a500135d3`, `8d9e9dd7358c`, `19fdd922d60e` |
| `armbian/build` | `a4a89b8a0049`, `patch/kernel/archive/rockchip64-7.3/` |
| Torvalds `master`, 6.18 stable | `f69035c81d74`, `68322516d397` (6.18.71) |
| Maxline | `maxline-public-20261221.1@f1c3103bfbe4` |
| DVFS v2 | patchwork series 1171089, mailbox sha256 `df4479b7369e…` |
| Armbian DVFS patch | sha256 `ebff80ea12bb…` |
| Armbian IOMMU patch | sha256 `2af74225ff18…` |
