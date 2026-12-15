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
board, and the first time the rewrite KUnit suites ran on hardware rather than
under QEMU or KVM.

| Item | Value |
|------|-------|
| Running kernel | `6.18.65-video-rewrite-kasan-rockchip64 #1 SMP PREEMPT Mon, 30 Nov 2026 18:46:12 +0000 (gc7aab336874b)` |
| Installed packages | `linux-image`, `linux-headers`, `linux-dtb` `video-rewrite-kasan-rockchip64` `26.11.0-trunk`, held |
| `/boot/vmlinuz-6.18.65-video-rewrite-kasan-rockchip64` sha256 | `40e901ca7c8d925b8eff547ebc5d805ce0b7ac9966294f95a57bcf9f72ed7484` |
| Boot | 2026-12-14 19:54 local |
| `rk_mpp_rewrite` KUnit | pass 111, fail 0, skip 0 |
| `rockchip-rga-rewrite` KUnit | pass 152, fail 0, skip 0 |
| Taint | `262144` (TAINT_TEST only, set by KUnit) |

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

## Boundary

- Idle boot only. No decode, encode or RGA job was submitted, so this closes
  the board-KUnit step of the
  [first-execution gate](2026-11-23-rewrite-kunit-first-execution-fixture-repair-and-case-audit.md#verification-gate)
  and nothing after it.
- Lockdep's end state is inferred from the absence of a disable message.
  `debug_locks` was not read, because `/proc/lockdep_stats` needs root.
- kmemleak's result is inferred from the absence of a leak message in the
  journal. `/sys/kernel/debug/kmemleak` was not read, because it needs root.
- One boot. The captured `dmesg` ends at 78 s; the 20-minute figure comes
  from the kernel journal.

## Next gate

Under this same boot, or a fresh one: read `debug_locks` and
`/sys/kernel/debug/kmemleak` as root, then read the vdec and RGA3 MMU
registers after a reset pulse and after the new restore, and run the
reset-contention, close/`RESET_SESSION`-under-load and suspend-with-async-RGA
gates from the
[2026-11-22 review](2026-11-22-rewrite-6-18-64-7-4-rc3-rebase-and-driver-review.md#boundary).
Re-check the sanitizer state after each of them.
