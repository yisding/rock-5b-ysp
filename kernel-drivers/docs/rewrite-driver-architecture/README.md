# Rewrite-driver architecture: a kernel-driver learning guide

Beginner-oriented, source-level tour of the RK3588 MPP and RGA rewrite drivers.
It assumes C familiarity, but introduces platform drivers, ioctls, DMA, IOMMUs,
interrupts, workqueues, and references where the implementation needs them.

This is a teaching guide, not a status ledger. It describes the drivers as they
are after the rework of December 2026: one file per subject, and one way for a
job to end. That code
[has not run on the board yet](../../../findings/2026-12-29-rewrite-drivers-split-and-refactored.md).

## What “rewrite kernel” means

Linux itself was not rewritten. Two Rockchip vendor-driver stacks are replaced
while keeping their userspace device-file contracts:

| Replacement driver | Compatible device file | Hardware |
|--------------------|------------------------|----------|
| `mpp-rewrite` | `/dev/mpp_service` | RK3588 RKVENC2, RKVDEC2, and separate VPU981/VSI AV1 decoder |
| `rga-rewrite` | `/dev/rga` | RK3588 RGA2 and RGA3 image engines |

The boundary is:

```text
application
  -> FFmpeg / GStreamer / direct test
  -> librockchip_mpp or librga
  -> ioctl on /dev/mpp_service or /dev/rga
  -> rewrite driver
  -> RK3588 hardware
```

The forward-port carries BSP drivers into a newer kernel with compatibility and
safety changes. The rewrite starts from the observed userspace contract and
public kernel APIs. Only one implementation may own each hardware/device-file
family in a build, so comparison requires separate boots.

The project goals are stable:

- **Compatibility:** preserve the supported Rockchip Linux media ABI.
- **Safety:** make buffer, job, hardware, interrupt, timeout, and teardown
  ownership explicit.
- **Maintainability:** use public Linux driver APIs instead of private BSP
  helpers.
- **Learning:** expose a tractable model of asynchronous DMA drivers.

This is not an upstream submission, new userspace API, codec-library rewrite,
or promise to support every historical Rockchip block and ioctl. “Clean-room”
means an independent implementation rather than a BSP source port; the exact
provenance boundary lives in
[rewrite drivers](../rewrite-drivers.md#what-clean-room-does-and-does-not-mean-here).

## Current status

Mutable qualification state deliberately lives outside this teaching guide:

| Question | Owner |
|----------|-------|
| What can users rely on now, and what one proof is next? | [`status.md` track 4](../../../status.md#dashboard) |
| Which exact source/package and accumulated results support that boundary? | [`rewrite-drivers.md` §6](../rewrite-drivers.md#6-status--citable-location) |
| Which immutable snapshots make citations reproducible? | [source map §8](../../../docs/source-trees.md#8-rewrite-driver-tree) |
| What must be proven before production use? | [rewrite validation plan](../rewrite-validation-plan.md) |
| How are build, KUnit, consumer, differential, and hostile gates run? | [rewrite conformance entry](../../tests/conformance.md) |

The code is in two directories, the same in both kernel lines. Each has an
`ABI.rst` with the exact commands, structures and refusals:

```text
drivers/video/rockchip/mpp-rewrite/
drivers/video/rockchip/rga-rewrite/
```

In scope are H.264 and H.265 encoding, H.264, H.265 and VP9 decoding, AV1
decoding on its own decoder, and the RGA operations that librga, FFmpeg and
GStreamer use. Older codec blocks, physical addresses from userspace and the
modes of other RGA versions are refused.

## Chapters

| Chapter | What it covers |
|---------|----------------|
| [0. Kernel development primer](00-kernel-development-primer.md) | What is different about kernel code: contexts, locks, references, address spaces, DMA, registers, errors, and a safe first change |
| [1. Ownership and Linux driver foundations](01-foundations.md) | Who owns what during one submission, and the Linux parts both drivers use: probe, power, interrupts, DMA |
| [2. MPP rewrite driver](02-mpp-driver.md) | Files, objects, the life of one job, how it ends, power, interrupts, recovery, two decoder cores, hard CCU, locks |
| [3. RGA rewrite driver](03-rga-driver.md) | Requests, buffers, validation, choice of a core, the life of one task, how it ends, fences, recovery, locks |
| [4. Design and error-path lessons](04-design-lessons.md) | The two designs side by side, and rules worth copying |
| [5. Observability and testing](05-observability-and-testing.md) | Counters, state files, KUnit, and what only the board can show |
| [6. Source reading and review](06-source-reading-and-review.md) | Reading order, review questions, glossary |
| [7. Case study: two reworks](07-ownership-refactor-case-study.md) | What the August and December reworks teach, and where to start a change |

New to kernel work? Read chapters 0 and 1, then 2 or 3, then 4 and 7. The
[glossary](06-source-reading-and-review.md#12-glossary) can be read on its own.

[Next: kernel development primer →](00-kernel-development-primer.md)
