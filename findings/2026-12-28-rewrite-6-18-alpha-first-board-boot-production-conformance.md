# Rewrite 6.18 PPA alpha boots and passes conformance; its RGA output matches the forward port

> Scope: clean-room rewrite MPP and RGA drivers (status track 4), first board
> run of the PPA alpha and of every driver change since 2026-12-20
> Source: `linux-rockchip64-ysp-alpha-6.18`
> `6.18.68+rk3588rewritealpha20261224-0ubuntu1`, built from
> `rk3588-rewrite-armbian-6.18.68@4bbcd48c3a35` (rewrite tip `f83a72ab6867`)
> Date: 2026-12-28
> Trust: MEASURED on the board, release configuration without sanitizers, one
> conformance run; BOOT-VERIFIED; SOURCE-INSPECTED for the KUnit gate; INFERRED
> where marked; PARTIAL

## Result

The 6.18 rewrite alpha was installed from the PPA and booted on 2026-12-28. It is
the first rewrite kernel from the archive to run on the board, the first without
KASAN and lockdep, and the first with the
[second review](2026-12-22-rewrite-bug-hunt-fixes-and-ownership-subtraction.md),
[third review](2026-12-23-rewrite-third-review-iotlb-and-overlay-placement.md) and
[reduction](2026-12-23-rewrite-drivers-reduced-vm-checked.md) commits.

- Boot KUnit passed 111 MPP + 155 RGA cases with none skipped.
- Conformance run `20261228-170122` passed all 11 stages in 154 s.
- **All 29 librga output artifacts are byte-identical to the
  [forward port's on 6.18.68](2026-12-16-forward-port-6-18-68-production-conformance-run.md).**
  The last KASAN build of the rewrite, `P7e7d-Cad24`, differed on 11 of them.
- The kernel log gained no line during any test, and no timeout, reset, IOMMU
  fault, quarantine or leak counter moved.

No KASAN build of this source has run, and nothing was unbound under load. See
[Boundary](#boundary).

### Conformance

`run-conformance.sh --target rewrite --configuration production --skip kunit --continue`

| Suite | Required | Diagnostic |
|-------|----------|------------|
| MPP | 12/12 | none |
| librga | 31/31 | 1 fail, 5 not built |
| GStreamer | 103/103 | 31 pass, 10 fail |
| FFmpeg | 14/14 | 11/11, AV1 included |

The diagnostic failures are the usual ones: `rga_allocator_drm_phy_demo` and
GStreamer's VP8 and JPEG encoder cases. KUnit was skipped because its gate could
not read a PPA kernel; that is [fixed below](#the-kunit-gate-now-accepts-ppa-kernels).

- H.264, HEVC, VP9, AV1 and Main10 P010 decode in the FFmpeg suite is bit-exact.
- The RGA3 cores now take ordinary work: 974 of the GStreamer suite's 1,278 RGA
  tasks, against 304 on RGA2. That is the scheduling change the second review
  made.
- `misaligned_base_reject_count` and `rga2_mmu_sink_hit_count` stayed 0.

### Against the forward port and the KASAN build

The suite comparators against KASAN run `20261220-170450` show no case that got
worse. They exit 1 on artifact mismatches: MPP 3, librga 11, GStreamer 2, FFmpeg
10. The 11 librga ones are scaling and colour-conversion outputs, and on all of
them the alpha is the build that equals the forward port. The likely reason is
that these jobs now run on the core the vendor driver picks; INFERRED, since the
core was not recorded per artifact. The rest are encoded bitstreams, which also
differ between two forward-port runs.

One of those was followed up. `mpi_rc2_h264` gave two different files over 80
repeats, 29 and 51 times. They differ only in the last packet, and the quality is
equal. The forward port has only been seen to give the first. End-of-stream timing
is the likely cause; INFERRED.

### The review gates

The second and third reviews asked for specific board checks. They named a
`rewrite-debug` build; these ran on the alpha, so they cover behaviour and not
memory safety.

| Check | Result |
|---|---|
| RGA3 copy at non-zero destination offsets ([second](2026-12-22-rewrite-bug-hunt-fixes-and-ownership-subtraction.md#verification-gate), item 2) | 30/30 byte-exact for RGBA and NV12 at x 0, 2, 8, 16, 100 and y 0, 32, 34. Compared with a CPU-built reference, not the forward port |
| Repeated fixed-QP encodes from a CPU-written pool (second, item 3) | 36/36 H.264 and 36/36 HEVC bitstreams identical, and identical to the forward port's |
| Small `overlay_rkrga` image at 64,32 ([third](2026-12-23-rewrite-third-review-iotlb-and-overlay-placement.md#verification-gate), item 1) | NV12 and RGBA: nothing changed outside the window. Inside it, RGBA equals a software overlay and NV12 is 33.3 dB from one. `-afbc on` gives the same picture as raster, but the log does not show that the decoder really produced AFBC. Not compared with the forward port |
| CPU writes beside a USERPTR source (third, item 2) | 9,000 blits on RGA3 at three source offsets: no lost write, no bad copy. RGA2 not tested |
| Encodes with idle gaps (third, item 3) | Identical to back-to-back encodes, with both encoder cores seen suspending between frames |
| Unbind and rebind under load (item 4 of both) | **Not run** |

Multi-threaded H.264 and HEVC decode, four parallel H.264 streams and
`decode-differential.sh` for H.264, HEVC, VP9 and AV1 also pass.

### Encoder quality no longer dips

`ffmpeg_encode_h264_options` and its HEVC twin use rate control, and earlier KASAN
runs had single bad frames that nobody explained
([2026-12-17](2026-12-17-rewrite-6-18-68-kasan-conformance-passes.md#output-quality)).
25 repeats per codec on the alpha have none:

| Lowest frame | H.264 | HEVC |
|---|---|---|
| Five earlier KASAN runs | 27.7 to 43.6 dB | 32.7 to 44.2 dB |
| Alpha, 25 runs each | 44.27 dB | 44.67 dB |
| Forward port 6.18.68 | 44.27 dB | 44.67 dB |

This fits the second review's fix for encoder source frames left in the CPU cache
(`415d4bdfeb8e`). It is not proof: the kernel configuration changed as well.

## The KUnit gate now accepts PPA kernels

`rewrite-kunit-log-check.sh` rejected this boot for two reasons, neither of them a
driver fault:

1. It takes the source commit from `uname`, where only local builds put it. It now
   falls back to the commit that `build-source-packages.sh` pins for the installed
   package version. Every alpha has the same release string and build timestamp, so
   it also requires the running kernel's build notes to appear in the installed
   image. A package that was upgraded but not booted is refused.
2. It required lockdep, which a release configuration does not have. It now requires
   lockdep when the booted config has lockdep, KASAN or KCSAN, and otherwise records
   `lockdep_state unavailable`.

The self-test covers both paths and three refusals: an unpinned version, a commit
other than the pin, and an image that is not the running one. Run as root on this
boot, the gate passes with source `4bbcd48c3a35`, 111 + 155 cases in manifest order
and no fatal line in the 306-line KUnit interval.

`rewrite-evidence-audit.sh` still requires live lockdep and a commit in `uname`, so a
paired audit of a PPA kernel does not pass yet.

## Boundary

- **Memory safety is untested on this source.** Without KASAN, a passing run says
  nothing about use-after-free or stray writes that do no visible harm. The fuzz
  stages, `iommu-stress` and `recovery-stress` last ran on `ab169b790c70`.
- Unbinding `rkvenc-ccu` or a decoder core under load was not tried. It needs root
  and may hang the board, and this kernel has no hung-task or lockup detector.
- KUnit is built in, so this is not the KUnit-free build that the
  [consolidation plan's Phase 0](../kernel-drivers/docs/rewrite-consolidation-plan.md#phases)
  asks for.
- No performance comparison, soak, suspend or `rkmppenc` run.
- The mainline line has never been on the board.

## Verification gate

*Updated 2026-12-30: the branch is now `41f06bffdc94` on 6.18.71 with 112 + 155 cases
([finding](2026-12-30-kernel-lines-on-6-18-71-and-7-4.md)); use that tip.*

Build `rewrite-debug` from `f83a72ab6867`, boot it, and require 111 + 155 KUnit with
live lockdep. Then run the default conformance set, `ioctl-fuzz-kasan`,
`iommu-stress` and `recovery-stress`, and last the unbind and rebind checks from the
table above.

## Evidence

- **Kernel:** `6.18.68-ysp-alpha-6.18-rockchip64`, boot ID `3d939c673b59…`, image
  sha256 `5b351f7708f1…`, config sha256 `8e2a5e59d9fa…`. The taint is TEST only.
- **Userspace:** librockchip-mpp1 `1.5.0+git20260805.a8b19653`, librga2
  `2.2.0+git20260725.26a50ef`, FFmpeg `7:8.0.3+rockchip+git20261130.52244650d8`.
- **Logs:** `20261228-170122-*` under
  `../rock-5b/build/rockchip-conformance/logs/rewrite/`, outside Git. The
  forward-port checksums come from its saved comparator output, because its log
  directory is no longer in the bundle.
