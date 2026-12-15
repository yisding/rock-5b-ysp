# Rewrite 6.18 tip builds as a KASAN/lockdep debug package; not installed

> Scope: clean-room rewrite drivers, local `rewrite-debug` flavor of
> `build-kernel.sh` (slot `video-rewrite-kasan-rockchip64`)
> Source: `linux-rock5b:rk3588-rewrite-6.18@c7aab336874b`, compiled on Linux
> 6.18.65 (`4700e3adf3b2`) with Armbian `dff8ebe2`
> Date: 2026-11-30
> Trust: MEASURED for the build and the package contents. Nothing was
> installed or booted, so this is no evidence about runtime behaviour.

## Result

The current 6.18 rewrite tip now exists as an installable debug package. It is
the first package of any kind built from a tip that contains Phases 2–5, the
boundary follow-up, the twenty review fixes and the repaired KUnit fixtures.

| Item | Value |
|------|-------|
| Build hash | `Pab4e-Cad24` |
| Release string | `6.18.65-video-rewrite-kasan-rockchip64` |
| Embedded version | `#… SMP PREEMPT Mon, 30 Nov 2026 18:46:12 +0000 (gc7aab336874b)` |
| Compiler | `aarch64-linux-gnu-gcc (Debian 14.2.0-19) 14.2.0` |
| Packaged config sha256 | `3c2ae5e6544369b790f4be4e92d83ec352eed90ff33b7a1d74c4dd5f98e71abd` |
| `linux-image` deb sha256 | `8d943d6be4089d482d042e7a7937b0af3c873c4ce073fb5fd58dc4c81c9202d6` |
| Wall time | 151 minutes |

The packaged config has `ROCKCHIP_MPP_REWRITE`, `ROCKCHIP_RGA_REWRITE` and both
`*_KUNIT_TEST` options built in, with `KUNIT`, `KASAN`, `PROVE_LOCKING` and
`DEBUG_KMEMLEAK` on. The vendor `ROCKCHIP_MPP_SERVICE` and `ROCKCHIP_MULTI_RGA`
are off, and `PROVE_RAW_LOCK_NESTING` is off as the debug fragment intends.
The script's own packaged-config check passed.

### Only 6.18.65 fits Armbian `dff8ebe2`

The build needed three attempts. The first two failed in Armbian's own patch
archive within about a minute, before any compile, and neither involved a
rewrite patch.

| Compiled base | Outcome |
|---------------|---------|
| rolling `linux-6.18.y`, then 6.18.66 | `general-can-1-skb-make-echo-skb-freeing-safe-in-any-IRQ-contex` does not apply: 6.18.66 carries it as `ebba0fe55fe3`. |
| `v6.18.64` (`fd7cfd39c885`) | `rk3588-1301-drm-dw-hdmi-qp-HDMI-2.0-scrambling` does not apply: it needs `dw_hdmi_qp` changes that arrived in 6.18.65. |
| `v6.18.65` (`4700e3adf3b2`) | All patches applied; build succeeded. |

The base was pinned with `ARMBIAN_KERNELBRANCH=commit:<sha>`. The rewrite
series is still cut from `v6.18.64..HEAD`, so this kernel is the rewrite tip's
patches on a base one stable release newer than the tree they were rebased and
KVM-tested on. The booted forward-port kernel is on the same 6.18.65 base.

The built source does include Armbian's CAN echo-skb patch. `build-kernel.sh`
gained that patch in its disable list later the same day for the forward-port
6.18.66 cut ([W01](../status.md#watch-w01)). A rewrite build repeated today on
a pinned 6.18.65 would therefore lack that change, which neither 6.18.65 nor
the disabled patch would supply.

### The rewrite worktree is back at its documented path

The build first had to be pointed at
`../rock-5b/build/rewrite-update-20261122/linux-6.18` with `KERNEL_TREE=`,
because the `rk3588-rewrite-6.18` worktree had been left there by the
2026-11-22 rebase. Eight scripts and the build map default to
`../rock-5b/kernel/linux-6.18-rkvenc`. After the build the worktree was moved
back to that path with `git worktree move`, so the defaults work again.

## Boundary

- Not installed and not booted at the time of this build. On 2026-12-14 the
  package was installed and booted, and all 263 KUnit cases passed on the
  board; see the
  [first board boot finding](2026-12-14-rewrite-6-18-debug-kernel-first-board-boot.md).
- This is a local debug package. No PPA composite exists for either tip, and
  nothing was built for the mainline tip.
- The debs are in the disposable Armbian output directory,
  `../rock-5b/build/kernel/rock5b-kernel-build/armbian-build/output/debs/`,
  and can be pruned.
- Whether ccache was used is not established. Armbian printed
  `USE_CCACHE / PRIVATE_CCACHE are ignored … use ENABLE_EXTENSIONS=ccache`,
  and `build-kernel.sh` still passes `USE_CCACHE=yes`. The 151-minute wall
  time is consistent with an uncached build but does not prove it, since the
  compiler also changed from GCC 13.3 to 14.2.
- The compiler change means this build is not comparable object-for-object
  with earlier `Cad24` builds.

## Verification gate

Install by hash after the recovery preparation in
[`install.md`](../install.md) §3:

```bash
sudo RECOVERY_READY=1 PHASH='Pab4e-Cad24' \
    bash kernel-drivers/scripts/install-kernel.sh
```

Then boot it and require all 263 KUnit cases with a fatal-free interval and
lockdep still enabled at the end, as the
[first-execution gate](2026-11-23-rewrite-kunit-first-execution-fixture-repair-and-case-audit.md#verification-gate)
states. KUnit runs before the initramfs, so set up crash capture first; a
wedge there leaves no HDMI, journal or ramoops trace.
