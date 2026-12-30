# Rewrite 6.18.68 KASAN conformance passes every required case, rotations included

> Scope: clean-room rewrite drivers, `rewrite-kasan` conformance profile on the
> `rewrite-debug` package built from `697cb614a8ef` (`P40a2-Cad24`)
> Source: `linux-rock5b:rk3588-rewrite-6.18@697cb614a8ef` on Linux 6.18.68;
> `kernel-drivers/tests/run-conformance.sh` default set
> Date: 2026-12-17
> Trust: MEASURED on the board, KASAN/lockdep/kmemleak configuration, one run
> per suite; SOURCE-INSPECTED and INFERRED for the RGA2 10-bit write refusal; BOOT-VERIFIED,
> KASAN-CLEAN, PARTIAL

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

### P010 rotate content check

The [request-gate review](2026-12-17-rewrite-rga-review-gate-mismatches.md#verification-gate)
asked for a 90° P010 rotate with its content compared. The new probe
[`rga-p010-rotate-test.cpp`](../kernel-drivers/tests/rga-p010-rotate-test.cpp)
did that on the same boot, from 14:15. It fills a P010 source with a
position-unique 10-bit pattern in both planes and compares every output sample
with a CPU-computed rotation. Each case runs through an imported handle and
through a raw dma-buf fd. It also copies a 4608×16 P010 image, whose 9216-byte
`vir_w` is above the 8192 bound the old preflight applied to it as pixels.

| Core set | 90° and 270°, 256×128 | 4608×16 copy |
|----------|-----------------------|--------------|
| `auto` (librga sends P010 to RGA3) | bit-exact, both paths | bit-exact, both paths |
| `rga3` | bit-exact, both paths; also at 1920×1080 | bit-exact, both paths |
| `rga2` | refused, `EOPNOTSUPP` | refused, `EOPNOTSUPP` |

`strace` shows the RGA2 refusal comes from the kernel: every RGA2 case, handle
and raw fd, gets `EOPNOTSUPP` from the request-submit ioctl. The rewrite's
`rk_rga2_format_info()` returns `-EOPNOTSUPP` for every 10-bit format when
`write` is set, so RGA2 reads 10-bit but never writes it. That refusal has
been there since the driver's first commit, `ea3d237974c0` (2026-07-01).

The vendor driver is inconsistent on the same point. Its capability table,
`rga2e_output_raster_format` in `rga_hw_config.c`, lists the four 10-bit
semiplanar formats as RGA2 outputs. But `RGA2_set_reg_dst_info()` in
`rga2_reg_info.c` has no 10-bit case in its destination-format switch; its
only 10-bit cases set tile block sizes. A raster 10-bit destination there would
leave `dst_format` at 0, which is RGBA8888. The rewrite's refusal therefore
looks like the safer reading of the hardware, not a missing feature, but that
is inferred from source only: nothing has measured what the vendor driver or
the forward port writes for an RGA2 P010 destination. Nothing userspace sends by
default reaches this case, because librga schedules 10-bit work on RGA3. The
kernel logged nothing during any of these runs.

The probe's reference was checked without a device first. `--self-test` builds
each of the four transposing orientations on the CPU and requires the scorer to
accept exactly that one and reject the other three.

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
- The conformance suites have no 10-bit rotate and no raw-fd 10-bit case wider
  than 4096 pixels. Only the separate P010 probe above covers those two
  [request-gate fixes](2026-12-17-rewrite-rga-review-gate-mismatches.md), and
  only on RGA3 and for raster P010; NV15 and tile layouts were not run. The
  fd-leak and LUT fixes are still KUnit-only.
- RGA2 cannot write 10-bit on the rewrite. Whether the hardware can is not
  settled: the vendor capability table says yes and the vendor register code
  says no. An RGA2 P010 destination on the forward port, checked for content,
  would decide it.
- Default set only. `rkmppenc` is not installed on the board, and
  `reset-contention` needs a KCSAN build. The opt-in stress stages ran after a
  reboot the same day. `ioctl-fuzz-kasan` failed only on a scanner false
  positive (fixed in `10ba638`), and `iommu-stress` crashed the board through
  RGA2; see the
  [RGA2 fuzz crash finding](2026-12-17-rewrite-rga2-scattered-userptr-fuzz-crashes-board.md).
  `recovery-stress` had not run then; it passed on 2026-12-20.
- The lockdep report disabled lockdep for this boot. Reboot before any
  lockdep-dependent stage.
- KASAN timings say nothing about performance, and no forward-port paired
  comparison was run.

## Next gate

*Done 2026-12-20 and 2026-12-28: the three stress stages
[pass](2026-12-17-rewrite-rga2-scattered-userptr-fuzz-crashes-board.md#opt-in-stages-on-p7e7d-cad24),
and the quality drop
[no longer occurs](2026-12-28-rewrite-6-18-alpha-first-board-boot-production-conformance.md#encoder-quality-no-longer-dips).*

The stress stages are blocked on the
[RGA2 fuzz crash](2026-12-17-rewrite-rga2-scattered-userptr-fuzz-crashes-board.md#next-gate).
Once it is understood, rerun `ioctl-fuzz-kasan`, `iommu-stress` and
`recovery-stress`. Repeat `ffmpeg_encode_h264_options` to see whether its quality drop recurs,
and keep running `rga-p010-rotate-test` on each new rewrite build.
