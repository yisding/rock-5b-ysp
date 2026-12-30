# forward-port-rk3588/

The **single** RK3588 MPP/RGA/AV1 forward-port patch series for Armbian
`rockchip64` / Linux 6.18 (`BRANCH=oldlts`), exported from branch **`rk3588-video-6.18`**
(the one canonical forward-port branch).

> **Provenance and BSP-backport verdicts** — per-patch class (`PORT` / `VENDOR` /
> `BSP-BUG` / …) and which fixes to carry back to Rockchip's `develop-6.1` — live
> in the [patch catalog](../../docs/patch-catalog.md). This README is the
> mechanical index; reference a patch by its **title** (stable across renumbering),
> not by its sequence number.

## Reference patches by title, not number

The sequence numbers here are just apply order. They are **not stable** — a
renumber (dropping/reordering a patch) shifts them. Cite a patch by its title or
commit (both in the index below); the number is only a locator for the file in
this directory. Dated `findings/` keep the numbers that were current when they
were written — resolve any older number through the **renumber map** at the end.

## 2026-07-23 cleanup

- **One branch.** The old `av1` / non-`av1` split is gone: AV1 (the RKMPP AV1
  decoder + Verisilicon IOMMU provider) is baked into the single line. The
  canonical branch is `rk3588-video-6.18`; the stale `rkvenc-fwport-*`,
  `*-route-b`, `*-rga-abi-fixes*`, `*-procfs-fix`, and `*-iommu-debug` branches
  are retired.
- **Directory renamed** from `forward-port-rk3588-av1/` (dropped the `-av1`);
  file prefix `rk3588-av1-fwport-` → `rk3588-fwport-`.
- **Renumbered contiguous `0001`–`0071`.** A stray `tools: libbpf: make kallsyms
  helpers const-correct` commit that had been sitting at old-`0012` (never part
  of the video forward-port; it was always excluded from the export, leaving a
  gap) was dropped from the branch. The resulting driver/DT tree is
  **byte-identical** to the previously validated tip `4401383a6d9b5` — only
  `tools/lib/bpf/libbpf.c` differs — so the booted `#8` validation still holds.
- Renumber rule: old `0001`–`0011` unchanged; old `0013`–`0072` → new
  `0001`-shifted-down-by-one (i.e. **old N → new N−1 for N ≥ 13**); old `0012`
  removed. Every patch's prior number is in the **Was** column below.

## Source

Exported with `git format-patch v6.18.71..rk3588-video-6.18` from the kernel
worktree at `../rock-5b/kernel/linux-6.18-rkvenc-av1-fwport` (branch
`rk3588-video-6.18`). This checked-in export is the contiguous `0001`–`0109`
snapshot ending at `267beb21927c`, which is also the fork's
`rk3588-video-6.18` branch tip.

On 2026-12-30 the branch was rebased from `v6.18.68` onto `v6.18.71`
(`68322516d397`), so every commit ID below changed again. All 109 patches
replayed with identical diffs (`git patch-id --stable`), and the rows were
remapped in order. Stable 6.18.69 to 6.18.71 change none of the files the
series touches. The pre-rebase tip `a19115942524` is kept as
`ysp-backup/rk3588-video-6.18-before-6.18.71-20261230`, locally and on the
`linux-rock5b` fork.

On 2026-12-15 the branch was rebased from `v6.18.67` onto `v6.18.68`
(`a3c82e3f4eda`), so every commit ID below changed again. All 109 patches
replayed with identical diffs (`git patch-id --stable`), and the rows were
remapped in order. Stable 6.18.68 changes 581 files, none of which the series
touches. The pre-rebase tip `a2aa2f11515c` is kept as
`ysp-backup/rk3588-video-6.18-before-6.18.68-20261215`, locally and on the
`linux-rock5b` fork.

On 2026-12-07 the branch was rebased from `v6.18.66` onto `v6.18.67`
(`18432203ad73e`), so every commit ID below changed again. All 109 patches
replayed with identical diffs (`git patch-id --stable`), and the rows were
remapped in order. Stable 6.18.67 changes none of the files the series
touches. The pre-rebase tip `ecbd21828135` is kept locally as
`ysp-backup/rk3588-video-6.18-before-6.18.67-20261207`.

On 2026-11-30 the branch was rebased from `v6.18.65` onto `v6.18.66`
(`2c7bb1d0212c2`). All 108 patches replayed with identical diffs. The
pre-rebase tip `cf2247ae9d59` is kept locally as
`ysp-backup/rk3588-video-6.18-before-6.18.66-20261130`. The 2026-11-28 rebase
onto `v6.18.65` was the same kind of move; its pre-rebase tip `9fb65e963624`
is `ysp-backup/rk3588-video-6.18-before-6.18.65-20261128`, locally and on the
`linux-rock5b` fork.

The 2026-11-22 paragraph below is history; the commit IDs it names are the
6.18.64-era ones.

On 2026-11-22 the branch was rebased from `v6.18` (`7d0a66e4bb908`) onto
`v6.18.64` (`fd7cfd39c8859`), so every commit ID below changed. The table rows
were remapped by exact number-and-title match. Patch `0005` lost one hunk that
stable now carries and gained the three-argument VSI `attach_dev`; all other
`0001`–`0097` diffs are unchanged. The pre-rebase tip `e7ff978398825` is kept as
`ysp-backup/rk3588-video-6.18-before-6.18.64-20261119`, locally and on the
`linux-rock5b` fork. See the
[6.18.64 finding](../../../findings/2026-11-22-forward-port-6-18-64-rebase-and-driver-review.md). W16 owns the moving branch;
the forward-port package record owns actual artifacts; the
[scorecard](../../docs/forward-port-status.md) owns accumulated validation.
Backup of the pre-cleanup tip: tag
`backup/pre-reorg-20260723` (`4401383a6d9b5`). Generated fallback/official `.deb`
files in the external build workspace are intentionally not tracked here — only
the `git format-patch` text is source material.

## The series, by campaign group

The order is the campaign order the series was built in: import base → mainline
integration → vendor RGA reconciliation → locally-found fixes → BSP-audit HIGH
port → the forward-port follow-ups. Full mechanics per patch are in the commit
messages; provenance/backport is in the [catalog](../../docs/patch-catalog.md).

### 0001–0002 — Import base

Vendor RK3588 MPP/RGA driver import + RK3588 device tree.

| # | Title | Commit | Was |
|---|-------|--------|-----|
| `0001` | video: rockchip: RK3588 vendor MPP (rkvenc2/rkvdec2) + RGA3/RGA2 drivers | `df25c83735c5` | — |
| `0002` | arm64: dts: rockchip: rk3588: VEPU580 encoder, rkvdec2 decoder, RGA3 nodes | `81086423aea6` | — |

### 0003–0016 — Mainline forward-port integration

Everything that exists only because the target is mainline 6.18 (IOMMU/DMA provider hooks, Verisilicon AV1 provider, DT, port-fix hardening). Not BSP-relevant.

| # | Title | Commit | Was |
|---|-------|--------|-----|
| `0003` | media: rockchip: mpp: route iommu fault handling through provider hooks | `0c60e0611f8a` | — |
| `0004` | media: rockchip: mpp: add mpp_iommu_shared_domain CCU helper | `fab0f56e8ea9` | — |
| `0005` | iommu: add Verisilicon IOMMU provider and Rockchip provider media hooks | `f90a4c398306` | — |
| `0006` | video: rockchip: mpp: forward-port MPP core and rkvdec2/rkvenc2 to 6.18 | `d09b47d995aa` | — |
| `0007` | video: rockchip: mpp: add RKMPP AV1 decoder | `d85fb99e8c58` | — |
| `0008` | video: rockchip: rga: depend on ROCKCHIP_IOMMU and harden version string | `62bbfde6ca60` | — |
| `0009` | arm64: dts: rockchip: rk3588: add decoder/AV1 IOMMUs, SRAM and node wiring | `5d2507f8a312` | — |
| `0010` | video: rockchip: mpp: convert rkvenc2 CCU attach to shared-domain helper | `b642cdf78ee4` | — |
| `0011` | video: rockchip: mpp: harden CCU shared-domain RCB windows and reset paths | `1d686bf53bb1` | — |
| `0012` | iommu: rockchip: restore large DMA segment support | `fd769a0149e0` | `0013` |
| `0013` | video: rockchip: rga: keep IOVAs below 32-bit wrap guard | `c9c859fdf223` | `0014` |
| `0014` | media: rockchip: harden IOMMU forward port | `5342e1cf6d59` | `0015` |
| `0015` | media: rockchip: rga3: map scattered userptr through IOMMU | `4e761db4d8ba` | `0016` |
| `0016` | media: rockchip: keep rkvenc RCB SRAM optional | `47ff1e1ee045` | `0017` |

### 0017–0036 — Vendor develop-5.10 RGA reconciliation

Rockchip-authored RGA fixes cherry-picked from develop-5.10 (batching, request lifetime, shadow_page, CSC/scale correctness). Already Rockchip's.

| # | Title | Commit | Was |
|---|-------|--------|-----|
| `0017` | video: rockchip: rga: add RK3588 low-voltage workarounds | `328114c8fb99` | `0018` |
| `0018` | video: rockchip: rga3: support hardware batching | `24781c2ee559` | `0019` |
| `0019` | video: rockchip: rga3: fix RGA2/RGA3 slave_mode execution failure after master_mode | `ddcdf8067d58` | `0020` |
| `0020` | video: rockchip: rga3: fix request leak when multi-task submit failed | `3bf239107641` | `0021` |
| `0021` | video: rockchip: rga3: fix request submit failed when acquire_fence is already signaled | `5dee41b6932f` | `0022` |
| `0022` | video: rockchip: rga3: fix page fault caused by IOMMU prefetch | `6bf39d7a2c37` | `0023` |
| `0023` | video: rockchip: rga3: add shadow_page for cache-line unaligned VA | `aadbc2ece383` | `0024` |
| `0024` | video: rockchip: rga3: fix cache-line unaligned VA access fault | `c8e914a6b7e2` | `0025` |
| `0025` | video: rockchip: rga3: fix VA map size calculation | `adfa2780816d` | `0026` |
| `0026` | video: rockchip: rga3: fix return value of rga_mm_lookup_iova() on error | `5b80c8fc8cbc` | `0027` |
| `0027` | video: rockchip: rga3: fix bi-linear scale-down coefficient check | `f9e22966fd1e` | `0028` |
| `0028` | video: rockchip: rga3: mpi_commit: add protection when scale-up | `3a582706fea3` | `0029` |
| `0029` | video: rockchip: rga3: enable config_intr and support parse error status | `96e0d9c53bec` | `0030` |
| `0030` | video: rockchip: rga3: fix incorrect check in update_LUT mode | `4b011a31a795` | `0031` |
| `0031` | video: rockchip: rga3: keep hardware tables file-local | `7f88266f87ec` | `0032` |
| `0032` | video: rockchip: rga3: clear tile4x4 chroma bases | `af81f2a95826` | `0033` |
| `0033` | video: rockchip: rga3: mpi_commit: restore output_params in rotate 90/270 | `30e4d8bf521e` | `0034` |
| `0034` | video: rockchip: rga3: mpi_commit: fix operator typo (| to ||) in rotate_mode check | `425a99e49391` | `0035` |
| `0035` | video: rockchip: rga3: fix R2Y CSC mode bit shift definition | `0d023b13db6f` | `0036` |
| `0036` | video: rockchip: rga3: skip full_csc check for R2Y-709L | `2643eae39239` | `0037` |

### 0037–0057 — Locally-found fixes on the validated tip

Where the BSP-backport value concentrates: lifetime/refcount/OOB fixes found
under KASAN/DMA-debug/hostile-ioctl replay on byte-identical BSP code. The
10-bit entries in this historical range were later proven forward-port
regressions; current `0072`/`0074` restore the BSP byte-stride ABI.

| # | Title | Commit | Was |
|---|-------|--------|-----|
| `0037` | video: rockchip: mpp: rkvenc2: Fix multi slice err hang issue | `2606a9710967` | `0038` |
| `0038` | video: rockchip: rga3: validate physical import pages | `81a1fa9b76ad` | `0039` |
| `0039` | video: rockchip: rga3: release session buffers by reference on close | `510777c82d5b` | `0040` |
| `0040` | video: rockchip: mpp: unlink sessions before private teardown | `72c1ff621ab5` | `0041` |
| `0041` | video: rockchip: mpp: clear session->dma after reset destroy | `df827fbbc114` | `0042` |
| `0042` | video: rockchip: rkvenc2: sample abort flag before task is freed | `a6d685eda4cb` | `0043` |
| `0043` | video: rockchip: rga3: accept legacy RGA2_GET_RESULT ioctl | `c3260d994568` | `0044` |
| `0044` | video: rockchip: rga3: validate staged request tasks | `3c5274522da7` | `0045` |
| `0045` | video: rockchip: rga3: accept legacy virtual addresses in task check | `b80cbd7c868d` | `0046` |
| `0046` | video: rockchip: rga3: report under-4G memory exclusion distinctly | `553d24f85365` | `0047` |
| `0047` | video: rockchip: rga3: program byte-literal strides for 10-bit rasters | `88996e5052d3` | `0048` |
| `0048` | video: rockchip: rga3: derive 10-bit plane offsets byte-literally | `f5daac6e5484` | `0049` |
| `0049` | video: rockchip: rga3: own RGA2 page tables through the DMA API | `8ec89edd38c9` | `0050` |
| `0050` | video: rockchip: rga3: serve over-4G memory on RGA2 via DMA-API mapping | `d53ac344ee32` | `0051` |
| `0051` | video: rockchip: rga3: drop the request initial reference exactly once | `bb4e90c86d3a` | `0052` |
| `0052` | video: rockchip: mpp: don't oops when a task's session has no device | `06761a68edb5` | `0053` |
| `0053` | video: rockchip: mpp: guard the wait-result path against a device-less session | `4b78a65514f4` | `0054` |
| `0054` | video: rockchip: mpp: bounds-check register-translation imports | `4cd5e38d1593` | `0055` |
| `0055` | video: rockchip: mpp: unmap RCB IOVA before freeing its pages | `20d596bbf14d` | `0056` |
| `0056` | rga: 0057 — job holds a session reference across its lifetime | `578f9a6795e2` | `0057` |
| `0057` | mpp: 0058 — reject RELEASE_FD on a session with no DMA (client-less NULL deref) | `60216b75d175` | `0058` |

### 0058–0068 — BSP-audit HIGH port

Every HIGH finding of the BSP audit still present on the 0057 tip; backport candidates by construction.

| # | Title | Commit | Was |
|---|-------|--------|-----|
| `0058` | video: rockchip: mpp: handle task message allocation failure | `9a373339325f` | `0059` |
| `0059` | video: rockchip: mpp: validate session fds before switching | `e249b9fae0d2` | `0060` |
| `0060` | video: rockchip: rkvdec2: bound RCB register indexes | `ae6eb3d05cd9` | `0061` |
| `0061` | video: rockchip: rkvdec2-link: test per-core disable flag | `6bb42b0c04dc` | `0062` |
| `0062` | video: rockchip: rkvenc2: bound class request arrays | `e88696111e1c` | `0063` |
| `0063` | video: rockchip: rga: balance acquire-fence references | `ff19b152b326` | `0064` |
| `0064` | video: rockchip: rga: clean shutdown jobs outside irq lock | `c4a959ed6eb2` | `0065` |
| `0065` | video: rockchip: rga: reject missing multi-plane handles | `c65a770b565f` | `0066` |
| `0066` | video: rockchip: rga: balance get-buffer error paths | `7c2cd89b6085` | `0067` |
| `0067` | video: rockchip: rga: unwind partial handle acquisition | `435a7550daa0` | `0068` |
| `0068` | video: rockchip: rga: require feature superset | `9f16a4967831` | `0069` |

### 0069 — Full-exercise follow-up

MPP INIT_CLIENT_TYPE double-init UAF (-EBUSY re-init guard), found by fuzzing the audit kernel.

| # | Title | Commit | Was |
|---|-------|--------|-----|
| `0069` | video: rockchip: mpp: reject re-init of an already-bound session | `714f55a6e54a` | `0070` |

### 0070–0071 — Forward-port regression / robustness

Our own port's issues found by the root-gate ladder: the mm_session debugfs UAF regression, and the RGA3 unaligned-userptr reject. Not BSP-latent.

| # | Title | Commit | Was |
|---|-------|--------|-----|
| `0070` | video: rockchip: rga: don't drop mm->lock during session-release teardown | `5fa1d8bad705` | `0071` |
| `0071` | video: rockchip: rga3: reject 16-misaligned IOMMU window base | `7415ed2f8a51` | `0072` |

### 0072–0073 — 10-bit stride convention / RGA2 page-table hardening (2026-07-24)

The GStreamer-suite NV12_10 root cause and its secondary discovery: `0072`
restores the legacy byte-stride ABI for 10-bit rasters on RGA3 (a regression
our own `0048` introduced; pairs with the ysp librga fork's im2d pixel→byte
conversion `c80eea7`, and both P010/NV15 gates plus the tracked
`rga-10bit-legacy-stride-test.c` probe must be re-run on the pair), and
`0073` makes the RGA2 MMU page-table builder fail closed with `-EOPNOTSUPP`
on above-4G entries instead of silently truncating to a hardware bus error.
The [stride finding](../../../findings/2026-07-24-rga3-legacy-blit-10bit-stride-convention-fault.md)
owns the dated validation and decision boundary.

| # | Title | Commit | Was |
|---|-------|--------|-----|
| `0072` | video: rockchip: rga3: honor the legacy byte-stride ABI for 10-bit rasters | `18fb0f11871c` | — |
| `0073` | video: rockchip: rga: reject above-4G RGA2 MMU page-table entries | `d6fbe7bdd4d7` | — |

### 0074 — 10-bit UV plane offset, the site `0072` missed (2026-07-24)

Running `0072`'s own verification gate on the booted production
`…20260724~rk1` kernel showed **`0072` was incomplete**: it converted the
RGA3 *stride* writer to byte-literal `vir_w` but left the sibling site
`rga_convert_addr()` (`rga_common.c`, from `0049`/`6c7eb3efa3f0`) still
scaling `vir_w` by the pixel depth to derive the **UV plane offset** — so
the depth is double-applied one site over. Tightly sized surfaces still
IOMMU-fault; over-sized ones **succeed and return chroma read from the wrong
offset**, a silent wrong-output bug that made the GStreamer NV12_10 cases
report false greens. `0074` drops the scaling (`y_bytes = vir_w * vir_h`)
and the now-redundant `compact_mode` branch. Compile-verified +
checkpatch-clean at preparation time; the
[UV-offset finding](../../../findings/2026-07-24-rga-10bit-uv-plane-offset-still-pixel-scaled.md)
owns the dated hardware evidence.

| # | Title | Commit | Was |
|---|-------|--------|-----|
| `0074` | video: rockchip: rga: derive 10-bit UV plane offsets byte-literally | `0fe9e3913098` | — |

### 0075 — RKVENC2 slice-FIFO terminal record (2026-07-25)

`rkvenc2_read_slice_len()` ignored `kfifo_in()` at both insertion sites, so a
full 256-entry per-task FIFO silently discarded records — including the
**terminal** one carrying `slice_info.last`. Userspace then drained every
stored record without ever seeing the last flag, the task completed and was
popped, and every later poll returned `-EIO`. `0075` routes both sites through
`rkvenc2_push_slice_len()`, which **reserves the last free slot for the
terminal record** (ordinary records are dropped first) and carries a dropped
record's length into the next stored one, so the stream always terminates and
the byte offsets stay exact. An overflowing frame is therefore still complete
and decodable — only the reported slice boundaries are coarser — so the
condition is counted and logged as a ratelimited warning and deliberately
**not** turned into an error return. Compile-verified (`W=1`) +
checkpatch-clean; the split_arg=4 hardware gate was met on 2026-07-25
([slice-FIFO finding](../../../findings/2026-07-20-rkvenc2-slice-fifo-terminal-drop.md)).

| # | Title | Commit | Was |
|---|-------|--------|-----|
| `0075` | video: rockchip: rkvenc2: reserve a slice fifo slot for the terminal record | `f8c23fbbd10d` | — |

### 0076–0079 — WARN/oops audit sweep (2026-07-29)

A systematic audit for code that can produce a kernel **WARNING or oops** found
**18 distinct defects**, fixed here in four file-grouped patches. Twelve are
reachable by any process that can open `/dev/mpp_service` or `/dev/rga`, and
five of those are unprivileged kernel-heap corruption rather than a splat:
`mpp_check_req()` clamped to the overflow amount instead of the remaining space
(and used a signed offset, so an offset ≥ `0x80000000` bypassed every bound);
the register-translation paths indexed `trans_info[]` with a 10-bit
user-supplied format against a 4-entry array, and used raw user `u16`s as
register indexes; and `rkvenc_update_req()` underflowed a `copy_from_user()`
length to ~4 GiB. The sweep also closes all five previously catalogued but
unfixed vendor-driver defects (D01–D05), whose catalogue is kept in the private
`rock-5b-security` repository.

Two changes are structural rather than a bounds check: `struct mpp_dev_var`
gained `trans_count` (set from `ARRAY_SIZE()` in all 14 `.trans_info =`
initialisers, plus a checked `mpp_get_trans_info()` accessor) because nothing
previously carried the array length; and both translation helpers now take a
register count, since callers pass buffers differing by two orders of magnitude
(360 decoder registers vs the encoder's 23-register `CLASS_BASE` class).

Full defect inventory, bounded validation, and gate disposition are in the
[audit finding](../../../findings/2026-07-29-forward-port-warn-oops-audit-and-fixes.md).

| # | Title | Commit | Was |
|---|-------|--------|-----|
| `0076` | video: rockchip: mpp: bound user register requests and translations | `8805c4e373b6` | — |
| `0077` | video: rockchip: mpp: fix IOMMU cookie typing and buffer-release ordering | `e79380f765b8` | — |
| `0078` | video: rockchip: rkvenc2/rkvdec2-link: fix window wrap, atomic clocks, WARN | `6f3264d74db2` | — |
| `0079` | video: rockchip: rga: fix job/buffer lifetime, locking and import validation | `2e2607bf5664` | — |

### 0080 — RGA mapped-SG contract repair (2026-07-31)

The forward port now treats several byte-adjacent mapped DMA entries as one
safe direct-address span and builds RGA2 page tables from the mapped entry
count, DMA lengths, and DMA addresses. Page-aligned real gaps become distinct
RGA2 PTE runs; sub-page gaps, short coverage, overflow, and above-32-bit PTEs
remain fail-closed. This preserves DMA-API/SWIOTLB ownership instead of
reinterpreting exporter pages. The forward-port scorecard owns the current
evidence boundary.

| # | Title | Commit | Was |
|---|-------|--------|-----|
| `0080` | media: rockchip: rga: honor mapped SG contracts | `5164e5070ae4` | — |

### 0081–0087 — ioctl/lifetime audit round 2 and review repairs (2026-08-01)

A second source audit found deterministic and racy memory-safety defects in the
MPP/RGA ioctl boundary and the RKVENC2/RKVDEC2 task lifecycle. The first five
commits repair MPP session/message and static dma-buf reference ownership,
RKVENC2 class-buffer/procfs bounds, RKVDEC2 timeout/`cur_task` lifetime, and
RGA import/request ownership. `0086` closes the sibling unauthenticated RGA
release path. Adversarial review then found three wrong or incomplete fixes and
additional same-shape races; `0087` repairs the RGA import count, orders MPP fd
release last, serializes dma-buf release lookup/check/put, completes timeout and
`cur_task` locking, and restores fd/PTR dma-buf de-duplication.

The [audit finding](../../../findings/2026-08-01-forward-port-uaf-oops-audit-round-2.md)
owns the dated validation boundary and missing discriminators.

| # | Title | Commit | Was |
|---|-------|--------|-----|
| `0081` | video: rockchip: mpp: fix session-switch lifetime, index refetch and msgs leak | `6401ef26bf4e` | — |
| `0082` | video: rockchip: mpp: make MPP_CMD_RELEASE_FD give back only what it took | `6b93162ec908` | — |
| `0083` | video: rockchip: rkvenc2: don't write through an unallocated class buffer | `c81ab02ddc70` | — |
| `0084` | video: rockchip: rkvdec2: sync-cancel the timeout work and clear cur_task | `7c216c53c242` | — |
| `0085` | video: rockchip: rga: authenticate the ioctl boundary and own imports properly | `a9a02e36a6b9` | — |
| `0086` | video: rockchip: rga: authenticate RGA_IOC_RELEASE_BUFFER | `6cbe56685024` | — |
| `0087` | video: rockchip: fix defects found reviewing the previous five commits | `ace77eb70f94` | — |

### 0088–0089 — RK3588 IEP2 import and safety review (2026-08-02)

`0088` adds the vendor-ABI IEP2 deinterlacing driver, binding, and ROCK 5B DT
path. `0089` is the result of three independent lifetime, ABI/DMA-boundary, and
probe/fault/remove reviews. It closes timeout and fault-callback UAFs, rejects
raw or undersized DMA submissions, balances the I1O1T auxiliary mapping, makes
clock/reset failures fatal, and adds exclusive fixed-IOVA reservation. It also
hides unsupported MPP hot-unbind controls; arbitrary DT-overlay removal still
does not have a complete common drain/unpublish contract.

See the
[complete safety review](../../iep2/docs/forward-port-safety-review.md) and the
[production-kernel result](../../../findings/2026-08-04-vaapi-interlaced-decode-broken-by-iep2-enablement.md#this-is-not-an-iep2-defect-and-iep2-now-has-production-kernel-evidence).

| # | Title | Commit | Was |
|---|-------|--------|-----|
| `0088` | video: rockchip: add RK3588 IEP2 deinterlacing | `e7a1e4cb6f6b` | — |
| `0089` | video: rockchip: harden IEP2 lifetimes and DMA bounds | `418ad52e33e0` | — |

### 0090–0092 — RGA lifetime and decoder recovery safety (2026-08-04)

These close the known-open RGA job-task borrow, provider fault-callback/token
race, unlocked MPP fault-task reads, soft-CCU retire-before-reset ordering, and
lost concurrent reset requests. RGA jobs now own their task snapshots while
publishing OSD results only into a pinned request. Provider handler removal is
a non-sleeping quiescence barrier, and failed soft-CCU tasks remain live until
reset has stopped hardware access.

The dated production-profile cancellation, recovery, native conformance,
VA-API, bounded-log, and soak campaign is recorded in the
[production finding](../../../findings/2026-08-04-forward-port-6-18-42-0092-production-validation.md).
See also the earlier
[source/fix finding](../../../findings/2026-08-04-forward-port-rga-uaf-recovery-safety-fixes.md).

| # | Title | Commit | Was |
|---|-------|--------|-----|
| `0090` | video: rockchip: rga: snapshot job task lists | `7c08e62c170e` | — |
| `0091` | iommu: rockchip: quiesce MPP fault callbacks on clear | `b78ebea83b7c` | — |
| `0092` | video: rockchip: rkvdec2: quiesce failed tasks before retire | `95e1a48ec056` | — |

### 0093 — RGA2 USERPTR SWIOTLB segment sizing (2026-08-08)

The first 6.18.43 production conformance run with the matching DTB passed ABI
and MPP, then isolated three RGA2-only official librga failures. High USERPTR
pages reached the 32-bit RGA2 DMA device as merged 2 MiB SG entries, exceeding
SWIOTLB's per-entry mapping limit before hardware start. `0093` sizes both
direct and transient RGA2 USERPTR SG entries from `dma_max_mapping_size()`;
RGA3 and physical-import coalescing are unchanged. The patch is strict-
checkpatch clean and affected-object compile-verified. Exact `0001`–`0096` is
published, installed, and booted: the former 2 MiB rejection is absent, but a
high contiguous USERPTR exposed the follow-on admission gap fixed by `0097`.
The [dated finding](../../../findings/2026-08-08-forward-port-rga2-userptr-swiotlb-segments.md)
owns the original result and correction route.

| # | Title | Commit | Was |
|---|-------|--------|-----|
| `0093` | video: rockchip: rga3: cap RGA2 USERPTR SG segments | `4c4c7fa11d5b` | — |

### 0094 — RGA2 high DMA-BUF staging (2026-08-08)

`0093` can shape driver-owned USERPTR SG tables, but a DMA-BUF importer cannot
split an exporter-owned 1 MiB high-memory entry before SWIOTLB rejects it.
`0094` keeps compatible work on the zero-copy RGA3 path and gives RGA2-only or
explicitly RGA2-pinned work a bounded, job-owned DMA32 staging path after an
exact attachment `-EIO`. Staging is shared by DMA-BUF identity across all
planes/tasks, copies back only after successful quiesced completion, and
exports lifecycle/leak counters. CPU-inaccessible exporters and buffers beyond
the 64 MiB per-job cap still fail closed. The patch is strict-checkpatch and
full-RGA-driver compile-verified and is booted as part of exact `0096`, but its
dedicated DMA-BUF staging and alias gates remain unverified. The
[dated finding](../../../findings/2026-08-08-forward-port-rga2-dmabuf-staging.md)
owns the design boundary and hardware gate.

| # | Title | Commit | Was |
|---|-------|--------|-----|
| `0094` | video: rockchip: rga3: stage incompatible RGA2 DMA-BUFs | `3c324e032de2` | — |

### 0095 — RGA ownership and high DMA-BUF alias closure (2026-08-08)

`0095` supersedes `0094`'s exact-`-EIO` staging trigger. The forward-port RGA2
path otherwise gave each successful transient SWIOTLB mapping a separate alias
image, so every high-address DMA-BUF now uses one bounded, job-shared DMA32
stage keyed by DMA-BUF identity. The patch also closes request/fence/scheduler,
session-handle/import, PM-unwind, pool-rollback, and shutdown ownership gaps
found by the subsequent multi-agent review. Strict checkpatch, production and
async-disabled full-RGA `W=1 WERROR=1` builds, and two final independent source
reviews pass. Exact `0096` is published and booted with partial conformance;
the dedicated ownership and alias-staging proof remains pending. The
[audit finding](../../../findings/2026-08-08-forward-port-rga-mpp-ownership-audit-fixes.md)
owns the complete boundary and verification gate.

| # | Title | Commit | Was |
|---|-------|--------|-----|
| `0095` | video: rockchip: rga3: harden request and DMA-BUF ownership | `d64608cb50cf` | — |

### 0096 — MPP session and provider fault ownership (2026-08-08)

`0096` serializes MPP session/result/DMA state and turns task admission into a
provider-owned prepare/publish/START/enable-delivery transaction. Rockchip and
VSI providers preserve faults latched after START, reject missing PM supplier
links, and quiesce callbacks consistently. RKVDEC2 hard CCU requests are forced
to soft mode before worker/IRQ selection. Full MPP and IOMMU-directory
`W=1 WERROR=1` builds, strict checkpatch, and independent MPP/integration
reviews pass. Exact `0096` is published and booted; its ordinary MPP suite
passes, while focused ownership, fault-admission, and hard-CCU fallback proof
remain pending.

| # | Title | Commit | Was |
|---|-------|--------|-----|
| `0096` | video: rockchip: mpp: serialize task and fault ownership | `db2e7019972d` | — |

### 0097 — RGA2 high contiguous USERPTR admission (2026-08-11)

The first exact-`0096` boot removed the original oversized-SG failure but
isolated a prior policy mistake. A multi-megabyte USERPTR backed by physically
contiguous high pages carried `RGA_MEM_PHYSICAL_CONTIGUOUS`; admission treated
that generic property as proof that the buffer had to bypass the RGA2 MMU,
even though a virtual import retains pinned pages and can use the transient
RGA2 remap. Gray256 therefore had no compatible core before mapping or hardware
start.

`0097` recognizes pinned virtual imports during admission, keeps the RGA2 MMU
enabled for a high contiguous USERPTR, and prepares its virtual address rather
than the high physical address. Below-4-GiB contiguous buffers stay direct;
raw high physical imports stay rejected; and high DMA-BUFs retain `0095`
staging. Strict checkpatch and a complete production-config RGA directory
build with `W=1 WERROR=1` pass. Exact Linux 6.18.44 source is signed,
extraction/source/config verified, and accepted as Pending source publication
`18669946`. The runtime replay passed on 6.18.68 on 2026-12-16.
The [dated finding](../../../findings/2026-08-11-forward-port-rga2-contiguous-userptr-rejection.md)
owns the measured `0096` failure, root cause, and verification gate.

| # | Title | Commit | Was |
|---|-------|--------|-----|
| `0097` | video: rockchip: rga3: remap contiguous high USERPTRs | `fa1679575cb7` | — |

### 0098–0107 — Full driver review on Linux 6.18.64 (2026-11-22)

A fresh full read of the MPP, RGA and IOMMU code by six independent reviewers
found no high-severity kernel memory-safety defect reachable from an
unprivileged device user. It did find these ten. `0106`–`0107` close a
plausible fail-open path: after a failed post-reset refresh, the codec MMU could
be left in bypass while tasks still ran. All ten are strict-checkpatch and
production-config `W=1` compile verified, and all booted with 6.18.64 on 2026-11-22. The
[dated finding](../../../findings/2026-11-22-forward-port-6-18-64-rebase-and-driver-review.md)
owns the defects, their reach, and what was reported but deliberately not
changed.

| # | Title | Commit | Was |
|---|-------|--------|-----|
| `0098` | video: rockchip: mpp: parse 32-bit requests with the real record size | `eb150c269b49` | — |
| `0099` | video: rockchip: mpp: do not report a stale IRQ status for a timed-out task | `9d763e8b9742` | — |
| `0100` | video: rockchip: mpp: release a failed task's core and keep draining | `6220ce0d62c9` | — |
| `0101` | video: rockchip: mpp: suppress sysfs unbind for rkvdec2, rkvenc2 and av1dec | `b79cce5bba45` | — |
| `0102` | video: rockchip: rkvenc2: free class buffers when the task format is missing | `b5b299d4725b` | — |
| `0103` | video: rockchip: mpp: initialise session state before exposing the node | `040c0763e592` | — |
| `0104` | video: rockchip: rga3: reject palette modes RGA2 cannot encode | `11b269fa13d5` | — |
| `0105` | video: rockchip: rga3: zero the hardware-version reply before copying it out | `2a332fe58275` | — |
| `0106` | iommu/rockchip: report a paging domain that is not translating | `93d8ed9a8a9d` | — |
| `0107` | video: rockchip: mpp: refuse tasks while the MMU is not translating | `f21be5207864` | — |

### 0108 — Encoder source-frame cache sync (2026-11-28)

Fixes the
[RKVENC encode corruption](../../../findings/2026-08-16-forward-port-rkvenc-intermittent-encode-corruption.md):
the driver now cleans the CPU cache for the source frame before every H.264
and HEVC encode, instead of only when a buffer is first imported.
Runtime-verified on the booted 6.18.65 package (2026-11-30).

| # | Title | Commit | Was |
|---|-------|--------|-----|
| `0108` | video: rockchip: rkvenc2: sync the source frame before each encode | `38a72cf50041` | — |

### 0109 — RGA error-log rate limit (2026-11-30)

One rejected RGA request logs eight or nine error lines, and the GStreamer
encoder plugin retries a rejected unaligned-userptr blit on every frame, so
two 60-frame streams wrote 2,160 kernel-log lines. The four RGA error macros
now use `pr_err_ratelimited()`, limited per call site.
Strict-checkpatch and production-config `W=1` compile verified; booted on 2026-12-01,
and on 2026-12-16 the GStreamer suite logged 90 lines instead of 2,160.

| # | Title | Commit | Was |
|---|-------|--------|-----|
| `0109` | video: rockchip: rga3: rate-limit the error messages | `267beb21927c` | — |

## Renumber map (2026-07-23)

Uniform: **old N → new N** for N ≤ 11; **old N → new N−1** for N ≥ 13; **old 0012
removed** (stray `libbpf` commit). Use the per-row **Was** column above for the
exact prior number of any patch; use this rule to resolve a bare old number in a
dated finding.
