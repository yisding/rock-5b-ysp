# Rewrite 6.18 KASAN conformance: MPP and decode are clean, the RGA driver rejects every rotation

> Scope: clean-room rewrite drivers, `rewrite-kasan` conformance profile on
> package `Pab4e-Cad24`
> Source: `linux-rock5b:rk3588-rewrite-6.18@c7aab336874b` on Linux 6.18.65;
> `kernel-drivers/tests/run-conformance.sh` default set
> Date: 2026-12-14
> Trust: MEASURED on the board, KASAN/lockdep/kmemleak configuration, one run
> per suite

## Result

This is the first `rewrite-kasan` conformance run to complete every stage.
The August 2026 runs on older tips left empty suite directories behind (see
[the soft-CCU wedge](2026-07-29-rewrite-soft-ccu-dual-core-wedge.md) and the
[intermittent H.26x finding](2026-08-06-rewrite-kasan-media-suite-userspace-fixes-and-intermittent-h264.md)).
The run took 712.5 s on the
[booted debug kernel](2026-12-14-rewrite-6-18-debug-kernel-first-board-boot.md).

| Stage | Result | Detail |
|-------|--------|--------|
| `kunit` | fail (harness) | 111/111 and 152/152; the two "fatal" lines were a scan false positive, fixed below |
| `system-info`, `matrix-identity`, `abi` | pass | `hw_support 0x10210` through the ioctl, so the 0 in the probe log is only the registration-time value |
| `mpp` | pass | 12 of 12, including `mpi_dec_mt_h264`, the case that wedged the board on 2026-07-29 |
| `librga` | fail | 27 of 31 required; all four failures are rotation or rectangle fill |
| `gstreamer` | fail | 96 of 103 required; all seven failures use RGA rotation |
| `ffmpeg` | fail | 13 of 14 required, 11 of 11 diagnostic; the one failure is `vpp_rkrga` crop+transpose |

Every suite's kernel-log scan was clean, lockdep stayed enabled, and every
`*.counters` stage passed. Across the run, MPP completed 10,737 jobs and RGA
1,484, with no timeout, recovery failure, IOMMU fault, spurious IRQ, RGA IRQ
error or quarantine. Decode work was split across both `rkvdec2` cores, and
AV1 ran 420 jobs on `av1dec`.

### Decode output is exact

`psnr_h264_decode_inf`, `psnr_hevc_decode_inf`, `psnr_vp9_decode_inf` and
`psnr_av1_decode_inf` all report `average:inf min:inf`. These are the cases the
intermittent H.26x corruption failed on rewrite kernels in August. The tip
carries the session-dispatch serialization commits (`c50054e70dd9`, `1fc6caf5c950`,
`b48d3f190924`). One clean run does not establish that the intermittent fault is
gone. The encode cases measured 46.42 dB (H.264, minimum 38.29) and 46.93 dB
(HEVC, minimum 44.25) against the 35 dB gate.

### Every failure is an RGA rotation (or rectangle) rejection

The twelve required failures share one cause: the rewrite RGA driver refuses
the job and librga reports `Operation not supported`.

- librga: `rga_transform_rotate_demo`, `rga_transform_rotate_flip_demo`,
  `rga_transform_center_rotate_demo` (90° RGBA 1280×720), and the
  `imrectangle` step of `ysp_librga_smoke`. RGA `unsupported_count` rose by
  exactly 4.
- GStreamer: `roundtrip_h264_rga_rotate{,_270}`,
  `generated_dec_h264_rga_rotate{,_270}` and
  `generated_transcode_h264_rga_to_h265` (`mppvideodec rotation=90`) log
  `RgaBlit ... RGA_BLIT fail: Operation not supported` and then "no valid
  frames found". `enc_h264_bgrx_rga_rotate{,_270}` ran to the suite's 120 s
  timeout. This legacy-blit path did not move `unsupported_count`, so it is
  rejected at a site that does not count.
- FFmpeg: `filter_vpp_rkrga_crop_transpose` fails with `RGA IM2D process
  failed`.

The forward-port production run on 6.18.65 passed every one of these cases
([2026-11-30](2026-11-30-forward-port-6-18-65-production-conformance-run.md)).
Flip, crop, resize, colour conversion, alpha, ROP, async and both RGA3 cores
pass on the rewrite.

### KUnit gate false positive, fixed

The KUnit boot-log scan matches its fatal regex case-insensitively, and this
kernel's release string is `6.18.65-video-rewrite-kasan-rockchip64`. Two USB
root-hub lines inside the KUnit interval (`usb usb7/usb8: Manufacturer: Linux
6.18.65-video-rewrite-kasan-rockchip64 ...`) therefore matched `KASAN`.
`suite-common.sh` now has `suite_dmesg_mask_release`, which replaces the
running release string with `<kernel-release>` before the match. Both the
KUnit check and the per-suite scan use it. Both selftests gained a case where
the release alone must stay clean and, for KUnit, one where a real `BUG:
KASAN:` line beside it must still fail. Re-scanning this boot's KUnit
interval with the fix gives zero fatal lines.

## Evidence and reproduction

- **Exercise:** `sudo env PATH=/usr/sbin:/usr/bin:/sbin:/bin
  PKG_CONFIG=/usr/bin/pkg-config bash kernel-drivers/tests/run-conformance.sh
  --continue`, auto-detected as profile `rewrite-kasan`.
- **Pass/fail signal:** `20261214-203229-conformance-results.tsv` and each
  suite's `summary.tsv`, `dmesg-scan.tsv` and `debugfs-counters-delta.tsv`
  under `../rock-5b/build/rockchip-conformance/logs/rewrite-kasan/`. Local and
  disposable; not committed.
- **Userspace:** the suite's FFmpeg was `ffmpeg-rockchip-81` at `463f542c32`,
  which lacks the W21 backpressure fix `da5befc806`; no transcode case hung.

## Boundary

- Identified on 2026-12-15: the request-validation gate refused the clip
  window librga always sends. It is fixed in source and KVM-guest KUnit only;
  see the [clip-gate finding](2026-12-15-rewrite-rga-clip-gate-rejected-librga-rotate-and-fill.md).
  *Closed 2026-12-17: with that and a second fix,
  [every required case passes](2026-12-17-rewrite-6-18-68-kasan-conformance-passes.md).*
- One run per suite. The decode PSNR result supports, but does not prove, the
  dispatch serialization fix.
- Default set only. `rkmppenc`, `ioctl-fuzz-kasan`, `iommu-stress` and
  `recovery-stress` were not run; `reset-contention` needs a KCSAN build.
