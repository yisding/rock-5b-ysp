# RK3588 RKMPP AV1 in the rewrite: design and open proof

> Scope: the AV1 decoder of the clean-room `/dev/mpp_service` rewrite, which keeps the
> `mpp-rockchip` / `av1_rkmpp` userspace ABI
>
> Date: 2026-07-17 (assessment); rewritten 2026-12-29 for the code as it is
>
> Trust: CODE-INSPECTED for the design; MEASURED on the board for decode on 2026-12-28, before
> the refactor of 2026-12-29; INFERRED for what a reset does to the block

## Result

AV1 decode works in the rewrite. The backend was estimated on 2026-07-17 at two to three weeks,
landed on 2026-07-29, and on 2026-12-28 decoded bit-exact on the board in the FFmpeg suite, in a
release build ([finding](../../../findings/2026-12-28-rewrite-6-18-alpha-first-board-boot-production-conformance.md)).
Since then the driver has been
[split and refactored](../../../findings/2026-12-29-rewrite-drivers-split-and-refactored.md),
and that state **has not run on the board yet**.

Still without proof on hardware: compressed output (AFBC) in all its forms, recovery after an
error, timeout or IOMMU fault, and unbind.

## How it is built

The AV1 decoder is a Verisilicon block with an IOMMU, interrupts and register banks of its own.
It shares with the other codecs everything that does not depend on the codec: messages, sessions,
imports, queue, start, watchdog and ending. What is special is in two files:

| Part | Where | What to know |
|---|---|---|
| Backend | `mpp_av1.c` | One core, ID `0x80019000`. START is register offset `0x0004`. The latched interrupt word replaces the cleared status register in the result. |
| Output compressor | `mpp_av1_afbc.c` | Works out the compressor's registers from the frame geometry with checked arithmetic. Header and payload must lie inside the buffer of output register 505. |
| Second IOMMU driver | `mpp_iommu.c` | One table row for the Rockchip IOMMU, one for the VSI IOMMU. Without a usable fault callback the core does not probe. |
| Second interrupt | `mpp_irq.c`, `mpp_av1_afbc.c` | The compressor's status is only noted and counted. The frame is done when the decoder says so. |

**Three register classes.** The ABI gives the decoder (VCD), its cache and the compressor one range
of offsets each. Each class has its own part of the register image, and a request must fit into
one class.

| Class | Offsets | Registers with addresses |
|---|---|---:|
| VCD | `0x00000..0x007fc` | 67 |
| cache | `0x10000..0x10294` | 24 |
| AFBC | `0x20000..0x2034c` | 12 |

That makes 103 address registers. The limit of 80 entries applies to the table userspace may
add, not to this one.

**A reset proves nothing here.** For the other codecs a reset that works shows that the core has
stopped. For AV1 this is not known. After an error the driver therefore cuts the IOMMU group of
the decoder off from memory for good, and AV1 is gone until the next boot. This is defect M1 of the
[critique](../../../findings/2026-12-20-rewrite-driver-critique-recovery-ownership-rule-duplication.md#defect-register);
the [consolidation plan](../../docs/rewrite-consolidation-plan.md#phases) says how the board could
show that it is too careful. Close and session reset wait for a running frame, so that a killed
program does not trigger it.

## What is left to prove on the board

First repeat the plain decode on the refactored drivers. Then:

### Formats and programs

- 8-bit and 10-bit AV1;
- raster output and AFBC output;
- IVF plus MP4 `av1C` and Matroska `CodecPrivate` inputs;
- `ffmpeg-rockchip av1_rkmpp` null decode and PSNR comparison;
- AV1 decode -> RGA scale/format conversion -> H.264 and HEVC encode;
- FFmpeg decoder `afbc=off`, `afbc=on`, and `afbc=rga` modes where supported;
- GStreamer AV1 decode/transcode when the selected plugin/runtime advertises
  the path.

### Life and recovery

- repeated short streams, EOS/drain, reset, close with queued/active work, and
  parallel sessions;
- malformed, boundary, cross-class, and high-offset register requests;
- allocation/usercopy fault injection at class and binding allocations;
- forced 500 ms timeout and successful subsequent decode;
- VSI IOMMU fault attribution, IRQ masking/refresh, exact-job completion with
  `-EIO`, and successful subsequent decode;
- unbind/rebind with no stale IRQ, mapping, work item, runtime-PM, or session
  references;
- KASAN, KCSAN/lockdep, and warning-free focused builds on both rewrite pins.

For compressed output there is one more question. The driver reports a frame as done when the
decoder is done. That the compressor's last write has reached memory by then is assumed. The
`av1_afbc_*` counters in debugfs record in which order the two interrupts come.

## API choice boundary

This assessment is specifically for RKMPP compatibility. If the only goal is
hardware AV1 playback, the existing Hantro/Verisilicon V4L2 stateless driver is
the smaller kernel-side path. It uses a different userspace contract and does
not make `av1_rkmpp` work.

For the current FFmpeg/Kodi/MPP/RGA stack, the RKMPP rewrite backend is the
relevant path because libmpp already supplies the AV1 parser/HAL and register
recipes. The RKMPP and Hantro drivers cannot bind the AV1 hardware
simultaneously; the board DT must continue to choose one consumer model.
