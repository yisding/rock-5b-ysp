# STATUS — project-wide dashboard (dated)

Whole-project state at a glance. The [forward-port scorecard](./kernel-drivers/docs/forward-port-status.md)
owns durable kernel capability evidence; this page owns the live public
boundary across **every** track.

**How to read it.** Every row carries a **last-verified date** — trust a row
only as of its date. Facts that can go stale *silently* (external PRs/MRs,
distro versions, and installed board state) are concentrated in the
[watchlist](#watchlist--facts-that-go-stale-silently) so routine maintenance
means re-checking one list. Update rule: the
[resyncing guide §6](./kernel-drivers/docs/resyncing.md) update-propagation table names this page
whenever a gate changes. The canonical status and optional-ledger procedure is in
[`CONTRIBUTING.md`](CONTRIBUTING.md); keep dates honest (re-verify, don't
re-date).

Symbols: ✅ hardware-validated or otherwise complete for its stated scope;
⚠️ usable or reviewable with a material caveat; 🚧 active work without the
required runtime proof; 🔄 waiting on an external review/rebase cycle; ❌ not
available yet. A subsystem absent from this dashboard is **untracked**, not
implicitly working or broken. The
[`support coverage inventory`](docs/support-coverage.md) exposes whole-board
areas that are only narrowly evidenced or entirely unassessed; capture runtime
evidence in [`findings/`](findings/README.md) before adding a new status track.

## Dashboard

This table answers **what is true as of the verification date**. Longer evidence
stays in the linked project or finding; no separate cross-project ledger is
currently needed. The next proof is kept in the separate table below so both
remain scannable.

| # | Track | Public state | Verified | Detail |
|---|-------|--------------|----------|--------|
| 1 | Kernel forward-port | ⚠️ On 2026-12-30 the unchanged series `0001`–`0109` was rebased onto longterm Linux **6.18.71** (tip `267beb21927c`, also the fork's `rk3588-video-6.18`) and uploaded without a local build ([finding](./findings/2026-12-30-kernel-lines-on-6-18-71-and-7-4.md), [W05](#watch-w05)); not booted. The last one that ran on the board is 6.18.68, below. On 2026-11-22 the series was `0001`–`0107` (tip `9fb65e963624`) on **6.18.64**. The branch was rebased with one adjusted patch (`0005` drops a hunk stable now carries and adopts the three-argument VSI `attach_dev`). A full six-reviewer read of the MPP/RGA/IOMMU code found no high-severity unprivileged memory-safety defect, and `0098`–`0107` fix what it confirmed, including an unprivileged RKVENC2 leak, timed-out tasks reported as successes, broken 32-bit request parsing, and a fail-closed gate for an MMU left in bypass. Both resync hazards are clear at 6.18.64. The 6.18.64 / `0001`–`0107` package Published, was installed from the PPA on 2026-11-22 and ran until 2026-11-30. Its first five days showed no oops and no MPP, RGA or IOMMU fault in the kernel log. On 2026-11-27 the standard **production** conformance set passed on it except one case: MPP 12/12, librga 31/31, GStreamer 103/103 required and FFmpeg 13/14, with clean kernel logs. The failure is `system_ffmpeg_encode_h264_options` at 32.0 dB against the 35 dB gate while its HEVC twin passed at 41.8 dB, so the intermittent RKVENC encode corruption survives this rebase. A twelve-run loop the same day failed 10 of 12 H.264 and 10 of 12 HEVC encodes, and making FFmpeg sync each input frame made all of them byte-identical and clean: the encoder reads stale cached input. **Both sides are now fixed in source (2026-11-28).** Patch `0108` makes RKVENC2 sync the source frame before every H.264/HEVC encode; the series was rebased unchanged onto Linux **6.18.65** (tip `cf2247ae9d59`, `linux-rock5b:rk3588-video-6.18`) and uploaded as `6.18.65+rk3588av1fwport20261128-0ubuntu1~rk1`, which built and Published on Launchpad the same day and was installed and booted on 2026-11-30. There `0108` is runtime-verified: with the unfixed system FFmpeg, 96 of 96 fixed-QP H.264 and HEVC encodes were byte-identical and above the gate, and the standard **production** conformance set then passed every stage for the first time: MPP 12/12, librga 31/31, GStreamer 103/103 and FFmpeg 14/14 required, with clean kernel-log scans. The source has since moved again: the series is rebased unchanged onto Linux **6.18.66** with `0109`, which rate-limits the RGA error messages (tip `ecbd21828135`), and `6.18.66+rk3588av1fwport20261130-0ubuntu1~rk1` Published and ran from 2026-12-01 to 2026-12-14; it left no oops and no MPP, RGA or IOMMU fault in the kernel log, but no conformance run was made on it. **On 2026-12-07** the unchanged series was rebased onto Linux **6.18.67** (`a2aa2f11515c`, identical patch diffs, `W=1` clean) and uploaded as `6.18.67+rk3588av1fwport20261207-0ubuntu1~rk1`; it Published the same day and was installed on 2026-12-14 but never booted. **On 2026-12-15** it was rebased unchanged onto Linux **6.18.68** (tip `a19115942524`, identical patch diffs) and uploaded as `6.18.68+rk3588av1fwport20261215-0ubuntu1~rk1`, which Launchpad built; it was installed from the PPA and booted on 2026-12-15. **On 2026-12-16** that boot passed every stage of the standard **production** conformance set (MPP 12/12, librga 31/31, GStreamer 103/103, FFmpeg 14/14 required, clean kernel-log scans), 72 of 72 RKVENC encode-loop runs bit-identical at 48.5 and 46.2 dB, and 50 consecutive passes each of gray256 and the two historically intermittent RGA2 USERPTR samples. It is the first runtime measurement of `0109`: GStreamer's RGA rejection lines fell from 2,160 to 90. An FFmpeg change that always syncs around CPU uploads (`52244650d8` on `yisding/ffmpeg-rockchip-81:fix/rkmpp-output-timeout`, Published on the PPA and installed on 2026-12-01) is runtime-verified on the unfixed 6.18.64 kernel: 12 of 12 H.264 and HEVC encodes byte-identical at 48.5 and 46.2 dB, against 6 of 12 failing with the packaged FFmpeg. Each conformance case ran once. Exact-tail sanitizer, hostile, alias-staging, fault-admission, soft-CCU and display gates all remain open; HDMI output was not checked because no display was attached. | 2026-12-30 | [6.18.68 conformance run](./findings/2026-12-16-forward-port-6-18-68-production-conformance-run.md), [6.18.65 conformance run](./findings/2026-11-30-forward-port-6-18-65-production-conformance-run.md), [PPA kernel record](./packaging/ppa/kernel-forward-port/README.md), [6.18.64 conformance run](./findings/2026-11-27-forward-port-6-18-64-production-conformance-run.md), [RKVENC encode-corruption finding](./findings/2026-08-16-forward-port-rkvenc-intermittent-encode-corruption.md), [6.18.64 finding](./findings/2026-11-22-forward-port-6-18-64-rebase-and-driver-review.md), [update finding](./findings/2026-09-13-kernel-lines-updated-to-latest-upstreams.md), [0097 finding](./findings/2026-08-11-forward-port-rga2-contiguous-userptr-rejection.md), [0095–0096 audit finding](./findings/2026-08-08-forward-port-rga-mpp-ownership-audit-fixes.md), [production validation](./findings/2026-08-04-forward-port-6-18-42-0092-production-validation.md), [series status](./kernel-drivers/docs/forward-port-status.md) |
| 2 | BSP-audit fixes | 🚧 All 11 remaining distinct HIGH audit bugs are ported as `0058`–`0068`; the combined tail passed KASAN, destructive-path, production conformance, and root gates. Several fixes still lack individual hostile-path tests, and the older 65-patch MEDIUM/LOW cleanup series remains unshippable. | 2026-07-24 | [BSP audit](./kernel-drivers/docs/bsp-audit.md), [port record](./findings/2026-07-22-bsp-high-current-tip-port.md), [patch catalog](./kernel-drivers/docs/patch-catalog.md) |
| 3 | DKMS channel | ⚠️ Compiles on 6.18; its DT overlay is dtc-validated but not boot-validated. | 2026-07-01 | [`packaging/dkms/`](packaging/dkms/README.md) |
| 4 | Clean-room rewrite drivers | 🚧 Both drivers have been split into files and refactored, with overlapping decode frames turned back on. That work is on a branch of its own, `rewrite-arch-6.18@79bd6334ec10`, pushed 2027-01-01, and in no package ([finding](./findings/2026-12-29-rewrite-drivers-split-and-refactored.md)). On 2026-12-31 it ran on the board for the first time, as the KASAN and lockdep build `P9377-Cad24` of `3a94f0ec108f` ([finding](./findings/2026-12-31-refactored-rewrite-drivers-first-board-run.md)): 148 + 189 KUnit cases, the conformance run, both fuzz programs, kill, reset, and unbind under load on three cores pass with clean kernel logs, and overlapping frames decode exactly. The `iommu-stress` stage failed only on a debug counter, corrected in `395239395b91` and not yet repeated on the board. On 2027-01-01 this kernel timed out good frames under mixed load and damaged some pictures: the driver started the clock of a job before the hardware, and RGA's interrupt threads kept it off the CPU in between. That is fixed in the source, passes 149 + 193 KUnit cases in a virtual machine, and has not run on the board; the published drivers have the same order ([finding](./findings/2027-01-01-rewrite-clock-started-before-the-hardware.md)). It probably explains a decode pause of 1.16 s, too. On 2027-01-01 quarter turns on RGA3 gave slightly different pictures in each run on this kernel; the cause is unknown and no other kernel was tried ([finding](./findings/2027-01-01-librga-imsync-hides-failed-jobs.md#open-quarter-turns-on-rga3-differ-between-runs)). Suspend, a release build, a long run and provoked faults are open. Since 2027-01-01 the refactored RGA driver copies a DMA-BUF that RGA2 cannot map, when no other core may run the task; that, too, has run only in a virtual machine ([finding](./findings/2026-08-08-rewrite-rga2-dmabuf-staging-design.md#what-was-built-2027-01-01)). What follows is about the published drivers. On 2026-12-30 both lines moved to the newest kernels and took one fix: the driver refuses an encoder start mode whose buffer addresses it could not check ([finding](./findings/2026-12-30-kernel-lines-on-6-18-71-and-7-4.md)). 6.18 is `41f06bffdc94` on `v6.18.71`, mainline `e396a4eaa55f` on `v7.4`, both pushed and uploaded as PPA alphas ([W05](#watch-w05)). Neither was compiled locally, run under KUnit or booted. On 2026-12-28 the 6.18 tip before that, `f83a72ab6867`, ran on the board for the first time, as the PPA alpha `6.18.68+rk3588rewritealpha20261224-0ubuntu1`, a release configuration without sanitizers ([finding](./findings/2026-12-28-rewrite-6-18-alpha-first-board-boot-production-conformance.md)). Boot KUnit passes 111 + 155, the conformance run passes every required case with clean kernel logs, and all 29 librga artifacts equal the forward port's. No KASAN build of that tip has run, unbind under load is untested with the published drivers, and the mainline line has never been on the board. It includes the three sets of changes below. On 2026-12-23 both drivers lost 13 percent of their production lines and two RGA defects were fixed, 35 commits on each line: 6.18 `f83a72ab6867`, mainline `72739c352be9` ([finding](./findings/2026-12-23-rewrite-drivers-reduced-vm-checked.md)). Both are pushed. KUnit passes 111 + 155 in a KVM guest. Hard CCU is unchanged. That 6.18 tip was Published in `rock5b-kernel618-rewrite` ([W05](#watch-w05)). Before that, on 2026-12-23 a third review fixed 19 more defects on both lines with nine commits: 6.18 `6346124be84b`, mainline `955e3e80e219` ([finding](./findings/2026-12-23-rewrite-third-review-iotlb-and-overlay-placement.md)). KUnit passes 111 + 159 in a KVM guest. They include stale IOMMU translations after a quick suspend and resume, and overlays that RGA3 drew in the wrong place. On 2026-12-22 a second review fixed 26 defects with six commits: 6.18 `5258a8dc1666`, mainline `c4ab6912a89a` ([finding](./findings/2026-12-22-rewrite-bug-hunt-fixes-and-ownership-subtraction.md)). KUnit passes 111 + 159 in a KVM guest. They include intermittent encoder corruption from cached frames and requests librga builds that were refused, and they change which RGA core runs ordinary work. The third-review tip was published in `rock5b-kernel618-rewrite` as `6.18.68+rk3588rewritealpha20261223-0ubuntu1` and is now Superseded, like the second-review tip's `6.18.68+rk3588rewritealpha20261222-0ubuntu1` ([W05](#watch-w05)); neither was ever installed. The tips before them are 6.18 `rk3588-rewrite-6.18@1197604321b6` on **`v6.18.68`** (rebased 2026-12-15 from `v6.18.64`, all 473 commits with identical diffs, force-pushed) and mainline `rk3588-rewrite-mainline@dd79c1db9003` on **`v7.4-rc3`**. On 2026-12-19–20 both took the RGA2 sink guard, the misaligned-base refusals, an RGB565 dither-flag fix, RGA2 scheduling for USERPTR jobs RGA3 cannot fetch, and fixes for review defects R1, R2, M5 and M9 ([RGA2 fuzz finding](./findings/2026-12-17-rewrite-rga2-scattered-userptr-fuzz-crashes-board.md#refusal-run)); `Pac0b-Cad24` booted `28bcc9ebf469` with 111 + 155 KUnit on hardware, and both fuzz cores pass 320/320. Both also carry the 2026-12-15 clip fix, the 2026-12-16 direct-fd rotate preflight fix and three 2026-12-17 [request-gate fixes from review](./findings/2026-12-17-rewrite-rga-review-gate-mismatches.md), with byte-identical driver files. They are the 2026-11-22 rebase plus its twenty driver-review fix commits (sixteen confirmed findings addressed, one only in part: the timeout, IOMMU-fault and error-IRQ paths still reset a running core), plus four KUnit-only commits from 2026-11-23 and two from 2026-11-24 that give MPP hardware objects one constructor shared by probe and every KUnit fixture (no behaviour change). On 2026-11-23 both suites were **executed for the first time, under QEMU emulation, not on the board**. The 2026-11-22 tip gave 251 of 268 with four oopses; all seventeen failures were stale fixtures, none a driver defect. With the fixtures repaired, their 101 kmemleak objects gone, and five redundant cases removed after a case-by-case audit, the manifest is **111 MPP + 152 RGA = 263** and all 263 pass on the 6.18 tip with lockdep and debug objects, and again with generic KASAN and kmemleak (no report, no leak). One report remains in the QEMU run and is not a fixture defect: under `PROVE_RAW_LOCK_NESTING` lockdep prints "Invalid wait context" because the MPP interrupt paths take the `spinlock_t` `hw->lock` inside the raw `regs_lock`. It does not block the board gate, because the debug kernel disables that checker on purpose; the cleanup is the deferred [minimal hard-IRQ plan](./kernel-drivers/docs/rewrite-minimal-hard-irq-plan.md). The driver payload is byte-identical between the two tips. Source audits pass: ownership 2,326/tree, fixture debt 310/tree, writer inventory 118 signals. On 2026-11-24 the suites moved from emulation to a **KVM guest** on the board's A76 cores and became a default profile of the build gate; at the new 6.18 tip all 263 pass there with lockdep alive to the end, and again with KASAN. Sharing the driver's lock classes exposed two more fixtures with the driver's lock order reversed; both are fixed. On 2026-11-30 the 6.18 tip was built as a local KASAN/lockdep `rewrite-debug` package (`Pab4e-Cad24`, on Linux 6.18.65). On 2026-12-14 it was **installed and booted on the board**: all 263 KUnit cases passed on hardware before the initramfs, every rewrite core bound, and about 20 minutes of idle uptime produced no KASAN, UBSAN, lockdep or kmemleak report, with `debug_locks` still 1 and an empty kmemleak report after a forced scan. Its first `rewrite-kasan` conformance run the same day completed every stage with clean kernel logs and zero timeout, fault or recovery counters over 10,737 MPP and 1,484 RGA jobs: MPP 12/12 (including the formerly wedging `mpi_dec_mt_h264`) and bit-exact H.264/HEVC/VP9/AV1 decode. All twelve required failures are the RGA driver rejecting rotation (and one rectangle fill) with `EOPNOTSUPP` (librga 27/31, GStreamer 96/103, FFmpeg 13/14); the forward-port passes the same cases. On 2026-12-15 a kretprobe trace traced them to the request-validation gate refusing the `clip` window librga always sends; the fix (`b54e909bd14d`, now `78374112cfe3`) accepts librga's two clip forms and passes 111 + 153 KUnit in the KVM guest on both lines, and the source-audit baselines are re-pinned to both tips at unchanged signal counts, and on 2026-12-16 the board booted it as `P6376-Cad24` (111 + 153 KUnit on hardware). Its conformance run fixed every librga rotate and fill demo, with clean kernel logs, lockdep enabled and zero fault counters. GStreamer, FFmpeg and the librga smoke test still failed their raw-fd 90/270° rotates (librga 30/31, GStreamer 96/103, FFmpeg 13/14). A kretprobe trace found a second, separate refusal: the direct-fd preflight checked librga's pre-swapped destination window against the unswapped canvas and returned `EINVAL`. The fix (`3ea94dbd2e72` / `a7a0bc318c43`) passes 111 + 154 KUnit in the KVM guest on both lines. On 2026-12-17 the board booted `P40a2-Cad24`, built from `697cb614a8ef` with that fix and the review fixes: 111 + 154 KUnit on hardware, then the **first fully green `rewrite-kasan` conformance run** ([finding](./findings/2026-12-17-rewrite-6-18-68-kasan-conformance-passes.md)). It passed all twelve stages with MPP 12/12, librga 31/31, GStreamer 103/103 and FFmpeg 14/14 required, every rotate case included. Kernel logs were clean with lockdep enabled, no fault, timeout or quarantine counter moved, no new `reject-*` event appeared, and H.264/HEVC/VP9/AV1 decode stayed bit-exact. `ffmpeg_encode_h264_options` still passed but fell to 42.6 dB average, 27.7 dB worst frame, against about 46 dB on the two earlier runs; the cause is unknown. No suite exercises the 10-bit rotate or wide raw-fd 10-bit review fixes, so a new probe, `rga-p010-rotate-test`, checked them on the same boot. P010 90° and 270° rotates and a 4608-pixel-wide raw-fd P010 copy are bit-exact on RGA3 through both handle and raw-fd buffers. RGA2 refuses every 10-bit destination with `EOPNOTSUPP`, as the rewrite always has. The vendor capability table lists 10-bit RGA2 outputs but its destination register code has no raster 10-bit case, so the refusal is probably right; that is unmeasured. On the 2026-12-14 boot, and again about 1 h 45 min after the 2026-12-17 run, lockdep reported a circular dependency outside the rewrite drivers (clock `prepare_lock` reached through the RK806 SPI PMIC under cpufreq), leaving `debug_locks` 0 for the rest of the boot. The 2026-12-17 boot also reported three suspected kmemleak objects; they were gone before they were read, and a forced scan found none. On 2026-12-20 the 6.18 tip was packaged as PPA composite `rk3588-rewrite-armbian-6.18.68@231c919f144d`, which passes the focused build and 111 + 159 KUnit in a KVM guest, and uploaded as `6.18.68+rk3588rewritealpha20261220-0ubuntu1`, a release configuration without sanitizers: the arm64 build succeeded on Launchpad and it Published; it was Superseded on 2026-12-22 and was never installed or booted ([package record](./packaging/ppa/kernel-rewrite-alpha-6.18/README.md)). The fork's `rk3588-rewrite-6.18` and `rk3588-rewrite-mainline` branches were fast-forwarded to these tips on 2026-11-24; read the fork itself for its state after that. The mainline alpha before 2026-12-30 was the 2026-09-13 composite on `v7.3-rc2`, which contains none of Phases 2–5, the boundary follow-up, or these fixes. Apart from the 2026-12-28 run, every board result here belongs to a local KASAN debug build. Terminal/failpoint/fallback/copyback, byte-exact artifact differential, decoder/reset/recovery, RGA3, overlay, AV1/VSI, sanitizer, performance, fuzz, and soak qualification all remain open. The separate RGA2 1 MiB SWIOTLB staging design is not in the published drivers. | 2027-01-01 | [clock before START](./findings/2027-01-01-rewrite-clock-started-before-the-hardware.md), [refactored drivers' board run](./findings/2026-12-31-refactored-rewrite-drivers-first-board-run.md), [first alpha board run](./findings/2026-12-28-rewrite-6-18-alpha-first-board-boot-production-conformance.md), [green KASAN conformance run](./findings/2026-12-17-rewrite-6-18-68-kasan-conformance-passes.md), [direct-fd preflight finding](./findings/2026-12-16-rewrite-rga-direct-fd-preflight-rejected-preswapped-rotate.md), [6.18.68 debug build](./findings/2026-12-16-rewrite-6-18-68-debug-kernel-built.md), [clip-gate finding](./findings/2026-12-15-rewrite-rga-clip-gate-rejected-librga-rotate-and-fill.md), [first conformance run](./findings/2026-12-14-rewrite-6-18-kasan-first-conformance-run.md), [first board boot finding](./findings/2026-12-14-rewrite-6-18-debug-kernel-first-board-boot.md), [6.18 debug build finding](./findings/2026-11-30-rewrite-6-18-debug-kernel-built-from-current-tip.md), [KVM gate and shared constructor finding](./findings/2026-11-24-rewrite-kunit-kvm-gate-and-shared-hw-fixture-constructor.md), [first KUnit execution finding](./findings/2026-11-23-rewrite-kunit-first-execution-fixture-repair-and-case-audit.md), [rebase and review finding](./findings/2026-11-22-rewrite-6-18-64-7-4-rc3-rebase-and-driver-review.md), [2026-09-13 update finding](./findings/2026-09-13-kernel-lines-updated-to-latest-upstreams.md), [Phase 4/5 completion](./findings/2026-08-11-rewrite-phases-4-5-task-execution-and-sealed-emission.md), [ownership refactor plan](./kernel-drivers/docs/rewrite-ownership-refactor-plan.md), [RGA2 staging design](./findings/2026-08-08-rewrite-rga2-dmabuf-staging-design.md), [RGA3 fixed-tip gate](./findings/2026-08-08-rga3-cross-process-contention-harness-plan.md), [overlay-chain gaps](./findings/2026-08-07-rewrite-rga-blend-chain-swiotlb-and-rga3-iommu-fault.md) |
| 5 | ffmpeg tree | ⚠️ The intermittent H.26x decode corruption on rewrite kernels has not recurred in any of the six FFmpeg suite runs since 2026-12-14, all with the driver limited to one dispatched decode job per session (`8fdb00c973403`, now `ac740325785b`): 120 decodes under load and 120 `-fast_parse 0` controls without a mismatch, and bit-exact H.264, HEVC and VP9. A likely cause of the corruption is known now: one buffer had two addresses, one for each core. The refactored, unpublished driver fixes that and overlaps frames again; on 2026-12-31 that was exact on the board, 80 of 80 decodes under load ([finding](./findings/2026-12-31-refactored-rewrite-drivers-first-board-run.md#overlapping-frames)). The published driver keeps the limit, so there one stream cannot use both decoder cores at once. MPP `a8b19653` and the FFmpeg lifetime fix remain exonerated. The board runs FFmpeg `52244650d8`, which contains the lifetime fix. On 2027-01-01 two userspace defects were fixed: librga reported failed asynchronous RGA jobs as finished, so FFmpeg could deliver wrong frames with exit code 0, and FFmpeg dropped requests for an RGA2 core ([finding](./findings/2027-01-01-librga-imsync-hides-failed-jobs.md)). The packages with the fixes are not installed yet. Published/install state belongs to [W05](#watch-w05); installed-package GRD fallback/recreation and AV1 container validation remain open. | 2027-01-01 | [dispatch-race finding](./findings/2026-08-07-rewrite-mpp-same-session-dual-core-dispatch-race.md#board-results-with-serialization), [intermittent decode finding](./findings/2026-08-06-rewrite-kasan-media-suite-userspace-fixes-and-intermittent-h264.md), [lifetime fix and gate](./findings/2026-07-30-ffmpeg-rkmpp-async-frame-lifetime-fix.md), [FFmpeg project](./video-libraries/ffmpeg/README.md) |
| 7 | GNOME Remote Desktop backend | 🚧 The release branch is installed and the kernel preconditions for the reconnect gate are met, but the authenticated idle reconnect has not run. The separate watchdog/forced-IDR candidate is built but absent from the installed binary and has no runtime proof. | 2026-08-04 | [reconnect finding](./findings/2026-07-29-rdp-reconnect-handover-redirect-race-and-inhibitor-idletime-reset.md), [watchdog finding](./findings/2026-08-01-grd-hw-encode-watchdog-forced-idr-bitrate-ceiling.md) |
| 8 | Mesa / Panfrost | 🔄 Selected G610 shards passed on the recorded MR heads, and the first of the four MRs is in Mesa since 26.3.0. The other three are open and need a rebase and new CI. [W06](#watch-w06) owns the live MR state. | 2026-12-30 | [`video-libraries/mesa/`](video-libraries/mesa/README.md) |
| 9 | Launchpad PPA | ⚠️ The normal PPA provides the complete nine-source system stack. On 2026-12-30 three kernels were uploaded without a local build ([finding](./findings/2026-12-30-kernel-lines-on-6-18-71-and-7-4.md)): forward-port Linux **6.18.71** / `0001`–`0109`, the 6.18 rewrite alpha on 6.18.71, and a new 7.4 rewrite alpha. All three built and are Published; none is installed. Forward-port Linux **6.18.64** / `0001`–`0107` (`6.18.64+rk3588av1fwport20261122-0ubuntu1~rk1`) came from source publication `18974511` and arm64 build `34003009`. It ran on the board from 2026-11-22 and is Superseded. Linux **6.18.65** / `0001`–`0108` (`6.18.65+rk3588av1fwport20261128-0ubuntu1~rk1`, source `18990365`, build `34030725`) ran from 2026-11-30 and is Superseded. Linux **6.18.66** / `0001`–`0109` (`6.18.66+rk3588av1fwport20261130-0ubuntu1~rk1`) came from source publication `18995101` and arm64 build `34036733`, ran on the board from 2026-12-01 to 2026-12-14 and is Superseded. Linux **6.18.67** / `0001`–`0109` (`6.18.67+rk3588av1fwport20261207-0ubuntu1~rk1`, source `19020366`, build `34086457`) Published on 2026-12-07, was installed from 2026-12-14 to 2026-12-15, and was never booted. Linux **6.18.68** / `0001`–`0109` (`6.18.68+rk3588av1fwport20261215-0ubuntu1~rk1`) was uploaded on 2026-12-15 as source publication `19089753`; its arm64 build `34168696` succeeded and the source and binaries Published the same day (6.18.67 is now Superseded), and the package was installed from the PPA and booted that evening. 6.18.71 has replaced it in the archive; on the board it is the fallback. Plymouth `-0ubuntu8.3~rk1` (source `19089871`, build `34263099`) is Published and installed as well. The 6.18 rewrite alpha was re-cut on 2026-12-20 as `6.18.68+rk3588rewritealpha20261220-0ubuntu1` in `rock5b-kernel618-rewrite` (source `19242978`, arm64 build `34739142`), which built and Published and is now Superseded; never installed. Its successor with the six second-review commits, `6.18.68+rk3588rewritealpha20261222-0ubuntu1` (source `19247518`, build `34745265`), was uploaded on 2026-12-22, built and Published that day, and is now Superseded; never installed. The one with the nine third-review commits, `6.18.68+rk3588rewritealpha20261223-0ubuntu1` (source `19252324`, build `34750976`), was uploaded on 2026-12-23, built and Published that day, and is now Superseded; never installed. The one with the 35 commits of the driver reduction, `6.18.68+rk3588rewritealpha20261224-0ubuntu1` (source `19259528`, build `34763405`), was uploaded on 2026-12-24: the arm64 build succeeded and the source and all three arm64 binaries Published that day; installed and booted on the board on 2026-12-28. The 6.18.71 alpha has replaced it in the archive. Both maxline profiles were re-cut on Linux `v7.4` and uploaded to the experimental archive on 2026-12-21 as `7.4.0+git20261221+rk3588maxline{public,wip}-0ubuntu1` (sources `19243566`/`19243569`, arm64 builds `34740133`/`34740137`): both builds succeeded on Launchpad and the sources and all six arm64 binaries Published that day, superseding the 2026-09-13 `7.3.0~rc2` pair; not installed. The `git20261221.1` pair that adds the six ported series (sources `19245534`/`19245535`, builds `34742568`/`34742569`) followed on 2026-12-22 UTC: both builds succeeded and its sources and all six arm64 binaries are Published, superseding the `git20261221` pair; not installed. The 2026-09-13 mainline rewrite alpha on 7.3-rc2 was never installed; the 7.4 one replaces it. FFmpeg with the RKMPP dma-buf sync fix, `7:8.0.3+rockchip+git20261130.52244650d8-0ubuntu1~rk1` (source publication `18994575`, arm64 build `34036213`), is installed since 2026-12-01; VA-API still needs exact PPA-binary replay. On 2027-01-01 a librga that reports failed jobs and an FFmpeg `4101d237c3` that keeps a requested RGA2 core were uploaded, built and Published ([finding](./findings/2027-01-01-librga-imsync-hides-failed-jobs.md)); neither is installed. [W05](#watch-w05) owns live publication identities. | 2026-12-30 | [6.18.64 finding](./findings/2026-11-22-forward-port-6-18-64-rebase-and-driver-review.md), [update finding](./findings/2026-09-13-kernel-lines-updated-to-latest-upstreams.md), [PPA kernel record](./packaging/ppa/kernel-forward-port/README.md), [0097 finding](./findings/2026-08-11-forward-port-rga2-contiguous-userptr-rejection.md) |
| 10 | Binary publishing | ❌ Repository licensing is defined, but no GitHub release, artifact set, or checksummed manifest exists. | 2026-08-05 | [`packaging/`](packaging/README.md), [`LICENSE.md`](LICENSE.md) |
| 11 | Kodi HW decode | 🚧 Decoder selection and media prerequisites are ready; Kodi build, tty1 playback, and packaging remain unproven, and the PPA publishes no Kodi package. | 2026-08-04 | [`apps/kodi/`](apps/kodi/README.md) |
| 12 | ROCK 5B SD/SPI boot chain | ⚠️ SPI → NVMe works; failing vendor raw artifacts have zero-byte U-Boot control DTBs, while the untested 26.5.1 `current` candidate has a valid DTB. | 2026-07-11 | [U-Boot comparison](./boot-firmware/docs/version-comparison.md) |
| 13 | Maximum-mainline kernel | 🚧 Both stacks moved from `v7.3-rc2` to released Linux **`v7.4`**. The release absorbed more than 80 of the 248 public commits (HDMI 2.0 scrambling, USBDP cleanup parts 1–2, SCDC debugfs, the HDMI audio N/CTS fix, RK3588 CAN-FD), and the rest were replayed from current sources rather than rebased: seven series at newer public revisions (DW-DP v13, HDMI YUV v6, RGA3 multicore v2, RKVDEC multicore v3, Samsung DC-PHY v9, V4L2 tracepoints v6, fdinfo v7), five as their linux-next as-applied commits (PCIe system PM v9, the vc4 HDMI conversion, the ROCK 5B USB-C DP AltMode device tree), and five new rows, for 189 public commits. A second pass the next day trial-applied the 21 public series in Collabora's status table that were not carried and pinned the fifteen that apply (IEP2, the VDPU720 JPEG decoder, VOP2 fixes, the CAN TX stall fix, USB port pairing, PHP IOMMU, PCIe IOMMU clock, the USB2 SError fix, SPI atomic, GPIO hibernation, eDP GPIO HPD, HDMI-RX bridge prep, and from linux-next the RTL8125 device trees, DFI clocks and VICAP Y8/Y10), for 289 public commits. A third pass ported the six that did not apply (HDMI 8K, HDMI VRR and QMS, DW-DP HDR, SMMUv3 runtime and system PM, Hantro fault recovery with its linux-next prerequisites, and the generic USB-C DP hotplug bridge), ending at **391 public commits**, so all 21 are carried. The WIP tail was rebuilt from Collabora's current `rockchip-v7.4` FRL stack (24 commits) because FRL was redesigned since the old donor snapshot. Both profiles pass the full-tree native arm64 `Image modules dtbs` build with no warning (3,482 modules each; incremental over an existing object tree), and the carried code the pinned configuration skips (vc4, DRM KUnit, the Exynos DP file) compiles under extended configurations; the compile gates caught two defects no merge reported in the refresh and two more in the ports, one of them 36 errors in KUnit tests that only the extended configuration builds. The public profile passes all 787 DRM and SMMUv3 KUnit cases in a KVM guest; `wip` fails two, as it did before the ports, because an HDMI cleanup test creates HDMI 2.1 connectors without the callbacks the FRL tail requires. The pin now enables the PHP SMMU and builds IEP2 and the JPEG decoder as modules. The exported patches reproduce both trees exactly. The 289-commit pin's source packages were signed and uploaded to `ubuntu-rock-5b-experimental` on 2026-12-21; Launchpad's cold arm64 builds succeeded with no compiler warning and the binaries Published that day. The 391-commit pin's source packages were signed and uploaded there at 02:12 UTC on 2026-12-22, both cold arm64 builds succeeded, again with no compiler warning, and its binaries are Published, superseding the 289-commit ones ([W05](#watch-w05)). The shared ROCK 5B device tree now carries the DP AltMode wiring (FUSB302 still `status = "fail"`), and a 7.4 kernel from this configuration has no Android binder because upstream removed the C driver. No maxline profile has been installed, booted, or hardware-tested. | 2026-12-21 | [7.4 refresh finding](./findings/2026-12-21-maxline-rebased-to-linux-7-4.md), [trial finding](./findings/2026-12-21-maxline-uncarried-series-trial.md), [port finding](./findings/2026-12-21-maxline-six-series-ported.md), [`maxline/`](./kernel-versions/maxline/README.md) |
| 14 | Desktop-app HW video (browsers) | 🚧 The current VA-API release passes its retained driver gates, and Google Chrome selects hardware decode for proven H.264 and VP9 cases. The exact PPA binary is not installed, browser replay remains manual, and the live Chrome GPU process was unsandboxed; automated pixel checks, sandbox proof, and the remaining app/display boundaries are open. | 2026-08-05 | [Chrome/driver finding](./findings/2026-08-04-google-chrome-rockchip-vaapi-green-stable-export.md), [`rockchip-vaapi` project](./video-libraries/vaapi/README.md) |
| 15 | CPU voltage binning (PVTM/eFuse) | ❌ No patch, branch, or build exists. The board's BSP-selected L5/L7/L7 voltage columns are measured and materially lower than mainline's worst-die table below 2.4 GHz; the two-track port plan is gated by cold-boot, SRAM-margin, and shared-DSU-rail validation. | 2026-07-27 | [port plan](./kernel-versions/docs/pvtm-opp-binning-plan.md), [measured index](./findings/2026-07-27-rk3588-pvtm-volt-sel-measured.md) |

## Next gates

A next gate is the smallest result that would materially advance its track, not
a general wish list. The action path points to the maintained runbook, exact
evidence owner, or decision boundary; keep it usable when a gate changes. Close
or replace a gate only with evidence from the owning detail page, and update the
dashboard date when public state changes.

| # | Track | Next proof | Action path |
|---|-------|------------|-------------|
| 1 | Kernel forward-port | Boot the 6.18.71 package and repeat the production conformance set. The 6.18.68 / `0001`–`0109` package passed the standard production conformance set, the RKVENC encode loop and the repeated RGA2 USERPTR samples on 2026-12-16. Attach a display and check HDMI output and modes, since Armbian `bb94f01e` changed the dw-hdmi-qp patches. Then run the alias-staging gates, confirm hard-CCU requests select soft mode, and exercise the exact tail under KASAN/lockdep plus RGA/MPP concurrency and provider fault-admission gates. | [6.18.68 conformance run](./findings/2026-12-16-forward-port-6-18-68-production-conformance-run.md), [6.18.64 finding](./findings/2026-11-22-forward-port-6-18-64-rebase-and-driver-review.md), [0097 verification gate](./findings/2026-08-11-forward-port-rga2-contiguous-userptr-rejection.md#verification-gate), [0095–0096 verification gate](./findings/2026-08-08-forward-port-rga-mpp-ownership-audit-fixes.md#verification-gate), [RKVENC encode-corruption gate](./findings/2026-08-16-forward-port-rkvenc-intermittent-encode-corruption.md#verification-gate), [production validation gaps](./findings/2026-08-04-forward-port-6-18-42-0092-production-validation.md#remaining-qualification-gaps) |
| 2 | BSP-audit fixes | Add targeted hostile-path gates for the acquire-fence, shutdown, missing-plane, and partial-handle fixes that broad conformance does not exercise. | [runtime gate inventory](./kernel-drivers/patches/cleanup-draft/verification.md#runtime-gate-result-record-here-when-run), [port record](./findings/2026-07-22-bsp-high-current-tip-port.md) |
| 3 | DKMS channel | Install on a stock 6.18 ROCK 5B, boot the overlay, and run `validate-combined.sh`. | [DKMS build and install](./packaging/dkms/README.md#dkms-build-install) |
| 4 | Clean-room rewrite drivers | For the refactored drivers, boot a KASAN kernel built from `79bd6334ec10` and repeat the mixed load for an hour without a timeout ([gate](./findings/2027-01-01-rewrite-clock-started-before-the-hardware.md#verification-gate)). On it, test suspend and resume under load, damaged H.265 and then damaged AV1 video, which can cost AV1 until a reboot ([order and reasons](./findings/2027-01-01-rewrite-recovery-suspend-and-the-av1-gap.md#verification-gate)), then build the same source as a release kernel and repeat `iommu-stress`, conformance, the overlap check and decode times on it, with one forced-RGA2 job on a 4K system-heap buffer ([gate](./findings/2026-12-31-refactored-rewrite-drivers-first-board-run.md#verification-gate)). Compare quarter turns on RGA3 on a forward-port and a published rewrite kernel ([gate](./findings/2027-01-01-librga-imsync-hides-failed-jobs.md#verification-gate)). For the published drivers, first boot the 2026-12-30 6.18 alpha: 112 + 155 KUnit and the conformance run ([gate](./findings/2026-12-30-kernel-lines-on-6-18-71-and-7-4.md#verification-gate)). Then build `rewrite-debug` from `41f06bffdc94`, boot it, and run the [alpha run's gate](./findings/2026-12-28-rewrite-6-18-alpha-first-board-boot-production-conformance.md#verification-gate): conformance, both fuzz stages and `recovery-stress` under KASAN, then unbind and rebind of an encoder or decoder core under load. The release-configuration alpha passed conformance and the other second- and third-review checks on 2026-12-28, which says nothing about memory safety. Before that, the default `rewrite-kasan` conformance set passes on `P40a2-Cad24` ([next gate](./findings/2026-12-17-rewrite-6-18-68-kasan-conformance-passes.md#next-gate)), but RGA2 accepted USERPTR image bases its hardware cannot fetch, which crashed the board twice ([RGA2 fuzz crash](./findings/2026-12-17-rewrite-rga2-scattered-userptr-fuzz-crashes-board.md#refusal-run)). `Pac0b-Cad24` (`28bcc9ebf469`; mainline `721e28ecdfc6`, both pushed) refuses them with `EINVAL`, keeps the sink guard, and adds RGA3's 16-byte refusal from forward-port `0071`. On it the RGA2 and RGA3 fuzz runs both pass 320/320, with no guard write and every misaligned base refused with `EINVAL`. Every librga RGB565 copy failed with `EOPNOTSUPP` because the driver refused librga's dither-down flag; `3e378a24c358` / `87922e4fd61d` (pushed) accept it. Its build `P974c-Cad24` passed the full `rewrite-kasan` conformance set on 2026-12-20 ([run](./findings/2026-12-17-rewrite-rga2-scattered-userptr-fuzz-crashes-board.md#conformance-on-p974c-cad24)), with `ffmpeg_encode_h264_options` back to 47.4 dB. In that run RGA3 refused 98 blits of 8-byte-aligned CPU buffers in two parallel H.264 cases, which passed by software fallback; `ab169b790c70` / `16a0f2e384a8` (pushed, KVM KUnit 111 + 157) schedule such jobs onto RGA2 when RGA2's validator and base alignment accept them. RGB565 copies now complete bit-exact at even offsets and are refused at odd ones on `P974c-Cad24`. Its build `P7e7d-Cad24` passed the full conformance set on 2026-12-20 with no refusals: the 98 blits ran on RGA2. Its opt-in run kept the board up and passed `recovery-stress`; `iommu-stress` and `ioctl-fuzz-kasan` failed on harness defects and pass with the fixed harness, `iommu-stress` now driving 1040 forced route-B mappings. **Milestone 2026-12-20: conformance-complete under KASAN on 6.18** (every runnable stage green; not yet a release result: of the critique's 29 defects 10 are open and 3 are fixed only in part, the first release-configuration build booted and passed conformance on 2026-12-28, with KUnit still built in, the mainline line has not been on the board, and corrupt-stream, KCSAN, suspend, soak and `rkmppenc` have not run). Run `rga-p010-rotate-test --cores rga2` on the forward port to settle whether RGA2 can write 10-bit at all. On the next booted `rewrite-debug` kernel, read the vdec and RGA3 MMU registers after a reset pulse and after the new restore, then run the reset-contention, close/`RESET_SESSION`-under-load and suspend-with-async-RGA gates the review created. Only then force terminal-reason permutations, task-generation IRQ/timeout/fault delivery, acquisition failpoints, fallback/copyback, retirement/quarantine balance, and byte-exact MPP/RGA command-artifact differentials before the decoder/reset/recovery, RGA3, overlay, AV1/VSI, sanitizer, performance, fuzz, and soak matrix. Of what the 2026-12-20 source critique asks for, `recovery-stress` passed on 2026-12-20 and a release configuration booted on 2026-12-28; corrupt-stream decode and injected faults have not run. | [RGA2 fuzz crash gate](./findings/2026-12-17-rewrite-rga2-scattered-userptr-fuzz-crashes-board.md#next-gate), [green-run next gate](./findings/2026-12-17-rewrite-6-18-68-kasan-conformance-passes.md#next-gate), [request-gate review gate](./findings/2026-12-17-rewrite-rga-review-gate-mismatches.md#verification-gate), [clip-gate next gate](./findings/2026-12-15-rewrite-rga-clip-gate-rejected-librga-rotate-and-fill.md#next-gate), [conformance run and rotation boundary](./findings/2026-12-14-rewrite-6-18-kasan-first-conformance-run.md#boundary), [first board boot and next gate](./findings/2026-12-14-rewrite-6-18-debug-kernel-first-board-boot.md#next-gate), [first KUnit execution gate](./findings/2026-11-23-rewrite-kunit-first-execution-fixture-repair-and-case-audit.md#verification-gate), [rebase and review next gate](./findings/2026-11-22-rewrite-6-18-64-7-4-rc3-rebase-and-driver-review.md#boundary), [Phase 4/5 runtime gate](./findings/2026-08-11-rewrite-phases-4-5-task-execution-and-sealed-emission.md#boundary-and-next-gate), [ownership refactor plan](./kernel-drivers/docs/rewrite-ownership-refactor-plan.md), [RGA3 fixed-tip gate](./findings/2026-08-08-rga3-cross-process-contention-harness-plan.md#verification-gate), [RGA2 staging design](./findings/2026-08-08-rewrite-rga2-dmabuf-staging-design.md#verification-gate), [overlay-chain boundary](./findings/2026-08-07-rewrite-rga-blend-chain-swiotlb-and-rga3-iommu-fault.md#boundary), [rewrite validation plan](./kernel-drivers/docs/rewrite-validation-plan.md), [driver critique gate](./findings/2026-12-20-rewrite-driver-critique-recovery-ownership-rule-duplication.md#verification-gate), [consolidation plan](./kernel-drivers/docs/rewrite-consolidation-plan.md) |
| 5 | ffmpeg tree | Install librga `957cbdf` and FFmpeg `4101d237c3`, repeat the [4K to ARGB conversion](./findings/2027-01-01-librga-imsync-hides-failed-jobs.md#verification-gate), then repeat the GRD fallback/recreation and AV1 container gates. Keep `ffmpeg_decode_h264_repeat_exact_load` required on every new rewrite kernel. | [lifetime integration gate](./findings/2026-07-30-ffmpeg-rkmpp-async-frame-lifetime-fix.md#verification-gate), [dispatch-race boundary](./findings/2026-08-07-rewrite-mpp-same-session-dual-core-dispatch-race.md#boundary) |
| 7 | GNOME Remote Desktop backend | Run the documented authenticated idle reconnect without restarting the daemon; then install the watchdog candidate before attempting its recovery/VBR gates. | [reconnect reproduction](./findings/2026-07-29-rdp-reconnect-handover-redirect-race-and-inhibitor-idletime-reset.md#act-4-latest-gnome-50-rebase-and-narrowed-june-fix-salvage), [watchdog gate](./findings/2026-08-01-grd-hw-encode-watchdog-forced-idr-bitrate-ceiling.md#verification-gate) |
| 8 | Mesa / Panfrost | Rebase !42679, !42613 and !42614 onto Mesa main, where !42563 is already in, then rerun the selected G610 CI on the new heads. | [W06 MR tips and selected CI](#watch-w06) |
| 9 | Launchpad PPA | Install and boot the 6.18.71 forward port and repeat the production conformance that 6.18.68 passed on 2026-12-16. Then, on it, close the alias-staging, ownership, fault-admission, and soft-CCU fallback gates. Then replay the installed exact-PPA FFmpeg/GRD integration gate. | [6.18.64 finding](./findings/2026-11-22-forward-port-6-18-64-rebase-and-driver-review.md), [update finding](./findings/2026-09-13-kernel-lines-updated-to-latest-upstreams.md), [0097 verification gate](./findings/2026-08-11-forward-port-rga2-contiguous-userptr-rejection.md#verification-gate), [W05 publication record](#watch-w05), [FFmpeg integration gate](./findings/2026-07-30-ffmpeg-rkmpp-async-frame-lifetime-fix.md#verification-gate) |
| 10 | Binary publishing | Select the first release's exact source/binary artifacts, verify each artifact's complete corresponding-source and third-party redistribution obligations, then publish a versioned checksummed manifest. | [license scope](./LICENSE.md), [artifact policy](./packaging/README.md) |
| 11 | Kodi HW decode | Build Kodi GBM/GLES and validate RKMPP playback with `kodi-gbm` on tty1. | [Kodi tty1 runbook](./apps/kodi/docs/build-hwaccel.md#5-test-on-tty1-gbm-needs-drm-master) |
| 12 | ROCK 5B SD/SPI boot chain | First get the 26.5.1 `current` U-Boot package again: 26.11.6 is installed now, and the script accepts only the 26.5.1 hashes. Then substitute the 26.5.1 `current` FIT, loader, and then both on a captured 26.2.1 SD baseline; record where each boot stops or succeeds. | [raw-SD hypothesis test](./scripts/README.md#rock-5b-raw-sd-u-boot-hypothesis-test) |
| 13 | Maximum-mainline kernel | The 391-commit pin, with the six ports, is built and Published in the experimental archive ([W05](#watch-w05)). Install `public` with serial recovery and prove boot, storage, network, display, suspend, and rollback before `wip`. Watch the first boot for IOMMU faults: the pin newly enables the PHP SMMU and changes the PCIe SMMU's clock handling, and the ported pin adds SMMU suspend and resume. | [verification record](./kernel-versions/maxline/verification.md#2026-12-21-compile-results-on-v74), [recovery-first test order](./kernel-versions/maxline/README.md#install-and-test-order) |
| 14 | Desktop-app HW video (browsers) | Install and replay the exact PPA VA-API binary, then automate pixel-checked Chrome H.264/VP9/HEVC selection while proving the live GPU process is sandboxed. | [Chrome automation/sandbox gate](./findings/2026-08-04-google-chrome-rockchip-vaapi-green-stable-export.md#boundary-and-next-gate), [package replay gate](./video-libraries/vaapi/README.md) |
| 15 | CPU voltage binning (PVTM/eFuse) | Boot a non-PPA static L5/L7 board override and prove each policy's selected rail voltage under verified compute load, including cold-boot and data-integrity checks. | [validation plan](./kernel-versions/docs/pvtm-opp-binning-plan.md#5-validation-plan-both-tracks), [measured baseline](./findings/2026-07-27-rk3588-pvtm-volt-sel-measured.md) |


## Status Ledger

No separate status ledger is currently needed: every track routes directly to
the project document, package record, or live finding that owns its evidence.
The optional-ledger rule remains in [`CONTRIBUTING.md`](CONTRIBUTING.md) if a
future track has irreducible cross-project synthesis. Keep this page as the
compact dashboard, next-gate queue, and watchlist of facts that can change
silently.

<a id="watchlist--facts-that-go-stale-silently"></a>

## Watchlist — facts that go stale silently

Re-check these on a maintenance pass. The index is the quick scan; each linked
detail names its external authority, exact recheck, freshness boundary, and the
state observed on its last-checked date.

| ID | Watch item | Last checked | Summary |
|----|------------|--------------|---------|
| W01 | [Armbian media-patch drift](#watch-w01) | 2026-12-30 | Both checkouts moved to Armbian main `a4a89b8a`, where 6.18 is now the `oldlts` branch; the same four core patches are disabled and `media-0001` and `media-0007` are unchanged. All 109 patches applied to 6.18.71. The DT anchors are unaudited. |
| W02 | [Armbian patcher precedence](#watch-w02) | 2026-12-30 | Reversed by Armbian on 2026-10-05: a userpatch now overrides the core patch of the same name, and an empty one disables it. `build-kernel.sh` still renames the core patches, which works too. |
| W04 | [Ubuntu FFmpeg version](#watch-w04) | 2026-12-30 | Resolute still publishes `7:8.0.1-3ubuntu2`. |
| W05 | [Launchpad PPA publication](#watch-w05) | 2027-01-01 | On 2027-01-01 librga `2.2.0+git20270101.957cbdf-0ubuntu1~rk1` (source `19278116`, build `34795794`) was uploaded, built and Published, and FFmpeg `7:8.0.3+rockchip+git20270101.4101d237c3-0ubuntu1~rk1` (source `19278481`, build `34796418`), which needs it, was uploaded after it, built and Published; neither is installed. On 2026-12-30 three kernels were uploaded without a local build: forward-port 6.18.71 / `0001`–`0109` (source `19271147`, build `34782768`), the 6.18 rewrite alpha `6.18.71+rk3588rewritealpha20261230-0ubuntu1` (source `19271121`, build `34782755`) and the 7.4 rewrite alpha `7.4.0+rk3588rewritealpha20261230-0ubuntu1` (source `19271335`, build `34783142`). All three arm64 builds succeeded, and the sources and all nine arm64 binaries are Published; none is installed. Before those: Forward-port 6.18.68 / `0001`–`0109` (source `19089753`, build `34168696`) and Plymouth `-0ubuntu8.3~rk1` (source `19089871`, build `34263099`) were both built and Published, binaries included, and are installed on the board; 6.18.71 has since replaced 6.18.68 in the archive, and 6.18.67 is Superseded. OpenSSH `1:10.6p2-1ubuntu2~rk1` (source `19242709`, build `34738517`) was uploaded to the experimental archive on 2026-12-20, built, and its arm64 binaries are Published; installed on the board the same evening. Rewrite 6.18 alpha `6.18.68+rk3588rewritealpha20261220-0ubuntu1` (source `19242978`, build `34739142`) was uploaded to `rock5b-kernel618-rewrite` on 2026-12-20, built and Published; it is now Superseded and was never installed. Its successor `6.18.68+rk3588rewritealpha20261222-0ubuntu1` (source `19247518`, build `34745265`) was uploaded there on 2026-12-22, built and Published; it is now Superseded and was never installed. Its successor `6.18.68+rk3588rewritealpha20261223-0ubuntu1` (source `19252324`, build `34750976`) was uploaded there on 2026-12-23, built and Published; it is now Superseded and was never installed. Its successor `6.18.68+rk3588rewritealpha20261224-0ubuntu1` (source `19259528`, build `34763405`) was uploaded there on 2026-12-24: the arm64 build succeeded, and the source and all three arm64 binaries were Published; installed on the board 2026-12-28, and since replaced in the archive by the 6.18.71 alpha. Maxline `7.4.0+git20261221+rk3588maxline{public,wip}-0ubuntu1` (sources `19243566`/`19243569`, builds `34740133`/`34740137`) was uploaded to the experimental archive on 2026-12-21: both arm64 builds succeeded and it Published that day, superseding the `7.3.0~rc2` pair; it is now Superseded itself and was never installed. The later `git20261221.1` maxline pin with the six ported series (sources `19245534`/`19245535`, builds `34742568`/`34742569`) was uploaded there at 02:12 UTC on 2026-12-22: both arm64 builds succeeded, and the sources and all six arm64 binaries are Published; not installed. |
| W06 | [Mesa MR stack](#watch-w06) | 2026-12-30 | !42563 merged on 2026-08-19 and is in Mesa 26.3.0 and later. The other three are open, unchanged since July, and need a rebase. |
| W07 | [`ffmpeg-rockchip-81` tips](#watch-w07) | 2026-12-30 | No branch moved since August; the replay evidence of `ffmpeg-80` and `ffmpeg-81` is still stale. Upstream nyanmisaka now has branches up to FFmpeg 9.1, with the encoder lifetime defect still in them. |
| W10 | [GRD release and recovery branches](#watch-w10) | 2026-12-30 | Release remains `c4ef3c9`. The forced-IDR recovery branch `100da72` was never pushed: it exists only on the development board. Package/board state routes to W05 and track 7. |
| W16 | [Forward-port kernel-fix tail](#watch-w16) | 2026-12-30 | Source tail is `0001`–`0109` on 6.18.71 (`267beb21927c`, also the fork tip), uploaded and not booted. The last one that ran on the board is 6.18.68 (`a19115942524`), which passed production conformance. |
| W26 | [Co-installed kernel branches split `/boot/dtb` vs `/boot/Image`](#watch-w26) | 2026-12-30 | The links agree today. In August, repointing `/boot/dtb` to the YSP set and rebooting restored MPP/RGA devices plus ABI/MPP conformance. The last-writer-wins split can recur after another multi-branch package transaction. |
| W17 | [Maximum-mainline proposal-set drift](#watch-w17) | 2026-12-21 | Re-audited on `v7.4`: six more series went upstream, seven were refreshed, five came from linux-next as applied, five are new, one is superseded. On 2026-12-21 the 21 uncarried public series in Collabora's status table were trial-applied: 15 apply and were pinned, and the other 6 were then ported and pinned, so all 21 are carried. |
| W18 | [rockchip-vaapi fork state](#watch-w18) | 2026-12-30 | Public fork `main` is `70f26d9`. Upstream moved to `08559e8` (v1.0.12); one of its fixes, for H.264 with B-frames, is not in the fork. W05 and track 14 own publication, installed-package, and browser state. |
| W20 | [Intermittent Plymouth initramfs-daemon boot stall](#watch-w20) | 2026-07-23 | The stall recurred with the parser fix installed, falsifying that loop as the sole cause. Disable Plymouth for mitigation; capture the next wedged daemon live. |
| W22 | [RK3588 per-die voltage binning absent from mainline](#watch-w22) | 2026-12-30 | Still absent in released Linux 7.4; the maintained plan and finding own the measured board entitlement and implementation consequences. |
| W23 | [Ramoops retention reversal & the 6.18.38 kernel A/B](#watch-w23) | 2026-07-29 | **Ramoops recovers records across warm reboots on the measured 6.18.40-era kernels** — ≥10 recoveries since 2026-07-26 on the same firmware stack, including a full oops record and a full panic record recovered after `panic=10` rebooted the board. The documented all-zero failure is scoped to the 6.18.38-era kernels and the firmware-phase hypothesis is retired; the four-reboot kernel A/B remains pending, and its `6.18.38-current` side is no longer installed. |
| W24 | [ROCK 5B stock-Ubuntu image inputs](#watch-w24) | 2026-12-30 | Ubuntu 26.04.1 and U-Boot v2026.10 are out; Linux 6.18 is still supported until December 2028. Re-pin before implementation. |

<a id="watch-w01"></a>
### W01 — Armbian media-patch drift

- **Authority:** remote — `armbian/build` main and its `rockchip64-6.18` media
  patch blobs.
- **Recheck:** Fetch the remote tip, then compare `media-0001` and `media-0007`
  blob IDs with `git ls-tree` before replaying the resync checklist.
- **Freshness:** Unknown after either media blob changes or the remote cannot be
  read; an unrelated main-tip move does not invalidate the cached blob result.
- **Why recheck:** DT patch 02 converts Armbian's nodes in place; changed node
  labels or patch anchors can break the build or decoder DT.
- **Last checked:** 2026-12-30
- **State 2026-12-30:** The forward-port lane and the primary checkout moved
  from `bb94f01e` to Armbian main `a4a89b8a`. `d562636f` drops the `dw_wdt`
  patches that 6.18.71 contains. Since `4883d71b` 6.18 is `oldlts`, 7.3 `current`
  and 7.4 `edge` and `bleedingedge`, so the 6.18 build configs name
  `linux-rockchip64-oldlts` now. The
  `media-0001` and `media-0007` blobs are the same as at `bb94f01e`. Among what the move
  brings to the ROCK 5B is `b90538c5`, which offers dirtyfb only when self refresh is
  used.
- **State 2026-12-07:** The forward-port lane and the primary checkout moved
  from `dff8ebe2` to Armbian main `bb94f01e`, which carries the 6.18.66 and
  6.18.67 patch rewrites (`f7679733`, `442ef291`) and drops the CAN echo-skb
  patch (`ac838784`); `build-kernel.sh` no longer lists it. `media-0001`,
  `media-0007`, `media-0010` and the per-device-ops IOMMU backport stay
  disabled. All 109 patches and every enabled core patch applied to 6.18.67.
  The move also brings a partial revert of the HDMI 2.0 scrambling patch
  (`36046de0`), a dw-hdmi-qp attach-encoder fix (`1f300f00`), and opt-in
  dual-core VEPU580 overlays (`02d7dfc6`); the overlays are not loaded by
  default, and their compatibility with the series' DT is unchecked.
- **State 2026-11-30:** The forward-port lane cut 6.18.66 on the same Armbian
  `dff8ebe2`. `general-can-1-skb-make-echo-skb-freeing-safe-in-any-IRQ-contex`
  is now disabled as well, because stable 6.18.66 carries that change;
  Armbian dropped the patch at `ac838784` and refreshed its 6.18 layer for
  6.18.66 at `f7679733`. Neither was taken: a rewrite-debug build was using
  the shared Armbian checkout. All 109 patches and every enabled core patch
  applied. The next cut should move to current Armbian main.
- **State 2026-11-28:** `armbian/build` main is `dff8ebe2`, and the forward-port
  lane moved to it because `eb97c8d0`'s HDMI 2.0 scrambling patch no longer
  applies to 6.18.65. `dff8ebe2` adds two core patches that collide with the
  series, `media-0010-rk3588-rkvdec-vp9-vdpu381` (needs `media-0001`) and
  `iommu-rockchip-drop-global-rk-ops-per-device-ops` (rewrites
  `rockchip-iommu.c`); `build-kernel.sh` now disables both. `media-0007` also
  changed again. All 108 patches and every enabled core patch applied. The
  patch 02 DT hunks remain unaudited. The disables are shared with the
  rewrite flavors, which have not been re-staged on `dff8ebe2`.
- **State 2026-11-22:** `armbian/build` main is `eb97c8d0`, and **both** media
  blobs changed: `media-0001` `fb1c0562fa57` → `751e0ceacf38`, `media-0007`
  `a2a4143ee2f8` → `b11a1cde993c`. Neither affects the forward-port package,
  because both stay disabled in that lane, and all 107 forward-port patches
  applied to 6.18.64 on this base. The patch 02 DT hunks remain unaudited
  against the changed `media-0001`. See the
  [6.18.64 finding](./findings/2026-11-22-forward-port-6-18-64-rebase-and-driver-review.md).
- **State 2026-09-13:** `armbian/build` main is `2a53f158`, and **`media-0001`
  changed** for the first time since this row was opened: `390c2e0bb071` →
  `fb1c0562fa57`. `media-0007` is unchanged at `a2a4143ee2f8`. The changed blob
  did **not** affect either package built from this base, because
  `build-kernel.sh` disables both media patches in the forward-port and 6.18
  rewrite lanes, and all 97 forward-port patches still applied to 6.18.51
  without a reject. The DT hunks of patch 02 are therefore still unaudited
  against the new `media-0001`; audit them before any build that leaves the
  Armbian media patches enabled. Checklist:
  [resyncing guide §4](./kernel-drivers/docs/resyncing.md).
- **State 2026-08-04:** Main was `9c26d236e194` with both blobs byte-identical
  to the 2026-07-11 reading (`390c2e0b` / `a2a4143e`).

<a id="watch-w02"></a>
### W02 — Armbian patcher precedence

- **Authority:** remote — `armbian/build` `lib/tools/patching.py` on main.
- **Recheck:** Fetch the remote file and inspect/diff the three ordering anchors
  named below with `git show` before relying on the rename workaround.
- **Freshness:** Unknown after the patcher blob or any named anchor changes;
  keep the cached conclusion only when a fresh inspection preserves all three.
- **Why recheck:** The self-contained-DT/AV1 build must rename two core media
  patches. A restored userpatch override, `series.conf` migration, or supported
  disable mechanism would change that procedure.
- **Last checked:** 2026-12-30
- **State 2026-12-30:** **The order is reversed.** Since Armbian `0df33f93`
  (2026-10-05) the core directories come first and the user ones last, so a
  same-named userpatch replaces the core patch, and an empty patch file disables
  it. Checkout `a4a89b8a` has it (blob `c38a71ce`). The rename in
  `build-kernel.sh` still works but is no longer the only way. A leftover
  userpatch with the name of a core patch now silently replaces it.
- **State 2026-08-04 (overtaken):** `lib/tools/patching.py` **has changed** — blob `d14c53f6`
  → `853cfd9c` — but the three load-bearing lines are untouched, so the
  core-wins conclusion holds and the rename workaround is still required. Read
  directly from the current blob: `CONST_PATCH_ROOT_DIRS` still appends the
  userpatches root *before* the core root; the `ALL_DIR_PATCH_FILES_BY_NAME`
  build is still a plain last-write-wins loop, so core still overwrites user;
  and `NORMAL_PATCH_FILES` is still re-sorted alphabetically afterwards.
  `CONST_ROOT_TYPES_CONFIG_ORDER` is also still `['core', 'user']`, preserving
  the trap that *config* resolves user-over-core while *patches* resolve
  core-over-user. **A blob change here is not a behavior change** — diff the
  three anchors before concluding anything. Mechanism and workaround:
  [`armbian-patch-precedence.md`](./packaging/docs/armbian-patch-precedence.md).

<a id="watch-w03"></a>
### W03 — Armbian codec-udev upstreaming

- **Disposition:** Retired 2026-08-05 — the upstream merge is a resolved package
  compatibility fact, not a live cache. The
  [`codec-udev` package owner](packaging/ppa/codec-udev/README.md) explains when
  the rule is native and when the package backfills older/custom images.

<a id="watch-w04"></a>
### W04 — Ubuntu FFmpeg version

- **Authority:** service — Launchpad's Ubuntu Resolute archive publications.
- **Recheck:** Query Launchpad `getPublishedSources` for source name `ffmpeg` in
  Resolute `Release` and compare the highest Published version.
- **Freshness:** Unknown after a newer publication appears, the API query fails,
  or immediately before changing the package hold/replacement policy.
- **Why recheck:** A future Resolute `7:8.1.x` can silently supersede the
  `+rkmpp` packages.
- **Last checked:** 2026-12-30
- **State 2026-12-30:** Unchanged — Resolute still publishes exactly one
  `Published` `ffmpeg` source, `7:8.0.1-3ubuntu2` in `Release` (published
  2026-02-20), per the Launchpad `getPublishedSources` API. No `7:8.1.x` has
  appeared, so the `+rkmpp` replacement is not at risk of being superseded yet.
  Hold recipe: [`packaging/README.md`](packaging/README.md).

<a id="watch-w05"></a>
### W05 — Launchpad PPA publication

<!-- ppa-live-ffmpeg: 7:8.0.3+rockchip+git20270101.4101d237c3-0ubuntu1~rk1 -->
<!-- ppa-live-grd: 50.2+rkmpp+git20260729.15.c4ef3c9-0ubuntu1~rk2 -->

- **Authority:** service — Launchpad's `ubuntu-rock-5b` source, build, binary,
  and archive-index records.
- **Recheck:** Query `getPublishedSources`, each relevant build and binary
  publication, and the Resolute arm64/all indexes; compare exact identities
  before install or migration.
- **Freshness:** Unknown after every upload or pending status transition, after
  an API/index failure, and before claiming a package is newly installable.
- **Why recheck:** Acceptance, build state, and binary publication can change
  after upload without a local repository edit.
- **Last checked:** 2027-01-01 (librga and FFmpeg only)
- **State 2027-01-01 (librga and FFmpeg, `ubuntu-rock-5b`):** librga now reports a
  failed job, and FFmpeg keeps a requested RGA2 core
  ([finding](./findings/2027-01-01-librga-imsync-hides-failed-jobs.md)). FFmpeg
  build-depends on that librga, so it was uploaded second. Neither is installed.
  - `librga` `2.2.0+git20270101.957cbdf-0ubuntu1~rk1`: source
    [`19278116`](https://launchpad.net/~yi-ding/+archive/ubuntu/ubuntu-rock-5b/+sourcepub/19278116/+listing-archive-extra),
    arm64 build [`34795794`](https://launchpad.net/~yi-ding/+archive/ubuntu/ubuntu-rock-5b/+build/34795794)
    `Successfully built` 17:27–17:36 UTC; source and arm64 binaries `Published`, and
    the resolute `binary-arm64` index lists them.
    `.dsc` SHA-256 `eb4c59d1ed0d9d7139184335472ce53069cfe99153432980ceae0642c177ea0f`.
  - `ffmpeg` `7:8.0.3+rockchip+git20270101.4101d237c3-0ubuntu1~rk1`: source
    [`19278481`](https://launchpad.net/~yi-ding/+archive/ubuntu/ubuntu-rock-5b/+sourcepub/19278481/+listing-archive-extra),
    arm64 build [`34796418`](https://launchpad.net/~yi-ding/+archive/ubuntu/ubuntu-rock-5b/+build/34796418)
    `Successfully built` 19:56–20:24 UTC; source and arm64 binaries `Published` at
    21:01 UTC and listed in the resolute `binary-arm64` index. The `ppa-live-ffmpeg`
    marker and the clean-installer pin now name it.
    `.dsc` SHA-256 `7bef3e5eef2bafc8af017c56c33f4354ff86398177f8598ba0a021b662c48164`.
  - A simulated upgrade of the board's 17 packages from these two sources removes and
    adds nothing. They have to go together: `libavcodec62` and `libavfilter11` depend
    on `librga2 (>= 2.2.0+git20270101.957cbdf)`.
  - **`clean-install-system-stack.sh` cannot install at the moment.** It pins a kernel
    and librga pair that was validated together, `6.18.42+rk3588av1fwport20260804` with
    `26a50ef`, and the archive no longer offers either. Moving the pair needs the
    10-bit RGA gates on the board with the current forward port and librga `957cbdf`.
- **State 2026-12-30 (three kernels, uploaded without a local build):** all
  three sources and all nine arm64 binaries were `Published` at 14:20 UTC, and the
  resolute `binary-arm64` indexes list them. The indexes no longer list the 6.18.68
  forward port and 6.18 alpha. None of the new kernels is installed. No build log has a
  warning or error in `drivers/video/rockchip/` or `drivers/iommu/`. Other archives were
  not requeried.
  - `linux-rockchip64-ysp` `6.18.71+rk3588av1fwport20261230-0ubuntu1~rk1` in
    `ubuntu-rock-5b`: source
    [`19271147`](https://launchpad.net/~yi-ding/+archive/ubuntu/ubuntu-rock-5b/+sourcepub/19271147/+listing-archive-extra),
    arm64 build
    [`34782768`](https://launchpad.net/~yi-ding/+archive/ubuntu/ubuntu-rock-5b/+build/34782768)
    `Successfully built` 10:32–11:23 UTC (gcc 15.2.0).
    [Package record](./packaging/ppa/kernel-forward-port/README.md).
  - `linux-rockchip64-ysp-alpha-6.18` `6.18.71+rk3588rewritealpha20261230-0ubuntu1` in
    `rock5b-kernel618-rewrite`: source
    [`19271121`](https://launchpad.net/~yi-ding/+archive/ubuntu/rock5b-kernel618-rewrite/+sourcepub/19271121/+listing-archive-extra),
    arm64 build
    [`34782755`](https://launchpad.net/~yi-ding/+archive/ubuntu/rock5b-kernel618-rewrite/+build/34782755)
    `Successfully built` 10:25–11:19 UTC (gcc 15.2.0).
    [Package record](./packaging/ppa/kernel-rewrite-alpha-6.18/README.md).
  - `linux-rockchip64-ysp-alpha-7.4` `7.4.0+rk3588rewritealpha20261230-0ubuntu1` in
    `rock5b-kernel72rc2-rewrite`: source
    [`19271335`](https://launchpad.net/~yi-ding/+archive/ubuntu/rock5b-kernel72rc2-rewrite/+sourcepub/19271335/+listing-archive-extra),
    arm64 build
    [`34783142`](https://launchpad.net/~yi-ding/+archive/ubuntu/rock5b-kernel72rc2-rewrite/+build/34783142)
    `Successfully built` 11:54–12:49 UTC (gcc 15.2.0).
    [Package record](./packaging/ppa/kernel-rewrite-alpha-7.4/README.md).
- **State 2026-12-28 (6.18 rewrite alpha, `rock5b-kernel618-rewrite`):**
  `6.18.68+rk3588rewritealpha20261224-0ubuntu1` was installed on
  the board from the archive and booted on 2026-12-28 (the image and DTB
  packages, not the headers). Source `19259528` and all three arm64 binaries
  are still `Published`. Other archives were not requeried.
  [Board run](./findings/2026-12-28-rewrite-6-18-alpha-first-board-boot-production-conformance.md).
- **State 2026-12-21 (maxline 7.4, experimental archive):**
  `linux-rockchip64-ysp-maxline-public` and `-wip`
  `7.4.0+git20261221+rk3588maxline{public,wip}-0ubuntu1` (Linux `v7.4`,
  public `1c980dcbc1dd` = 289 commits, WIP `34c9dba83d4d` = +24) were signed
  and uploaded to `ubuntu-rock-5b-experimental` at 16:18 UTC on 2026-12-21
  (08:18 PST) and accepted as source publications
  [`19243566`](https://launchpad.net/~yi-ding/+archive/ubuntu/ubuntu-rock-5b-experimental/+sourcepub/19243566/+listing-archive-extra)
  (`public`, 16:18 UTC) and
  [`19243569`](https://launchpad.net/~yi-ding/+archive/ubuntu/ubuntu-rock-5b-experimental/+sourcepub/19243569/+listing-archive-extra)
  (`wip`, 16:19 UTC); `getPublishedSources` shows both `Published` at 16:29
  UTC. Arm64 build
  [`34740133`](https://launchpad.net/~yi-ding/+archive/ubuntu/ubuntu-rock-5b-experimental/+build/34740133)
  (`public`) ran 16:18–17:01 UTC and
  [`34740137`](https://launchpad.net/~yi-ding/+archive/ubuntu/ubuntu-rock-5b-experimental/+build/34740137)
  (`wip`) 16:20–17:09 UTC; both are `Successfully built` (gcc 15.2.0). These
  are the first cold, whole-package builds of the pin, and neither log has a
  compiler warning or error. `getPublishedBinaries` shows `linux-image`,
  `linux-dtb` and `linux-headers-ysp-maxline-{public,wip}-rockchip64`
  `Published` for arm64 at 18:06 UTC, and the resolute `binary-arm64` index
  listed all six at 18:09 UTC. The 2026-09-13 `7.3.0~rc2` sources
  (`18730849`/`18730850`) and binaries are now `Superseded`. Nothing is
  installed on the board. Other archives were not requeried. This is the
  289-commit pin.
  [Package record](./packaging/ppa/kernel-maxline/README.md).
- **State 2026-12-22 UTC (maxline 7.4 with the six ports, experimental
  archive):** `linux-rockchip64-ysp-maxline-public` and `-wip`
  `7.4.0+git20261221.1+rk3588maxline{public,wip}-0ubuntu1` (public
  `f1c3103bfbe4` = 391 commits, WIP `e8b00aca8a90` = +24) were signed and
  uploaded to `ubuntu-rock-5b-experimental` at 02:12 and 02:14 UTC on
  2026-12-22 (18:12 PST on 2026-12-21). `getPublishedSources`
  shows source publications
  [`19245534`](https://launchpad.net/~yi-ding/+archive/ubuntu/ubuntu-rock-5b-experimental/+sourcepub/19245534/+listing-archive-extra)
  (`public`) and
  [`19245535`](https://launchpad.net/~yi-ding/+archive/ubuntu/ubuntu-rock-5b-experimental/+sourcepub/19245535/+listing-archive-extra)
  (`wip`) `Published` at 02:44 UTC, which made the `git20261221` sources
  `Superseded`. Arm64 build
  [`34742568`](https://launchpad.net/~yi-ding/+archive/ubuntu/ubuntu-rock-5b-experimental/+build/34742568)
  (`public`) ran 02:14–03:01 UTC and
  [`34742569`](https://launchpad.net/~yi-ding/+archive/ubuntu/ubuntu-rock-5b-experimental/+build/34742569)
  (`wip`) 02:15–02:58 UTC; both are `Successfully built` (gcc 15.2.0). These
  are the first cold, whole-package builds of the pin, and neither log has a
  compiler warning or error. `getPublishedBinaries` shows all six
  `linux-image`, `linux-dtb` and
  `linux-headers-ysp-maxline-{public,wip}-rockchip64` arm64 binaries
  `Published` at 04:17 UTC and the `git20261221` ones `Superseded` at 04:18
  UTC; the resolute `binary-arm64` index listed the new six at 04:19 UTC, so
  `apt` now selects them. Nothing is installed on the board.
  [Package record](./packaging/ppa/kernel-maxline/README.md).
- **State 2026-12-24 (6.18 rewrite alpha, `rock5b-kernel618-rewrite`):**
  `linux-rockchip64-ysp-alpha-6.18` `6.18.68+rk3588rewritealpha20261224-0ubuntu1`
  (composite `rk3588-rewrite-armbian-6.18.68@4bbcd48c3a35`: the 2026-12-23
  composite plus the 35 commits of the driver reduction, rewrite tip
  `f83a72ab6867`) was signed and uploaded on 2026-12-25 at 05:02 UTC and accepted
  at 05:02 UTC as source publication
  [`19259528`](https://launchpad.net/~yi-ding/+archive/ubuntu/rock5b-kernel618-rewrite/+sourcepub/19259528/+listing-archive-extra).
  Arm64 build
  [`34763405`](https://launchpad.net/~yi-ding/+archive/ubuntu/rock5b-kernel618-rewrite/+build/34763405)
  ran 05:02–06:05 UTC and is `Successfully built` (gcc 15.2.0). Its log has no
  compiler warning under `drivers/video/rockchip/` or `drivers/iommu/`.
  `getPublishedBinaries` shows `linux-image`, `linux-dtb` and
  `linux-headers-ysp-alpha-6.18-rockchip64` `Published` for arm64 at 06:24
  UTC, and the resolute `binary-arm64` index lists all three. The `20261223`
  source and binaries are now `Superseded`.
  [Package record](./packaging/ppa/kernel-rewrite-alpha-6.18/README.md).
- **State 2026-12-23 (6.18 rewrite alpha, `rock5b-kernel618-rewrite`):**
  `linux-rockchip64-ysp-alpha-6.18` `6.18.68+rk3588rewritealpha20261223-0ubuntu1`
  (composite `rk3588-rewrite-armbian-6.18.68@848d79eb8afc`: the 2026-12-22
  composite plus the nine third-review commits, rewrite tip `6346124be84b`) was
  signed and uploaded at 08:38 UTC and accepted at 08:39 UTC as source
  publication
  [`19252324`](https://launchpad.net/~yi-ding/+archive/ubuntu/rock5b-kernel618-rewrite/+sourcepub/19252324/+listing-archive-extra),
  `Published` at 09:13 UTC. Arm64 build
  [`34750976`](https://launchpad.net/~yi-ding/+archive/ubuntu/rock5b-kernel618-rewrite/+build/34750976)
  ran 08:39–09:28 UTC and is `Successfully built` (gcc 15.2.0). Its log has no
  compiler warning under `drivers/video/rockchip/` or `drivers/iommu/`.
  `getPublishedBinaries` shows `linux-image`, `linux-dtb` and
  `linux-headers-ysp-alpha-6.18-rockchip64` `Published` for arm64 at 10:22
  UTC, and the resolute `binary-arm64` index lists all three. The
  `20261222` source and binaries are now `Superseded`. Nothing is installed on
  the board.
  [Package record](./packaging/ppa/kernel-rewrite-alpha-6.18/README.md).
- **State 2026-12-22 (6.18 rewrite alpha, `rock5b-kernel618-rewrite`):**
  `linux-rockchip64-ysp-alpha-6.18` `6.18.68+rk3588rewritealpha20261222-0ubuntu1`
  (composite `rk3588-rewrite-armbian-6.18.68@9b988267440b`: the 2026-12-20
  composite plus the six second-review commits, rewrite tip `5258a8dc1666`) was
  signed and uploaded at 16:01 UTC and accepted at 16:02 UTC as source
  publication
  [`19247518`](https://launchpad.net/~yi-ding/+archive/ubuntu/rock5b-kernel618-rewrite/+sourcepub/19247518/+listing-archive-extra),
  `Published` at 16:34 UTC. Arm64 build
  [`34745265`](https://launchpad.net/~yi-ding/+archive/ubuntu/rock5b-kernel618-rewrite/+build/34745265)
  ran 17:43–18:37 UTC and is `Successfully built` (gcc 15.2.0). Its log has no
  compiler warning under `drivers/video/rockchip/` or `drivers/iommu/`.
  `getPublishedBinaries` shows `linux-image`, `linux-dtb` and
  `linux-headers-ysp-alpha-6.18-rockchip64` `Published` for arm64 at 20:18
  UTC, and the resolute `binary-arm64` index lists all three. The
  `20261220` source and binaries are now `Superseded`. Nothing is installed on
  the board.
  [Package record](./packaging/ppa/kernel-rewrite-alpha-6.18/README.md).
- **State 2026-12-21 (6.18 rewrite alpha, `rock5b-kernel618-rewrite`):**
  `linux-rockchip64-ysp-alpha-6.18` `6.18.68+rk3588rewritealpha20261220-0ubuntu1` (composite
  `rk3588-rewrite-armbian-6.18.68@231c919f144d`: Linux 6.18.68, Armbian
  `bb94f01e` patch layer, rewrite tip `1197604321b6`) was signed and uploaded
  at 07:16 UTC on 2026-12-21 (23:16 PST on 2026-12-20) and accepted at 07:17
  UTC as source publication
  [`19242978`](https://launchpad.net/~yi-ding/+archive/ubuntu/rock5b-kernel618-rewrite/+sourcepub/19242978/+listing-archive-extra).
  `getPublishedSources` shows it `Published` at 07:48 UTC. Arm64 build
  [`34739142`](https://launchpad.net/~yi-ding/+archive/ubuntu/rock5b-kernel618-rewrite/+build/34739142)
  started at 07:19 UTC and was `Successfully built` at 08:11 UTC (2,694 s,
  gcc 15.2.0). `getPublishedBinaries` shows `linux-image`, `linux-dtb` and
  `linux-headers-ysp-alpha-6.18-rockchip64` `Published` for arm64 at 08:31
  UTC, and the resolute `binary-arm64` index listed all three at 08:39 UTC.
  It is not installed on the board. The 2026-09-13 package
  `6.18.51+rk3588rewritealpha20260913-0ubuntu1` (source `18730846`) is now
  `Superseded`. Other archives were not requeried.
  [Package record](./packaging/ppa/kernel-rewrite-alpha-6.18/README.md).
- **State 2026-12-20 (OpenSSH, experimental archive):** `openssh`
  `1:10.6p2-1ubuntu2~rk1` (Ubuntu `tenacious` `1:10.6p2-1ubuntu2` re-versioned
  for resolute, no source change) was signed and uploaded to
  `ubuntu-rock-5b-experimental` at 02:36 UTC on 2026-12-21 (18:36 PST on
  2026-12-20) and accepted as source publication
  [`19242709`](https://launchpad.net/~yi-ding/+archive/ubuntu/ubuntu-rock-5b-experimental/+sourcepub/19242709)
  (still `Pending` at 03:15 UTC); arm64 build
  [`34738517`](https://launchpad.net/~yi-ding/+archive/ubuntu/ubuntu-rock-5b-experimental/+build/34738517)
  was `Successfully built` at 02:44 UTC, and `getPublishedBinaries` shows all
  seven arm64 binaries `Published` at 03:10 UTC; the resolute `binary-arm64`
  index listed them at 03:15 UTC. The source has been `Published` since 03:10 UTC.
  The board installed it with an ordinary `apt` upgrade at 20:19 PST that
  evening and has run it since the 21:41 PST reboot. The normal-archive
  identities below were not requeried. [OpenSSH package record](./packaging/ppa/openssh/README.md).
- **State 2026-12-16:** `getPublishedSources`, the two builds and
  `getPublishedBinaries` show both 2026-12-15 uploads complete. Forward-port
  `6.18.68+rk3588av1fwport20261215-0ubuntu1~rk1`: source `19089753`
  `Published` at 21:24 UTC, arm64 build `34168696` `Successfully built` at
  22:03 UTC, and `linux-image`, `linux-headers` and `linux-dtb-ysp-rockchip64`
  `Published` for arm64 at 22:16 UTC. 6.18.67 source `19020366` is
  `Superseded`. Plymouth `-0ubuntu8.3~rk1`: source `19089871` `Published` at
  22:16 UTC, arm64 build `34263099` `Successfully built` at 21:42 UTC, and the
  `plymouth` and `libplymouth5` arm64 binaries `Published` at 22:16 UTC. The
  board installed both from the PPA at 19:59 PST (03:59 UTC on 2026-12-16)
  and has booted the 6.18.68 kernel since.
- **State 2026-12-15 (Plymouth):** `plymouth`
  `24.004.60+git20250831.4a3c171d-0ubuntu8.3~rk1` (Ubuntu `-0ubuntu8.2` plus
  upstream `45655f12`) was signed and uploaded at 21:35 UTC and accepted as
  source publication
  [`19089871`](https://launchpad.net/~yi-ding/+archive/ubuntu/ubuntu-rock-5b/+sourcepub/19089871)
  (`Pending`); arm64 build
  [`34263099`](https://launchpad.net/~yi-ding/+archive/ubuntu/ubuntu-rock-5b/+build/34263099)
  was `Needs building`. It supersedes `-0ubuntu8.1~rk1`, which Ubuntu's
  `-0ubuntu8.1` and `-0ubuntu8.2` in `resolute-proposed` already outranked.
- **State 2026-12-15 (6.18.68):** forward-port
  `6.18.68+rk3588av1fwport20261215-0ubuntu1~rk1` (`0001`–`0109`) was signed and
  uploaded at 20:03 UTC in one attempt and accepted as source publication
  [`19089753`](https://launchpad.net/~yi-ding/+archive/ubuntu/ubuntu-rock-5b/+sourcepub/19089753/+listing-archive-extra)
  (`Pending`, created 20:04 UTC); arm64 build
  [`34168696`](https://launchpad.net/~yi-ding/+archive/ubuntu/ubuntu-rock-5b/+build/34168696)
  was `Needs building`. The same query found 6.18.67 build `34086457`
  `Successfully built` at 20:22 UTC and the source `Published` at 20:43 UTC on
  2026-12-07, with 6.18.66 `Superseded`. 6.18.67 is installed on the board
  but has never been booted.
- **State 2026-12-07 (6.18.67):** forward-port
  `6.18.67+rk3588av1fwport20261207-0ubuntu1~rk1` (`0001`–`0109`) was signed and
  uploaded at 19:23 UTC in one attempt and accepted as source publication
  [`19020366`](https://launchpad.net/~yi-ding/+archive/ubuntu/ubuntu-rock-5b/+sourcepub/19020366/+listing-archive-extra)
  (`Pending`, created 19:25 UTC); arm64 build
  [`34086457`](https://launchpad.net/~yi-ding/+archive/ubuntu/ubuntu-rock-5b/+build/34086457)
  was `Currently building`. The same query found 6.18.66 source `18995101`
  `Published` (21:18 UTC on 2026-11-30) with build `34036733`
  `Successfully built`, 6.18.65 `Superseded`, and FFmpeg `52244650d8` source
  `18994575` `Published` with build `34036213` `Successfully built`; the
  `ppa-live-ffmpeg` marker and the clean-installer pin now name it. The board
  installed both 6.18.66 and that FFmpeg from the PPA at 07:54 PST on
  2026-12-01.
- **State 2026-11-30 (6.18.66):** forward-port
  `6.18.66+rk3588av1fwport20261130-0ubuntu1~rk1` (`0001`–`0109`) was signed and
  uploaded at 20:05 UTC, after one `dput` attempt timed out, and accepted as
  source publication
  [`18995101`](https://launchpad.net/~yi-ding/+archive/ubuntu/ubuntu-rock-5b/+sourcepub/18995101/+listing-archive-extra)
  (`Pending`). arm64 build
  [`34036733`](https://launchpad.net/~yi-ding/+archive/ubuntu/ubuntu-rock-5b/+build/34036733)
  was `Needs building` at 20:13 UTC. FFmpeg build `34036213` was also still
  `Needs building`, two hours after its upload.
- **State 2026-11-30:** arm64 build `34030725` completed `Successfully built`
  at 20:07 UTC on 2026-11-28. `linux-image-ysp-rockchip64`
  `6.18.65+rk3588av1fwport20261128-0ubuntu1~rk1` Published at 20:31 UTC and the
  6.18.64 image is `Superseded`; the source publication is `Published`. The
  board has not upgraded (`dpkg-query` and `uname -r` both report 6.18.64).
  Nothing else was rechecked.
- **State 2026-11-30 (FFmpeg):** system FFmpeg
  `7:8.0.3+rockchip+git20261130.52244650d8-0ubuntu1~rk1`, which adds the RKMPP
  dma-buf sync fix to the `c9428bedaa` package, was signed and uploaded at
  18:04 UTC and accepted as source publication
  [`18994575`](https://launchpad.net/~yi-ding/+archive/ubuntu/ubuntu-rock-5b/+sourcepub/18994575/+listing-archive-extra)
  (`Pending`). arm64 build
  [`34036213`](https://launchpad.net/~yi-ding/+archive/ubuntu/ubuntu-rock-5b/+build/34036213)
  was `Needs building` at 18:06 UTC. The `ppa-live-ffmpeg` marker above and
  the clean-installer pin stay at `c9428bedaa` until the binaries Publish.
  Source SHA-256: orig
  `fbfd6c5cfb7c781f05bf3f68cb02cd577fd64fa086f06576d63353eb238d3778`, `.dsc`
  `dbb484995e1da796a9442acbb85a3f3d94701f9336299e98c6de05ba2542c426`, source
  `.changes`
  `68ac744390b7f6c1ad3506d86355ded934598736382979afbeb3630306444576`.
- **State 2026-11-28:** Normal PPA: forward-port
  `6.18.65+rk3588av1fwport20261128-0ubuntu1~rk1` (`0001`–`0108`) was signed and
  uploaded at 19:17 UTC and accepted as source publication
  [`18990365`](https://launchpad.net/~yi-ding/+archive/ubuntu/ubuntu-rock-5b/+sourcepub/18990365/+listing-archive-extra)
  (`Pending`). arm64 build
  [`34030725`](https://launchpad.net/~yi-ding/+archive/ubuntu/ubuntu-rock-5b/+build/34030725)
  was `Currently building` at 19:20 UTC. 6.18.64 remains the install
  candidate until the new binaries Publish. Nothing else was rechecked.
- **State 2026-11-27:** The 6.18.64 binaries Published. On the board,
  `apt-cache policy linux-image-ysp-rockchip64` shows
  `6.18.64+rk3588av1fwport20261122-0ubuntu1~rk1` as both installed and
  candidate, from `ppa.launchpadcontent.net/yi-ding/ubuntu-rock-5b` Resolute
  arm64. `dpkg.log` records the upgrade from 6.18.51 at 2026-11-22 10:23 PST,
  so the image, DTB and headers binaries were Published by then. The
  "binaries not yet published" and "install candidate remains 6.18.51" lines
  in the 2026-11-22 state below are superseded. The rewrite alphas and maxline
  profiles were not rechecked.
- **State 2026-11-22:** Normal PPA: forward-port
  `6.18.64+rk3588av1fwport20261122-0ubuntu1~rk1` (`0001`–`0107`) was signed and
  uploaded, and is accepted as source publication
  [`18974511`](https://launchpad.net/~yi-ding/+archive/ubuntu/ubuntu-rock-5b/+sourcepub/18974511/+listing-archive-extra)
  (now `Published`). arm64 build
  [`34003009`](https://launchpad.net/~yi-ding/+archive/ubuntu/ubuntu-rock-5b/+build/34003009)
  completed `Successfully built` at 17:07 UTC. At 17:15 UTC its image, DTB, and
  headers binaries were not yet published. Until they Publish, the
  archive's install candidate remains 6.18.51 / `0097`, which is installed and
  booted on the board (since 2026-11-03), correcting the "nothing is installed"
  line below. The rewrite alphas and maxline profiles are unchanged. The
  [PPA kernel record](./packaging/ppa/kernel-forward-port/README.md) owns the
  signed artifact hashes.
- **State 2026-09-13:** Five kernel source uploads, each verified against the
  Launchpad API after transfer:
  - Normal PPA: forward-port `6.18.51+rk3588av1fwport20260913-0ubuntu1~rk1` is
    **Published** as source publication
    [`18730790`](https://launchpad.net/~yi-ding/+archive/ubuntu/ubuntu-rock-5b/+sourcepub/18730790),
    with arm64 build
    [`33593313`](https://launchpad.net/~yi-ding/+archive/ubuntu/ubuntu-rock-5b/+build/33593313)
    `Successfully built` at 14:22 UTC. `linux-image-ysp-rockchip64`,
    `linux-dtb-ysp-rockchip64`, and `linux-headers-ysp-rockchip64` are all
    Published at that exact version, so it is the archive's install candidate.
    Nothing is installed or booted from it.
  - The same query settles the August question left open below: the
    `6.18.44` / `0097` source did publish and its arm64 build
    [`33490065`](https://launchpad.net/~yi-ding/+archive/ubuntu/ubuntu-rock-5b/+build/33490065)
    reports `Successfully built`. It is now `Superseded` and was never
    installed.
  - `rock5b-kernel72rc2-rewrite`: `7.3.0~rc2+rk3588rewritealpha20260913-0ubuntu1`
    is **Published**, arm64 build
    [`33593381`](https://launchpad.net/~yi-ding/+archive/ubuntu/rock5b-kernel72rc2-rewrite/+build/33593381)
    `Successfully built`, and all three binaries are Published.
  - `rock5b-kernel618-rewrite`: `6.18.51+rk3588rewritealpha20260913-0ubuntu1`
    is **Published**, arm64 build
    [`33593384`](https://launchpad.net/~yi-ding/+archive/ubuntu/rock5b-kernel618-rewrite/+build/33593384)
    `Successfully built`, and all three binaries are Published.
  - `ubuntu-rock-5b-experimental`: both maxline profiles,
    `7.3.0~rc2+git20260913+rk3588maxline{public,wip}-0ubuntu1`, are
    **Published** — the first maxline packages ever to reach an archive —
    with arm64 builds
    [`33593389`](https://launchpad.net/~yi-ding/+archive/ubuntu/ubuntu-rock-5b-experimental/+build/33593389)
    (`public`) and
    [`33593390`](https://launchpad.net/~yi-ding/+archive/ubuntu/ubuntu-rock-5b-experimental/+build/33593390)
    (`wip`) both `Successfully built`, and all binaries Published for both.
  All five kernel lines from this pass are now built and binary-published on
  Launchpad; none is installed or booted. A successful `dput` proves
  client-side transfer only; the
  [PPA kernel record](./packaging/ppa/kernel-forward-port/README.md) owns the
  signed artifact hashes.
- **State 2026-08-11:** Exact Linux 6.18.44 / `0001`–`0097` forward-port
  source package `6.18.44+rk3588av1fwport20260811-0ubuntu1~rk1` is signed,
  checksum-, extraction-, source-, config-, and `dput --check-only`-verified.
  Client-side `dput` transferred all five artifacts at 17:30 PDT and wrote an
  upload marker with SHA-256
  `e351ea71a22ad052e891fc3e31de5655953f968fb60e52d2b9331771233d9c46`.
  An exact-version Launchpad API query immediately afterward returned no
  source record. A later recheck found exact source publication
  [`18669946`](https://launchpad.net/~yi-ding/+archive/ubuntu/ubuntu-rock-5b/+sourcepub/18669946)
  in `Pending` state. Archive acceptance is confirmed; arm64 build, binary
  publication, install, boot, and runtime remain unverified. The
  [PPA kernel record](./packaging/ppa/kernel-forward-port/README.md) owns the
  signed artifact hashes. The preceding forward-port source
  `6.18.43+rk3588av1fwport20260808-0ubuntu1~rk1` publication
  [`18663042`](https://launchpad.net/~yi-ding/+archive/ubuntu/ubuntu-rock-5b/+sourcepub/18663042)
  is `Published`; arm64 build
  [`33479597`](https://launchpad.net/~yi-ding/+archive/ubuntu/ubuntu-rock-5b/+build/33479597)
  is `Successfully built`; and image, DTB, and headers binary publications
  `247936301`, `247936299`, and `247936300` are all `Published`. The board's
  installed image/DTB/headers identities match this exact version; W16 owns the
  boot and partial-conformance result. The last confirmed Published and
  installed PPA state therefore contains the complete `0001`–`0096`
  source/binary set.
- **State 2026-08-08:** Signed forward-port source package
  `6.18.43+rk3588av1fwport20260808-0ubuntu1~rk1` completed client-side `dput`
  transfer of all five artifacts at 17:45 PDT. An exact-version Launchpad API
  query immediately afterward returned no source publication, including in
  Pending state, so acceptance, build, and publication remain unverified.
  This upload does not change the last confirmed public candidate: official
  Launchpad API rechecks list nine Published source packages in the normal PPA.
  Forward-port 6.18.43 source publication
  `18661703` is `Published`, arm64 build `33477272` is `Successfully built`,
  and its image, DTB, and headers binary publications `247896370`, `247896368`,
  and `247896369` are all `Published`; the live Resolute arm64 index selects
  that exact 6.18.43 version for all three package names. Installed/booted board
  state is outside this service-authority item and belongs to W16; its later
  2026-08-08 update records the 6.18.43 installation. The older 6.18.42 `0092`
  source publication is `18656958` with successful arm64 build `33467257`.
  MPP source publication `18657949` is also
  `Published`, build
  `33468629` is `Successfully built`, and the live index selects
  `1.5.0+git20260805.a8b19653+ds-0ubuntu1~rk1`. All four
  installed MPP runtime/development/demo packages report that exact version;
  the maintained [MPP evidence basis](./vendor-libraries/mpp/docs/mpp-library-architecture.md#vp9-presentation-event-ownership)
  owns the installed-runtime closure. This closes the
  previous forward-port publication/install/boot milestone. VA-API ysp13 source
  publication `18657954` is Published, arm64 build `33468630` succeeded, and
  live binary publications include the driver `247800963` and its
  architecture-independent config package; those PPA-built binaries have not
  replaced the same-version local build. A later authoritative recheck found
  FFmpeg `c9428bedaa` source publication `18658504` Published, arm64 build
  `33469512` successful, all 29 binary publications `247812235`–`247812263`
  Published, and the live arm64 index selecting the exact package. It remains
  uninstalled and its GRD integration gate remains open. GRD source publication
  `18654077`, arm64 build `33461880`, and binary publication `247717203` remain
  Published; the live index selects the exact installed `~rk2` version. A clean-install run is still useful
  when migrating a different machine from incompatible PPAs; it is not missing
  evidence for the already-published kernel artifact.
<a id="watch-w06"></a>
### W06 — Mesa MR stack

- **Authority:** remote — GitLab merge-request, head, pipeline, and detailed
  merge-status records for !42679, !42613, !42614 and !43161.
- **Recheck:** Query these GitLab MR API records and the pipelines attached
  to their returned heads; do not infer mergeability from the web UI.
- **Freshness:** Unknown after any `updated_at`, head, state, merge-status, or
  pipeline change, or whenever GitLab declines the API query.
- **Why recheck:** Review feedback, CI, merge state, and rebase requirements
  determine the next upstream action.
- **Last checked:** 2026-12-30
- **State 2026-12-30:** !42563 was merged on 2026-08-19 as `632e69b6a34a`. It is in
  Mesa 26.3.0 and later, and not in the 26.2.4 that the board runs. The other three are
  open, have not changed since July, and need a rebase:

  | MR | State | Head | Last updated |
  |----|-------|------|--------------|
  | [!42563](https://gitlab.freedesktop.org/mesa/mesa/-/merge_requests/42563) | merged | `632e69b6a34a` | 2026-08-19 |
  | [!42679](https://gitlab.freedesktop.org/mesa/mesa/-/merge_requests/42679) | `need_rebase` | `6509025064fe` | 2026-07-23 |
  | [!42613](https://gitlab.freedesktop.org/mesa/mesa/-/merge_requests/42613) | `need_rebase` | `8875a22856da` | 2026-07-06 |
  | [!42614](https://gitlab.freedesktop.org/mesa/mesa/-/merge_requests/42614) | `need_rebase` | `4c23f1db1f9c` | 2026-07-06 |

  !42613 and !42614 still carry the heads whose four selected G610 shards passed. A
  rebase makes new heads, and these need new runs. !42679's pipeline 1700107 (selected
  jobs: x86 build, clang, llvmpipe, softpipe) ran on its current head; the entry of
  2026-08-04 wrongly said that it was older. The web UI blocks scripts; use the GitLab
  API. Also open: !43161, kusma's workaround with a depth bias of zero (`45ee1dfa5e04`,
  2026-08-05, needs a rebase), and the superseded
  [!38433](https://gitlab.freedesktop.org/mesa/mesa/-/merge_requests/38433).

<a id="watch-w07"></a>
### W07 — `ffmpeg-rockchip-81` tips

- **Authority:** remote — `yisding/ffmpeg-rockchip-81` branch refs.
- **Recheck:** Run `git ls-remote` for `main`, `ffmpeg-80`, and `ffmpeg-81`, then
  compare each returned head with the pin whose evidence is being reused.
- **Freshness:** Unknown after any branch head moves or the remote query fails;
  source/FATE or hardware evidence never carries across an unreviewed move.
- **Why recheck:** The canonical master, 8.0, and 8.1 lines follow moving
  upstream branches; later upstream movement requires a fresh replay and test.
- **Last checked:** 2026-12-30
- **State 2026-12-30:** No canonical branch has moved since 2026-08-04:

  | Branch | Recorded 2026-07-19 | Now | |
  |--------|--------------------|-----|---|
  | `main` | `8b57e531d1fc` | `8b57e531d1fc` | unchanged |
  | `ffmpeg-80` | `be753f3bbb2c` | `ab675f19cf17` | moved before 2026-08-04 |
  | `ffmpeg-81` | `8d3ca020b6a2` | `629f4968d226` | moved before 2026-08-04 |

  The 2026-07-19 source-build and `fate-source` results belong to the old
  `ffmpeg-80`/`ffmpeg-81` heads and **do not carry forward**; both lines need a fresh
  replay and test before any claim about them is repeated.

  Upstream `nyanmisaka/ffmpeg-rockchip` has moved much further. It now has branches
  `8.0`, `8.1`, `9.0` and `9.1`; `master` and `9.1` are `9f4b3ed30399` (2026-11-20). Its
  encoder still resets and destroys MPP before it clears its list of frames, so it still
  has the defect of the
  [async-frame lifetime finding](findings/2026-07-30-ffmpeg-rkmpp-async-frame-lifetime-fix.md).
  Before the next replay, compare with those branches: they may save the work.

  The dedicated PPA remains at `be367abfe6`; separate normal-PPA branch
  `fix/rkmpp-output-timeout` is public. Its commit `52244650d8` is the installed
  package; `4101d237c3` followed on 2027-01-01 (W05). The combined GRD hardware gate
  is still pending.

<a id="watch-w08"></a>
### W08 — AV1 container-extradata validation

- **Disposition:** Retired 2026-08-05 — this is an internal validation gate, not
  silent external drift. [Status track 5](#dashboard) owns the one next proof;
  the [Kodi runbook](apps/kodi/docs/build-hwaccel.md#6-known-limits) retains the
  `av1C` mechanism and the [FFmpeg scorecard](video-libraries/ffmpeg/docs/validation.md)
  retains its evidence boundary.

<a id="watch-w09"></a>
### W09 — Kodi build and tty1 playback

- **Disposition:** Retired 2026-08-05 — build/playback is active internal work
  and PPA membership is already cached by W05. [Status track 11](#dashboard)
  owns the public boundary and next proof; the
  [Kodi front door](apps/kodi/README.md) and
  [tty1 runbook](apps/kodi/docs/build-hwaccel.md) own the operation.

<a id="watch-w10"></a>
### W10 — GRD release and recovery branches

- **Authority:** remote — `gitlab.gnome.org/yding/gnome-remote-desktop` for the
  release branch; the board's checkout `~/Code/rock-5b/gnome/grd/` for
  `fix/forced-idr-recovery`, which has not been pushed.
- **Recheck:** Run `git ls-remote` for `release/50.2-rkmpp`; look for the recovery
  branch there and in the checkout. W05 separately rechecks package publication.
- **Freshness:** Unknown after either branch moves or the query fails; board
  installation and reconnect evidence remain owned by status track 7.
- **Why recheck:** A branch move changes the source identity behind package or
  reconnect/recovery evidence without changing this repository.
- **Last checked:** 2026-12-30
- **State 2026-12-30:** `release/50.2-rkmpp` remains at public release
  `c4ef3c9`. `fix/forced-idr-recovery` is `100da72`, one commit above it, and is on
  no server: a lost disk would lose it. Push it or export it as a patch.
  W05 owns the package publication cache. [Status track 7](#dashboard), the
  [reconnect evidence](findings/2026-07-29-rdp-reconnect-handover-redirect-race-and-inhibitor-idletime-reset.md),
  and the [recovery finding](findings/2026-08-01-grd-hw-encode-watchdog-forced-idr-bitrate-ceiling.md)
  own installed state, measured results, and next proofs.

<a id="watch-w11"></a>
### W11 — Repository-wide license

- **Disposition:** Retired 2026-08-05 — repository licensing is a stable policy
  owned by [`LICENSE.md`](LICENSE.md); [status track 10](#dashboard) owns the
  still-open artifact redistribution/publication boundary.

<a id="watch-w12"></a>
### W12 — Dev-box-only artifacts

- **Disposition:** Retired 2026-08-05 — the identified at-risk artifacts are
  captured and workspace hygiene is a repository rule, not a changing host
  fact. [`external-workspaces.md`](packaging/external-workspaces.md) owns the
  reconstruction/disposition map; [`CONTRIBUTING.md`](CONTRIBUTING.md) owns the
  no-build-artifacts contract.

<a id="watch-w13"></a>
### W13 — librga P010/P210 series

- **Disposition:** Retired 2026-08-05 — the paired kernel/librga ABI and measured
  10-bit boundary are resolved project knowledge. The maintained
  [P010/P210 contract](vendor-libraries/rga/docs/librga-p010-p210-rkrga.md)
  owns the shipping rule; the
  [KASAN validation](findings/2026-07-25-forward-port-6-18-40-kasan-full-validation.md)
  retains the exact exercised identity and signals.

<a id="watch-w14"></a>
### W14 — YSP Armbian builder

- **Disposition:** Retired 2026-08-05 — the completed build and wrapper behavior
  are stable evidence rather than a current host cache. The
  [kernel-build owner](kernel-drivers/docs/kernel-builds.md) and
  [builder finding](findings/2026-07-08-armbian-builder-setup.md) retain the
  exact identity, resource boundary, and recovery rule.

<a id="watch-w15"></a>
### W15 — RGA session-close fix vs. the frozen import

- **Disposition:** Retired 2026-08-05 — this is checked-in regeneration debt,
  so it cannot drift without a repository change. The
  [patch catalog](kernel-drivers/docs/patch-catalog.md),
  [resyncing guide](kernel-drivers/docs/resyncing.md), and
  [session-close finding](findings/2026-07-17-rga-session-close-uaf.md) own the
  fix, frozen-import boundary, and next regeneration action.

<a id="watch-w16"></a>
### W16 — Forward-port kernel-fix tail

- **Authority:** board — the ROCK 5B's booted kernel and installed package
  database; W05 separately owns Launchpad publication state.
- **Recheck:** Compare `uname -r` and `uname -v` with `dpkg-query` versions for
  image/DTB/headers, then follow the production-validation identity checks.
- **Freshness:** Unknown after any kernel package operation, boot-selection
  change, reboot into another kernel, payload modification, or unavailable board.
- **Why recheck:** The frozen base pair, maintained split series, PPA package,
  and booted debug build can silently carry different kernel-fix tails. Keep the
  exported patch tail and the claimed production gate aligned with the exact
  KASAN evidence.
- **Last checked:** 2026-12-30
- **State 2026-12-30 (source):** The series was rebased unchanged onto Linux
  **6.18.71** (`68322516d397`); all 109 patch-ids are identical and stable
  changes none of the series' files. The tip `267beb21927c` was force-pushed to
  the fork's `rk3588-video-6.18`, and `a19115942524` is kept as
  `ysp-backup/rk3588-video-6.18-before-6.18.71-20261230`, locally and on the
  fork. Not built locally; uploaded, not booted.
- **State 2026-12-15 (source):** The series was rebased unchanged onto Linux
  **6.18.68** (`a3c82e3f4eda`); all 109 patch-ids are identical and stable
  changes none of the series' files. The tip `a19115942524` was force-pushed
  to the fork's `rk3588-video-6.18` (from `cf2247ae9d59`), and the pre-rebase
  tip `a2aa2f11515c` is kept as
  `ysp-backup/rk3588-video-6.18-before-6.18.68-20261215`, locally and on the
  fork. No local `W=1` build was run; uploaded, not booted.
- **State 2026-12-30 (booted):** The board has run the 6.18 rewrite alpha
  (`6.18.68-ysp-alpha-6.18-rockchip64`) since 2026-12-28. Until then it ran the
  6.18.68 forward port, which stays installed as the fallback. 6.18.71 is not
  installed.
- **State 2026-12-16 (booted):** The board ran
  `6.18.68-ysp-rockchip64` from the PPA package
  `6.18.68+rk3588av1fwport20261215-0ubuntu1~rk1`, installed at 19:59 PST and
  booted at 20:14 PST on 2026-12-15; the archive deb's `vmlinuz` md5 matches
  the booted image. After 10.5 hours the kernel was untainted with no fatal
  kernel-log line, and the production conformance set, encode loop and
  RGA2 USERPTR repeats all passed; see the
  [6.18.68 conformance run](./findings/2026-12-16-forward-port-6-18-68-production-conformance-run.md).
  6.18.67 was never booted. The previous boot ran the rewrite debug kernel;
  before that, 6.18.66's second boot (2026-12-07 to 2026-12-14) also left no
  oops and no MPP, RGA or IOMMU fault in the kernel log.
- **State 2026-12-07 (source):** The series was rebased unchanged onto Linux
  **6.18.67**; all 109 patch-ids are identical and stable changes none of the
  series' files. The local tip is `a2aa2f11515c`; the pre-rebase tip
  `ecbd21828135` is kept locally as
  `ysp-backup/rk3588-video-6.18-before-6.18.67-20261207`. The fork still
  points at `cf2247ae9d59`. Production-config `W=1` of `drivers/iommu/` and
  `drivers/video/rockchip/` is warning-free; uploaded, not booted.
- **State 2026-12-07 (booted):** The board has run the 6.18.66 / `0001`–`0109`
  package since 08:03 PST on 2026-12-01 (`uname -r`
  `6.18.66-ysp-rockchip64`, Launchpad build). That boot ran six days with no
  oops, `WARNING`, or MPP, RGA or IOMMU fault in the kernel log and shut down
  cleanly; the board rebooted into the same kernel at 11:09 PST on
  2026-12-07. No conformance run, gray256, USERPTR or sanitizer result exists
  for 6.18.66, so `0109` is still unmeasured at runtime.
- **State 2026-11-30 (source):** The series was rebased unchanged onto Linux
  **6.18.66** and gained `0109`, which rate-limits the RGA error messages.
  The local `rk3588-video-6.18` tip is `ecbd21828135`; the pre-rebase tip
  `cf2247ae9d59` is kept locally as
  `ysp-backup/rk3588-video-6.18-before-6.18.66-20261130`. The fork still points
  at `cf2247ae9d59`. The tracked export is `0001`–`0109`. The board runs
  6.18.65 / `0001`–`0108`, so `0109` is compile verified only.
- **State 2026-11-30 (booted):** The board now runs the 6.18.65 /
  `0001`–`0108` package: `linux-image-ysp-rockchip64` reports
  `6.18.65+rk3588av1fwport20261128-0ubuntu1~rk1` and `uname -r` reports
  `6.18.65-ysp-rockchip64` from the Launchpad build, booted at 10:18 PST. With
  the still-unfixed system FFmpeg, `rkvenc-encode-loop.sh` passed 96 of 96
  H.264 and HEVC encodes, so `0108` is runtime-verified; see the
  [RKVENC finding](./findings/2026-08-16-forward-port-rkvenc-intermittent-encode-corruption.md#fixed-in-ffmpeg-and-in-the-driver-2026-11-28).
  The kernel log is clean. The standard production conformance set then
  passed every stage on this boot; see the
  [6.18.65 conformance run](./findings/2026-11-30-forward-port-6-18-65-production-conformance-run.md).
  No repeated gray256 or USERPTR gate and no sanitizer result exists for this
  kernel. The "remains compile verified only" line
  below is superseded.
- **State 2026-11-30:** `linux-rock5b:rk3588-video-6.18` was force-updated to
  `cf2247ae9d59`, and `9fb65e963624` is public as
  `linux-rock5b:ysp-backup/rk3588-video-6.18-before-6.18.65-20261128`; the
  "fork was not updated" line below is superseded. The board still runs
  6.18.64 / `0001`–`0107`, so `0108` remains compile verified only.
- **State 2026-11-28:** Source moved; the board did not. The series was
  rebased unchanged onto Linux **6.18.65** and gained `0108`, which syncs the
  RKVENC2 source frame before each H.264/HEVC encode. The local
  `rk3588-video-6.18` tip is `cf2247ae9d59`; the pre-rebase tip `9fb65e963624`
  is kept locally as `ysp-backup/rk3588-video-6.18-before-6.18.65-20261128`.
  The fork was **not** updated: `linux-rock5b:rk3588-video-6.18` still points
  at `9fb65e963624`, and the backup branch is not pushed. The tracked export
  is `0001`–`0108`. The board still runs 6.18.64 / `0001`–`0107`, so `0108`
  is strict-checkpatch and `W=1` compile verified only.
- **State 2026-11-27:** The board runs the 6.18.64 / `0001`–`0107` package.
  `linux-image-ysp-rockchip64`, `linux-dtb-ysp-rockchip64` and
  `linux-headers-ysp-rockchip64` all report
  `6.18.64+rk3588av1fwport20261122-0ubuntu1~rk1`, installed from the PPA on
  2026-11-22 at 10:23 PST. `/boot/Image`, `/boot/dtb` and `/boot/uInitrd`
  point at its `6.18.64-ysp-rockchip64` artifacts, and `uname -r` reports that
  release from a Launchpad build, booted at 10:24 PST the same day and up for
  five days. The kernel log for that boot has no oops, `BUG:` or panic, and no
  MPP, RGA or IOMMU fault, timeout or error line. The same day the standard
  production conformance set passed on it except
  `system_ffmpeg_encode_h264_options` (32.0 dB, the known RKVENC encode
  corruption); see the
  [6.18.64 conformance run](./findings/2026-11-27-forward-port-6-18-64-production-conformance-run.md).
  No gray256, repeated-USERPTR or sanitizer result is recorded, and those
  gates below remain open.
- **State 2026-11-22:** **The 2026-09-13 state below was stale on the board.**
  `linux-image-ysp-rockchip64`, `linux-dtb-ysp-rockchip64` and
  `linux-headers-ysp-rockchip64` all report
  `6.18.51+rk3588av1fwport20260913-0ubuntu1~rk1`. `/boot/Image` and
  `/boot/dtb` have pointed at its `6.18.51-ysp-rockchip64` artifacts since
  2026-11-03, and that kernel is booted (`uname -r`
  `6.18.51-ysp-rockchip64`, up since 2026-11-19). So `0097` now has
  **boot** evidence, but no recorded gray256, USERPTR or conformance result;
  the gates below remain open. Source moved again: the series was rebased onto
  Linux **6.18.64** and extended to `0001`–`0107` with ten review fixes. The
  tip is `9fb65e963624`, which `linux-rock5b:rk3588-video-6.18` now points at
  (force-updated 2026-11-22). The pre-rebase tip `e7ff978398825` stays public
  as `linux-rock5b:ysp-backup/rk3588-video-6.18-before-6.18.64-20261119`.
  See the
  [6.18.64 finding](./findings/2026-11-22-forward-port-6-18-64-rebase-and-driver-review.md).
- **State 2026-09-13:** The board is unchanged — `6.18.43-ysp-rockchip64` /
  `0001`–`0096` is still the installed and booted tail, so every runtime claim
  in the 2026-08-11 state below still stands, including the gray256 failure.
  What moved is source and packaging only: the series is unchanged at
  `0001`–`0097` (tip `e7ff978398825`) and was re-cut onto Linux **6.18.51**.
  All 97 patches applied with no reject, and both top-ranked resync hazards are
  re-checked clear at that base — `struct iommu_dma_cookie` is byte-for-byte
  the 6.18.44 layout with `iovad` still first, and `IOMMU_COOKIE_NONE` still
  exists in `include/linux/iommu.h`. The packaged tree extracts as Linux
  6.18.51, six key driver and IOMMU files byte-match the branch tip, the config
  keeps `CONFIG_ROCKCHIP_MPP_SERVICE=y` and `CONFIG_ROCKCHIP_MULTI_RGA=y` with
  KASAN/KCSAN/lockdep/DMABUF_DEBUG off, and there are no `*-rewrite` paths. Its
  arm64 build succeeded and all three binaries are Published, so `0097` is now
  the archive's install candidate for the first time.
  Two identities that were open on 2026-08-11 are also settled: the 6.18.44 /
  `0097` source published and built successfully, and it was never installed.
  So `0097` still has **no** runtime evidence of any kind, and closing that is
  now purely an install-and-boot step.
- **State 2026-08-11:** `6.18.43-ysp-rockchip64` is booted from its matching
  `/boot/Image` and `/boot/dtb`; installed image, DTB, and headers all report
  `6.18.43+rk3588av1fwport20260808-0ubuntu1~rk1`, the published
  `rk3588-video-6.18@7698e7018e3d5` / `0001`–`0096` tail. Production
  conformance passes system/matrix identity, ABI replay, all 12 MPP cases, and
  30/31 required librga cases. Gray256 alone is rejected before hardware start
  because a high physically contiguous USERPTR is misclassified as a raw
  direct-address buffer; no SWIOTLB failure or fatal kernel signature appears.
  Source `e7ff978398825` / patch `0097` repairs admission, RGA2-MMU selection,
  and address preparation consistently and passes strict checkpatch plus a
  complete production-config RGA `W=1 WERROR=1` build. Exact Linux 6.18.44
  source package `6.18.44+rk3588av1fwport20260811-0ubuntu1~rk1` is signed,
  extraction/source/config verified, and accepted as Pending source publication
  `18669946`, but build, boot, and runtime remain unverified. See the
  [0097 finding](./findings/2026-08-11-forward-port-rga2-contiguous-userptr-rejection.md).
- **State 2026-08-08:** `6.18.43-ysp-rockchip64` (source
  `6.18.43+rk3588av1fwport20260807-0ubuntu1~rk1`, `0001`–`0092`) is installed
  and now boots `/boot/dtb-6.18.43-ysp-rockchip64`. The corrected-DTB
  production run passed system/matrix identity, ABI replay, and all 12 MPP
  cases, then stopped at three RGA2-only official librga cases whose 2 MiB
  high-USERPTR entries exceed SWIOTLB's per-map limit. Maintained source
  `rk3588-video-6.18@7698e7018e3d5` / `0001`–`0096` contains the focused,
  compile/review-verified USERPTR segment-sizing, all-high alias-safe DMA-BUF
  staging, RGA/MPP lifetime, provider-admission, and soft-CCU fallback fixes.
  Its signed source package
  `6.18.43+rk3588av1fwport20260808-0ubuntu1~rk1` passed checksum/extraction and
  exact-source checks and completed client-side PPA transfer, but Launchpad
  acceptance/build/publication, install, and boot remain unverified. See W26,
  the [DTB finding](./findings/2026-08-08-forward-port-boot-dtb-symlink-mismatch.md),
  the [USERPTR finding](./findings/2026-08-08-forward-port-rga2-userptr-swiotlb-segments.md),
  the [DMA-BUF staging finding](./findings/2026-08-08-forward-port-rga2-dmabuf-staging.md),
  and the [0095–0096 audit finding](./findings/2026-08-08-forward-port-rga-mpp-ownership-audit-fixes.md).
- **State 2026-08-04:** The board booted `6.18.42-ysp-rockchip64`; installed
  image, DTB, and headers matched source package
  `6.18.42+rk3588av1fwport20260804-0ubuntu1~rk1`, whose maintained/exported
  source identity is `7d53bc7a3adc` / `0001`–`0092`. W05 owns current
  Launchpad publication. The
  [production validation](./findings/2026-08-04-forward-port-6-18-42-0092-production-validation.md)
  and [fix finding](./findings/2026-08-04-forward-port-rga-uaf-recovery-safety-fixes.md)
  own the exercised gates and remaining qualification boundary.

<a id="watch-w17"></a>
### W17 — Maximum-mainline proposal-set drift

- **Authority:** remote — kernel.org branches, public proposal revisions, and
  subsystem integration branches consumed by the maxline manifest.
- **Recheck:** Refresh the remote refs/proposal revisions and rerun the
  package-owned manifest/range audit before making a newer maximum claim.
- **Freshness:** Unknown after any consumed ref or proposal revision moves, or
  when a required remote cannot be inspected.
- **Why recheck:** Upstream Linux, public proposal revisions, and integration
  branches move independently. The checked-in profiles remain reproducible,
  but "maximum current public support" becomes stale without changing this
  repository.
- **Last checked:** 2026-12-21
- **State 2026-12-21:** Moved to released Linux `v7.4@87b69755cfd3` and
  re-audited against patchwork, `next-20261218`, and Collabora's status table.
  `v7.4` made more than 80 of the 248 public commits redundant and retired six
  ledger rows to `upstream`: `hdmi-2-scrambling` (all of v12), `usbdp-cleanup`
  parts 1 and 2, `hdmi-scdc-debugfs`, `hdmi-qp-audio-ncts`, `rk3588-can`, and
  `naneng-tx-detect-erratum`. Seven series were refreshed — DW-DP v11→v13,
  HDMI YUV v3→v6, RGA3 multicore v1→v2, RKVDEC multicore v1→v3, Samsung DC-PHY
  v4→v9, V4L2 tracepoints v2→v6, fdinfo v3→v7. Five rows now come from
  linux-next as applied (PCIe system PM v9 and its neighbours, the vc4 HDMI
  conversion, the HDMI audio `-EOPNOTSUPP` fix, the ROCK 5B DP AltMode device
  tree), five rows are new (HDMI connector API cleanup v4, dwc3 Rockchip glue
  v19, USBDP part 3 v17, the VOP2 AXI-reset IOMMU fix v3, HDMI audio/PHY
  serialization v9), and `vop2-clock-reset` is superseded by HDMI YUV v6. The
  WIP tail was rebuilt from Collabora `rockchip-v7.4@35a86880f1cc` because FRL
  was redesigned. Still deferred: `accel/rocket` DVFS, now v2; its prerequisites are in
  `v7.4`, so it can be ported now
  ([trial](findings/2026-12-30-rk3588-npu-drivers-ports-and-rocket.md#trial-rocket-dvfs-on-the-maxline-tree)).
  Collabora lists
  RK3588 hardware crypto as not applicable upstream; maxline keeps v3. At
  first about twenty public series in the status table were not carried — HDMI 8K
  v3, VRR v2, IEP2 v6, the VDPU720 JPEG decoder v8, Hantro fault recovery v4,
  and others listed in the
  [refresh finding](findings/2026-12-21-maxline-rebased-to-linux-7-4.md#upstream-verdicts-recorded-not-acted-on).
  A [trial on 2026-12-21](findings/2026-12-21-maxline-uncarried-series-trial.md)
  applied all 21: eleven apply cleanly, four needed context-only fixes, and
  the 15 build together as 100 commits. They were pinned the same day, as
  `maxline-public-20261221` (289 commits, 65 ledger rows). The other six
  needed a real port and were
  [ported](findings/2026-12-21-maxline-six-series-ported.md) and pinned later
  that day as `maxline-public-20261221.1` (391 commits, 72 ledger rows):
  HDMI 8K v3, HDMI VRR v2, DW-DP HDR v1, SMMUv3 PM v11, Hantro fault recovery
  v4 with 27 linux-next prerequisites, and the generic USB-C DP hotplug
  bridge, where the status table's link is stale and the current posting is
  v8. Recheck these six first: VRR is v2 of a new KMS interface and DW-DP HDR
  is a v1. PHP IOMMU v1 is still a
  v1: it turns on an SMMU in front of SATA, both GMACs, and one USB 3.0 host
  controller on every RK3588 board.
  The status table says HDMI YUV, USBDP part 3, and the scrambling test tail
  are "7.5-rc1", but none was in `next-20261218`. Both profiles pass the
  full-tree compile gate.
- **State 2026-09-13:** Rebased onto released Linux `v7.3-rc2@df2908090cda3`
  and re-audited against patchwork. The release absorbed 55 of the 299 public
  commits and retired ten complete series to `upstream`: `pci-port-reset`,
  `pci-wakeirq`, `hdptx-clock-fixes`, `csi-dphy-2500`, `vop2-multi-output`,
  `vop2-yuv-background`, `rkvdec-h265-fixes`, `dp-altmode-race`, plus the
  non-i915 part of `force-color-format` and five reconciled `hdmi-yuv`
  commits. Five series were refreshed to newer public revisions — DW-DP v8→v11,
  usbdp v13→v14, rkisp2 v1→v3, Samsung DC-PHY v2→v4, RK3588 crypto v2→v3 — and
  one, `accel/rocket` RK3588 DVFS v1, is deferred because it requires the
  unmerged RK3576 NPU enablement base. Three loose `accel/rocket` fixes and
  three `crypto: rockchip` follow-up fixes are recorded but unintegrated. Note
  that `lore.kernel.org` is now behind an anti-bot challenge; this audit used
  the `patchwork.kernel.org` API instead, and one series copy there was
  incomplete (the rkisp2 v3 `linux-rockchip` record is missing patch 1/5; the
  `linux-media` copy is complete). Public passes a full native arm64 compile;
  WIP is not compiled.
- **State 2026-08-02:** Linux `7.2-rc6`, Torvalds `master@075b74841bd0`,
  `next-20260731@415606a7be93`, public `e6951bc3f935`, WIP
  `73d29539f7bb`, public-next `0cae4ac66823`, WIP-next `15a5179dc3b2`,
  41 public dispositions, and 25 WIP donors are pinned in
  [`manifest.yaml`](kernel-versions/maxline/manifest.yaml),
  [`public-series.tsv`](kernel-versions/maxline/public-series.tsv), and
  [`wip-donors.tsv`](kernel-versions/maxline/wip-donors.tsv). The audit
  found revised HDMI, DW-DP, SCDC, HDPTX, HDMI-RX, and CAN series; new public
  VP9, DCPHY, and N/CTS work; plus DRM, USB, media, and PHY acceptance changes.
  Linus/public passes its full compile gate; linux-next/WIP has focused and
  partial-build evidence, but its full build was stopped by request. Debian
  packaging and all hardware validation remain open; re-audit before claiming
  a later proposal maximum.

<a id="watch-w18"></a>
### W18 — rockchip-vaapi fork state

- **Authority:** remote — `yisding/rockchip-vaapi` main and its recorded
  `woodyst/rockchip-vaapi` upstream head.
- **Recheck:** Run `git ls-remote` for both main refs and compare the returned
  commits with the source identities whose validation is being reused.
- **Freshness:** Unknown after either head moves or a remote query fails;
  publication and installed/browser evidence remain with W05 and track 14.
- **Why recheck:** The VA-API-driver track lives in an external fork, not this
  repo; the fork branch and the upstream it descends from move independently
  of any change here.
- **Last checked:** 2026-12-30
- **State 2026-12-30:** Public fork `main` is still `70f26d9`. Upstream
  `woodyst/main` moved on 2026-09-24 from `e8c64dd` to `08559e8` (v1.0.12), with
  two changes to decoding. The fork already has its own version of both main fixes:
  the default reference counts in the H.264 PPS, and waiting when the MPP input
  queue is full. It does not set `base:fast_out` for H.264, which upstream now does
  because MPP otherwise holds back B-frames that `vaSyncSurface` waits for. Whether
  the fork needs that has not been tested. The
  [VA-API owner](video-libraries/vaapi/README.md) and
  [stable-export finding](./findings/2026-08-04-google-chrome-rockchip-vaapi-green-stable-export.md)
  retain the release mechanism and exercised evidence; W05 and dashboard track
  14 own changing publication and installed/browser state.

<a id="watch-w19"></a>
### W19 — MPP `INIT_CLIENT_TYPE` double-call → use-after-free

- **Disposition:** Retired 2026-08-05 — the verified `-EBUSY` re-init guard is
  resolved kernel knowledge, not external state. The public
  [patch catalog](kernel-drivers/docs/patch-catalog.md) and
  [root-cause finding](findings/2026-07-22-mpp-process-request-list-add-double-add-warn.md)
  retain behavior, patch identity, trust, and validation. The working
  memory-corruption reproducer remains only in the private `rock-5b-security`
  repository and is not linked or reproduced here.

<a id="watch-w20"></a>
### W20 — Intermittent Plymouth initramfs-daemon boot stall

- **Authority:** board — the ROCK 5B boot transaction, initramfs payload, and
  live `plymouthd` task state.
- **Recheck:** On the next stall use `debug-shell.service` and
  `plymouth.debug=stream:/dev/ttyS2` to capture the daemon's stack, `wchan`, and
  syscall before reset; use `plymouth.enable=0` for the exclusion boot.
- **Freshness:** Unknown after kernel, initramfs, Plymouth package, serial-console,
  or boot-argument changes; a healthy boot alone does not close an intermittent hit.
- **Why recheck:** Intermittent, so it goes quiet between hits and is easy to
  misattribute. Two boots on 2026-07-22 (`#3` and `#6`) never reached
  `sysinit.target` and were hard power-cycled. The loud
  `systemd-networkd-wait-online` timeout in the log is **not** the cause — it is
  chronic and non-fatal (the healthy boot logs the identical timeout *and* the
  identical PCIe PMU-notifier lockdep splat, yet reaches `graphical.target`).
  Stays live until the internal wedge is captured live (the parser fix alone
  did **not** stop it), or Plymouth is disabled for an exclusion boot.
- **Last checked:** 2026-07-23
- **Package 2026-12-15:** the PPA backport was re-cut on Ubuntu's
  `-0ubuntu8.2` (then in `resolute-proposed`) as `-0ubuntu8.3~rk1`, carrying
  the same CSI fix. It Published the same day and was installed at 19:59 PST;
  the board has booted many times since. Up to 2026-12-20 Plymouth was enabled and
  no stall is recorded, which says little about an intermittent fault; since then
  `/boot/armbianEnv.txt` sets `plymouth.enable=0`, so later boots say nothing. This changes the package, not
  the stall's state: the stall itself was last checked on 2026-07-23. See the
  [Plymouth package record](./packaging/ppa/plymouth/README.md).
- **State 2026-07-23:** The stall recurred with the patched `~rk1` Plymouth
  verified in the booted initramfs, so the incomplete-CSI parser loop is not
  the sole cause. `plymouth.enable=0` remains the mitigation and exclusion
  test. On the next hit, capture the wedged daemon before reset as specified by
  the recheck above. The
  [initial mechanism finding](./findings/2026-07-22-rock5b-boot-hang-plymouth-initramfs-daemon.md)
  and [recurrence finding](./findings/2026-07-23-rock5b-boot-hang-recurred-with-patched-plymouth.md)
  own the transaction evidence and attribution history; W05 owns publication.

<a id="watch-w21"></a>
### W21 — ffmpeg-rockchip `rkmpp` transcode deadlock without the `da5befc806` backpressure fix

- **Disposition:** Retired 2026-08-05 — the version-attribution trap and
  backpressure fix are stable FFmpeg evidence, while moving branch heads belong
  to W07. [`fix-candidates.md`](video-libraries/ffmpeg/docs/fix-candidates.md)
  owns the mechanism and
  [the validation finding](findings/2026-07-23-forward-port-current-tip-full-validation-run.md)
  owns the exercised binaries, pass/fail signals, and kernel exclusion.

<a id="watch-w22"></a>
### W22 — RK3588 per-die voltage binning absent from mainline

- **Authority:** remote — kernel.org Linux source and Rockchip DT bindings.
- **Recheck:** Search current `drivers/soc/rockchip/`, `drivers/cpufreq/`,
  `cpufreq-dt-platdev.c`, and RK3588 OPP DT for a per-die selector and its cells.
- **Freshness:** Unknown after the inspected kernel ref moves or the source
  cannot be fetched; the board's measured L5/L7/L7 entitlement is stable evidence.
- **Why recheck:** Whether upstream gains RK3588 eFuse-driven OPP selection is an
  external fact that changes without a repository edit, and it is the difference
  between our mainline-based kernels running vendor **worst-die** voltages and
  running per-part ones. It also gates any honest BSP-vs-forward-port power or
  thermal comparison: without this, such a comparison measures the missing
  driver, not the port. Watch `drivers/soc/rockchip/`, `drivers/cpufreq/` for a
  rockchip entry, and `rk3588-opp.dtsi` for `opp-supported-hw`.
- **Last checked:** 2026-12-30
- **State 2026-12-30:** Still absent in released Linux 7.4: `drivers/cpufreq/` and
  `drivers/soc/rockchip/` have no OPP-selection driver, `cpufreq-dt-platdev.c` has no
  rk3588 entry, and `rk3588-opp.dtsi` has no `opp-supported-hw`.
- **State 2026-07-27:** Still absent at maxline `v7.2-rc5-252`
  (`fac7077731585`): no RK3588 per-die selector or required DT cells, and
  `rk3588-opp.dtsi` remains the flat table. The
  [measured-entitlement finding](./findings/2026-07-27-rk3588-pvtm-volt-sel-measured.md)
  and [implementation plan](./kernel-versions/docs/pvtm-opp-binning-plan.md)
  own the stable board measurements, upstream-shape analysis, and next gate.

<a id="watch-w23"></a>
### W23 — Ramoops retention reversal & the 6.18.38 kernel A/B

- **Authority:** board — the ROCK 5B firmware/kernel combination and its
  `/sys/fs/pstore` / `/var/lib/systemd/pstore` records.
- **Recheck:** Run the maintained write → warm reboot → read probe on the
  current kernel and on a 6.18.38 control without booting BSP between. The 6.18.38
  kernel is no longer installed (checked 2026-12-30), so it has to be rebuilt first.
- **Freshness:** Unknown after kernel, DTB, firmware, ramoops-layout, or pstore
  service changes, or when the post-reset archive was not captured.
- **Why recheck:** Two facts here drift silently. The kernel A/B (four
  reboots, once a 6.18.38 kernel is built) is the open gate that turns "kernel-generation-
  scoped" from the best available inference into a proof, and nobody schedules
  reboots automatically. And `/var/lib/systemd/pstore/` only stays meaningful
  if it is checked after crashes — `systemd-pstore` archives and erases
  `/sys/fs/pstore` within seconds of every boot, which is exactly the blind
  spot that hid the working channel for two days.
- **Last checked:** 2026-07-29
- **State 2026-07-29:** Retention **works** on the measured 6.18.40-era kernels:
  ≥10 cross-reset recoveries (2026-07-26 12:14 onward)
  across `6.18.40-ysp`, `6.18.40-video-port-kasan`, and
  `6.18.40-video-rewrite-kasan`, on the unchanged
  `ddr-v1.20-b8ce94f14b / bl31-v1.48 / uboot-rmbian-201` firmware — including
  the 2026-07-27 19:38:08 GRD-SG oops dump recovered after a later clean warm
  reboot, plus the 2026-07-29 08:01:41 idle-task panic recovered after
  `panic=10` rebooted the board. Both full records were archived under
  `/var/lib/systemd/pstore/`. The
  2026-07-21..24 all-zero failures were real (systemd-pstore condition-skip
  lines prove pstore was genuinely empty on those boots) but every one ran on
  a 6.18.38-era kernel; the flip coincides with repo `49b115e` (2026-07-25,
  6.18.38 → 6.18.40 rebuild wave) with DTB node, cmdline, and userspace held
  constant. The fixing change is unidentified (upstream 6.18.39/40, Armbian
  patch refresh, and repo patchset revision moved together). Open gate: probe
  `write` → warm reboot → `read` on `6.18.40-ysp`, then the same on
  `6.18.38-current-rockchip64`, which was still installed then. Do not boot the BSP kernel
  between a crash and a recovery attempt (its `0xe0000@0x110000` window
  contains and corrupts ours). Detail:
  [`findings/2026-07-28-ramoops-retention-works-on-6-18-40-kernels.md`](./findings/2026-07-28-ramoops-retention-works-on-6-18-40-kernels.md);
  recovered panic:
  [`findings/2026-07-29-mpp-isr-fault-handler-clear-sleeps-panics-idle-task.md`](./findings/2026-07-29-mpp-isr-fault-handler-clear-sleeps-panics-idle-task.md);
  maintained boundary:
  [`boot-firmware/docs/ramoops-retention.md`](./boot-firmware/docs/ramoops-retention.md).

<a id="watch-w24"></a>
### W24 — ROCK 5B stock-Ubuntu image inputs

- **Authority:** remote — Canonical image/cookbook/schema publications,
  kernel.org LTS records, upstream U-Boot releases, and external firmware refs.
- **Recheck:** Review the current Ubuntu arm64 image and schema references,
  kernel.org LTS table, and released U-Boot/firmware refs; use `git ls-remote`
  for source heads before re-pinning the implementation plan.
- **Freshness:** Unknown after any newer point image, schema, LTS designation,
  U-Boot release, or firmware ref, or when a source cannot be queried.
- **Why recheck:** Ubuntu point images and seeds, the draft Image Cookbook and
  `ubuntu-image`/`ukpack` schemas, kernel.org's projected LTS dates, upstream
  U-Boot releases, and external firmware pins can move independently. Each can
  invalidate the proposed build inputs without changing any YSP source.
- **Last checked:** 2026-12-30 for versions; 2026-08-01 for the rest
- **State 2026-12-30:** Ubuntu 26.04.1 is out, U-Boot's newest release is v2026.10
  (v2027.01 is at rc5), `ubuntu-image` is tagged up to 3.10.10, and kernel.org still
  lists Linux 6.18 as longterm until December 2028.
- **State 2026-08-01:** Ubuntu 26.04 publishes a generic arm64 preinstalled
  server image; Canonical's draft Image Cookbook covers unsupported hardware
  with a device PPA and records `ubuntu-image` 3.6.0 schemas. kernel.org lists
  Linux 6.18 as longterm through December 2028. The inspected U-Boot identity
  `6741b0dfb41` is a non-release tip, so select and re-pin a released tag before
  implementation. Evidence and source links:
  [`findings/2026-08-01-stock-ubuntu-rock5b-successor-architecture.md`](./findings/2026-08-01-stock-ubuntu-rock5b-successor-architecture.md);
  durable design:
  [`docs/ubuntu-rock5b-image-plan.md`](./docs/ubuntu-rock5b-image-plan.md).

<a id="watch-w25"></a>
### W25 — libmpp VP9 repeated-reference output ownership

- **Disposition:** Retired 2026-08-05 — the defect is resolved knowledge, not
  an external fact that can go stale silently. The maintained
  [MPP presentation-event model and evidence basis](./vendor-libraries/mpp/docs/mpp-library-architecture.md#vp9-presentation-event-ownership)
  owns the mechanism, repair, validation result, trust, and boundary. [W05](#watch-w05)
  remains the dated cache for Launchpad publication state, and dashboard track
  9 remains the public package/runtime rollup.

<a id="watch-w26"></a>
### W26 — Co-installed kernel branches split `/boot/dtb` vs `/boot/Image`

- **Authority:** board — the ROCK 5B's `/boot` symlinks and installed kernel
  package set.
- **Recheck:** After any kernel package operation on a board with more than one
  `linux-image`/`linux-dtb` branch installed, confirm `/boot/dtb` and
  `/boot/Image` resolve to the **same** branch as `uname -r`, and that
  `/dev/mpp_service` and `/dev/rga` exist before trusting a conformance run.
- **Freshness:** Unknown after any `apt upgrade`/`dpkg` run that reconfigures a
  `linux-dtb-*` or `linux-image-*` package.
- **Why recheck:** Each branch's postinst unconditionally repoints its shared
  global symlink (`/boot/dtb` from the dtb package, `/boot/Image` from the image
  package) to its own version — last-writer-wins, with no default-kernel concept.
  When two branches are configured in one transaction, dpkg can order the dtb and
  image packages oppositely, leaving the two symlinks on different branches. A
  mismatched DTB presents as "the vendor drivers created no devices," not as a
  boot error.
- **Last checked:** 2026-12-30
- **State 2026-12-30:** They agree: `uname -r`, `/boot/Image` and `/boot/dtb` all
  name `6.18.68-ysp-alpha-6.18-rockchip64`, and both device nodes exist.
- **State 2026-08-08:** The initial `6.18.43-ysp-rockchip64` boot had
  `/boot/dtb -> dtb-6.18.43-current-rockchip64`, so MPP/RGA created no devices.
  Repointing the symlink to `dtb-6.18.43-ysp-rockchip64` and rebooting restored
  `/dev/mpp_service`, `/dev/rga`, passing ABI replay, and all 12 MPP cases. The
  repair is fragile against the next multi-branch upgrade (prefer purging or
  holding the unused `current` branch). Mechanism and evidence are in
  [`findings/2026-08-08-forward-port-boot-dtb-symlink-mismatch.md`](./findings/2026-08-08-forward-port-boot-dtb-symlink-mismatch.md).
