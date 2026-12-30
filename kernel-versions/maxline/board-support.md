# What maxline adds for the ROCK 5B

The short version is that maxline is a **mainline enablement kernel**, not a
newer copy of the working Armbian kernel:

- `maxline-public` starts at released Linux `v7.4@87b69755cfd3`, pinned on
  2026-12-20, and adds the pinned public RK3588 proposals not present there.
- `maxline-wip` adds experimental HDMI 2.1 FRL controller support on top of
  `maxline-public`; VDPU381 VP9 is part of the public profile.
- Neither profile has booted on the ROCK 5B. Both pass a full native arm64
  compile gate on `v7.4`, and the current packages were uploaded to the
  experimental archive on 2026-12-22 UTC, built there, and are Published. There is no hardware result for
  either.
- Maxline does not carry the private Rockchip MPP and RGA interfaces used by
  this project's hardware-validated 6.18 media kernel.

That last point matters most in practice: maxline contains more *mainline*
RK3588 work, but it is not a drop-in upgrade for the known-working video
encode/decode stack.

## How the comparison is layered

The three reference kernels answer different questions:

| Reference | What it represents here | What maxline adds beyond it |
| --- | --- | --- |
| Armbian 6.18 | The working ROCK 5B distribution and board-integration baseline. This project's combined 6.18 build also has hardware-validated private MPP/RGA support. | Upstream RK3588 work from 6.19 through 7.4, followed by the maxline proposal queue. It does **not** retain the private MPP/RGA userspace contract. |
| Ubuntu 26.04 kernel 7.0 | Ubuntu's default generic kernel generation for 26.04. Ubuntu records that Resolute ships with 7.0 and publishes a generic arm64 build. It is a distribution/version reference here, not a ROCK 5B kernel that this project has boot-tested. | RK3588 changes merged in upstream 7.1 through 7.4, followed by the maxline proposal queue. Ubuntu-specific security, configuration, and packaging changes are not inherited because maxline starts from Torvalds' tree. |
| Linux `v7.4@87b69755cfd3` | The exact source base of both current maxline profiles. | Only the checked-in maxline deltas described below. |

The Ubuntu references are the [Resolute 7.0 transition
record](https://bugs.launchpad.net/ubuntu/+source/zfs-linux/+bug/2142758) and
the [generic 7.0 arm64 image
package](https://packages.ubuntu.com/resolute-updates/linux-image-7.0.0-27-generic).
Armbian carries its own patch stack, so the version-layer summary below should
not be read as a claim that no individual feature was backported by Armbian.

## What the newer upstream base contributes

These are inherited from upstream and are **not** maxline-authored additions:

- After 6.18, upstream gained more HDMI PHY fixes, high-color-depth support,
  and HDMI CEC support for RK3588.
- Linux 7.0 added the HDMI FRL-capable PHY layer, VOP2 display cleanup, audio
  groundwork needed by DisplayPort, better HDMI-input detection, base
  VDPU381 H.264/H.265 decoding, and several AV1, RKVDEC, and CSI receiver
  fixes. The FRL PHY alone does not provide HDMI 2.1 FRL output; the HDMI
  controller and link-training half is separate.
- Linux 7.1 added Rockchip USB-C/USBDP mux fixes, FUSB302 display hot-plug
  plumbing, more display mode and infoframe support, PCIe diagnostics, and
  fixes for some USB-C DisplayPort adapters.
- Linux 7.2 added basic RGA3, VICAP video capture and MIPI CSI host support,
  the AV1 IOMMU, more RK3588 audio clocks, HDMI-input EDID fixes, and the HDMI
  FRL-enable GPIO descriptions already present in the ROCK 5B device tree.
- Linux 7.3 added PCI Root Port reset and WAKE# handling, the HDPTX clock
  fixes, CSI D-PHY operation up to 2.5 Gbit/s, VOP2 multi-output and
  YUV-background fixes, RKVDEC H.265 fixes, the connector color-format
  property outside i915, and the Type-C AltMode negotiation race fix.
- Linux 7.4 added HDMI 2.0 SCDC scrambling and high-TMDS operation for the
  RK3588 HDMI controller with its hot-plug rework, SCDC link-health debugfs,
  correct HDMI audio N/CTS, most of the USBDP PHY cleanup, RK3588 CAN-FD
  nodes, the HDMI-input audio driver, the FRL TxFFE PHY controls, and a
  Naneng combo-PHY erratum fix. It also **removed** the C binder driver, so
  a 7.4 kernel built from this configuration has no Android binder.

This upstream layer is why maxline has useful gains over the 6.18 and 7.0
version baselines even before its own patch is applied.

## What `maxline-public` adds beyond the pinned upstream snapshot

The public ledger contains 72 entries. Twenty-two are already in the pinned
Linus base and one is superseded; they are recorded only for provenance. The
actual delta integrates 49 rows of not-yet-Linus work: 22 applied directly,
17 reconciled where proposals overlap or needed a port or a context fix, and
10 taken as their maintainer-applied commits from `next-20261218`. The
combined tree is 391 commits above `87b69755cfd3`.

Because `v7.4` absorbed HDMI 2.0 scrambling, SCDC diagnostics, most of the
USBDP cleanup, and CAN-FD, several rows of the table below now describe a
smaller maxline-specific remainder than they did on earlier bases.

| Area | Code added by maxline | What that means on the ROCK 5B |
| --- | --- | --- |
| Dual HDMI output | 10-bit YUV422 and 8/10-bit YUV420 output, VOP2 AXI/DCLK reset handling with its IOMMU-ordering fix, overscan, the HDMI connector API cleanup with HDMI 2.0 KUnit coverage, serialization of HDMI audio callbacks against PHY power transitions, variable refresh rate and Quick Media Switching with their new KMS connector properties, and 8K output by splicing two VOP2 video ports | The existing two HDMI outputs are described and enabled in the upstream ROCK 5B device tree, so these patches extend a real board path. The VRR properties are a user-space interface that is still under review upstream and can change. An 8K mode needs the splice and, above HDMI 2.0 rates, the FRL code that only `wip` has. No mode, cable, monitor, audio, or hot-plug behavior has been hardware-tested with maxline yet. |
| USB-C and DisplayPort | The Rockchip dwc3 glue driver with its USBDP PHY reset quirk, runtime muxing between USB3 and DP, DW DisplayPort runtime and system power management, audio and out-of-band hot-plug support, HDR static metadata and BT.2020 colorimetry on DW DisplayPort, a generic hot-plug bridge for USB-C DisplayPort connectors, and the queued ROCK 5B DP AltMode device-tree wiring | Maxline now **does** change the shared ROCK 5B device tree: it enables `dp0`, routes VOP2 `vp2` to it, and connects the USBDP PHY and Type-C connector graph. The FUSB302 Type-C controller is still marked `status = "fail"` there, as upstream leaves it, so the path needs a bootloader fixup before it can probe. This is board wiring plus code, not a tested ROCK 5B DP AltMode. |
| Video decode and RGA | Public VDPU381 VP9 v1, RKVDEC multicore scheduling, RGA3 parallel/multicore scheduling, shared scheduler integration, tracepoints, and per-file hardware-use statistics | The RK3588 decoder and RGA blocks are described by the upstream SoC tree and the drivers compile. These are mainline V4L2 and mainline RGA interfaces, not Rockchip's private MPP service or `librga` ABI. |
| NPU | Rocket-driver support for standalone DPU/PPU tasks and pipelined workloads | All three NPU cores are enabled by the upstream ROCK 5B device tree and the enhanced Rocket driver compiles. Workloads have not been run on this build. |
| Camera and ISP | The RKISP2 ISP driver, statistics and parameter paths, a shared RKCIF/VICAP/ISP media graph, and Samsung CSI DCPHY receiver support | The patch adds RK3588 ISP/DCPHY code and SoC descriptions, but the ROCK 5B tree has no sensor endpoints or board camera pipeline for them. The needed libcamera pipeline/IPA is separate userspace work. This does not yet produce a usable camera. |
| HDMI input | The SoC device-tree nodes for HDMI-receiver audio capture; the driver side is upstream in 7.4 | The board already enables HDMI input. Maxline adds the still-unmerged description of the audio side, but neither capture nor interaction with HDMI output has been tested. |
| PCIe and NVMe | System suspend/resume support with PME_Turn_Off, as queued in linux-next, plus neighbouring `dw-rockchip` fixes | The ROCK 5B PCIe/NVMe ports already exist in its device tree, so this is intended to improve real board paths. Suspend, wake, link recovery, and NVMe integrity remain untested. |
| I2C | SCL debounce and bus-recovery improvements | A robustness improvement for RK3588 I2C buses; compiled but not exercised on the board. |
| Hardware crypto | An RK3588 crypto driver and SoC node | The driver is built as a module, but the new node remains disabled and maxline adds no ROCK 5B override to enable it. |
| Deinterlacer and JPEG decode | The IEP2 deinterlacer and the VDPU720 JPEG decoder, as mainline V4L2 memory-to-memory drivers with their RK3588 SoC nodes | Both nodes are enabled in the SoC tree and both drivers are built as modules, so they should probe on the ROCK 5B. Neither has been loaded or run. |
| Hantro video codecs | Fault and timeout recovery for the Hantro/VeriSilicon driver: core resets on a timeout or decode error, IOMMU reinitialization after a reset, and the reset lines described in the SoC tree, on top of the driver's linux-next backlog | The RK3588 AV1 decoder and the VEPU121 JPEG encoder cores this driver runs are enabled in the SoC tree, so this is a real board path. The error paths it changes have not been exercised. |
| Display fixes | VOP2 clocking, sync-polarity, plane-offset and AFBC window fixes; GPIO-based hot-plug for the Analogix eDP controller | The VOP2 fixes sit under both HDMI outputs. The ROCK 5B does not wire the eDP controller, so that series is carried code only. |
| IOMMUs | The PHP SMMU enabled with its masters attached, the PCIe SMMU's clock and reset described and kept running, and SMMUv3 system-sleep and runtime power management | The PHP SMMU now sits in front of SATA, both GMACs, and the host-only USB 3.0 controller on every RK3588 board; on the ROCK 5B that is one USB 3.0 host path, since the board's Ethernet and NVMe are on PCIe. The PCIe SMMU change is on the NVMe and Ethernet path. Both SMMUs now save and restore their state over system suspend; runtime PM stays off because neither SMMU node has a power domain. None of this has been booted. |
| USB | USB 2.0/3.0 port pairing across different host controllers in the USB core, and a fix for an SError when the USB2 PHY clock is requested while the PHY is suspended | Core USB hub code and the Inno USB2 PHY both change; enumeration and resume are untested. |
| Ethernet | The on-board RTL8125 described under its PCIe port, with an `ethernet0` alias | Lets the bootloader pass a MAC address through the device tree. This is the one new board-level description. |
| HDMI input | A media controller device, async-subdevice support, and 5V-detect changes that prepare for an HDMI bridge in front of the receiver | Changes the probe and hot-plug paths of the HDMI-input driver the board already uses; untested. |
| SPI, GPIO, CAN, DFI, VICAP | Atomic SPI transfers as a last resort, GPIO bank register restore after hibernation, Rockchip CAN-FD TX-stall and restart fixes, DFI monitor clocks, and Y8/Y10 formats for VICAP and the CSI receiver | SPI and GPIO are core board plumbing. CAN-FD and VICAP have no ROCK 5B consumer wired. |

Neither maxline profile changes `rk3588-rock-5b.dts` or
`rk3588-rock-5b.dtsi`. The shared ROCK 5B/5B+/5T file gains the USB-C
DisplayPort wiring described above and the RTL8125 Ethernet description. Everything else reaches the board by
improving drivers used by existing ROCK 5B nodes. New camera and crypto nodes
are SoC descriptions left disabled unless a board device tree explicitly
wires and enables them. CAN-FD is no longer a maxline addition: the driver and
its three disabled SoC nodes are upstream in 7.4.

## What `maxline-wip` adds

The WIP profile is 24 commits above `maxline-public` and adds one experimental
feature:

- The HDMI controller half of Fixed Rate Link, taken from Collabora's current
  `rockchip-v7.4` branch: FRL constants and connector infrastructure, SCDC
  link training, FRL rate validation and selection, audio clock regeneration
  in FRL mode, VOP bandwidth-clock scaling, PHY mode switching, and
  transmitter feed-forward-equalization control. This joins the FRL PHY
  support already in Linux 7.0, the ROCK 5B enable GPIOs already in 7.2, and
  the TxFFE PHY controls now in 7.4. Together with the video-port splice in
  `public` this is the code an 8K HDMI 2.1 mode needs, but no such mode has
  been tried. It does not add HDMI ARC or HDCP.
The FRL code is present in the compiled objects. It has not run on this board,
so WIP means “available for bring-up,” not “supported hardware.”

## What maxline deliberately does not promise

- No boot, storage, network, USB, display, suspend, accelerator, or rollback
  test has passed on a ROCK 5B because neither package has been installed.
- No private `/dev/mpp_service` ABI, `h264_rkmpp`/`hevc_rkmpp` path, Rockchip
  MPP encoder stack, private `/dev/rga` ABI, or `librga` compatibility. Use the
  combined Armbian 6.18 kernel when those validated interfaces are required.
- No complete mainline RK3588 H.264 or H.265 encoder. The VEPU580 work is not
  part of these profiles.
- No HDMI ARC or HDCP; no DMC memory-frequency scaling; and no unpublished
  camera, encoder, decoder, or board-enablement work.
- No working claim for DisplayPort AltMode, camera, crypto, HDMI 8K, VRR,
  or DisplayPort HDR on the ROCK 5B merely because their driver code
  compiled.
- No Android binder: Linux 7.4 dropped the C driver and this configuration
  does not build the Rust one.

## Evidence and recommended use

Both `v7.4` trees passed the source compile gates recorded in
[`verification.md`](verification.md), and Launchpad built and Published both
profiles' arm64 packages. The payloads of those packages have not been
inspected. The package-content and external-module headers results are from the
superseded 2026-07-17 profiles; they prove the packaging mechanism only.

- Keep the combined Armbian 6.18 kernel for the known-working private
  MPP/RGA media stack and as the rollback kernel.
- Try `maxline-public` first for mainline RK3588 bring-up and validation.
- Try `maxline-wip` only after the public profile is understood, and only when
  testing FRL. VDPU381 VP9 should first be tested on `public`.

The exact source identities and build results are in
[`manifest.yaml`](manifest.yaml). Every public input and its disposition is in
[`public-series.tsv`](public-series.tsv); every WIP donor is in
[`wip-donors.tsv`](wip-donors.tsv). The historical technical rationale is in
[`integration-design-record.md`](integration-design-record.md); the measured
build and package evidence is in [`verification.md`](verification.md).
