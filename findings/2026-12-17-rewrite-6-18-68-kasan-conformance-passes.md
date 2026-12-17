# Rewrite 6.18.68 KASAN conformance passes every required case, rotations included

> Scope: clean-room rewrite drivers, `rewrite-kasan` conformance profile on the
> `rewrite-debug` package built from `697cb614a8ef` (`P40a2-Cad24`)
> Source: `linux-rock5b:rk3588-rewrite-6.18@697cb614a8ef` on Linux 6.18.68;
> `kernel-drivers/tests/run-conformance.sh` default set
> Date: 2026-12-17
> Trust: MEASURED on the board, KASAN/lockdep/kmemleak configuration, one run
> per suite; BOOT-VERIFIED, KASAN-CLEAN, PARTIAL

## Result

The board booted `6.18.68-video-rewrite-kasan-rockchip64` with `uname -v`
ending `g697cb614a8ef`. Boot KUnit passed 111/111 and 154/154 with no sanitizer
report. The `rewrite-kasan` conformance run that followed (`20261217-101210`,
500.2 s) passed all twelve stages:

| Stage | Result | Previous run (`P6376-Cad24`, 2026-12-16) |
|-------|--------|------------------------------------------|
| `kunit`, `system-info`, `matrix-identity`, `abi` | pass | pass |
| `mpp` | 12/12 | 12/12 |
| `librga` | 31/31 required | 30/31 |
| `gstreamer` | 103/103 required | 96/103 |
| `ffmpeg` | 14/14 required, 11/11 diagnostic | 13/14 |
| every `*.counters` stage | pass | pass |

This closes the
[direct-fd preflight verification gate](2026-12-16-rewrite-rga-direct-fd-preflight-rejected-preswapped-rotate.md#verification-gate).
`ysp_librga_smoke`, FFmpeg `vpp_rkrga` crop+transpose and all seven GStreamer
rotate cases pass. That includes `generated_transcode_h264_rga_to_h265` and the
two `enc_h264_bgrx_rga_rotate{,_270}` encoder cases, which ran in about one
second instead of timing out at 120 s. The encoder cases were not traced on the
failing kernel, but they pass with the preflight fix, which supports the
attribution in that finding. The 180° variants and the three librga transform
demos still pass.

### Kernel state through the run

- Every suite's kernel-log scan was `clean`, with `lockdep_state 1`.
- The run took MPP's cumulative `started_job_count` to 11,002 and RGA's to
  1,907. No timeout, recovery-failure, IOMMU-fault, spurious-IRQ or quarantine
  counter moved.
- The RGA event ring holds the same four entries as on 2026-12-16: two
  `reject-config` (`-22`) from the ABI stage's deliberate bad-config probes, and
  two `reject-validate` (`-95`) from the smoke test's unsupported AFBC32x8 and
  RFBC64x4 probes. No new `reject-*` event.
- librga's `dmabuf_rga2_map_failure_count +1` and `unsupported_count +2` match
  the previous two runs. The map failure coincides with the one new kernel line
  in that suite, `swiotlb buffer is full (sz: 1048576 bytes)` on `rga2`, which
  also appears in the 2026-12-14 and 2026-12-16 runs. That is the deliberately
  unimplemented [RGA2 staging design](2026-08-08-rewrite-rga2-dmabuf-staging-design.md).

### Output quality

H.264, HEVC and VP9 decode, plus diagnostic AV1, are bit-exact (`average:inf
min:inf`), as on the two earlier runs. Crop+transpose measured 38.93 dB average,
38.20 dB minimum. The HEVC Main10 P010 RGA case is bit-exact.

`ffmpeg_encode_h264_options` passed its 35 dB average gate but lower than
before:

| Run | Average | Worst frame |
|-----|---------|-------------|
| 2026-12-14 | 46.42 dB | 38.29 dB |
| 2026-12-16 | 46.94 dB | 41.19 dB |
| 2026-12-17 | 42.63 dB | 27.73 dB |

The HEVC options case also varies between runs (44.35/32.73 dB on 2026-12-16,
44.87/34.77 dB here). Nothing in this run identifies the cause, so this is a
recorded anomaly, not a defect.

### After the run

About 1 h 45 min after the suites finished, two reports appeared:

- **12:04:17, lockdep:** "possible circular locking dependency detected" in
  `kworker` running `dbs_work_handler`. cpufreq `ondemand` →
  `dev_pm_opp_set_rate` → `regulator_set_voltage` → RK806 regmap → SPI
  `__spi_sync` holding `&ctlr->io_mutex` → `rockchip_spi_runtime_resume` →
  `clk_prepare` → `prepare_lock`. The cycle is `prepare_lock` →
  `&ctlr->bus_lock_mutex` → `&ctlr->io_mutex`, closed through `fs_reclaim`
  (`clk_notifier_register` in `dw8250_probe`) and the SPI-NOR/mtdblock read
  path. No rewrite-driver frame appears. This matches the report on the
  [2026-12-14 first boot](2026-12-14-rewrite-6-18-debug-kernel-first-board-boot.md),
  whose header that capture cut off; this one is complete. Lockdep is off for
  the rest of the boot.
- **12:05:24, kmemleak:** "3 new suspected memory leaks". At 14:04 the kmemleak
  report was empty, and a forced scan at 14:04:57 added no report. The objects
  were therefore freed or referenced again before anyone read them, which makes
  them transient false positives. Their backtraces are lost, so they cannot be
  attributed.

## Evidence and reproduction

- **Identity:** `uname -v` ends `(g697cb614a8ef)`. The run's `kunit.tsv`
  correlates both suites to source commit `697cb614a8ef`, package
  `linux-image-video-rewrite-kasan-rockchip64=27.02.0-trunk` and config
  `2d818319c439…`. `matrix-identity` confirms both rewrite drivers and KASAN,
  with neither vendor driver nor KCSAN present.
- **Exercise:** `sudo env PATH=/usr/sbin:/usr/bin:/sbin:/bin
  PKG_CONFIG=/usr/bin/pkg-config bash kernel-drivers/tests/run-conformance.sh
  --continue`, auto-detected as `rewrite-kasan`, started about 6 min after boot.
- **Pass/fail signal:** `20261217-101210-conformance-results.tsv`
  (`overall run pass 0`) and each suite's `summary.tsv`, `dmesg-scan.tsv` and
  `debugfs-counters-delta.tsv` under
  `../rock-5b/build/rockchip-conformance/logs/rewrite-kasan/`. Local and
  disposable; not committed.
- **After-run reports:** `journalctl -k -b` for this boot. kmemleak was checked
  with `cat /sys/kernel/debug/kmemleak` and then `echo scan` into the same file.

## Boundary

- One run per suite. The bit-exact decode supports, but does not prove, that
  the August intermittent H.26x corruption is gone.
- The suites have no 10-bit rotate and no raw-fd 10-bit case wider than 4096
  pixels. This green run therefore does not exercise two of the
  [2026-12-17 request-gate fixes](2026-12-17-rewrite-rga-review-gate-mismatches.md).
  Their P010 90° rotate content check is still open, and the fd-leak and LUT
  fixes are KUnit-only.
- Default set only. `ioctl-fuzz-kasan`, `iommu-stress` and `recovery-stress`
  were not run. `rkmppenc` is not installed on the board, and `reset-contention`
  needs a KCSAN build.
- The lockdep report disabled lockdep for this boot. Reboot before any
  lockdep-dependent stage.
- KASAN timings say nothing about performance, and no forward-port paired
  comparison was run.

## Next gate

Reboot into the same package, confirm 111 + 154 KUnit, then run
`run-conformance.sh --continue --only ioctl-fuzz-kasan,iommu-stress,recovery-stress`.
Separately, rotate a P010 frame by 90° through im2d onto a raw dma-buf and
compare its content, and repeat `ffmpeg_encode_h264_options` to see whether
its quality drop recurs.
