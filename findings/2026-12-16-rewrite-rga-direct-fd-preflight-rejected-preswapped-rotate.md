# Rewrite RGA direct-fd preflight refused librga's pre-swapped 90/270-degree destination; fixed on both tips

> Scope: clean-room rewrite drivers, RGA request preflight; board run on the
> `rewrite-debug` package `P6376-Cad24`
> Source: `linux-rock5b:rk3588-rewrite-6.18@78374112cfe3` (booted) on Linux
> 6.18.68; `rga_rewrite.c` `rk_rga_preflight_direct_img()`. Fix
> `3ea94dbd2e72` (6.18) and `a7a0bc318c43` (mainline)
> Date: 2026-12-16
> Trust: MEASURED (board conformance run, kretprobe trace and `strace` on the
> board; fix KUnit in a KVM guest).

> **Gate closed 2026-12-17:** the fix ran on the board and every rotate case
> passes ([finding](2026-12-17-rewrite-6-18-68-kasan-conformance-passes.md)).

## Result

`P6376-Cad24`, the 6.18.68 debug build with the librga clip fix, was installed
and booted. KUnit passed 111/111 and 153/153 on hardware, and the
`rewrite-kasan` conformance run that followed passed `kunit`, `system-info`,
`matrix-identity`, `abi` and `mpp` (12/12). Every suite's kernel-log scan was
clean with lockdep still enabled. Every `*.counters` stage passed, with no
timeout, IOMMU fault, recovery failure or quarantine.

The clip fix worked for the cases it was aimed at. Every librga rotate,
rotate+flip, centre-rotate and rectangle demo now passes. The run still failed
in three suites:

| Suite | Required | Not passing |
|-------|----------|-------------|
| `librga` | 30/31 | `ysp_librga_smoke`, at its dma-buf rotate step |
| `gstreamer` | 96/103 | the same seven rotate cases as on 2026-12-14: four decode and one transcode `fail`, two `mpph264enc rotation=` cases `timeout` |
| `ffmpeg` | 13/14 | `vpp_rkrga` crop+transpose |

Every one of these is an RGA 90° or 270° rotate onto a buffer passed as a raw
dma-buf fd. librga's `RGA_BLIT` gets `-EINVAL`, not the `-EOPNOTSUPP` of the
clip bug. The debugfs event ring recorded nothing for them; its four entries
are the ABI stage's deliberate bad-config probes and the smoke test's
unsupported AFBC32x8/RFBC64x4 probes.

## Root cause

A kretprobe trace of one failing GStreamer decode+rotate
(`mppvideodec rotation=90`, NV12 320×240 onto a 256×144 BGRx canvas) recorded
five refused blits. Each returned `-22` from `rk_rga_preflight_direct_task`,
which passed it up through `rk_rga_prepare_tasks_locked` to
`rk_rga_ioctl_blit`. None reached validation, emission or the event ring.

The preflight runs only for images passed as raw dma-buf fds or userptrs.
Handle-imported images skip it, which is why the librga demos pass.
`rk_rga_preflight_direct_img()` bounds `x_offset + act_w` by `vir_w` and
`y_offset + act_h` by `vir_h`. librga's legacy transform path submits a 90/270°
destination window pre-swapped: `act_w` carries the canvas height, while
`vir_w`/`vir_h` stay in canvas orientation. This is the same convention the
[clip-gate finding](2026-12-15-rewrite-rga-clip-gate-rejected-librga-rotate-and-fill.md)
describes. So the GStreamer request arrives as act 144×256 on a 256×144 canvas,
FFmpeg's as 640×360 on a 384-wide canvas, and the smoke test's as 256×128 on a
128×256 canvas. The preflight rejects all three.

`rk_rga2_validate_bitblt()` already un-swaps before the same comparison, and
the RGA3 emit KUnit cases submit the swapped form. No KUnit case sent a
swapped rotate through the direct-fd preflight, so the 153/153 KUnit pass
could not catch this.

The two GStreamer encoder cases fail through the same ioctl. With this boot,
`strace` of `mpph264enc rotation=90` on BGRx input shows `RGA_BLIT_SYNC`
returning `EINVAL`. The plugin's `gst_mpp_rga_do_convert` logs `failed to blit`
and the pipeline never finishes, which the suite reports as a 120 s timeout.
That they share the preflight cause is inferred from the matching errno and
request shape; it was not traced.

## Fix

`3ea94dbd2e72` (`rk3588-rewrite-6.18`), cherry-picked as `a7a0bc318c43`
(`rk3588-rewrite-mainline`), both fast-forwards pushed to the fork. When the
image is the destination and the request rotates by 90 or 270 degrees,
`rk_rga_preflight_direct_img()` checks a canvas-oriented copy of it.
`rk_rga2_decode_transform()` uses the same rule to set `rot_90`. The
row-stride check also uses that copy, since for 10-bit raster images it bounds
`x_offset + act_w` the same way. Classification still sees the caller's
pointer, because it selects the MMU flag by image identity. Per-image rotate
modes keep the raw window and are still refused by the validators.

A new KUnit case, `rk_rga_direct_rotate_preswapped_dst_kunit`, exercises the
GStreamer and FFmpeg shapes at 90° and 270°. It also checks that the bound
still holds for 0°, 180°, a too-small canvas, a swapped source and a per-image
rotate mode, and that the new helper agrees with `rk_rga2_decode_transform()`
for all four orientations. The manifest is now 111 + 154. Both tips pass 265/265 in
the KVM guest, and `rga_rewrite.c` stays byte-identical between them. The
ownership audit (2,326 signals/tree) and writer inventory (118) are unchanged;
only their source-head pins moved.

## Evidence and reproduction

- **Board run:** `sudo env PATH=/usr/sbin:/usr/bin:/sbin:/bin
  PKG_CONFIG=/usr/bin/pkg-config bash kernel-drivers/tests/run-conformance.sh
  --continue`, auto-detected as `rewrite-kasan`, 711.6 s. Results are in
  `20261216-140403-conformance-results.tsv` and the per-suite directories
  under `../rock-5b/build/rockchip-conformance/logs/rewrite-kasan/`. Local
  and disposable; not committed.
- **Trace:** a root script placed `r:` kretprobes on thirteen legacy-blit
  functions. Four are `.constprop.0` clones and need that suffix in the
  probe target. The script then ran the pipeline above with the suite's
  `GST_PLUGIN_PATH`.
- **Fix gate:** `bash kernel-drivers/tests/rewrite-kunit-qemu.sh <tree>` on
  both worktrees, `PASS: every case passed with no kernel report`.

## Boundary

- The fix has not run on the board. Whether each rotate then passes RGA2/RGA3
  validation and produces correct output is unknown. The KUnit case only
  shows that the preflight now admits these requests and still rejects the
  malformed ones.
- The two encoder timeouts are attributed to this cause by errno and request
  shape, not by a trace. If they persist after the fix, trace them
  separately. The plugin hanging after a refused blit is a userspace bug
  either way.
- One run per suite. The diagnostic-only failures (VP8/JPEG encoders,
  `drm_phy`) are unchanged and not part of this gate.

## Verification gate

Build a `rewrite-debug` package from `3ea94dbd2e72`, install and boot it, and
require 111 + 154 KUnit cases on the board. Then rerun `run-conformance.sh`
and require `ysp_librga_smoke`, the seven GStreamer rotate cases and FFmpeg
`vpp_rkrga` crop+transpose to pass, with the stages that pass now still
passing and no new `reject-*` events.
