# How the rewrite drivers use KUnit

The rewrite drivers have KUnit cases for logic that needs no RK3588 hardware:
parsing, bounds, choice of a core, register images, state changes, and every way for
a job to end. They run when a kernel with the suites boots, in a virtual machine or
on the board.

A run counts only if both of these hold:

- every case that the [manifest](../tests/rewrite-kunit-manifest.tsv) names has run
  and passed, in order, and nothing else ran;
- the kernel log of the same interval has no sanitizer report, warning, lockdep
  report, reference-count error or IOMMU fault.

Passing cases alone are not enough: a case can say `ok` after it provoked a KASAN
report.

```mermaid
flowchart LR
  source["*_kunit.c beside<br/>the file it tests"] --> manifest["Generated manifest:<br/>suite and case"]
  source --> guest["KVM guest<br/>seconds, no board"]
  source --> package["rewrite-debug<br/>package"]
  package --> boot["Boot on the board<br/>KASAN + lockdep"]
  boot --> ktap["Results in debugfs"]
  boot --> log["Kernel log of<br/>the interval"]
  manifest --> guest
  manifest --> gate["rewrite-kunit-log-check.sh"]
  ktap --> gate
  log --> gate
  gate --> evidence["Report with kernel,<br/>source and package"]
```

Where KUnit stands among the other tests is in the
[guide, chapter 5](rewrite-driver-architecture/05-observability-and-testing.md)
and in the [validation plan](rewrite-validation-plan.md).

## Where the tests are

A test file stands beside the file it tests: `mpp_sched_kunit.c` beside
`mpp_sched.c`. Each has one suite, named after the driver and the area:
`rk_mpp_rewrite_sched`, `rk_rga_rewrite_rga2_emit`. `rga_workloads_kunit.c` is the
exception: it holds whole requests as FFmpeg, GStreamer, librga and a display server
send them.

| Driver | Test files | Shared builders | Kconfig symbol |
|---|---|---|---|
| MPP | `mpp-rewrite/*_kunit.c` | `mpp_fixtures_kunit.[ch]` | `CONFIG_ROCKCHIP_MPP_REWRITE_KUNIT_TEST` |
| RGA | `rga-rewrite/*_kunit.c` | `rga_kunit.[ch]` | `CONFIG_ROCKCHIP_RGA_REWRITE_KUNIT_TEST` |

The list of cases is the manifest. It is generated and never edited:

```bash
python3 kernel-drivers/tests/rewrite-kunit-manifest.py TREE            # compare
python3 kernel-drivers/tests/rewrite-kunit-manifest.py --update TREE   # write
```

The driver has no test hook in its control flow. A `static` function that a test
calls is marked `VISIBLE_IF_KUNIT`: it is `static` in a build without tests. A few
functions that move hardware, such as those for the reset lines, let a test replace
them (`KUNIT_STATIC_STUB_REDIRECT`), which is nothing in a build without KUnit.

Both symbols need their driver built in and default to `n`, also with
`KUNIT_ALL_TESTS=y`. A kernel for evidence needs:

```text
CONFIG_KUNIT=y
CONFIG_KUNIT_DEBUGFS=y
CONFIG_KUNIT_DEFAULT_ENABLED=y
CONFIG_KUNIT_AUTORUN_ENABLED=y
CONFIG_ROCKCHIP_MPP_REWRITE=y
CONFIG_ROCKCHIP_MPP_REWRITE_KUNIT_TEST=y
CONFIG_ROCKCHIP_RGA_REWRITE=y
CONFIG_ROCKCHIP_RGA_REWRITE_KUNIT_TEST=y
```

The vendor drivers own the same device nodes, so `ROCKCHIP_MPP_SERVICE`,
`ROCKCHIP_MULTI_RGA` and `VIDEO_ROCKCHIP_RGA` must be off. If one of them is on, the
rewrite is configured off, its directory builds nothing, and `make` still succeeds. A
claim that something compiled therefore needs the resolved symbols.

KUnit runs after all drivers have been probed and before the initramfs. The suites
use services, sessions and cores of their own and never touch the live driver.

## Rules for fixtures

A fake object must have what the driver would have set up before it calls the
function under test.

- **Use the builders.** An MPP core comes from `rk_mpp_kunit_alloc_hw()` or
  `rk_mpp_kunit_hw_init()`, a session from `rk_mpp_kunit_alloc_session()`, a job from
  `rk_mpp_kunit_alloc_job()`; the RGA builders are in `rga_kunit.h`. They call the
  init functions of the driver (`rk_mpp_hw_state_init()` and others). So a new member
  is set up in every test, and the locks have the driver's lockdep classes: a wrong
  order in a test is reported.
- **Register the cleanup when you take the resource**, before the first assertion
  that can end the test. This holds for memory, file descriptors, files, fences,
  devices, timers and work items, and for objects linked into a list.
- **Keep objects with work items off the stack**, or use the `ONSTACK` variants with
  their destroy call.
- **Say how a fake core stops.** A core without reset lines cannot prove that it
  stopped. A test that wants a good or a failed stop has to ask for it.
- **When a test fails after a change of the driver, find out which one is right.** Do
  not weaken a check in the driver to keep an old test green.

A warning in the log is a failed run even if every case says `ok`. The first full run
on the board, in July 2026, taught this: incomplete fixtures and real driver defects
together produced crashes and warnings in cases that partly reported success
([causes](../../findings/2026-07-26-rewrite-kunit-failure-root-causes.md)). The kernel
prints some reports only a few times per boot, so repair the first ones and run again.

## Build and boot path

The device-free gate builds committed source exported with `git archive`, so
generated files or stale objects in a developer worktree cannot conceal a
failure:

```bash
REWRITE_BUILD_PROFILES='normal test-disabled memory race' JOBS=8 \
  bash kernel-drivers/tests/rewrite-build-gate.sh all

REWRITE_BUILD_PROFILES=test-disabled VERIFY_ABI_STATIC_ASSERT=1 JOBS=8 \
  bash kernel-drivers/tests/rewrite-build-gate.sh all
```

The profiles build both driver directories, the Rockchip IOMMU provider and the Rock 5B
device tree. Before that, `all` checks that both kernel lines carry the same drivers,
runs the [layering check](../tests/rewrite-layering-check.py), and compares the cases
with the manifest.

| Profile | What it adds |
|---|---|
| `normal` | Warnings are errors; every file of a driver is built; nothing is left undefined. |
| `test-disabled` | A kernel without KUnit: the driver needs no test code, and no file uses a function that is visible only to tests. With `VERIFY_ABI_STATIC_ASSERT=1` it also proves that a changed ABI constant breaks the build. |
| `memory` | KASAN and fault injection, compiled only. |
| `race` | KCSAN and lockdep, compiled only. |
| `sparse` | The static checker, on the 6.18 line. |
| `kunit-run` | Runs the suites in the KVM guest described below. |

Only `kunit-run` runs anything. The default is `normal kunit-run`, so a default run needs
QEMU and access to `/dev/kvm`.

Build the bootable KASAN/lockdep flavor with:

```bash
ARMBIAN_USE_CCACHE=yes \
  bash kernel-drivers/scripts/build-kernel.sh rewrite-debug
```

The flavor configuration in
[`config-rock5b-rewrite-debug-kernel.conf.sh`](../scripts/debug-kernel/config-rock5b-rewrite-debug-kernel.conf.sh)
forces both drivers and suites built-in. Install and recover through the
[debug-kernel runbook](debug-kernel.md), then verify the booted release and
configuration through the
[kernel validation runbook](kernel-validation-runbook.md).

## Executing the suites in a KVM guest

[`rewrite-kunit-qemu.sh`](../tests/rewrite-kunit-qemu.sh) executes the suites
in a virtual arm64 `virt` machine. It needs no package, no reboot of the
board, and no root:

```bash
bash kernel-drivers/tests/rewrite-kunit-qemu.sh <kernel-tree>
KUNIT_QEMU_KASAN=1 \
  bash kernel-drivers/tests/rewrite-kunit-qemu.sh <kernel-tree>
KUNIT_QEMU_RAW_NESTING=1 \
  bash kernel-drivers/tests/rewrite-kunit-qemu.sh <kernel-tree>
bash kernel-drivers/tests/rewrite-kunit-qemu.sh --install-qemu
```

The script exports the committed `HEAD` of `<kernel-tree>` into a scratch
source tree, gives that tree's own `tools/testing/kunit/kunit.py` a minimal
kunitconfig, builds the kernel out of tree, and boots it under QEMU with KVM.
The configuration selects both rewrite drivers with their suites, the Rockchip
and VSI IOMMU providers, `PROVE_LOCKING`, `DEBUG_ATOMIC_SLEEP`,
`DEBUG_OBJECTS` with work, timer, and free tracking, and `DEBUG_LIST`, and
leaves the vendor MPP/RGA drivers off. Further arguments go to `kunit.py`: a
glob for the suites or cases to run, or one of its options. Without a glob the
script compares the cases that ran with those that the source registers.

- **Source.** `<kernel-tree>` is a git checkout of a rewrite line. What runs
  is its committed `HEAD`: uncommitted changes are ignored and the checkout is
  not touched. The export uses a private index and a persistent scratch tree,
  so an unchanged file keeps its timestamp and the rebuild is incremental. A
  checkout that holds in-tree build output needs no manual export.
- **Acceleration.** `KUNIT_QEMU_ACCEL` is `kvm` (default) or `tcg`. `kvm`
  needs read/write access to `/dev/kvm` (membership of the `kvm` group) and
  fails rather than fall back: `kunit.py` lists KVM first and falls back
  silently, so the script also fails when the console lacks
  `KVM: hypervisor services detected`. `tcg` is software emulation.
- **CPU pinning.** Under `kvm` the guest is pinned to the host's
  largest-capacity CPU cluster, the four Cortex-A76 cores (host CPUs 4–7) on
  this board, and gets one guest CPU per pinned core. KVM does not support a
  guest CPU migrating between unlike cores of a big.LITTLE SoC, so the pin is
  not optional here. Only the guest is pinned; the kernel builds on every
  core. `KUNIT_QEMU_SMP` overrides the guest CPU count, which is 2 under
  `tcg`.
- **Lockdep configuration.** By default the script builds the way the debug
  kernel does: it applies the same
  [locknest prompt patch](../patches/debug-kernel/0002-lockdep-make-PROVE_RAW_LOCK_NESTING-prompt-uncondit.patch)
  to the exported tree and turns `PROVE_RAW_LOCK_NESTING` off, so lockdep
  stays alive for the whole run and a pass means lockdep saw every case.
  `KUNIT_QEMU_RAW_NESTING=1` leaves the checker on; that is the mode the
  [minimal hard-IRQ plan](rewrite-minimal-hard-irq-plan.md) uses for its exit
  gates.
- **KASAN.** `KUNIT_QEMU_KASAN=1` adds generic KASAN as a separate, slower
  build.
- **QEMU.** `qemu-system-aarch64` is taken from `PATH`, or from the unpacked
  copy under `KUNIT_QEMU_ROOT` (default
  `../rock-5b/build/qemu-userland/root`). `--install-qemu` creates that copy
  without root: it downloads the distribution packages with `apt download`
  and unpacks them with `dpkg -x`.
- **Output.** Everything goes to `KUNIT_QEMU_BUILD_DIR`, by default
  `../rock-5b/build/rewrite-kunit-qemu/<label>`, where the label is
  `KUNIT_QEMU_LABEL` or the branch name. The exported source, one output
  directory per instrumentation variant, and the console log
  (`console-nest<0|1>-kasan<0|1>.log`) live there. The compiler cache is the
  shared `~/Code/.ccache`.
- **Exit status.** `0` when every case passes and the console is quiet; `1`
  when a case fails, or a case that the source registers did not run; `kunit.py`'s status when the
  build or boot fails; `3` when every case passes but the
  console holds a kernel warning, lockdep report, or sanitizer report; `4`
  when lockdep was turned off during the run.

The build gate's `kunit-run` profile calls this script with its defaults; see
[Build and boot path](#build-and-boot-path). Do not run two instances for the
same branch at once: they share one exported source tree.

A clean run shows that every registered case passes on that source and that
the console stays quiet under the selected instrumentation, with lockdep
still enabled at the end. KVM adds speed and real concurrency on four cores
and nothing else: it is still a `virt` machine, not the board, and a clean
run does not satisfy the compound gate:

- no RK3588 device, interrupt, or IOMMU exists on the `virt` machine, so the
  production services the suites must coexist with on the board are absent,
  and the cases touch only their own fixtures;
- the kernel is not the `rewrite-debug` package and does not carry its full
  instrumentation set; in particular the script has no kmemleak mode, and the
  2026-11-23 kmemleak verdict came from a separate untracked init on the
  KASAN kernel;
- its console scan is a short fixed pattern list, not `SUITE_DMESG_FATAL_RE`;
  and
- nothing binds the result to an installed package or a board boot interval.

Use it to find fixture failures before spending a package build and a board
boot on them. The compound boot gate below is still required.

## Reading the boot result

With debugfs mounted, KUnit exposes the most recent result for each suite:

```text
/sys/kernel/debug/kunit/rk_mpp_rewrite_<area>/results
/sys/kernel/debug/kunit/rk_rga_rewrite_<area>/results
```

These are generated debugfs files. They commonly report a size of zero through
`stat` while returning complete KTAP when read. Test readability with `-r` or
read the file directly; do not use `-s` as a presence check.

The YSP parser encodes the exact pass contract:

```bash
sudo bash kernel-drivers/tests/rewrite-kunit-log-check.sh
```

For each suite of the manifest it requires:

| Field | Required value |
|-------|----------------|
| Inner KTAP plan | exactly the number of cases in the manifest |
| Observed case results | exactly the planned count |
| Failed cases | 0 |
| Skipped cases | 0 |
| Suite summary | `ok` |
| Ordered names | exactly the case list `rewrite-kunit-manifest.tsv` names, in that order; a mismatch is reported as added/missing case names |
| Other suites of these drivers | none |
| Source identity | 12–40 digit commit, embedded as `-g<commit>` in `uname -r` or ` g<commit>` in `uname -v`; for a PPA kernel, the commit pinned for the installed package version (below) |
| Configuration | SHA-256 of the booted kernel config |
| Package | installed image package name and version |

The checker extracts the complete boot KUnit interval beginning at the outer
KTAP header, through the result of the last suite that the plan announces. It scans that interval through
`SUITE_DMESG_FATAL_RE` from
[`suite-common.sh`](../tests/suite-common.sh). When the booted config has
lockdep, KASAN or KCSAN, it also requires `debug_locks` in `/proc/lockdep_stats`
to remain `1`. Missing/incomplete log access, a fatal match, or disabled lockdep
fails the compound gate even when every KTAP assertion reports `ok`. A release
configuration has no lockdep; the report then says `lockdep_state unavailable`,
and the result says nothing about locking. The expression remains shared so new
sanitizer and Rockchip IOMMU fault signatures cannot drift between suites.

A PPA kernel has no commit in `uname`, and every alpha has the same release and
build timestamp. For those the checker reads the composite commit that
[`build-source-packages.sh`](../../packaging/ppa/build-source-packages.sh) pins for
the installed package version, and requires the running kernel's build notes
(`/sys/kernel/notes`) to appear in `/boot/vmlinuz-$(uname -r)`. An upgraded package
that has not been booted fails. If the pins have moved past the installed version,
point `KUNIT_PACKAGE_PINS` at that script from the commit that pinned it.

The checker and the manifest belong to one version of the drivers. For an older kernel,
use the checkout of this repository that pinned it: before the split there were two suites
with other names.

## Capture a reproducible result

Run these commands from the YSP repository after booting the rewrite debug
kernel. Evidence belongs in the external conformance workspace, not in Git:

```bash
run_id=$(date -u +%Y%m%dT%H%M%SZ)
evidence="../rock-5b/build/rockchip-conformance/logs/rewrite/$run_id-kunit"
mkdir -p "$evidence"

uname -a > "$evidence/uname.txt"
sudo cp "/boot/config-$(uname -r)" "$evidence/config"
for suite in $(sudo ls /sys/kernel/debug/kunit | grep -E '^rk_(mpp|rga)_rewrite_'); do
  sudo cat "/sys/kernel/debug/kunit/$suite/results" > "$evidence/$suite.ktap"
done

package_name=$(dpkg-query -S "/boot/vmlinuz-$(uname -r)" |
  awk -F ': ' 'NR == 1 { print $1 }')
package_id=$(dpkg-query -W -f='${Package}=${Version}' "$package_name")
sudo env \
  KUNIT_SOURCE_COMMIT=<commit of the driver source> \
  KUNIT_EXPECTED_SOURCE_COMMIT=<commit you meant to test> \
  KUNIT_CONFIG_FILE="$PWD/$evidence/config" \
  KUNIT_PACKAGE_ID="$package_id" \
  KUNIT_REPORT="$PWD/$evidence/result.tsv" \
  bash kernel-drivers/tests/rewrite-kunit-log-check.sh
```

The checker derives `result-journal.txt`, `result-fatal.txt`, and
`result-dmesg-scan.tsv` beside `result.tsv`. Retain those files with the exact
KTAP, configuration, and boot identity. `KUNIT_DMESG_SOURCE` can point at a
previously captured complete kernel journal for offline parsing; normal
qualification reads the live boot ring. `KUNIT_REQUIRE_LOCKDEP=0`
exists only for sanitizer kernels built without lockdep and is not a
qualification setting; a release configuration needs no override.
[`rewrite-evidence-audit.sh`](../tests/rewrite-evidence-audit.sh) still requires live
lockdep and a commit in `uname`, so it rejects PPA kernels.

[`run-conformance.sh`](../tests/run-conformance.sh) enables the
KUnit checker by default for rewrite profiles and writes a
`<RUN_ID>-kunit.tsv` report plus the correlated journal/fatal/scan artifacts
before moving on to ABI, MPP, librga, GStreamer, FFmpeg, comparator, counter,
and per-suite dmesg gates.

## Do not rerun on a live system for evidence

A suite that runs again later has no complete log interval, and its result cannot be tied
to one boot. Use a fresh boot.

## What a green run proves

It proves that the running kernel executed every registered case, that all assertions
held, and that the kernel reported nothing meanwhile. That is good evidence for parsing
and validation, formats and register images, scheduling, timeouts, faults, aborts and
recovery decisions, and for lists, references, imports and fences in the cases that were
modeled.

It does not prove:

- probe, clocks, power domains, registers, interrupts, DMA or the IOMMU;
- correct pixels, bitstreams or decoded pictures;
- that every program or every core works;
- speed, long runs or heat;
- safety in races and with fault timing that nobody modeled.

Those need the tests on the board, listed in the [validation guide](validation-index.md)
and in the [conformance procedure](../tests/conformance.md).

## History

The dated findings hold the results of single runs. Four are worth knowing:

- [2026-07-26](../../findings/2026-07-26-rewrite-kunit-failure-root-causes.md): the first
  full boot, and why passing cases were not enough.
- [2026-11-23](../../findings/2026-11-23-rewrite-kunit-first-execution-fixture-repair-and-case-audit.md):
  the suites had fallen behind the drivers, because nobody had run them for months.
- [2026-11-24](../../findings/2026-11-24-rewrite-kunit-kvm-gate-and-shared-hw-fixture-constructor.md):
  since then a KVM guest runs them for every change.
- [2026-12-29](../../findings/2026-12-29-rewrite-drivers-split-and-refactored.md): the tests
  moved into files beside the driver files, and planted faults showed what they notice.
