# Crash-debug kernel — KASAN, lockdep, and ramoops diagnostics

How to build, install, and roll back a **heavily-instrumented Armbian kernel**
for the ROCK 5B that turns diagnosable crashes into evidence: ramoops/pstore
can keep the kernel log across a warm reboot, KASAN/lockdep turn latent memory
and locking bugs into loud reports, and `panic=10` brings the box back after a
panic. Hard locks, failures before ramoops registers, and power loss still need
serial or netconsole.

> Provenance: the tracked configs and install tooling live in
> [`scripts/debug-kernel/`](../scripts/debug-kernel/); the build itself runs
> through the unified [`scripts/build-kernel.sh`](../scripts/build-kernel.sh)
> (`forward-port-debug` / `rewrite-debug` flavors, see the
> [kernel-builds map](./kernel-builds.md)). Only the Armbian build tree and
> outputs live in the external `/home/yi/Code/rock-5b/build/kernel/rock5b-kernel-build/`
> scratch workspace. The entry point regenerates the complete flavor patch
> series and matching Armbian core-patch exclusions before every debug build
> instead of trusting leftover userpatch state.
> Build-cache behavior, including why a changed `.config` can force broad
> Kbuild work without deleting ccache, is documented in the
> [kernel build ccache guide](./kernel-build-ccache.md).

## 1. When you need this

- **IOMMU faults / oopses in the codec or GPU path** that take the box down
  before you can read dmesg — ramoops preserves the final console output.
- **Reproducing [BSP audit](./bsp-audit.md) findings**: several HIGH findings
  (OOB writes, UAF/refcount bugs) are reachable from unprivileged ioctls;
  KASAN + `DEBUG_LIST`/`DMA_API_DEBUG` are what turn "occasionally weird"
  into a precise report with a stack trace. This is the natural runtime gate
  for the [`kernel-drivers/patches/cleanup-split`](../patches/cleanup-split) series.
- GPU crashes under accelerated Firefox/RDP rendering (the original
  motivation); ramoops helps when the failure reaches the dump path, while a
  complete hard lock still needs off-board capture.
- Locking bugs: `PROVE_LOCKING` / `DEBUG_ATOMIC_SLEEP` catch e.g. the audit's
  sleep-in-atomic class statically at first execution.

## 2. Choosing the Armbian kernel base

Armbian's stable branches float. For a debug kernel you generally want **the
same source as the installed kernel**, so line numbers and the driver patch
stack match.

The local flavors now carry **no** `KERNELBRANCH` pin: they inherit
Armbian's mainline-family default, which resolves to
`branch:linux-${KERNEL_MAJOR_MINOR}.y` — the rolling 6.18 stable branch. The
production/KASAN and forward-port/rewrite configs are deliberately kept in
step, so all local kernels track stable together and a KASAN trace still lines
up with the production kernel it is explaining.

The consequence is that the base moves between rebuilds. When a build has to be
reproducible, or directly comparable to an earlier one, pin it explicitly at the
wrapper:

```bash
ARMBIAN_KERNELBRANCH=commit:<sha> \
  bash kernel-drivers/scripts/build-kernel.sh rewrite-debug
```

`build-kernel.sh` passes `KERNELBRANCH` to `compile.sh` only when
`ARMBIAN_KERNELBRANCH` is non-empty; otherwise the flavor's config decides.

The mechanism is a plain Armbian userpatches config
(`userpatches/config-rock5b-debug-kernel.conf.sh`, or the
`config-rock5b-rewrite-debug-kernel.conf.sh` sibling for the rewrite flavor):

```bash
BOARD="rock-5b"  BRANCH="video-port-kasan"  RELEASE="resolute"   # its own slot
INSTALL_HEADERS="yes"
# no KERNELBRANCH: inherit branch:linux-${KERNEL_MAJOR_MINOR}.y (see §2)
KERNEL_BTF="yes"                # keep DWARF/BTF even if RAM looks tight
source ".../ysp-debug-instrumentation.conf.sh"  # defines the shared hook:
# custom_kernel_config__rock5b_hard_reboot_debug() { opts_y+=( ... ) }  # §3 below
```

plus a base config seeded from a running kernel: the first debug build of a slot
copies `/boot/config-$(uname -r)` to `userpatches/linux-rockchip64-<slot>.config`,
and later builds reuse that copy unless `RESEED_CONFIG=1` is set. It first stages the flavor's patch series, then invokes
`PREFER_DOCKER=yes ./compile.sh rock5b-debug-kernel kernel` (or the rewrite
config name) by default; output debs land in `armbian-build/output/debs/`. Set
`PREFER_DOCKER=no` only when the native caller can satisfy Armbian's root
relaunch. (Heavy build; the KASAN+lockdep kernel takes a long while on the
board itself.)

## 3. The debug config set — and what each piece catches

All applied via the `custom_kernel_config__…` hook (`opts_y+=` /
`opts_val[]`), so Armbian's own config stays untouched — same zero-edit
philosophy as [Armbian packaging guide](../../packaging/docs/armbian-packaging.md).

| Group | Options | Catches |
|-------|---------|---------|
| Persistent crash capture | `PSTORE`, `PSTORE_RAM`, `PSTORE_CONSOLE`, `PSTORE_PMSG`, `PSTORE_FTRACE`; `PSTORE_DEFAULT_KMSG_BYTES=262144` | dmesg/console/pmsg records preserved in RAM across a reboot (built-in so pstore exists before userspace; the ftrace frontend stays compiled but has no DT RAM zone) |
| Fail loudly, stay up on an oops | `SOFTLOCKUP_DETECTOR`, `HARDLOCKUP_DETECTOR`, `DETECT_HUNG_TASK` (timeout 60 s), `WQ_WATCHDOG`, `RCU_CPU_STALL_TIMEOUT=21`, `BOOTPARAM_HUNG_TASK_PANIC`, `BOOTPARAM_SOFTLOCKUP_PANIC` — **`PANIC_ON_OOPS` deliberately OFF** (`opts_n`) | hung tasks and soft lockups panic, because a stall during boot-time KUnit would otherwise leave no trace; with `panic_on_oops=0` a process-context oops prints its full trace and the board stays up for journald and pstore to capture it without ending the repro session |
| Readable traces | `KALLSYMS_ALL`, `STACKTRACE`, `FRAME_POINTER`, `GDB_SCRIPTS` | symbolized stacks in the pstore dump |
| Memory sanitizers | `KASAN` (`GENERIC`, `INLINE`, `VMALLOC`), `PAGE_OWNER`, `PAGE_POISONING`, `DEBUG_PAGEALLOC`, `PAGE_TABLE_CHECK`, `DMA_API_DEBUG(_SG)`, `DEBUG_SG`, `DEBUG_LIST`, `DEBUG_PLIST`, `DEBUG_NOTIFIERS` | UAF/OOB (the bsp-audit.md HIGH class), DMA mapping misuse (dma-buf import paths, how-the-drivers-work.md §6), corrupted lists |
| Object lifecycle | `DEBUG_OBJECTS`, `DEBUG_OBJECTS_FREE`, `DEBUG_OBJECTS_TIMERS`, `DEBUG_OBJECTS_WORK`, `DEBUG_OBJECTS_RCU_HEAD` | debug-object init/activate/free state checking on the async MPP worker tasks, workqueue items, timers, and RCU callbacks the rewrite recovery paths lean on — catches free-while-active and double-init that KASAN only sees after reuse |
| Fault injection | `FAULT_INJECTION`, `FAULT_INJECTION_DEBUG_FS`, `FAILSLAB`, `FAIL_PAGE_ALLOC`, `FAULT_INJECTION_USERCOPY`, `FUNCTION_ERROR_INJECTION` | scoped allocation/usercopy failure tests for rewrite parser/import/control unwind paths via `ioctl-fuzz-smoke.sh` `IOCTL_FUZZ_FAIL_NTH_MAX`, plus the broader recovery-matrix work in `rewrite-validation-plan.md` §4 |
| Locking diagnostics | `PROVE_LOCKING`, `LOCK_STAT`, `DEBUG_ATOMIC_SLEEP`, `DEBUG_PREEMPT`, `DEBUG_{SPINLOCK,MUTEXES,RT_MUTEXES,RWSEMS,IRQFLAGS}`, `DEBUG_WW_MUTEX_SLOWPATH` | lock-order inversions, sleep-in-atomic |
| DRM/GPU | `DRM_DEBUG_MM`, `DRM_DEBUG_MODESET_LOCK`, `DRM_PANIC` | Panthor/display path corruption |
| Explicitly **off** | `KFENCE`, `KCSAN`, `DEBUG_INFO_NONE/REDUCED` | KASAN is the one sanitizer; lighter/race-oriented ones conflict or add noise |

For a device-free preflight before building/installing this kernel,
[`../tests/rewrite-build-gate.sh`](../tests/rewrite-build-gate.sh) now has
`REWRITE_BUILD_PROFILES=memory` for KASAN/fault-injection/debug-object object
coverage and
`REWRITE_BUILD_PROFILES=race` for the separate KCSAN/lockdep object coverage.
Those profiles only prove the rewrite objects compile with the instrumentation;
booted runtime evidence still comes from this debug kernel plus the separate
KCSAN race kernel in [`rewrite-validation-plan.md`](./rewrite-validation-plan.md).

## 4. Configure ramoops diagnostics (+ persistent journal)

Ramoops needs a reserved-memory region the boot chain preserves. The measured
6.18.40-era kernels recovered at least ten records across warm reboots through
2026-07-29, including a full oops dump, so the setup below is a working crash-capture
channel within that tested boundary. The same window came back all-zero on the
6.18.38-era kernels. A later real kernel panic was also recovered after
`panic=10` rebooted the board, proving the direct panic path. Keep serial or
netconsole for complete hard locks, early failures, and power loss; the
maintained scope and pending kernel-generation A/B are in the
[boot-firmware retention guide](../../boot-firmware/docs/ramoops-retention.md).

The debug DTB package carries `/reserved-memory/ramoops@118000`: `reg = <0x0 0x118000 0x0
0xd0000>`, `no-map`, `record-size = 0x40000`, `console-size = 0x80000`,
`pmsg-size = 0x10000`, and `ecc-size = <16>`. Rockchip's pinned 6.1 BSP
(`develop-6.1@b4ef083dc0c3`, `rk3588-linux.dtsi`) reserves
`0x110000-0x1f0000` for ramoops, uses the first 32 KiB for its firmware boot
log, and starts a separate minidump slot at `0x1f0000`. The upstream node uses
`0x118000-0x1e8000`, deliberately excluding both vendor-only areas and leaving
the last 32 KiB unassigned. Linux RAM starts at `0x200000`. Upstream ramoops
does not support Rockchip's vendor-only `boot-log-size` property.

The old overlay at `0x4fe000000` was wrong: that top-of-DRAM range is rewritten
across an RK3588 reset. Its ten persistent-RAM zones consequently failed ECC
validation on every boot and `/sys/fs/pstore` stayed empty. The enable script
now verifies the fixed node in `/boot/dtb/rockchip/rk3588-rock-5b.dtb`, removes
the obsolete managed overlay and its `user_overlays=ramoops` selection, then
configures the remaining boot/sysctl policy:

- `extraargs` += `pstore.backend=ramoops pstore.kmsg_bytes=262144
  printk.always_kmsg_dump=1 panic=10`.
- `/etc/modules-load.d/ramoops.conf` (harmless with the built-in driver) and
  `/etc/sysctl.d/99-ramoops-panic-on-oops.conf` (`kernel.panic_on_oops=0` —
  debug builds keep the board up on a process-context oops so journald captures
  the live trace and the repro session survives).

Verify after reboot: `test -d /sys/module/ramoops`, `sysctl kernel.panic_on_oops`,
and `dmesg | grep -i 'ramoops\|pstore'`. To detect a recovered record, use
`journalctl -b -u systemd-pstore` and inspect `/var/lib/systemd/pstore/` as
root; `/sys/fs/pstore` is normally empty by login because the service has
already archived and erased its records.

> **Validation state (2026-07-28):** the replacement DTB and ramoops Linux
> configuration register correctly, and the 6.18.40-era kernels repeatedly
> recover records across warm reboot. A 2026-07-27 GRD-SG oops dump survived a
> later clean reboot, and a 2026-07-29 idle-task panic survived the configured
> `panic=10` reboot; both were archived by `systemd-pstore`. The earlier
> all-zero result remains valid only for the 6.18.38-era kernels, while the
> fixing change and same-day 6.18.38/6.18.40 A/B remain open.

**Persistent journal** (so the *previous boot's* userspace logs survive too):
point `/var/log/journal` at `/var/log.hdd/journal` (Armbian's zram log
layout otherwise discards it), set `Storage=persistent`, `SystemMaxUse=256M`,
`SystemMaxFileSize=64M`, `MaxRetentionSec=1month` in `journald.conf`, restart
`systemd-journald`, `journalctl --flush`. Then `journalctl -b -1` works after
a crash.

## 5. Install, hold, roll back

> ⚠️ **A debug kernel can outgrow the U-Boot load map and die with no output
> at all.** Stock RK3588 U-Boot leaves 127.0 MiB between `kernel_addr_r`
> (`0x00400000`) and `fdt_addr_r` (`0x08300000`). An arm64 `Image` reserves
> `image_size` bytes there — text **plus BSS**, which is much larger than the
> file — so a kernel past that gap zeroes the loaded device tree while clearing
> BSS and dies before console init: no HDMI, no serial, no ramoops, no journal
> boot entry. Measured 2026-07-24: the `P4052-C40aa-H7883` rewrite debug build
> (`image_size` 132.4 MiB) failed exactly this way, while the 2026-07-23
> `P3695` build (113.4 MiB) booted. Raise the addresses once with
> [`set-boot-load-addresses.sh`](../scripts/debug-kernel/set-boot-load-addresses.sh)
> (fdt → 192 MiB, scratch → 200 MiB, initrd → 208 MiB, giving the kernel
> 188 MiB); it only rewrites `/boot/boot.cmd` + `boot.scr`, and **no kernel,
> initrd, or DTB needs regenerating** — `uInitrd` carries load/entry `0`, the
> `Image` header sets the 2 MiB-anywhere placement flag, and DTBs hold no load
> address. `install-kernel.sh` now refuses an oversize image up front
> rather than letting you find out at the next reboot. The revert takes
> `kernel-revert.sh`'s target flags (`--auto` / `--device` / `--root`) and runs
> on a bare rescue image: `--apply` leaves both a copy of the script and a
> `boot.{cmd,scr}.stock-loadaddr` snapshot in the target `/boot`, so
> `sudo bash set-boot-load-addresses.sh --auto --revert` restores stock
> addresses from an SD-card rescue boot even with no `mkimage` installed.

**Install** (`install-kernel.sh` logic): back up the current
`/boot` kernel artifacts (`Image`, `vmlinuz-*`, `initrd.img-*`, `uInitrd-*`,
`System.map-*`, `config-*`, `dtb-*`) into a timestamped `boot-backups/<stamp>/`
dir, `dpkg -i` the image+dtb+headers debs that `PHASH=` names from
`armbian-build/output/debs/`, then **`apt-mark hold`**
`linux-{image,dtb,headers}-<slot>-rockchip64` (for example
`video-rewrite-kasan`) so an apt upgrade can't silently replace the debug kernel
mid-investigation.

**Restore stock** (`(restore recipe in debug-kernel/README.md)` logic):

1. The stock kernel is still installed beside the debug one. Point the `/boot`
   symlinks back with `kernel-revert.sh switch <release>`, and `apt-mark unhold` the
   debug packages if you want to remove them.
2. Only if the stock packages themselves are damaged:
   `apt-get install --allow-downgrades --reinstall` **image, dtb, AND headers
   together at the same pinned version**. Installing
   headers separately with `|| true` once let a leftover locally-built KASAN
   headers package shadow the stock ones and silently break every out-of-tree
   module build — the lockstep reinstall is the fix.
3. Run the ramoops disable script (§4 policy/obsolete-overlay removals).
4. **Verify header/kernel agreement**: diff the `CONFIG_KASAN`/
   `CONFIG_MODVERSIONS` lines of `/boot/config-$(uname -r)` vs
   `/lib/modules/$(uname -r)/build/.config`; if they differ, out-of-tree
   modules built against those headers will not load (§6).

## 6. The KASAN/vermagic uname-collision gotcha

> **2026-07-29 update:** largely historical. The per-slot BRANCHes already
> give every flavor its own `uname -r`, and `build-kernel.sh` now appends
> ` g<sha12>` of the `KERNEL_TREE` HEAD to the build timestamp — `uname -v`,
> via the always-on `ysp-build-stamp` extension — so successive builds
> *within* a slot are source-identified too; `rewrite-kunit-log-check.sh`'s
> identity gate parses it from there. (The release string cannot carry the
> sha: Armbian's deb packaging derives `${kernel_version_family}`
> independently as `${version}-${BRANCH}-${LINUXFAMILY}` and hard-fails on
> any `LOCALVERSION` divergence — measured 2026-07-30.) The collision below
> only applies to the legacy shared-slot era.

The debug kernel and the stock kernel share the same `uname -r`
(`6.18.35-current-rockchip64`), so they **collide** in `/lib/modules` and
`/usr/src`: whichever headers package was installed last is what DKMS and
manual module builds compile against, and a KASAN-instrumented `.ko` will not
load on the stock kernel (and vice versa). Canonical entry:
[gotchas](../../docs/gotchas.md) § Runtime ("KASAN/vermagic kernel-variant
collision"). Consequences here:

- After restoring stock, always run the §5 step-4 header check.
- Don't build the [`packaging/dkms/README.md`](../../packaging/dkms/README.md) package
  while debug headers are installed unless you intend to run it *on* the
  debug kernel.
- Moot for the combined `=y` kernel — nothing is built out-of-tree.

## 7. Reading a crash after reboot

Pstore mounts at `/sys/fs/pstore` (ramoops backend), but the stock
`systemd-pstore` service normally moves recovered records to
`/var/lib/systemd/pstore/` and erases the RAM zones before login. Read the boot
journal first, then the archive:

```bash
sudo journalctl -b -u systemd-pstore
sudo ls -l /var/lib/systemd/pstore
# dmesg-ramoops-*    ← the oops/panic kmsg dump (what you usually want)
# console-ramoops-0  ← last console output (PSTORE_CONSOLE)
# pmsg-ramoops-0     ← userspace-written records (PSTORE_PMSG)
sudo less /var/lib/systemd/pstore/dmesg-ramoops-0
```

If the service is disabled or has not run yet, copy records from
`/sys/fs/pstore` before removing them to re-arm the zones. With the normal
service, do not interpret that directory: its emptiness is expected and says
nothing about recovery. Pair the pstore record with `journalctl -b -1` (§4
persistent journal) for the userspace side of the timeline. With `GDB_SCRIPTS`
(§3) and BTF (§2) kept, addresses in the dump symbolize against the debug
build's `vmlinux` in the Armbian build tree.

## 8. Perf caveat — never benchmark under this kernel

KASAN-inline instruments every memory access; lockdep instruments every lock;
`DEBUG_PAGEALLOC`/`PAGE_OWNER` add per-page work. Codec throughput numbers on
this kernel are meaningless — the validated figures (720p encode ~359 fps
H.264 / ~297 fps H.265, transcode 17–42× realtime,
[`kernel-drivers/tests/README.md`](../tests/README.md) § Observed results) were measured on the
**non-debug combined kernel** ([kernel status](./forward-port-status.md)). The config's
own comment says it: this kernel is for reproducing the crash, not for daily
use. Capture the bug here; measure performance there.

## 9. Production/soak kernel notes — KFENCE, stale-memory hardening, perf comparability (W5 remaining)

The heavy debug kernel above is deliberately **not** where soak-only hardening
belongs. Two related but separate production/soak concerns are tracked here so
they are not lost when the debug kernel's config is copied:

| Concern | Where it belongs | Concrete options | Why not in the debug kernel |
|---|---|---|---|
| Low-rate UAF tripwire | **Production/soak kernel C** (the non-debug `rewrite` flavor when used for soak) | `KFENCE` (sampled, low overhead; interval tunable via `kfence.sample_interval`) | Conflicts with KASAN's shadow-memory instrumentation — §3 explicitly keeps `KFENCE` off beside `KASAN`. KFENCE supplements, not replaces, dedicated sanitizer passes; its sampled pool gives low detection probability per fault. |
| Stale-memory / usercopy hardening | **Soak kernel** (either a dedicated soak flavor or kernel C when soaking) | `INIT_ON_ALLOC_DEFAULT_ON=y`, `INIT_ON_FREE_DEFAULT_ON=y`, `HARDENED_USERCOPY=y` / `HARDENED_USERCOPY_DEFAULT_ON=y` | At review time (2026-08-25) the 6.18 worktree already had `INIT_ON_ALLOC_DEFAULT_ON=y` and `HARDENED_USERCOPY=y` / `HARDENED_USERCOPY_DEFAULT_ON=y`; only `INIT_ON_FREE_DEFAULT_ON` was unset. Verify the flavor's effective provenance before enabling — stock-Armbian-seeded configs may differ per flavor. |
| Perf comparability | **Gate, not a config** | If soak and performance share kernel C, any `INIT_ON_*` option added for soak **requires re-measured paired forward-port baselines under identical options**, or soak and perf split into separate kernels. The forward-port perf-ratio gate is meaningless across differing hardening options. | — |

Operator action at the next soak/production build is to verify the flavor's
effective `.config` provenance, enable the missing `INIT_ON_FREE_DEFAULT_ON`
(and `KFENCE` for soak) via the same `custom_kernel_config__…` hook or flavor
config that the debug kernel uses, and record the changed configs beside the
boot/validation results. The `rewrite-build-gate.sh` memory profile is **not**
where soak hardening belongs — it mirrors the debug kernel's object-lifecycle
family, not production/soak hardening.
