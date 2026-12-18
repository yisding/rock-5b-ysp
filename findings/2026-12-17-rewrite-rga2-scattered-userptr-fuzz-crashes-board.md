# Rewrite RGA2 corrupts kernel memory under the scattered-USERPTR fuzz; a sink-guard build is pending

> Scope: clean-room rewrite RGA driver, RGA2 core (`fdb80000.rga2`), USERPTR
> buffers scattered across pages
> Source: `linux-rock5b:rk3588-rewrite-6.18@697cb614a8ef` (`P40a2-Cad24`,
> Linux 6.18.68, KASAN/lockdep/kmemleak); guard commit `21a9346b0b55`;
> `kernel-drivers/tests/rga-iommu-fuzz.cpp`
> Date: 2026-12-17
> Trust: MEASURED for the two crashes and the replay results; SOURCE-INSPECTED
> for the driver comparison; INFERRED and unproven for the cause; the guard
> build is not booted. OPEN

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

- Two crashes, both RGA2 with scattered USERPTR, and no third. Neither
  identifies the operation, size or channel that triggered it.
- That RGA2 wrote the bytes is inferred from one register value, not observed.
- The forward port has not run `rga-iommu-fuzz -c rga2 -n 64`, so the claim
  that the vendor pool hides the same overreach is untested.
- The guard covers 1024 pages (4 MiB of RGA2 address space) on each side. A
  stray access farther out still escapes. Reads through a guard are not seen.

## Next gate

Install the guard package and confirm 111 + 154 KUnit. Then run
`rga-iommu-fuzz -c rga2 -n 64 -o all -t both -s 1 -v` with synced logging.

- **Guard written, and the board survives:** the report names the channel,
  side and geometry. Fix the extent the driver computes, and keep the guard.
- **Board crashes with no guard report:** the hypothesis is wrong. Replay one
  operation at a time (`-o copy|resize|rotate|cvt`), with the serial console
  attached.
- **Neither:** rerun several times before treating the bug as gone.

Separately, port the `0071` unaligned-base refusal to the rewrite's RGA3
path.
