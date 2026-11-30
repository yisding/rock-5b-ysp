# Forward-port 6.18.65 passes the full production conformance set

> Scope: kernel forward port, `0001`–`0108` on Linux 6.18.65, through the
> standard `run-conformance.sh` set
> Source: PPA package `linux-image-ysp-rockchip64`
> `6.18.65+rk3588av1fwport20261128-0ubuntu1~rk1` (series tip `cf2247ae9d59`,
> `linux-rock5b:rk3588-video-6.18`), Launchpad build `34030725`
> Date: 2026-11-30
> Trust: MEASURED on the board, production configuration only, PARTIAL. One
> run per suite.

## Result

On the installed and booted 6.18.65 forward-port, every stage of the standard
conformance set passes. This is the first run with no required failure since
the RKVENC encode corruption was found.

| Stage | Result | Detail |
|-------|--------|--------|
| `system-info`, `matrix-identity`, `abi` | pass | Target and configuration `forward-port` / `production`. |
| `mpp` | pass | 12 of 12 required. |
| `librga` | pass | 31 of 31 required. Diagnostic: 1 fail (`rga_allocator_drm_phy_demo`), 5 samples not built for this platform. |
| `gstreamer` | pass | 103 of 103 required; 31 diagnostic pass, 10 diagnostic fail (VP8 and JPEG encoders, which RK3588 does not offer). |
| `ffmpeg` | pass | 14 of 14 required; all 11 diagnostic cases pass. |

The diagnostic outcomes are the same set as the
[6.18.64 run](2026-11-27-forward-port-6-18-64-production-conformance-run.md).

### The encode cases now pass on the driver fix alone

`system_ffmpeg_encode_h264_options` measured average 47.04 dB (minimum 44.90)
and `system_ffmpeg_encode_hevc_options` 46.70 dB (minimum 44.27), against the
35 dB gate. On 6.18.64 the H.264 case failed at 32.00 dB (minimum 25.26).

The suite's FFmpeg was the binary `git-2026-07-11-844d95e047`, which does not
have the FFmpeg-side sync fix, and the installed system FFmpeg was also the
unfixed `c9428bedaa` package. So the pass is due to forward-port `0108`, which
syncs the source frame in the driver. The
[RKVENC finding](2026-08-16-forward-port-rkvenc-intermittent-encode-corruption.md)
owns the defect and the 96-run loop from the same boot.

### Kernel log

Every suite's fatal scan was clean. MPP and FFmpeg added no kernel-log lines.
librga added 12 and GStreamer 2,160, all RGA request rejections. The GStreamer
lines are 240 rejected requests of eight or nine lines each, where the driver
refuses an unaligned scattered USERPTR source (`iova ... not 16-byte aligned;
unaligned scattered userptr is unsupported`) and the plugin falls back. The
6.18.64 runs logged the same rejection pattern (480 `failed to map job info`
lines here and in run `20261127-133636`), so this is not new with 6.18.65.

## Evidence and reproduction

- **Identity:** ROCK 5B, `6.18.65-ysp-rockchip64` (Launchpad build), booted
  2026-11-30 10:18 PST. Userspace as in the 6.18.64 run: `librockchip-mpp1`
  `1.5.0+git20260805.a8b19653+ds-0ubuntu1~rk1`, `librga2`
  `2.2.0+git20260725.26a50ef-0ubuntu1~rk1`.
- **Exercise:** `run-conformance.sh --target forward-port --configuration
  production --continue`, run by the operator under `sudo`, with the system
  `PATH`, `PKG_CONFIG=/usr/bin/pkg-config` and the 6.18.65 UAPI headers.
- **Pass/fail signal:** `20261130-102425-conformance-results.tsv` (`overall
  pass`, 100.8 s) and each suite's `summary.tsv` and `dmesg-scan.tsv`.
- **Artifacts:** run `20261130-102425` under
  `../rock-5b/build/rockchip-conformance/logs/forward-port/`. Local and
  disposable; not committed.

## Boundary

- Production configuration only. No KASAN/lockdep build of this tail was run,
  and none of the hostile, fault-admission, alias-staging or soft-CCU gates.
- gray256 passed once as an ordinary librga case; it and the two historically
  intermittent RGA2 USERPTR samples were not run as their own repeated gate.
- One iteration per case. The repeated evidence for the encode fix is the
  loop in the RKVENC finding, not this run.
- The Armbian `dff8ebe2` patch layer under this package has boot and
  conformance evidence only; HDMI modes, Wi-Fi and other board functions were
  not tested here.
