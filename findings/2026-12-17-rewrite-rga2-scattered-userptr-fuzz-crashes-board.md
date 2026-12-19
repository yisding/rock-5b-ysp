# Rewrite RGA2 corrupts kernel memory when both USERPTR bases are misaligned; a sink guard contains it

> Scope: clean-room rewrite RGA driver, RGA2 core (`fdb80000.rga2`), USERPTR
> buffers scattered across pages
> Source: `linux-rock5b:rk3588-rewrite-6.18@697cb614a8ef` (`P40a2-Cad24`,
> Linux 6.18.68, KASAN/lockdep/kmemleak); guard commit `21a9346b0b55`;
> `kernel-drivers/tests/rga-iommu-fuzz.cpp`
> Date: 2026-12-17; guard run 2026-12-18
> Trust: MEASURED for the two crashes, the replay, and the guard run on
> `P8081-Cad24`; SOURCE-INSPECTED for the driver comparison; INFERRED for how
> the stray writes reached kernel memory before the guard. BOOT-VERIFIED, OPEN

## Result

The first `iommu-stress` run on the rewrite crashed the board, and a pinned
replay crashed it again. Both crashes came from RGA2 jobs on scattered USERPTR
buffers. The evidence points to the RGA2 engine writing pixel data into memory
outside the job's buffers. The cause is not established.

### Crash 1: the `iommu-stress` stage

The board was rebooted after the
[default conformance run](2026-12-17-rewrite-6-18-68-kasan-conformance-passes.md),
and the stage ran `rga-iommu-fuzz -n 64 -o all -t both -s 1` on the scheduler's
own core choice. At 14:24:37 the RGA2 IRQ thread oopsed:

- `Unable to handle kernel paging request at virtual address 938cf802fa6fa410`
  in `__bfs+0x1b0`. That is lockdep's dependency search, reached from
  `rk_rga_job_complete+0x190` → `__wake_up` → `try_to_wake_up` →
  `_raw_spin_lock_irqsave`, in `irq/35-fdb80000`.
- The faulting pointer came from x19 `938cf802fa6fa3e0`. That is not a kernel
  address. It looks like the fuzzer's pattern fill sitting where lockdep keeps
  static dependency data.
- The IRQ thread exited with IRQs disabled and a preempt count of 4, and the
  board kept running degraded. Before the Oops, the stage had done 18 refused
  operations and about 52 RGA2 interrupts. No kernel report appeared between
  the start of the stage and the Oops, other than the fault-injection lines of
  the earlier stage.

A driver bug in the IRQ path would usually show KASAN or a NULL pointer. A
non-kernel value in lockdep's static tables suggests that a device wrote there,
not the CPU, because KASAN does not see DMA.

### Pinned replay

`rga-iommu-fuzz` gained `-c auto|rga3|rga2` (it calls
`imconfig(IM_CONFIG_SCHEDULER_CORE, …)`), and a fresh boot ran it one step at a
time, stopping on any kernel report or taint change:

| Step | Arguments | Kernel | Result |
|------|-----------|--------|--------|
| `rga3-sweep` | `-c rga3 -n 0 -s 1 -v` | clean | PASS 4, FAIL 60 |
| `rga3-full` | `-c rga3 -n 64 -o all -t both -s 1` | clean | PASS 80, FAIL 240 |
| `rga2-sweep` | `-c rga2 -n 0 -s 1 -v` | clean | PASS 64 (16 bit-exact, 48 refused as designed) |
| `rga2-full` | `-c rga2 -n 64 -o all -t both -s 1 -v` | **board reset** | none |

The board reset 20–40 s into `rga2-full`. Nothing survived it. The step's
log directory was empty, because ext4 lost the unsynced writes. The journal of
that boot ends at 14:43:40. `systemd-pstore` found `/sys/fs/pstore` empty. The
hardware watchdog needs about 89 s, so this was either a panic that left no
ramoops record or a reset below the kernel. A write into firmware-owned memory,
such as physical page 0, could cause the latter.

The sweep is 64 small 80x64 RGBA copies. The full run adds random-size copy,
resize, 180° rotate and RGBA→NV12 conversion up to 1024x768. RGA2 survives the
sweep and dies in the full run. So the trigger lies in those operations or
sizes. Which one is not known, because the per-trial log did not reach disk.

### RGA3 returns zeros for an unaligned scattered base

This is a separate bug that the replay exposed. RGA3 accepts a scattered
USERPTR window whose base is not 16-byte aligned and writes zeros
(`got=00 want=a5`) instead of refusing the job. The fuzzer expects the refusal
that forward-port patch `0071` adds. Both RGA3 replay steps showed it, with no
kernel report. It needs the rewrite's equivalent of `0071`.

## Source comparison

The rewrite's RGA2 USERPTR path was compared with the vendor `rga3/rga_mm.c`,
the old `rga2/rga2_mmu_info.c`, and forward-port patches `0013`, `0015`,
`0022`–`0025`, `0049`, `0050` and `0071`. These causes were ruled out:

| Suspect | Rewrite behaviour |
|---------|-------------------|
| Page-table entries above 4 GiB | Mapped through the DMA API with a 32-bit mask. An entry above `U32_MAX - (PAGE_SIZE - 1)` is refused with `EOPNOTSUPP`, not truncated. |
| SWIOTLB moving a page offset (`0049`) | RGA2 sets the page-preserving `dma_set_min_align_mask`. |
| Scatter list to page table | Runs merge only when contiguous, and a break that is not page-aligned on both sides is refused. |
| Boundary shadow copies | Offsets and lengths stay inside one page. Shadow pages are `GFP_DMA32` for RGA2, so they are never bounced. |
| `697cb614a8ef` (fd close on preflight refusal) | Runs before anything reaches the hardware. |
| Prefetch thresholds | The vendor writes them only for the IOMMU-backed RGA2 variant. RK3588's RGA2 uses the plain MMU path, and its `MMU_CTRL1` and base writes match the rewrite's. |

One difference remains. The rewrite allocates each RGA2 table with
`dma_alloc_coherent` at exactly the image's page count. Entries past the end
are the allocation's zeroed slack, then whatever memory follows. Memory before
the table is unrelated. So an engine access that strays outside the computed
extent resolves to physical page 0 or to an arbitrary address. The vendor
drivers carve tables from a shared pool, and the old RGA2 driver rounds each
one up to 16 entries. There, the same stray access hits another table's valid
pages and does no harm the kernel can see. This fits both crashes, but nothing
shows yet that RGA2 strays at all.

## Sink-guard build

Commit `21a9346b0b55`, "frame RGA2 page tables with sink guards", tests the
hypothesis and contains it at the same time:

- Every RGA2 table gets 1024 guard entries before and after the image's
  entries. They point at a poisoned per-channel head or tail sink page,
  allocated at probe below 4 GiB. The image's RGA2 virtual addresses start
  after the head guard.
- When a job's tables are released, with the engine stopped, any sink page the
  engine wrote is reported as `RGA2 MMU <channel> <head|tail> guard written:`.
  The report includes the byte range, the table size and the job's source and
  destination geometry. It is counted in debugfs `rga2_mmu_sink_hit_count`,
  and the page is re-poisoned.

KUnit in the KVM guest passed 111 + 154 on `21a9346b0b55`. No RGA2 device
probes there, so the guard itself is exercised only on the board.

The `rewrite-debug` package built the same afternoon as `P8081-Cad24`, with a
config identical to `P40a2-Cad24`. Its `uname -v` ends `g21a9346b0b55`, and the
image contains the `guard written` report string. The `linux-image` deb
sha256 is `32ccf08c370a9b46ae5cbf8d861f840cb79227b5642fefa99f33b4aa8e17cb44`.
It took 48 minutes. The 130-minute build before it had compiled without ccache,
because Armbian now ignores `USE_CCACHE` (fixed in `af9fe0c`). The package is
not installed yet.

## Guard run

`P8081-Cad24` booted on 2026-12-18 with `uname -v` ending `g21a9346b0b55`,
and boot KUnit passed 111 + 154. The run that reset the board,
`rga-iommu-fuzz -c rga2 -n 64 -o all -t both -s 1 -v`, now completed with
the taint unchanged (TEST only), `PASS=264 FAIL=56`. It logged 144
`guard written` reports, plus at least 30 lost to rate limiting. All of them
came from the destination table: 73 head, 71 tail. The guard caught writes that
used to land in kernel or firmware memory.

Single jobs then isolated the trigger. These were one RGBA 8888 80x64 or
224x384 copy on RGA2, both buffers scattered USERPTR, at chosen byte offsets
into the first page:

| Source offset | Destination offset | Result |
|---------------|--------------------|--------|
| multiple of 4 | multiple of 4 | success, bit-exact, no guard report |
| 1 or 2 | 0 or 16 | reported success, 2,566 bytes wrong |
| 0, 3 or 16 | 1, 2, 33, 62 or 63 | `EFAULT` from the request ioctl, no guard report |
| 1 or 2 | 61, 62 or 63 | `EFAULT` **and** a head-sink write: 48–104 bytes at sink offset `0x5a0` |

The last row repeats exactly. `EFAULT` here is `rk_rga2_irq_result()`'s answer
to the engine's error interrupt or a bus error, so these jobs ran on the
hardware and failed partway. They wrote into the head guard on the way, which
means below the destination's first page. Without the guard, that address
wraps below RGA2 virtual address 0. The engine then reads a table "entry"
about 4 MiB past the table and writes fuzz pixels to whatever physical address
it finds there. That matches crash 1's pattern-like value in lockdep's data,
and crash 2's reset with nothing logged.

So the fault is that the rewrite passes RGA2 a USERPTR image base that is not
4-byte aligned. RGA2 cannot handle such a base:

- a misaligned source reads the wrong bytes and reports success;
- a misaligned destination fails;
- misaligning both can make the engine write outside the destination.

The fuzzer counts the failures as expected refusals, and the wrong-pixel
successes are its 56 differential mismatches. The RGA2 sweep was not new
evidence of health either. Its 48 "refusals" were these hardware failures.

## Evidence and reproduction

- **Crash 1:** run `20261217-142408`, `iommu-stress` stage. The Oops text is
  kept in `../rock-5b/build/rga-p010-rotate/` (disposable).
- **Replay:** scratch `~/Code/tmp/rga-replay/replay.sh` around a
  `rga-iommu-fuzz` built with `-c`. Per-step logs are in
  `../rock-5b/build/rga-iommu-replay/20261217-1443{45,18,29}/` (disposable).
  `-144429` is the empty `rga2-full` directory.
- **Pass/fail signal:** the journal's kernel reports and the taint value before
  and after each step; the fuzzer's `PASS=`/`FAIL=` line.

## Boundary

- Only RGBA 8888 copies were isolated. Which alignment RGA2 needs for 1-, 2-
  and 3-byte formats and for the chroma planes is not measured. The 4-byte rule
  above is the RGBA result.
- The guard run's tail reports were not isolated to a single job.
- That the pre-guard crashes came from these writes is inferred. Both crashes
  ran the same fuzz, but neither left a record of the job that faulted.
- The forward port has not run `rga-iommu-fuzz -c rga2 -n 64`, so the claim
  that the vendor pool hides the same overreach is untested.
- The guard covers 1024 pages (4 MiB of RGA2 address space) on each side. A
  stray access farther out still escapes. Reads through a guard are not seen.

## Next gate

Refuse RGA2 jobs whose image base is misaligned, before they reach the
hardware, and keep the guard. Settle the per-format alignment first: repeat
the single-job probe with RGB565, RGB888 and NV12 at offsets 1–3. Then the
fuzz run above must finish with no `guard written` report and no `EFAULT`,
and with every misaligned case refused.

Separately, port the `0071` unaligned-base refusal to the rewrite's RGA3
path.
