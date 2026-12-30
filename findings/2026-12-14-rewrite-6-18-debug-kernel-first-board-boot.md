# Rewrite 6.18 debug kernel boots on the board: all 263 KUnit cases pass with no sanitizer report

> Scope: clean-room rewrite drivers, `rewrite-debug` package `Pab4e-Cad24`
> (slot `video-rewrite-kasan-rockchip64`)
> Source: `linux-rock5b:rk3588-rewrite-6.18@c7aab336874b` on Linux 6.18.65
> (`4700e3adf3b2`), built as recorded in the
> [2026-11-30 build finding](2026-11-30-rewrite-6-18-debug-kernel-built-from-current-tip.md)
> Date: 2026-12-14
> Trust: MEASURED (boot log and kernel journal of one boot, about 20 minutes
> of idle uptime, no media workload)

## Result

This is the first time any kernel from the current rewrite tips booted on the
board. The KUnit suites had run on the board before, last on 2026-08-08, but not
with the fixtures repaired since then, which had run only under QEMU or KVM.

| Item | Value |
|------|-------|
| Running kernel | `6.18.65-video-rewrite-kasan-rockchip64 #1 SMP PREEMPT Mon, 30 Nov 2026 18:46:12 +0000 (gc7aab336874b)` |
| Installed packages | `linux-image`, `linux-headers`, `linux-dtb` `video-rewrite-kasan-rockchip64` `26.11.0-trunk`, held |
| `/boot/vmlinuz-6.18.65-video-rewrite-kasan-rockchip64` sha256 | `40e901ca7c8d925b8eff547ebc5d805ce0b7ac9966294f95a57bcf9f72ed7484` |
| Boot | 2026-12-14 19:54 local |
| `rk_mpp_rewrite` KUnit | pass 111, fail 0, skip 0 |
| `rockchip-rga-rewrite` KUnit | pass 152, fail 0, skip 0 |
| Taint | `262144` (TAINT_TEST only, set by KUnit) |
| `debug_locks` in `/proc/lockdep_stats` | `1` at about 24 minutes of uptime (lockdep still enabled) |
| `/sys/kernel/debug/kmemleak` | empty, read as root after a forced `scan` at about 34 minutes of uptime |

The KUnit pass ran before the initramfs, at 7.6–8.45 s, and did not wedge.
The suites' "quarantined after recovery failure", "IOMMU restore after
recovery reset failed" and "reg 172 points one past its mapping" lines are the
fault-injection cases' own messages; each sits beside an `ok` result.

Neither the boot log nor the kernel journal up to about 20 minutes of uptime
contains a `BUG:`, `WARNING:`, KASAN, UBSAN, refcount, lockdep, hung-task,
soft-lockup or RCU-stall report. It also has no "turning off the locking
correctness validator" line, and kmemleak printed no "new suspected memory
leaks" line after its scan thread started at 6.2 s.

Every rewrite hardware object bound:

- `rkvdec2` cores 0 and 1 (`hw_id 0x53813f05`, ccu-gated, soft-ccu), with the
  `rkvdec2-ccu` and 1 MiB RCB scratch per core
- `rkvenc2` cores 0 and 1 (`hw_id 0x50603312`) and the `rkvenc2-ccu`
- `av1dec` (`hw_id 0x80019000`)
- `rga3` cores 0 and 1 (3.0.76831) and `rga2` (3.2.63318)
- `/dev/mpp_service` (`rk3588-mpp-rewrite-0.2`) and `/dev/rga`
  (`rk3588-rga-rewrite-0.1`)

`/dev/mpp_service` logs `hw_support=0x00000000` because it registers at 4.82 s,
before the codec cores bind at 6.59–7.57 s. Whether the value seen later
through the ioctl is filled in was not checked.

The other boot noise comes from outside the rewrite drivers:
`rockchip-pm-domain` `-517` probe deferrals, `mmc0`/`mmc2` with no card,
`rockchip-drm` finding no CRTC at that point, and `rtc-hym8563` unable to read
the clock.

### Lockdep fired later, outside the rewrite drivers

At 52,695 s of uptime (about 10:32 PST on 2026-12-15, long after the
[conformance run](2026-12-14-rewrite-6-18-kasan-first-conformance-run.md)
ended) lockdep printed a possible circular locking dependency, so
`debug_locks` is 0 for the rest of this boot. Every frame in the captured
part is outside the rewrite drivers. The new edge, `#0`, takes the clock
framework's `prepare_lock` from the cpufreq `ondemand` worker:
`od_dbs_update` → `dev_pm_opp_set_rate` → `regulator_set_voltage` →
`rk8xx_is_enabled_wmsk_regmap` → `rk806_spi_bus_read` → SPI runtime resume →
`rockchip_spi_runtime_resume` → `clk_prepare`. The recorded chain includes
`fs_reclaim` (`#1`, taken under `clk_notifier_register` in `dw8250_probe`) and
an SPI-controller registration from `rockchip_sfc_probe`. The report's header
and the first lock in the cycle were cut off by the `grep -B70` capture, so
the exact cycle is not recorded.

## Boundary

- Idle boot only. No decode, encode or RGA job was submitted, so this closes
  the board-KUnit step of the
  [first-execution gate](2026-11-23-rewrite-kunit-first-execution-fixture-repair-and-case-audit.md#verification-gate)
  and nothing after it.
- One boot. The captured `dmesg` ends at 78 s; the 20-minute figure comes
  from the kernel journal.
- Lockdep is off from 52,695 s onwards, so nothing run later in this boot,
  including the 2026-12-15 rotation trace, has lockdep coverage. A fresh
  boot is needed for any lockdep-covered gate. Whether the stock or
  forward-port kernels hit the same cycle is unknown, because neither enables
  lockdep.

## Next gate

Under this same boot, or a fresh one: read the vdec and RGA3 MMU
registers after a reset pulse and after the new restore, and run the
reset-contention, close/`RESET_SESSION`-under-load and suspend-with-async-RGA
gates from the
[2026-11-22 review](2026-11-22-rewrite-6-18-64-7-4-rc3-rebase-and-driver-review.md#boundary).
Re-check the sanitizer state after each of them.
