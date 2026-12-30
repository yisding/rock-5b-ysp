# Review of the rewrite RGA request gates found three more refusals and an fd leak; fixed on both tips

> Scope: clean-room rewrite drivers, RGA request preflight and ignored-field gate
> Source: `rk3588-rewrite-6.18@3ea94dbd2e72` `rga_rewrite.c`
> `rk_rga_task_clip_is_default()`, `rk_rga_preflight_direct_img()`,
> `rk_rga_prepare_tasks_locked()`; librga fork `im2d_impl.cpp`. Fixes
> `28104b9142ca`, `10c7095fd275`, `697cb614a8ef` (6.18) and `f9f2282bae15`,
> `c41c5dff72b9`, `708f2c98a384` (mainline)
> Date: 2026-12-17
> Trust: SOURCE-INSPECTED, MEASURED (KUnit in a KVM guest only; not run on the board)

> **Gate run 2026-12-17:** `P40a2-Cad24` booted with 111 + 154 KUnit, passed
> conformance, and its P010 rotates are bit-exact on RGA3
> ([finding](2026-12-17-rewrite-6-18-68-kasan-conformance-passes.md)).

## Result

The clip and direct-fd bugs that failed the December conformance runs both came
from `e75c41aa8fe1` (2026-08-11). Reading the request checks that commit added
against librga and the vendor driver found four more defects. New KUnit checks
fail on `3ea94dbd2e72` for every one and pass with the fixes.

| Defect | Effect | Reach |
|--------|--------|-------|
| The clip gate compares im2d's pixel clip with a 10-bit `dst.vir_w` in bytes, then uses the pre-swapped window | Every im2d 90/270° rotate onto raster or tile P010/NV15 refused, `EOPNOTSUPP` | Handle and raw-fd images |
| The preflight bounds `vir_w` at 8192, but 10-bit `vir_w` is a byte stride | P010 wider than 4096 pixels and NV15 wider than 6553 refused, `EINVAL` | Raw fd and userptr images only |
| The preflight returns before any acquire fd is recorded | With `user_close_fence` clear, each refused request leaks an fd, against `ABI.rst` | Callers that leave fd ownership to the driver; the librga fork closes its own |
| The clip gate reads the clip of a LUT load, which librga's `generate_update_lut_req()` never initializes | Refusal depends on stack contents | `IM_UPDATE_LUT`, which librga itself uses only in `imcfa()` |

None of the required conformance cases is known to exercise these, so they do
not explain the nine failures of the `P6376-Cad24` run.

The same review compared RGA2 rotate, mirror, scale and destination-corner
emission with the vendor `rga2_reg_info.c`, and RGA3 rotate and scale emission
with `rga3_reg_info.c`, and found no difference for the requests librga sends.

## The KUnit gate reported PASS on failing cases

`rewrite-kunit-qemu.sh` trusted the status of `kunit.py --raw_output=all`, which
is 0 even when cases fail. The first run of the new checks printed
`pass:151 fail:3` and then `PASS: every case passed`. The script now reads the
TAP stream. The totals it printed before were correct, so check those, not the
verdict line, in older logs.

## Boundary

- Nothing here has run on the board. KUnit shows the requests are admitted, not
  that the hardware output is correct.
- The conformance suites have no 10-bit rotate and no raw-fd 10-bit case wider
  than 4096 pixels, so a green run does not cover the first two fixes.
- The emission comparison was by reading, for raster images.

## Verification gate

Boot `P40a2-Cad24`, the `rewrite-debug` package built from `697cb614a8ef` on
2026-12-17 (it supersedes the unbooted `P115a-Cad24`, which lacks these fixes),
require 111 + 154 KUnit, then pass the
[direct-fd preflight gate](2026-12-16-rewrite-rga-direct-fd-preflight-rejected-preswapped-rotate.md#verification-gate).
Separately, rotate a P010 frame by 90° through im2d and compare its content.
