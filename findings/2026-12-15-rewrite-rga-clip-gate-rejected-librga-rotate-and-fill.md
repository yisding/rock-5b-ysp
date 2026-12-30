# Rewrite RGA refused librga's clip window, which rejected every 90/270° rotate and imrectangle

> Scope: clean-room rewrite drivers, `rockchip_rga_rewrite` request validation
> Source: `linux-rock5b:rk3588-rewrite-6.18`, fix `b54e909bd14d` on the
> `v6.18.64` base, `78374112cfe3` after the 6.18.68 rebase; librga
> `yisding/librga@58064e3` `core/NormalRga.cpp`
> Date: 2026-12-15
> Trust: MEASURED for the cause (kretprobe trace on the board, booted
> `Pab4e-Cad24`). The fix is KUnit-verified in the KVM guest.

> **Gate run 2026-12-16 and 2026-12-17:** on the board the fix cured the librga
> demos, but raw-fd rotates failed
> [a second check](2026-12-16-rewrite-rga-direct-fd-preflight-rejected-preswapped-rotate.md).
> With both fixes
> [every required case passes](2026-12-17-rewrite-6-18-68-kasan-conformance-passes.md).

## Result

The [first `rewrite-kasan` conformance run](2026-12-14-rewrite-6-18-kasan-first-conformance-run.md)
lost all twelve required cases to `EOPNOTSUPP` from the RGA driver: every
librga, GStreamer and FFmpeg 90/270° rotate, and the `imrectangle` step of
`ysp_librga_smoke`. The rejecting check is
`rk_rga_task_validate_ignored_semantics`. It runs first in
`rk_rga_task_hw_type_mask`, before either core's validator, and refused the
`rga_req.clip` window that librga's legacy paths always send.

| Probe (kretprobe, one `rga_transform_rotate_demo`) | Return |
|----------------------------------------------------|--------|
| `rk_rga_task_validate_ignored_semantics` | `-95` |
| `rk_rga_task_hw_type_mask` | `-95` |
| `rk_rga_hw_get_for_job` | `0` |
| `rk_rga_job_queue_ref` | `-95` |

Nothing reached `rk_rga3_validate_bitblt`, `rk_rga2_validate_bitblt` or either
emitter. This path records no `reject-validate` or `reject-emit` event in the
debugfs ring, which is why the ring showed nothing for the failures.

### The two clip shapes librga sends

- **`RgaBlit`** (`NormalRga.cpp:1143`) sets the clip to the destination
  canvas, `[0, vir_w - 1] × [0, vir_h - 1]`. For a 90° rotate it also
  pre-swaps the destination `act_w`/`act_h` but leaves `vir_*` in canvas
  orientation. A 1280×720 → 720×1280 rotate therefore arrives with clip
  `xmax = 719` against a window right edge of 1280, and the gate's "clip covers
  the window" test failed.
- **`RgaCollorFill`** (`NormalRga.cpp:1714`) sets `[0, act_w - 1] ×
  [0, act_h - 1]` with no offset. `imrectangle` draws four strips at non-zero
  offsets, so none of them was covered.

The vendor driver never reads `req->clip`; its only clip handling is the CSC
range clip. Its uapi header documents the default as the destination canvas.
The gate came in with `5331eea10842` ("harden rewrite driver boundaries",
2026-08-11), whose message gives no rationale. The existing KUnit rotate
fixtures passed because none of them sets `clip`.

### Fix

`rk_rga_task_clip_is_default` now also accepts:

- a clip that covers the whole destination canvas, which cannot cut an
  in-bounds window; and
- for colour fills only, librga's exact `[0, act_w - 1] × [0, act_h - 1]`
  form, which the vendor driver ignores and fills unclipped.

Any other clip that does not cover the emitted window is still refused with
`-EOPNOTSUPP`. The new `rk_rga_librga_clip_forms_kunit` checks both librga
forms and a one-pixel-narrower variant of each, plus the fill form on a
bitblt, which must stay refused. checkpatch is clean. In the KVM guest
(`rewrite-kunit-qemu.sh`, lockdep build) MPP 111/111 and RGA 153/153 passed
at `b54e909bd14d` with no kernel report, and again at the rebased tip
`78374112cfe3` on Linux 6.18.68. The rebase replayed all 473 commits with
identical diffs (`git range-diff`); the pre-rebase tip is kept as
`backup/rk3588-rewrite-6.18-pre-6.18.68`, locally and on the fork.

## Evidence and reproduction

- Tracer: a root shell script placed `r:` kretprobes in the `rgarot` group on
  twelve candidate functions, ran
  `build/rockchip-conformance/out/librga-samples/bin/rga_transform_rotate_demo`
  once and removed the probes. librga's own log line shows the rejected
  request: `src 1280×720`, `dst 720×1280` canvas, `rotate[90(0x1)]`. Seven
  candidate functions are inlined or static and were not probed; the trace
  did not need them. The demo ran without the suite's input file, which
  does not matter here: librga submits the request either way.

## Boundary

- Guest evidence only. No board kernel carries the fix, and no librga,
  GStreamer or FFmpeg case has been rerun with it.
- The cause is traced only for `rga_transform_rotate_demo`. The other two
  librga rotate demos, the GStreamer rotates, FFmpeg `crop_transpose` and
  `imrectangle` go through the same `RgaBlit`/`RgaCollorFill` clip code, but
  no trace was taken for them. The two GStreamer `enc_*_rga_rotate` 120 s
  timeouts are presumed to be the same rejection, but that is not shown.
- Mainline: the fix was cherry-picked to `rk3588-rewrite-mainline` as
  `c51f2e7c0a91`, leaving `rga_rewrite.c` byte-identical between the two
  lines (blob `0b8919b07f09`), and 111 + 153 KUnit pass there in the KVM
  guest too.

## Next gate

Build a `rewrite-debug` package from the rebased 6.18 tip, boot it, and rerun
the librga, GStreamer and FFmpeg stages of `run-conformance.sh`. All twelve
cases should pass, with no new `reject-*` events and `unsupported_count`
unchanged.
