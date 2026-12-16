# Rewrite 6.18 tip with the librga clip fix builds as a KASAN debug package on Linux 6.18.68; not installed

> Scope: clean-room rewrite drivers, local `rewrite-debug` flavor of
> `build-kernel.sh` (slot `video-rewrite-kasan-rockchip64`)
> Source: `linux-rock5b:rk3588-rewrite-6.18@78374112cfe3`, compiled on Linux
> 6.18.68 (`a3c82e3f4eda`) with Armbian `bb94f01e`
> Date: 2026-12-16
> Trust: MEASURED for the build and the package contents. Nothing was
> installed or booted, so this is no evidence about runtime behaviour.

> **Gate run 2026-12-16:** installed and booted the same day. KUnit passed
> 111 + 153 on the board. The conformance run fixed the librga rotate and fill
> demos, but GStreamer, FFmpeg and the librga smoke test still failed their
> raw-fd rotates, this time in a different preflight check; see the
> [direct-fd preflight finding](2026-12-16-rewrite-rga-direct-fd-preflight-rejected-preswapped-rotate.md).

## Result

The 6.18 rewrite tip that carries the librga clip-window fix now exists as an
installable debug package. It replaces `Pab4e-Cad24`, the 6.18.65 build of
`c7aab336874b` whose
[conformance run](2026-12-14-rewrite-6-18-kasan-first-conformance-run.md)
failed every RGA rotation and rectangle fill. The fix and its cause are in the
[clip-gate finding](2026-12-15-rewrite-rga-clip-gate-rejected-librga-rotate-and-fill.md).

| Item | Value |
|------|-------|
| Build hash | `P6376-Cad24` |
| Release string | `6.18.68-video-rewrite-kasan-rockchip64` |
| Embedded version | `# SMP PREEMPT Wed, 16 Dec 2026 14:50:14 +0000 (g78374112cfe3)` |
| Compiler | `aarch64-linux-gnu-gcc (Debian 14.2.0-19) 14.2.0` |
| Package version | `27.02.0-trunk` (Armbian re-version of `6.18.68-Sa3c8-D37c2-P6376-Cad24-He121-HK01ba-Vc222-Bb2d8-R448a`) |
| Packaged config sha256 | `2d818319c43922675c815d7b6de67a88061918a3f47c3f4229fbd35f2d70a77e` |
| `linux-image` deb sha256 | `854df91b3b0aa5718bf7d98dee70c49e21b48363db1a9a9a9b959fe4144ab225` |
| Wall time | 130.5 minutes (Armbian `Runtime`) |

The packaged config has `ROCKCHIP_MPP_REWRITE`, `ROCKCHIP_RGA_REWRITE` and
both `*_KUNIT_TEST` options built in, with `KUNIT`, `KASAN`, `PROVE_LOCKING`
and `DEBUG_KMEMLEAK` on. The vendor `ROCKCHIP_MPP_SERVICE` and
`ROCKCHIP_MULTI_RGA` are off, and `PROVE_RAW_LOCK_NESTING` is off. The
script's own packaged-config check passed. The KUnit case for the fix,
`rk_rga_librga_clip_forms_kunit`, is in the image's `System.map`.

The config class `Cad24` is unchanged. Against `Pab4e-Cad24` the packaged
config gains only what the newer stable base brings:
`ARM64_ERRATUM_2738461`, `ARM64_WORKAROUND_BROKEN_AMU_CORECNT`, and two unset
NVMe auth options.

### The compiled base now matches the rebased tree

The 2026-11-30 build had to compile the rewrite patches on 6.18.65, one stable
release newer than the 6.18.64 tree they were rebased and KVM-tested on,
because Armbian `dff8ebe2` only fitted 6.18.65. This build has no such gap.
The patch base resolved automatically to `v6.18.68` (`a3c82e3f4eda`), and the
compiled base was pinned to the same commit with
`ARMBIAN_KERNELBRANCH=commit:a3c82e3f4eda…`. Every rewrite patch and every
enabled Armbian core patch applied on the first attempt. The 6.18.68
forward-port PPA cut used the same Armbian `bb94f01e`.

## Evidence and reproduction

- **Exercise:**
  `ARMBIAN_KERNELBRANCH=commit:a3c82e3f4eda6662daba4bc5b67b4078cc76aa60 bash kernel-drivers/scripts/build-kernel.sh rewrite-debug`
  from the clean `rk3588-rewrite-6.18` worktree at
  `../rock-5b/kernel/linux-6.18-rkvenc`, exit 0, 06:48–09:00 PST.
- **Pass/fail signal:** Armbian's `Kernel build finished`, the script's
  packaged-config check and `STEP 6` results; the config and release string
  above were read back from the image deb.
- **Artifacts:** the four debs in
  `../rock-5b/build/kernel/rock5b-kernel-build/armbian-build/output/debs/`
  (disposable).

## Boundary

- Not installed and not booted. It is the same rewrite source the KVM guest
  ran 111 + 153 KUnit cases on, but no board result exists for it yet.
- The build ran alongside the forward-port conformance run and loops on the
  same board, so its wall time is not a clean measure. Whether ccache served
  any of it is not established, as in the previous build.
- A local debug package only. No PPA composite exists for this tip.

## Verification gate

Install by hash after the recovery preparation in
[`install.md`](../install.md) §3:

```bash
sudo RECOVERY_READY=1 PHASH='P6376-Cad24' \
    bash kernel-drivers/scripts/install-kernel.sh
```

This takes over the next boot from the forward-port kernel. Boot it and
require all KUnit cases, including the new clip case, with a fatal-free
interval and lockdep still enabled. Then run
`run-conformance.sh --target rewrite --configuration kasan` and require the
twelve rotation and rectangle cases that failed on `Pab4e-Cad24` to pass.
