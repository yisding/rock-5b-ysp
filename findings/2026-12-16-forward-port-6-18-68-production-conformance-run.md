# Forward-port 6.18.68 passes production conformance, the encode loop and the RGA2 USERPTR repeats

> Scope: kernel forward port, `0001`–`0109` on Linux 6.18.68, through the
> standard `run-conformance.sh` set plus the RKVENC encode loop and repeated
> RGA2 USERPTR samples
> Source: PPA package `linux-image-ysp-rockchip64`
> `6.18.68+rk3588av1fwport20261215-0ubuntu1~rk1` (series tip `a19115942524`,
> `linux-rock5b:rk3588-video-6.18`), Launchpad build `34168696`
> Date: 2026-12-16
> Trust: MEASURED on the board, production configuration only, PARTIAL. One
> conformance run; the loops are repeated runs within the same boot.

## Result

The first boot of the 6.18.68 forward-port passes every stage of the standard
conformance set, as 6.18.65 did. This is also the first conformance run that
measures `0109`, which rate-limits the RGA error messages.

| Stage | Result | Detail |
|-------|--------|--------|
| `system-info`, `matrix-identity`, `abi` | pass | Target and configuration `forward-port` / `production`. |
| `mpp` | pass | 12 of 12 required. |
| `librga` | pass | 31 of 31 required. Diagnostic: 1 fail (`rga_allocator_drm_phy_demo`), 5 samples not built for this platform. |
| `gstreamer` | pass | 103 of 103 required; 31 diagnostic pass, 10 diagnostic fail (VP8 and JPEG encoders, which RK3588 does not offer). |
| `ffmpeg` | pass | 14 of 14 required; all 11 diagnostic cases pass. |

The overall run took 206.5 s, against 100.8 s for 6.18.65. It ran alongside a
local KASAN kernel compile, so the timings say nothing about the kernel. The
diagnostic outcomes are the same set as the
[6.18.65 run](2026-11-30-forward-port-6-18-65-production-conformance-run.md).
`system_ffmpeg_encode_h264_options` measured average 47.59 dB (minimum 44.27)
and `system_ffmpeg_encode_hevc_options` 46.97 dB (minimum 44.67), against the
35 dB gate.

### `0109` bounds the GStreamer kernel-log flood

Every suite's fatal scan was clean. MPP and FFmpeg added no kernel-log lines,
and librga added 12, as on 6.18.65. GStreamer added 90, down from 2,160. These
are the same rejection that 6.18.65 logged 240 times: the driver refuses an
unaligned scattered USERPTR source (`iova ... not 16-byte aligned; unaligned
scattered userptr is unsupported`) and the plugin falls back. Each of the
nine messages in that sequence now appears exactly 10 times, which is the
per-call-site limit `0109` applies. Every required case that triggers the
rejection still passes.

### Encode loop: 72 of 72 bit-identical

`rkvenc-encode-loop.sh`, 12 runs in each of the `plain`, `device0` and
`device1` modes, with the suite's unfixed FFmpeg `844d95e047` as the encoder,
so the driver's `0108` sync is the only cache fix in play:

| Codec | Distinct bitstreams per mode | Runs below 35 dB | PSNR average |
|-------|-----------------------------:|-----------------:|--------------|
| H.264 | 1 / 12 | 0 | 48.53 dB |
| HEVC | 1 / 12 | 0 | 46.22 dB |

The PSNR values are identical to the 6.18.65 loop in the
[RKVENC finding](2026-08-16-forward-port-rkvenc-intermittent-encode-corruption.md).
The loop added no kernel-log line.

### RGA2 USERPTR samples: 150 of 150

`rga_cvtcolor_gray256_demo`, `rga_transform_center_rotate_demo` and
`rga_rop_demo` each ran 50 times in a row as the unprivileged `video` user,
classified with the suite's own `classify_librga_sample_status`. All 150 runs
pass and the kernel log gained no line, so there was no under-4-GiB policy
rejection, SWIOTLB mapping failure, IOMMU fault or warning. This is the
repeated runtime result the
[`0097` verification gate](2026-08-11-forward-port-rga2-contiguous-userptr-rejection.md#verification-gate)
asks for. The RGA debugfs counters are root-only and were not read for these
loops; the conformance run's `librga` stage did read them.

### Comparator: only encoded bitstreams differ

`*-suite-compare.sh` against the 6.18.65 run reports no case-result or
performance regression. All 29 librga artifacts and every decoded-frame
checksum are identical (corrected 2026-12-28 from 66, which also counted the
37 case rows). It exits 1 on 16 artifact mismatches, all of them
encoded bitstreams: six MPP and GStreamer encodes with CBR, slices or
multiple threads, and ten FFmpeg encode and transcode outputs. The
6.18.64→6.18.65 comparison shows the same kind of mismatch on many of the
same cases.

One of them, GStreamer `enc_h264_rc_fixqp`, had matched between 6.18.64 and
6.18.65. Ten repeats of its exact pipeline on this boot produced the 6.18.65
bitstream four times and the 6.18.68 one six times. Both decode to 43.5 dB
(minimum 43.2 dB) against the `videotestsrc` source frames, so the difference
is harmless run-to-run variation in that pipeline, not a kernel change or the
stale-input corruption, which measured 25–32 dB.

### Boot identity and health

- The `vmlinuz` in the downloaded PPA deb and `/boot/vmlinuz-6.18.68-ysp-rockchip64`
  both have md5 `7dd58c9eb20810f7cd050f7b8e2fc531`. The deb's sha256 is
  `6d37bfd9c46061465d0834da96ae738149e15739e59b70207c0fc0d9c95a7c83`.
  `/sys/kernel/notes` SHA-256 is
  `02ff8608b6910e89832412f428e93be025c59bfb53472257caf608757dd96d83`.
- Booted 2026-12-15 20:14 PST. After 10.5 hours of uptime the kernel was
  untainted and the whole boot's kernel journal (944 lines) had no match for
  `SUITE_DMESG_FATAL_RE`. `/dev/mpp_service`, `/dev/rga` and the DRM nodes
  were present.
- `test-decode.sh` passed, and `decode-differential.sh` was bit-exact against
  software for H.264, H.265, VP9 and AV1.

## Evidence and reproduction

- **Identity:** ROCK 5B, `6.18.68-ysp-rockchip64` (Launchpad build) on
  Armbian's `bb94f01e` patch layer. Userspace: `librockchip-mpp1`
  `1.5.0+git20260805.a8b19653+ds-0ubuntu1~rk1`, `librga2`
  `2.2.0+git20260725.26a50ef-0ubuntu1~rk1`, system FFmpeg
  `8.0.3+rockchip+git20261130.52244650d8-0ubuntu1~rk1`. The suite's FFmpeg is
  the binary `git-2026-07-11-844d95e047`.
- **Exercise:** `run-conformance.sh --target forward-port --configuration
  production --continue`, run by the operator under `sudo`, with the system
  `PATH`, `PKG_CONFIG=/usr/bin/pkg-config`, and `KERNEL_UAPI` and
  `KERNEL_ARCH_UAPI` pointing at `/usr/src/linux-headers-6.18.68-ysp-rockchip64`.
  Device-free `--validate` passed every stage with the same environment.
  `CODEC=h264|hevc rkvenc-encode-loop.sh 12`. The USERPTR repeats were a
  scratch loop around the sample binaries in
  `../rock-5b/build/rockchip-conformance/out/librga-samples/bin`.
- **Pass/fail signal:** `20261216-065722-conformance-results.tsv` (`overall
  pass`), each suite's `summary.tsv` and `dmesg-scan.tsv`, and each loop's
  `summary.tsv`.
- **Artifacts:** conformance run `20261216-065722` under
  `../rock-5b/build/rockchip-conformance/logs/forward-port/`, encode loops
  `../rock-5b/build/rkvenc-encode-loop/20261216-fwport6.18.68-{h264,hevc}`.
  Local and disposable; not committed.

## Boundary

- Production configuration only. No KASAN/lockdep build of this tail was run,
  and none of the alias-staging, hard-CCU fallback, ownership,
  fault-admission or hostile gates.
- HDMI output was not checked. Both connectors read `disconnected` because
  no display was attached, so the Armbian `bb94f01e` dw-hdmi-qp change has no
  runtime evidence here. The `hdmi0-sound` and `hdmi1-sound` deferred-probe
  lines are the same two the 6.18.66 boots logged; the command line
  blacklists `snd_soc_hdmi_codec`.
- One conformance iteration per case. The RGA2 USERPTR repeats are 50 runs
  each, not a soak, and did not read the root-only counters.
- Wi-Fi, storage and other board functions were not tested.
