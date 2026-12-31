# kernel-forward-port/ - PPA kernel source package

This directory owns the source-package path for the co-installable ROCK 5B
forward-port kernel.

**Uploaded 2026-12-30:**
`6.18.71+rk3588av1fwport20261230-0ubuntu1~rk1` — the unchanged `0001`–`0109`
forward-port series, rebased onto longterm Linux 6.18.71 (`68322516d397`) as
`267beb21927c`, which is also the fork's `rk3588-video-6.18` tip. All 109 patches
replayed with identical `git patch-id --stable` diffs, and 6.18.69 to 6.18.71
change none of the files the series touches. The Armbian build input moved from
`bb94f01e` to `a4a89b8a`, which drops the `dw_wdt` patches that 6.18.71 contains. No
local build was run: Launchpad's build is the first compile of this tree. Not
booted.

The archive reports Linux 6.18.71, has no `*-rewrite` or `*.orig` paths, and its 134
driver, IOMMU and header files are byte-identical to `267beb21927c`;
`rk3588-base.dtsi` differs only by Armbian's CAN-FD nodes and the VPU121 compatible
override, as before. The packaged config is the unchanged tracked file. `gpg --verify`
reports good signatures on the `.dsc`, `.buildinfo` and source `.changes`. Signed-artifact
SHA-256 values:

- orig: `96b642a50044e8c711f46e16007688b4c1447719ac4babaf2b7fe0f3bead0ce0`;
- Debian tar: `5d5c70c5dc62efa4a6e86ceb3ba6b6eed5bddf3f2c0e7877af2c3b9d33e6b189`;
- `.dsc`: `8ef515dda224377a9911e6eee0190e7775a548da31aaa8dcdfbf84de157c68be`;
- `.buildinfo`: `47fb7ee9b600f4a0110ab3747253d6a301fc4cf26de4697c659e40aac016e75c`;
- source `.changes`: `4b5284f721d20439b13a342aec167a57b4dd1473047d75e900e8a002305bbf30`.

`dput` transferred all five artifacts in one attempt by 10:31 UTC, and Launchpad
accepted them as source publication
[`19271147`](https://launchpad.net/~yi-ding/+archive/ubuntu/ubuntu-rock-5b/+sourcepub/19271147/+listing-archive-extra); arm64 build
[`34782768`](https://launchpad.net/~yi-ding/+archive/ubuntu/ubuntu-rock-5b/+build/34782768) started at 10:32 UTC. It
succeeded at 11:23 UTC (gcc 15.2.0) without a compiler warning, and the source
and its three arm64 binaries were `Published` at 13:17 UTC.
[W05](../../../status.md#watch-w05) owns later observations.

**Uploaded 2026-12-15:**
`6.18.68+rk3588av1fwport20261215-0ubuntu1~rk1` — the unchanged `0001`–`0109`
forward-port series, rebased onto longterm Linux 6.18.68 (`a3c82e3f4eda`) as
`a19115942524`, which was then also the fork's `rk3588-video-6.18` tip. All 109
patches replayed with identical `git patch-id --stable` diffs, and 6.18.68
changes none of the files the series touches. The Armbian build input stays
at `bb94f01e`, because Armbian main has no rockchip64-6.18 change since; its
rolling `linux-6.18.y` selected 6.18.68 and every enabled core patch applied.
Unlike 6.18.67, no local `W=1` build was run for this cut; Launchpad's build
is the first compile of this tree.

**Booted 2026-12-15:** the arm64 build reached the PPA archive and was
installed from it at 19:59 PST, replacing the never-booted 6.18.67, and booted
at 20:14 PST. The `vmlinuz` in the archive deb matches the booted image. On
2026-12-16 it passed every stage of the standard production conformance set,
72 of 72 RKVENC encode-loop runs and 150 repeated RGA2 USERPTR sample runs;
see the [6.18.68 conformance run](../../../findings/2026-12-16-forward-port-6-18-68-production-conformance-run.md).

The generated `.dsc` passed `dscverify --nosigcheck` and extracted as Linux
6.18.68. 79 of the 80 files the series touches are byte-identical to
`a19115942524`; `rk3588-base.dtsi` differs only by Armbian's CAN-FD nodes and
the VPU121 compatible override, as before. The packaged config is the
unchanged tracked file, and the tree has no `*-rewrite` paths. `debsign`
signed the `.dsc`, `.buildinfo` and source `.changes` with
`0FDDE6BC55FF095DF2A92BB78F3025C4AA2228E6`, and `gpg --verify` reports good
signatures on all three. Signed-artifact SHA-256 values:

- orig: `32c2f32d51bffd70d5100808aa966b8d218c77f4877478d95de3d9cd2941330d`;
- Debian tar: `f252a4904043ffaaf490b91e52f9e167df1d87c0328b3dd2a0d3f69a38232cff`;
- `.dsc`: `0978f4bc75b680e59fafdc0d6212889c23f5a2b2b80c6c1385f39188f6816a9b`;
- `.buildinfo`: `574072b1721fb0a991ee72f58767aabdf1a6d97d5794f53a191a2e1208c743d5`;
- source `.changes`: `7ba823d8f075b4ab66fce21d7c5d6b65922ea84ed2db188d59659b80e1af1e5e`.

`dput --check-only` passed, and `dput` transferred all five artifacts in one
attempt at 20:03 UTC, writing the `.ppa.upload` log (SHA-256
`2085905d92f0edb12abd3637c9df0eeacbdb27f4ae09de8a2dcb2ff4846e22c6`).
Launchpad accepted it as source publication
[`19089753`](https://launchpad.net/~yi-ding/+archive/ubuntu/ubuntu-rock-5b/+sourcepub/19089753/+listing-archive-extra)
(created 20:04 UTC, `Pending`), and arm64 build
[`34168696`](https://launchpad.net/~yi-ding/+archive/ubuntu/ubuntu-rock-5b/+build/34168696)
was `Needs building` at commit time. Rechecked 2026-12-16: the build was
`Successfully built` at 22:03 UTC, the source Published at 21:24 UTC and the
image, headers and DTB binaries at 22:16 UTC on 2026-12-15.

The 6.18.67 package below built successfully at 20:22 UTC and Published at
20:43 UTC on 2026-12-07, superseding 6.18.66, and is now Superseded by
6.18.68. It was never booted: the board ran 6.18.66 until 2026-12-14, then
the rewrite debug kernel, then 6.18.68.
[W05](../../../status.md#watch-w05) and [W16](../../../status.md#watch-w16)
own later observations.

**Uploaded 2026-12-07:**
`6.18.67+rk3588av1fwport20261207-0ubuntu1~rk1` — the unchanged `0001`–`0109`
forward-port series, rebased onto longterm Linux 6.18.67 (`18432203ad73e`) as
local tip `a2aa2f11515c` (the fork's branch still holds the 6.18.65 tip
`cf2247ae9d59`). All 109 patches replayed with identical `git patch-id
--stable` diffs, and 6.18.67 changes none of the files the series touches.
The production-config `W=1` build of `drivers/iommu/` and
`drivers/video/rockchip/` is warning-free. The kernel is not booted.

The lane moved from Armbian build input `dff8ebe2` to current main
`bb94f01e`, which carries Armbian's patch rewrite against 6.18.67
(`442ef291`). Armbian dropped its CAN echo-skb patch itself at `ac838784`, so
`build-kernel.sh` no longer lists it; the other four core patches stay
disabled. The move also brings in Armbian's partial revert of the HDMI 2.0
scrambling patch (`36046de0`), a dw-hdmi-qp attach-encoder fix (`1f300f00`),
and opt-in RK3588 dual-core VEPU580 overlays (`02d7dfc6`, not loaded by
default). All 109 patches and every enabled core patch applied, and the
unapplied-patch gate passed.

The uploaded `debian/changelog` entry's runtime basis wrongly names the
6.18.65 package as the booted kernel; the board had been running 6.18.66
since 2026-12-01. The package content is unaffected.

The generated `.dsc` passed `dscverify --nosigcheck` and extracted as Linux
6.18.67. 79 of the 80 files the series touches are byte-identical to
`a2aa2f11515c`; `rk3588-base.dtsi` differs only by Armbian's own layer (the
CAN-FD nodes and the VPU121 compatible override). The packaged config is the
unchanged tracked file, and the tree has no `*-rewrite` paths. Direct GPG
verification reports good signatures on the `.dsc`, `.buildinfo`, and source
`.changes` from `0FDDE6BC55FF095DF2A92BB78F3025C4AA2228E6`. Final
signed-artifact SHA-256 values are:

- orig: `fe1a8332da86f7f2dca917d0ccec9feb18c4a70c25a1700083199edebea781fe`;
- Debian tar: `d2fbe00ada02a4a778aa382db4a7a6c18e6483dbb7f97e9962bde91fc46b326e`;
- `.dsc`: `5b6b9c0b2e82ca37f564a9457ea887a1aa30091487c91a6230db868a8dffc1ef`;
- `.buildinfo`: `11e12b01c2b461330a5e9037c2cf753412d1d530dc1d0d88e8a9f098b0375d1f`;
- source `.changes`: `85af5e4a1711e1276427ea5e2dc012b9b6bface96ee0135c571481fdb3a20bfe`.

`dput --check-only` passed, and `dput` transferred all five artifacts in one
attempt at 19:23 UTC, writing
`linux-rockchip64-ysp_6.18.67+rk3588av1fwport20261207-0ubuntu1~rk1_source.ppa.upload`
(SHA-256
`348f2051cb38a5bde2a8f209698091d8ee2ed3c78d19cfe20942095f896b8781`).
Launchpad accepted it as source publication
[`19020366`](https://launchpad.net/~yi-ding/+archive/ubuntu/ubuntu-rock-5b/+sourcepub/19020366/+listing-archive-extra)
(created 19:25 UTC, `Pending`), and arm64 build
[`34086457`](https://launchpad.net/~yi-ding/+archive/ubuntu/ubuntu-rock-5b/+build/34086457)
was `Currently building` at commit time. Until it Publishes, 6.18.66 remains
the install candidate and the booted kernel.
[W05](../../../status.md#watch-w05) and [W16](../../../status.md#watch-w16)
own later observations.

**Uploaded 2026-11-30:**
`6.18.66+rk3588av1fwport20261130-0ubuntu1~rk1` — the `0001`–`0109`
forward-port tip `ecbd21828135` (local `rk3588-video-6.18`; the fork's branch
still holds the 6.18.65 tip `cf2247ae9d59`), rebased onto longterm Linux
6.18.66 (`2c7bb1d0212c2`). All 108 existing patches replayed with identical
diffs. New patch `0109` rate-limits the RGA driver's error messages per call
site. `0109` and the 6.18.66 base are strict-checkpatch and production-config
`W=1` compile verified (`drivers/iommu/` and `drivers/video/rockchip/`, zero
warnings); neither is booted.

The lane stayed on Armbian build input `dff8ebe2`. Stable 6.18.66 carries the
change in Armbian's
`general-can-1-skb-make-echo-skb-freeing-safe-in-any-IRQ-contex` patch, so
`build-kernel.sh` now disables it with the other four; Armbian itself dropped
it at `ac838784`. With that, all 109 patches and every enabled core patch
applied, and the unapplied-patch gate added on 2026-11-28 passed. Armbian's
own 6.18.66 patch refresh (`f7679733`) was not taken, because another build
was using the shared Armbian checkout at the time.

The generated `.dsc` passed `dscverify --nosigcheck` and extracted as Linux
6.18.66. 79 of the 80 files the series touches are byte-identical to
`ecbd21828135`; `rk3588-base.dtsi` differs only by Armbian's own layer. The
packaged config is the unchanged tracked file, and the tree has no
`*-rewrite` driver paths. Direct GPG verification reports good signatures on
the `.dsc`, `.buildinfo`, and source `.changes` from
`0FDDE6BC55FF095DF2A92BB78F3025C4AA2228E6`. Final signed-artifact SHA-256
values are:

- orig: `e0d40f1f12f3f6c8d91fa047ad021ef974ff781658ee2628b695c7a90184a42f`;
- Debian tar: `79f8936cb2ef5f2a9c219d5c6e9a6b807474fa78f1ffbdd4c39d03ab1e4035f0`;
- `.dsc`: `e2bb4e393aee97b0931020ea190a88889d997574312b7c0a2e5bf55a40e6a078`;
- `.buildinfo`: `2de668cf48b9ae913167421b217db83fa4559fc20ca0840914b9f6ff05ac9765`;
- source `.changes`: `b201715d3a148555feecd9fac781c3f6b6e019be5e970f90e8e6126ecfddbceb`.

`dput --check-only` passed. The first `dput` timed out while sending the orig
tarball and left nothing Launchpad could process; the retry transferred all
five artifacts at 20:05 UTC and wrote
`linux-rockchip64-ysp_6.18.66+rk3588av1fwport20261130-0ubuntu1~rk1_source.ppa.upload`
(SHA-256
`cabca68d4bbf4cb0618665674dec4890f9534192c3e6a71edf3a13cefb047c12`).
Launchpad accepted it as source publication
[`18995101`](https://launchpad.net/~yi-ding/+archive/ubuntu/ubuntu-rock-5b/+sourcepub/18995101/+listing-archive-extra)
(created 20:06 UTC, `Pending`), and arm64 build
[`34036733`](https://launchpad.net/~yi-ding/+archive/ubuntu/ubuntu-rock-5b/+build/34036733)
was `Needs building` at 20:13 UTC. The source Published at 21:18 UTC and
the build completed `Successfully built` at 22:21 UTC, superseding 6.18.65. The
board installed the image from the PPA at 07:54 PST on 2026-12-01 and booted
`6.18.66-ysp-rockchip64` at 08:03 PST. That boot ran six days with no oops,
`WARNING`, or MPP, RGA or IOMMU fault in the kernel log and shut down cleanly
(checked 2026-12-07). No conformance run exists for 6.18.66, so `0109`'s
runtime effect is unmeasured; the "neither is booted" statement above
describes the upload day.
[W05](../../../status.md#watch-w05) and [W16](../../../status.md#watch-w16)
own later observations.

**Uploaded 2026-11-28:**
`6.18.65+rk3588av1fwport20261128-0ubuntu1~rk1` — the `0001`–`0108`
forward-port tip `cf2247ae9d59` (`linux-rock5b:rk3588-video-6.18`,
force-updated 2026-11-30), rebased onto longterm Linux
6.18.65 (`4700e3adf3b24`). All 107 existing patches replayed with identical
diffs. New patch `0108` makes RKVENC2 sync the source frame before every
H.264 and HEVC encode; the
[RKVENC finding](../../../findings/2026-08-16-forward-port-rkvenc-intermittent-encode-corruption.md)
owns the defect and its measurements. `0108` and the 6.18.65 base are
strict-checkpatch and production-config `W=1` compile verified
(`drivers/iommu/` and `drivers/video/rockchip/`, zero warnings). Neither is
booted, so the driver fix has no runtime result.

The dedicated PPA lane used Armbian build input `dff8ebe2` (was `eb97c8d0`).
The uploaded `debian/changelog` entry wrongly names `eb97c8d0`: it was written
before the bump. The package content is from `dff8ebe2`.
The bump was forced: a first cut on `eb97c8d0` staged 6.18.65 with Armbian's
`rk3588-1301-drm-dw-hdmi-qp-HDMI-2.0-scrambling` only partly applied, because
6.18.65 changed `dw_hdmi_qp-rockchip.c`. Armbian logged the failure and exited
zero, and nothing in our scripts checked. That cut was discarded, not
uploaded. `build-kernel.sh` now fails any build whose Armbian log reports
unapplied patches (`YSP_ALLOW_FAILED_PATCHES=1` overrides). `dff8ebe2` carries
Armbian's patch rewrite against 6.18.65 and adds two core patches that the
forward-port lane now disables alongside `media-0001` and `media-0007`:

- `media-0010-rk3588-rkvdec-vp9-vdpu381`, which builds on the disabled
  `media-0001`;
- `iommu-rockchip-drop-global-rk-ops-per-device-ops`, a mainline backport
  for RK3566's mixed v1/v2 MMUs that rewrites `rockchip-iommu.c` underneath
  the series' provider hooks. Every RK3588 MMU is v2.

On `dff8ebe2` all 108 patches and every enabled core patch applied. The
generated `.dsc` passed `dscverify --nosigcheck` and extracted as Linux
6.18.65. 79 of the 80 files the series touches are byte-identical to
`cf2247ae9d59`; `rk3588-base.dtsi` differs only by Armbian's own layer, as
before. The packaged config is the unchanged tracked file, and the tree has
no `*-rewrite` driver paths. Direct GPG verification reports good signatures
on the `.dsc`, `.buildinfo`, and source `.changes` from
`0FDDE6BC55FF095DF2A92BB78F3025C4AA2228E6`. Final signed-artifact SHA-256
values are:

- orig: `bcca058a6196fc86528872d93c7cc009367170aea5612ce5881846503732aefb`;
- Debian tar: `d135b567459b6f1ed38cecb641d7d943a27ef34aa0a94a3261c57c78d07ca8a9`;
- `.dsc`: `bbf82c2a393d8510c0ddc1d0e7667147f12f76ab7aec768faad245805ac65886`;
- `.buildinfo`: `bbb0997339eafb9419df4115941d0adc3be5321cbfb24fc8527d4d6e36f486e5`;
- source `.changes`: `a627076257e40a950943c04321a2147233dd0a94c4d596c97854b2735161c094`.

`dput --check-only` passed, and `dput` transferred all five source artifacts
to `ppa:yi-ding/ubuntu-rock-5b` at 19:17 UTC, writing
`linux-rockchip64-ysp_6.18.65+rk3588av1fwport20261128-0ubuntu1~rk1_source.ppa.upload`
(SHA-256
`5f28eaf94d73b33b5f91810683c012fd12e63a7ae7b8e1186c2d319f5ef1c3f8`).
Launchpad accepted it as source publication
[`18990365`](https://launchpad.net/~yi-ding/+archive/ubuntu/ubuntu-rock-5b/+sourcepub/18990365/+listing-archive-extra)
(created 19:18 UTC, `Pending`), and arm64 build
[`34030725`](https://launchpad.net/~yi-ding/+archive/ubuntu/ubuntu-rock-5b/+build/34030725)
completed `Successfully built` at 20:07 UTC. Its image binary Published at
20:31 UTC and the 6.18.64 one is `Superseded`, so 6.18.65 is the archive's
install candidate (checked 2026-11-30). The board installed it and booted
`6.18.65-ysp-rockchip64` at 10:18 PST on 2026-11-30. On that boot the encode
loop passed 96 of 96 runs with unfixed FFmpeg, which is the runtime result
for `0108`; the "not booted" statements above describe the upload day.
This is the first full-tree compile of the series on Armbian `dff8ebe2`'s
patch layer. [W05](../../../status.md#watch-w05) and
[W16](../../../status.md#watch-w16) own later observations.

**Uploaded 2026-11-22:**
`6.18.64+rk3588av1fwport20261122-0ubuntu1~rk1` — the complete `0001`–`0107`
production forward-port tip `9fb65e963624` (`linux-rock5b:rk3588-video-6.18`),
rebased onto longterm Linux 6.18.64. The dedicated PPA lane used Armbian build
input `eb97c8d0`, which selected Linux 6.18.64 from `linux-6.18.y`. Armbian's
patcher applied all 107 patches. The staged lane matched the maintained
forward-port IOMMU fault-handler implementation and contained zero
`*-rewrite` paths. The [6.18.64 finding](../../../findings/2026-11-22-forward-port-6-18-64-rebase-and-driver-review.md)
owns the rebase, the ten review fixes `0098`–`0107`, and their boundary.

The generated `.dsc` passed `dscverify --nosigcheck` and extracted cleanly as
Linux 6.18.64. 79 of the 80 files the series touches are byte-identical to
`9fb65e963624`. The 80th, `rk3588-base.dtsi`, differs only by Armbian's own
layer: a CAN-FD node and the `media-0003` VPU121 compatible override. Every
forward-port video node is present. The packaged config is the unchanged
tracked file. Direct GPG verification reports good signatures on the `.dsc`,
`.buildinfo`, and source `.changes` from
`0FDDE6BC55FF095DF2A92BB78F3025C4AA2228E6`. Final signed-artifact SHA-256
values are:

- orig: `4e775f1964f90c32928324b4912bc75c0ba5f2a37c860ca6ac86549e452df506`;
- Debian tar: `193df5d15c1a37e09103ee4a37aea29bc5a82d2b53987b27d760191c6670cb1a`;
- `.dsc`: `d9f97c670b2951879d0266c7db455b9f7259b914f537b07378198ebb63faa3e2`;
- `.buildinfo`: `3e0f5fc1311366e5c39c2849a6588d29b94bb5e38d6da17727a1d377ea864f18`;
- source `.changes`: `dd00f5515f2260d1d3b151b7addedc22238c3a4dbe4779d2eb285c602329002c`.

`dput --check-only` passed its suite, source-only, field, checksum, and GPG
gates. `dput` then transferred all five source artifacts to
`ppa:yi-ding/ubuntu-rock-5b` and wrote
`linux-rockchip64-ysp_6.18.64+rk3588av1fwport20261122-0ubuntu1~rk1_source.ppa.upload`
(SHA-256
`b8857eff9c57ac4a17b70dab709401dc660835d8558985f378a361becb12d221`).
A Launchpad API query then returned source publication
[`18974511`](https://launchpad.net/~yi-ding/+archive/ubuntu/ubuntu-rock-5b/+sourcepub/18974511/+listing-archive-extra)
(created 16:07 UTC). arm64 build
[`34003009`](https://launchpad.net/~yi-ding/+archive/ubuntu/ubuntu-rock-5b/+build/34003009)
completed `Successfully built` at 17:07 UTC, and the source publication is now
`Published`. At 17:15 UTC the image, DTB, and headers binaries were not yet
published at this version, so 6.18.51 remained the archive's install
candidate. The binaries Published later that day: the board upgraded to this
exact version from the PPA at 10:23 PST on 2026-11-22 and has booted it since
(`6.18.64-ysp-rockchip64`, checked 2026-11-27). That is boot evidence only;
runtime behaviour is unverified. [W05](../../../status.md#watch-w05) and
[W16](../../../status.md#watch-w16) own later observations.

**Correction to the 2026-09-13 entry below.** The 6.18.51 package it describes
has been installed and booted on the board since 2026-11-03, so its "not
installed" statements are stale. That gives `0097` boot evidence only; no
gray256, USERPTR, or conformance result exists for it.

**Published 2026-09-13:**
`6.18.51+rk3588av1fwport20260913-0ubuntu1~rk1` — the unchanged complete
`0001`–`0097` production forward-port tip `e7ff978398825`, re-cut onto the
current stable base. The dedicated PPA lane used Armbian build input
`2a53f158`, which selected Linux 6.18.51 commit `f6388029ea9e2` from the
`linux-6.18.y` branch, and applied all 97 patches with no reject and no
adjustment. The staged lane matched the maintained forward-port IOMMU
implementation, kept its required synchronous fault handler, and contained
zero `*-rewrite` paths.

Both forward-compat hazards the
[resync guide](../../../kernel-drivers/docs/resyncing.md) ranks highest were
re-checked against this base and are clear: `struct iommu_dma_cookie` in
`drivers/iommu/dma-iommu.c` is byte-for-byte the 6.18.44 layout with `iovad`
still the first member, and `IOMMU_COOKIE_NONE` still exists.

The generated `.dsc` passed `dscverify --nosigcheck` and extracted cleanly.
The extracted source reports Linux 6.18.51; `rga_mm.c`, `rga_drv.c`,
`mpp_common.c`, `mpp_iommu.c`, `rockchip-iommu.c`, and `vsi-iommu.c` are all
byte-identical to `e7ff978398825`; and the packaged config keeps
`CONFIG_ROCKCHIP_MPP_SERVICE=y` and `CONFIG_ROCKCHIP_MULTI_RGA=y` while leaving
the rewrite drivers, KASAN, KCSAN, `PROVE_LOCKING`, and `DMABUF_DEBUG` off.
Direct GPG verification reports good signatures on the `.dsc`, `.buildinfo`,
and source `.changes` from
`0FDDE6BC55FF095DF2A92BB78F3025C4AA2228E6`. Final signed-artifact SHA-256
values are:

- orig: `dcf7953f4d7cc90f7ca22930fb62eba0d1bb20b60c6b8c7fd02b57d8fcb6ee55`;
- Debian tar: `29cdb073b84fcbe376a58d3769f5c9fcb3d7d1f8ea090b27339c5190f071215c`;
- `.dsc`: `871aead5a6895302faa139727e97b24e36623720ed3ade1ce735aca3b03289db`;
- `.buildinfo`: `fcf06fa4c50a9791d8f6945b77a214b868831e3ee299f5a64f0531eaac42f09c`;
- source `.changes`: `a1bea055a4e7af474edfa2a983f75a14976efa382d2d8da24aaa6ff7135b318f`.

`dput --check-only` passed its suite, source-only, field, checksum, and GPG
gates. `dput` then transferred all five source artifacts to
`ppa:yi-ding/ubuntu-rock-5b` and wrote
`linux-rockchip64-ysp_6.18.51+rk3588av1fwport20260913-0ubuntu1~rk1_source.ppa.upload`
(SHA-256
`fc24fea83b9931c8c7bd73b62ca5f5126967cfe0147924bac3f5feedc83dd072`).
A Launchpad API query then returned exact source publication
[`18730790`](https://launchpad.net/~yi-ding/+archive/ubuntu/ubuntu-rock-5b/+sourcepub/18730790)
in `Published` state. arm64 build
[`33593313`](https://launchpad.net/~yi-ding/+archive/ubuntu/ubuntu-rock-5b/+build/33593313)
completed `Successfully built` at 14:22 UTC, and `linux-image-ysp-rockchip64`,
`linux-dtb-ysp-rockchip64`, and `linux-headers-ysp-rockchip64` are all
`Published` at this exact version, so it is now the normal PPA's install
candidate. Installation, boot, and runtime behavior are unverified.

The same query settled the open question from the entry below: the `20260811`
source did publish and its arm64 build
[`33490065`](https://launchpad.net/~yi-ding/+archive/ubuntu/ubuntu-rock-5b/+build/33490065)
completed successfully. It was never installed, so patch `0097` still has no
runtime evidence of any kind.

**Accepted 2026-08-11 (source publication pending):**
`6.18.44+rk3588av1fwport20260811-0ubuntu1~rk1` — the complete
`0001`–`0097` production forward-port tip `e7ff978398825`. The canonical
dedicated PPA lane used Armbian build input `535528112704`, selected Linux
6.18.44 stable commit `1efe5d048a391`, applied all 97 patches, retained source
stamp `e7ff97839882`, matched the maintained forward-port IOMMU implementation,
kept its required synchronous fault handler, and contained zero `*-rewrite`
paths.

The generated `.dsc` passed `dscverify --nosigcheck` and extracted cleanly.
The extracted source reports Linux 6.18.44; packaged `rga_mm.c` is byte-identical
to `e7ff978398825`; and the packaged config keeps
`CONFIG_ROCKCHIP_MPP_SERVICE=y` and `CONFIG_ROCKCHIP_MULTI_RGA=y` while leaving
the rewrite drivers, KASAN, and KCSAN off. Direct GPG verification reports good
signatures on the `.dsc`, `.buildinfo`, and source `.changes` from
`0FDDE6BC55FF095DF2A92BB78F3025C4AA2228E6`. Final signed-artifact SHA-256
values are:

- orig: `3e93aa748e19cbdd865c28445c3202ad5450c318940845cbd5a2b54a52a9efba`;
- Debian tar: `89124c04c98c03a02108aa81f32a2e2e250ff9e689572306db7b62870a41da43`;
- `.dsc`: `63fb79a878a99c8c14cd0356888fa4de8601c44df35b5ad5d1595063266b6231`;
- `.buildinfo`: `495485845fa095b66359493797625e20a4fc8434c52057e85e8b3422b807a64b`;
- source `.changes`: `65796c461e99a2aa8ed6f6f3521b0b0f204043e892a03e8ed0aaa4754adfe988`.

`dput --check-only` passed its suite, source-only, field, checksum, and GPG
gates. `dput` then transferred all five source artifacts to
`ppa:yi-ding/ubuntu-rock-5b` at 17:30 PDT and wrote
`linux-rockchip64-ysp_6.18.44+rk3588av1fwport20260811-0ubuntu1~rk1_source.ppa.upload`
(SHA-256
`e351ea71a22ad052e891fc3e31de5655953f968fb60e52d2b9331771233d9c46`).
An exact-version Launchpad API query immediately afterward returned no source
record. A later authoritative recheck found exact source publication
[`18669946`](https://launchpad.net/~yi-ding/+archive/ubuntu/ubuntu-rock-5b/+sourcepub/18669946)
in `Pending` state. This confirms archive acceptance; the arm64 build, binary
publication, installation, boot, and runtime behavior remain unverified.

**Previous published, installed, and booted (checked 2026-08-11):**
`6.18.43+rk3588av1fwport20260808-0ubuntu1~rk1` — the complete
`0001`–`0096` production forward-port tip `7698e7018e3d5`. The dedicated PPA
lane applied all 96 patches after Armbian build input `7b923c78b50d` selected
Linux 6.18.43, retained source stamp `7698e7018e3d`, matched the maintained
forward-port IOMMU implementation, and contained zero `*-rewrite` paths.

The generated `.dsc` passed `dscverify --nosigcheck` and extracted cleanly.
The extracted source reports Linux 6.18.43; all 19 files changed by patches
`0095`–`0096` are byte-identical to `7698e7018e3d5`; and the packaged config
keeps `CONFIG_ROCKCHIP_MPP_SERVICE=y` and `CONFIG_ROCKCHIP_MULTI_RGA=y` while
leaving the rewrite drivers, KASAN, KCSAN, `PROVE_LOCKING`, and
`DMABUF_DEBUG` off. Direct GPG verification reports good signatures on the
`.dsc`, `.buildinfo`, and source `.changes` from
`0FDDE6BC55FF095DF2A92BB78F3025C4AA2228E6`. Final signed-artifact SHA-256
values are:

- orig: `ec9c79ba6fdedd926c2d47916ca01a8cd0b919ceb578e4060990fdfa43b68e2e`;
- Debian tar: `5b5227f53c4d878d8408bf33e066ee69ec80c52589fc86fb77ec20eb68e3fd5c`;
- `.dsc`: `b041513da6405c5a753faff8914ba4ea9058fffaffacd2ca81f2296c326a00e4`;
- `.buildinfo`: `88dfb9cd50dcb73b82292c7f46f676a8977bf0c2591a4f74dc12b6e86241f6b5`;
- source `.changes`: `ca33abfc6d1dce4658fa69eea8f2b1927143cf464f47becc5044737a346b4173`.

`dput` passed its suite, field, checksum, and GPG gates and transferred all
five source artifacts to `ppa:yi-ding/ubuntu-rock-5b` at 17:45 PDT, writing
`linux-rockchip64-ysp_6.18.43+rk3588av1fwport20260808-0ubuntu1~rk1_source.ppa.upload`
(SHA-256
`5675dc61aa1eb5f04407558b842b85fceded3dde984c6ec7d997a92a6a4d29ba`).
Launchpad later published exact source publication
[`18663042`](https://launchpad.net/~yi-ding/+archive/ubuntu/ubuntu-rock-5b/+sourcepub/18663042),
arm64 build
[`33479597`](https://launchpad.net/~yi-ding/+archive/ubuntu/ubuntu-rock-5b/+build/33479597)
completed successfully, and image/DTB/headers binary publications
`247936301`, `247936299`, and `247936300` are all Published. The board's
installed image, DTB, and headers match this exact version, and `/boot/Image`
and `/boot/dtb` select the corresponding `6.18.43-ysp-rockchip64` artifacts.

The 2026-08-11 production run passed system and matrix identity, ABI replay,
all 12 MPP cases, and 30/31 required librga cases. Gray256 alone failed before
hardware start: a high physically contiguous USERPTR was misclassified as raw
direct-address memory and excluded RGA2 before patch `0093`'s transient remap.
Source patch `0097` at `e7ff978398825` fixes all three admission/MMU/address
decisions and passes strict checkpatch plus a complete production-config RGA
`W=1 WERROR=1` build. It is packaged and accepted as a Pending source
publication in the 6.18.44 successor above, but is not booted or
runtime-verified. See the
[`0097` finding](../../../findings/2026-08-11-forward-port-rga2-contiguous-userptr-rejection.md).

**Previous Published 2026-08-07 candidate:** `6.18.43+rk3588av1fwport20260807-0ubuntu1~rk1`
— the unchanged `0001`–`0092` production forward-port tip `7d53bc7a3adc`
rebased by Armbian onto Linux 6.18.43. Dedicated-lane patch-only staging
matched the production tree's IOMMU implementation and found zero
`*-rewrite` paths. A fresh `.dsc` extraction reports Linux 6.18.43, carries
the exact production config, enables RKVENC2, RKVDEC2, and IEP2, and leaves
KASAN, lockdep, and `DMABUF_DEBUG` off. `dscverify --nosigcheck` validates all
payload checksums, and direct GPG checks validate the `.dsc`, `.buildinfo`,
and source `.changes` signatures from `0FDDE6BC…AA2228E6`.

`dput` completed at 11:19 PDT and wrote
`linux-rockchip64-ysp_6.18.43+rk3588av1fwport20260807-0ubuntu1~rk1_source.ppa.upload`.
Launchpad Published source publication at 11:50 PDT
[`18661703`](https://launchpad.net/~yi-ding/+archive/ubuntu/ubuntu-rock-5b/+sourcepub/18661703)
and arm64 build
[`33477272`](https://launchpad.net/~yi-ding/+archive/ubuntu/ubuntu-rock-5b/+build/33477272),
which completed successfully at 12:08 PDT. Launchpad Published all three arm64
binaries — `linux-image-ysp-rockchip64`, `linux-dtb-ysp-rockchip64`, and
`linux-headers-ysp-rockchip64` — at 12:33 PDT, so this exact version is now the
normal PPA's install candidate. It is now installed and booted with the
matching YSP DTB. The 2026-08-08 production run passed identity, ABI, and MPP,
then stopped at three RGA2-only large-USERPTR librga failures. Successor source
patch `0093` fixes driver-owned USERPTR segment sizing, while `0095` supersedes
`0094` with all-high alias-safe DMA32 staging and RGA ownership repairs;
`0096` closes MPP/provider ownership and disables hard-CCU selection. The
`0093`–`0096` tail is in the Published, installed, and booted `20260808`
successor described above. Its old oversized-SG signature is absent and 30/31
required librga cases pass; the remaining high-contiguous-USERPTR admission
gap is fixed by source patch `0097`, packaged and accepted as a Pending source
publication in the 6.18.44 successor above. See the
[USERPTR finding](../../../findings/2026-08-08-forward-port-rga2-userptr-swiotlb-segments.md),
[ownership audit finding](../../../findings/2026-08-08-forward-port-rga-mpp-ownership-audit-fixes.md),
and [0097 finding](../../../findings/2026-08-11-forward-port-rga2-contiguous-userptr-rejection.md).

**Previous 2026-08-04 upload:** `6.18.42+rk3588av1fwport20260804-0ubuntu1~rk1`
— the `0001`–`0092` forward-port tip `7d53bc7a3adc`, adding the RGA
request-config lifetime fix, non-sleeping IOMMU fault-callback quiescence, and
RKVDEC2 soft-CCU recovery ordering. Strict checkpatch and the affected-object
arm64 `W=1` build pass; no full local kernel build was run for this upload.

The first patch-only provenance pass caught root-owned `mpp-rewrite/` and
`rga-rewrite/` build leftovers in the shared worktree and refused to stage the
package. Those two exact directories were removed and patch-only staging was
repeated; its IOMMU function comparison passes and it reports zero
`*-rewrite` paths. An independent full-tree comparison against the Published
`20260803` orig finds exactly the eight files changed by commits `0090`–`0092`,
with no added, removed, or unrelated path, and all eight byte-match public
branch tip `7d53bc7a3adc` in a fresh `.dsc` extraction. The extracted package
reports Linux 6.18.42, carries the exact production config, and has zero
rewrite-driver paths. `dscverify --nosigcheck` validates both tarballs and
direct GPG checks validate the `.dsc`, `.buildinfo`, and source `.changes`
signatures from `0FDDE6BC…AA2228E6`.

`dput` completed at 17:05 PDT and wrote
`linux-rockchip64-ysp_6.18.42+rk3588av1fwport20260804-0ubuntu1~rk1_source.ppa.upload`.
Launchpad Published source publication
[`18656958`](https://launchpad.net/~yi-ding/+archive/ubuntu/ubuntu-rock-5b/+sourcepub/18656958)
and arm64 build
[`33467257`](https://launchpad.net/~yi-ding/+archive/ubuntu/ubuntu-rock-5b/+build/33467257)
on `bos03-arm64-004` completed successfully in 41m44s. The build log ends with
`Status: successful`; all three arm64 binaries are now Published, installed,
and booted. The running `6.18.42-ysp-rockchip64` image, DTB, and headers report
the exact `20260804` package version. A full production-profile campaign covers
ABI, MPP, FFmpeg, GStreamer, librga/RGA, decoder liveness/quality, IOMMU and
recovery stress, the independent VA-API matrix, bounded kernel-log scans, and
two-hour decode and encode soaks. Encode passes flat; decode completes with an
empty kernel delta but misses its strict userspace fd-span oracle at 36 versus
32 despite falling head/tail medians. See the
[production validation finding](../../../findings/2026-08-04-forward-port-6-18-42-0092-production-validation.md).

**Previous 2026-08-03 upload:** `6.18.42+rk3588av1fwport20260803-0ubuntu1~rk1`
— the `0001`–`0089` forward-port tip `7615b69a744af`, adding the two RK3588
IEP2 deinterlacing commits to the Published `0001`–`0087` source. The Armbian
stable base moved from 6.18.41 to 6.18.42 during staging, so this cut carries
that stable delta without a repeat of the older full conformance campaign.

**`CONFIG_ROCKCHIP_MPP_IEP2` was missing from the packaged config** and is added
here. Without it the 20260802 config would have built this source with the IEP2
driver compiled out — the package would have published cleanly and simply not
had the feature.

The worktree was staged with `build-kernel.sh forward-port --patch-only`. That
run initially failed its own provenance gate: the guard treated
`rockchip_iommu_sync_fault_handler` as proof of a rewrite composite, but commit
`7615b69a744af` legitimately added that symbol to the forward-port line. The
guard now judges the symbol against the flavor tree instead of asserting which
line owns it, and passes. A concurrent `rewrite-debug` build then re-staged the
shared worktree underneath, wiping the IEP2 staging and leaving root-owned
`mpp-rewrite/` and `rga-rewrite/` directories; staging was re-run after those
were removed. Cutting an orig during that window would have repeated the
2026-07-25 contamination.

Verified on the artifacts, not just the worktree: the orig carries
`mpp_iep2.c`, `rockchip_iep2_regs.h`, the IEP2 Kconfig and `mpp_iep2.o` Makefile
wiring, `rockchip,iep-v2` plus `iommu@fdbb0800` in `rk3588-base.dtsi`, and both
`&iep`/`&iep_mmu` in `rk3588-rock-5b.dtsi`; it reports Linux 6.18.42 and
contains **zero** `*-rewrite/` paths across 101043 entries. The packaged config
has `CONFIG_ROCKCHIP_MPP_IEP2=y` with KASAN, lockdep, and `DMABUF_DEBUG` off.
`dscverify` validated both tarballs, `debsign` signed the `.dsc`,
`.buildinfo`, and source `.changes` with `0FDDE6BC…AA2228E6` (both
`gpg --verify` good), and `dput` completed at 19:32 PDT writing
`linux-rockchip64-ysp_6.18.42+rk3588av1fwport20260803-0ubuntu1~rk1_source.ppa.upload`.

**Published (checked 2026-08-04).** The Launchpad API reports the source and
all three arm64 binaries — `linux-image-ysp-rockchip64`,
`linux-dtb-ysp-rockchip64`, `linux-headers-ysp-rockchip64` — Published at this
exact version, so this is what `apt` now installs from
`ppa:yi-ding/ubuntu-rock-5b`. The package was installed and booted on the board
the same day as `6.18.42-ysp-rockchip64`, where IEP2 is confirmed working
standalone for the first time on a production (non-KASAN) kernel. Enabling IEP2
also un-masked a `rockchip-vaapi` defect that broke interlaced H.264 decode on
the then-published `ysp10` driver; `rockchip-vaapi 1.0.11+ysp12` fixes it and
restores 17/17 pinned vectors to bit-exact on this kernel
([regression finding](../../../findings/2026-08-04-vaapi-interlaced-decode-broken-by-iep2-enablement.md)).
That is the tier-1 gate set only: full conformance, the HEVC sweep, ABI replay,
GStreamer, RGA completion, and the soaks were not run on this artifact and
remain pending. The documented SD rescue + `kernel-revert.sh` commands have
been used successfully by the operator; see the
[recovery finding](../../../findings/2026-08-04-forward-port-sd-rescue-rollback-used.md).

**Previous 2026-08-02 upload:** `6.18.41+rk3588av1fwport20260802-0ubuntu1~rk1`
— the complete `0001`–`0087` forward-port tip `5b87d46eefdcb`. It adds the
seven post-08-01 MPP/RKVENC2/RKVDEC2/RGA ioctl, lifetime, ownership, and review
repair commits to the Published `0001`–`0080` source. The worktree was staged
with `build-kernel.sh forward-port --patch-only`; the wrapper verified the
atomic-safe IOMMU setter against the forward-port tree, rejected the rewrite-only
sync helper, and found zero `*-rewrite` paths. The generated `.dsc` and both
tarballs validate, a fresh `dpkg-source -x` reports Linux 6.18.41, all 11 driver
files touched by the new tail byte-match the forward-port tip, and the packaged
config retains MPP/RGA/AV1 with `DMABUF_DEBUG`, KASAN, and lockdep disabled.
`debsign` signed the `.dsc`, `.buildinfo`, and source `.changes` with
`0FDDE6BC…AA2228E6`; direct GPG verification passed. `dput` completed at 11:44
PDT and wrote
`linux-rockchip64-ysp_6.18.41+rk3588av1fwport20260802-0ubuntu1~rk1_source.ppa.upload`.
GitHub branch `rk3588-video-6.18` was published at `5b87d46eefdcb` for this
upload. Launchpad source publication
[`18654047`](https://launchpad.net/~yi-ding/+archive/ubuntu/ubuntu-rock-5b/+sourcepub/18654047)
is Published and arm64 build
[`33461848`](https://launchpad.net/~yi-ding/+archive/ubuntu/ubuntu-rock-5b/+build/33461848)
succeeded; all three binaries were Published. This predecessor was superseded
by the `20260803` package before becoming the current board target.

**Previous 2026-07-29 upload:** `6.18.40+rk3588av1fwport20260729-0ubuntu1~rk1`
— **provenance repair** of the production package. The `…20260725` orig was
accidentally a rewrite-composite snapshot of the shared Armbian worktree: its
`drivers/iommu/rockchip-iommu.c` carried the rewrite branch's hardened
`rockchip_iommu_set_fault_handler()`, whose sleeping clear path panicked the
installed `~rk2` kernel from the vendor MPP job ISR on 2026-07-29 08:01
([ISR-panic finding](../../../findings/2026-07-29-mpp-isr-fault-handler-clear-sleeps-panics-idle-task.md),
[orig-provenance finding](../../../findings/2026-07-29-production-6-18-40-orig-is-rewrite-composite-snapshot.md)).
The re-cut export matches the forward-port tree byte-for-byte on the
driver/IOMMU payload and drops the leftover
`drivers/video/rockchip/*-rewrite/` directories — the exporter now excludes
those paths permanently — while changing no config relative to `~rk2`
(`CONFIG_DMABUF_DEBUG` stays off). `debsign` signed the `.dsc`, `.buildinfo`,
and source `.changes` with `0FDDE6BC…AA2228E6` (`gpg --verify` good); `dput`
to `ppa:yi-ding/ubuntu-rock-5b` completed client-side and wrote
`linux-rockchip64-ysp_6.18.40+rk3588av1fwport20260729-0ubuntu1~rk1_source.ppa.upload`.
Its Launchpad result was not recorded here; the later packages above
replaced it.

**Superseded 2026-07-25 upload:** `6.18.40+rk3588av1fwport20260725-0ubuntu1~rk1`
— a **production (non-debug)** source package of `rk3588-video-6.18` tail
`0001`–`0075`, rebased to Linux 6.18.40 stable commit `221fc2f4d0ed`.
It carries the hardware-verified 2026-07-25 fixes for RGA 10-bit UV plane
offsets (`0074`) and the RKVENC2 slice-FIFO terminal record (`0075`). Source
packaging used the tracked production config rather than the transient Armbian
worktree `.config`; `dpkg-source -x` plus `make olddefconfig` verified the
extracted source reports `6.18.40`, keeps `CONFIG_ROCKCHIP_MPP_SERVICE=y`,
`CONFIG_ROCKCHIP_MPP_AV1DEC=y`, and `CONFIG_VIDEO_ROCKCHIP_RGA=m`, and leaves
`CONFIG_KASAN`/`CONFIG_PROVE_LOCKING` disabled. The extracted source also
contains the `rkvenc2_push_slice_len()` terminal-slot logic and byte-literal
RGA UV-offset calculations. `debsign` signed the `.dsc`, `.buildinfo`, and
source `.changes` with `0FDDE6BC…AA2228E6`; `gpg --verify` passed; `dput` to
`ppa:yi-ding/ubuntu-rock-5b` completed client-side and wrote
`linux-rockchip64-ysp_6.18.40+rk3588av1fwport20260725-0ubuntu1~rk1_source.ppa.upload`.
It was published, installed and booted, and has been superseded since.

The previously uploaded candidate: `6.18.38+rk3588av1fwport20260724-0ubuntu1~rk1`
— production source of tail `0001`–`0073`, adding the RGA3 raster 10-bit
byte-stride ABI fix and the RGA2 above-4G page-table reject over the Published
`…20260723`. It was source-packaged, signed, and `dput`-uploaded client-side;
Launchpad processing was still pending when superseded locally by the 6.18.40
`…20260725` upload.

The previously published candidate: `6.18.38+rk3588av1fwport20260723-0ubuntu1~rk1`
— production build `P5618-Cb831`, contiguous series `0001`–`0071`; **Published**
with source publication
[`18639187`](https://launchpad.net/~yi-ding/+archive/ubuntu/ubuntu-rock-5b/+sourcepub/18639187),
board-installed/booted, passed full conformance + root gates 2026-07-24.

The published candidate before that:

| Field | Current evidence |
|-------|------------------|
| Version | `6.18.38+rk3588av1fwport20260717-0ubuntu1~rk1` |
| Launchpad | Source publication `18626523`; successful arm64 build `33412608`; exact image present in the live PPA index. |
| Contents | RGA session-close reference lifetime fix, early MPP procfs unlink, the preceding raw-import hardening, and the full MPP/RGA/AV1 forward port. |
| Board result | Package install and boot passed. The first conformance preflight Oopsed before a media case, so driver conformance and rollback remain unproven. |
| Superseded by | The `20260723` upload above carries the entire `0044`-onward tail (RGA ABI/10-bit/DMA fixes, the `0052`-`0058` lifetime fixes, the BSP-audit HIGH port, and the `0070`/`0071`/`0072`-era fixes), all renumbered into the contiguous `0001`–`0071` series. The intermediate local `…20260720` (0042/0043 only, build `Pf558-Cb831`) was never uploaded. |

Earlier package iterations established the packaging path: the initial build
failed because `mkimage` was absent; retry `18614559`/`33387391` added
`u-boot-tools`; recreated-main publication `18619788` copied the working
image/DTB/header set; and the 2026-07-16 replacements added the Rockchip 5.10
RGA reconciliation, RKVENC2 multi-slice fix, and raw physical-import hardening.
Their exact IDs and dated transitions remain in [Validation Status](#validation-status)
instead of being mixed into the current-state summary. The compact
[archive incident record](../history/2026-07-06-ubuntu-rock-5b-upload-log.md)
retains only the cross-package recovery decisions.

The PPA is the delivery path for the production kernel. The Armbian wrapper in
[`../../../kernel-drivers/scripts/build-kernel.sh`](../../../kernel-drivers/scripts/build-kernel.sh)
also produces local binary `.deb`s, mainly debug kernels, under the external
Armbian build workspace. Launchpad PPAs accept source uploads (`.dsc` + `*_source.changes`), not arbitrary
prebuilt binary kernel `.deb`s, so those local artifacts cannot be added to
`ppa:yi-ding/ubuntu-rock-5b` directly.

## Packaging policy

The package remains conservative and recovery-friendly:

| Field | Decision |
|-------|----------|
| Source package | `linux-rockchip64-ysp`; do not reuse Armbian's source name until the upgrade/recovery behavior is proven. |
| Binary packages | Co-installable names first: `linux-image-ysp-rockchip64`, `linux-dtb-ysp-rockchip64`, and `linux-headers-ysp-rockchip64`. A later drop-in package can replace `linux-image-current-rockchip64` after boot/revert testing. |
| Architecture | `arm64` only. |
| Kernel variant | Armbian `rockchip64-oldlts` 6.18 worktree with the self-contained-DT RK3588 MPP/RGA/AV1/IEP2 forward port applied. The older convert-in-place combined kernel can use the same source-package shape later if needed. |
| Upload state | `20261230` Linux 6.18.71 source carrying `0001`–`0109` (`267beb21927c`) and its three arm64 binaries are Published (source `19271147`, build `34782768`); not installed. The last forward-port package that ran on the board is `20261215`, the same series on 6.18.68, which passed production conformance on 2026-12-16. |

## Source Inputs

The local build wrapper currently owns these inputs: `ROCK5B_WORKSPACE`
defaults to the sibling `rock-5b` workspace, and `WORKSPACE_ROOT` defaults to
that grouped root.

| Input | Default |
|-------|---------|
| Patched Armbian kernel worktree | `KERNEL_PPA_REPO=$WORKSPACE_ROOT/build/kernel/rock5b-kernel-build/armbian-build-ppa/cache/sources/linux-kernel-worktree/6.18__rockchip64__arm64__ppa-forward-port` |
| Production kernel config | `KERNEL_PPA_CONFIG=$ROOT/packaging/ppa/kernel-forward-port/debian/config/arm64-rockchip64.config` |
| Source package name | `KERNEL_PPA_SOURCE=linux-rockchip64-ysp` |
| Upstream version | `KERNEL_PPA_UPSTREAM_VERSION=6.18.71+rk3588av1fwport20261230` |

The exporter copies the patched worktree contents, including Armbian patch
changes and untracked patch-added files, while excluding `.git`, `.config`,
build products, `.orig` backups, and `debian/`. It then overlays this directory's
`debian/` packaging and copies the tracked production config into
`debian/config/arm64-rockchip64.config`.

**Pending for the next build** (config changed 2026-12-30, not in `20261230`). These
follow Armbian's current 6.18 config; name them in that build's changelog entry:

- TCP uses CUBIC by default instead of Reno
  ([finding](../../../findings/2026-08-01-armbian-rockchip64-defaults-tcp-reno.md)).
- `RT_GROUP_SCHED_DEFAULT_DISABLED=y`, so that PipeWire gets real-time priority
  ([finding](../../../findings/2026-12-30-rt-group-scheduling-blocks-pipewire-realtime.md)).
- `CRYPTO_CRC32C=y`: btrfs needs it to mount. `REALTEK_PHY=y` and `BLK_DEV_DM=y`: no
  longer dependent on the initramfs.
- `MODULE_ALLOW_BTF_MISMATCH=y`: a module whose debug type information does not match
  the kernel loads with a warning instead of being rejected.
- `LSM` uses Armbian's list. AppArmor stays the main module; new are the BPF hooks,
  which systemd uses to restrict file systems, and `safesetid`.

## Debian helper scripts

These helpers are invoked by `debian/rules`, not directly by board users. The
same source-package-local copies ship in `kernel-sgguard/` and every rewrite-alpha
directory so every export is self-contained; `scripts/check-doc-consistency.py`
enforces that the copies remain byte-identical.

| Helper | Role |
|--------|------|
| [`debian/scripts/install-kernel-packages.sh`](debian/scripts/install-kernel-packages.sh) | Stages the image/modules, DTBs, and buildable headers into their three binary-package roots. |
| [`debian/scripts/write-maintainer-scripts.sh`](debian/scripts/write-maintainer-scripts.sh) | Generates image/DTB/header maintainer scripts with Armbian-compatible `/boot`, initramfs, symlink, and header-prepare behavior. |

## Launchpad Constraints

- Build from source in the Launchpad build chroot. Do not upload the Armbian
  output `.deb`s as PPA inputs.
- Do not depend on network access during `debian/rules build`.
- Do not depend on Docker, privileged mounts, or the interactive Armbian
  `compile.sh` relaunch path inside Launchpad.
- Keep all source, generated patches, config, and Debian packaging in the source
  package or in build-dependencies available from Ubuntu/the PPA.
- Preserve Armbian-compatible boot hooks, initramfs generation, DTB placement,
  and recovery behavior before publishing a package that can supersede the stock
  Armbian kernel.

## Build Source Package

```bash
bash kernel-drivers/scripts/build-kernel.sh ppa-forward-port
# (delegates to packaging/ppa/build-source-packages.sh kernel)
```

The original source was generated on 2026-07-09, signed/uploaded on 2026-07-10
local time, then rebuilt as `~rk2` with `u-boot-tools` in Build-Depends. The
session-lifetime source, for example, was generated, validated, signed, and
uploaded on 2026-07-17 as the files below. Later cuts have the same four:

```text
packaging/ppa/out/artifacts/linux-rockchip64-ysp_6.18.38+rk3588av1fwport20260717.orig.tar.gz
packaging/ppa/out/artifacts/linux-rockchip64-ysp_6.18.38+rk3588av1fwport20260717-0ubuntu1~rk1.debian.tar.xz
packaging/ppa/out/artifacts/linux-rockchip64-ysp_6.18.38+rk3588av1fwport20260717-0ubuntu1~rk1.dsc
packaging/ppa/out/artifacts/linux-rockchip64-ysp_6.18.38+rk3588av1fwport20260717-0ubuntu1~rk1_source.changes
```

The orig tarball is large (`272M` in the first export), so the kernel target is
not part of the no-argument `build-source-packages.sh` default.

## Validation Status

Passed:

- `dpkg-buildpackage -S -sa -us -uc -d` through the helper.
- `dpkg-source -x` of the generated `.dsc`.
- `debian/rules override_dh_auto_configure` in the extracted source, proving the
  packaged config reaches `olddefconfig`.
- Full local arm64 binary build from the regenerated source package:
  - `linux-image-ysp-rockchip64_6.18.38+rk3588av1fwport20260709-0ubuntu1~rk1_arm64.deb`
  - `linux-dtb-ysp-rockchip64_6.18.38+rk3588av1fwport20260709-0ubuntu1~rk1_arm64.deb`
  - `linux-headers-ysp-rockchip64_6.18.38+rk3588av1fwport20260709-0ubuntu1~rk1_arm64.deb`
- Normalized payload comparison against the matching local Armbian
  `6.18.38-current-rockchip64` debs:
  - module file list: `3574` vs `3574`, no normalized path differences;
  - DTB package file list: `390` vs `390`, no normalized path differences;
  - in-image DTB copy file list: `390` vs `390`, no normalized path differences;
  - Rockchip MPP AV1 config is enabled in both builds:
    `CONFIG_ROCKCHIP_MPP_AV1DEC=y`.
- Maintainer-script comparison against the matching local Armbian debs:
  - image scripts run the same `/etc/kernel/*.d` hook families with the YSP
    release string, update `/boot/Image`, and preserve the FAT `/boot` path;
  - DTB scripts use the same `/boot/dtb` symlink-or-move behavior with the YSP
    release string;
  - header scripts use the same prepare flow, with one intentional tolerance:
    `tools/bpf/resolve_btfids` failure is non-fatal in the YSP package.
- `debsign` signed the `.dsc`, `.buildinfo`, and `.changes` with
  `0FDDE6BC55FF095DF2A92BB78F3025C4AA2228E6`.
- `dput ppa:yi-ding/ubuntu-rock-5b` completed client-side upload of the signed
  source package.
- Launchpad API/log check on 2026-07-10 23:30 PDT: source publication
  `18614540` is `Published`; arm64 build `33387353` `Failed to build` because
  `/bin/sh: 1: mkimage: not found` while generating
  `arch/arm64/boot/dts/rockchip/overlay/rockchip-fixup.scr`.
- Retry `~rk2` adds `u-boot-tools` to Build-Depends, extracts cleanly from the
  generated `.dsc`, signs successfully, and was uploaded with `dput`.
- Launchpad API check on 2026-07-10 23:49 PDT: retry source publication
  `18614559` is `Pending`; arm64 build `33387391` is `Currently building` on `bos03-arm64-047`.
- Launchpad API/public-index check on 2026-07-11 21:44 PDT: retry source
  publication `18614559` is Published, build `33387391` is `Successfully
  built`, and the image, DTB, and headers packages are public.
- Fresh-main API check on 2026-07-14 20:28 PDT: copied source publication
  `18619788` and all three copied arm64 binaries are Published in
  `ppa:yi-ding/ubuntu-rock-5b`.
- The 2026-07-16 production Armbian integration build applied the 37-patch
  forward-port series to 6.18.38, compiled and packaged image/DTB/headers/libc
  development packages successfully, and reported build identity
  `Pf618-Cb831`.
- The replacement source helper completed `dpkg-buildpackage -S -sa`, and
  `dpkg-source -x` verified every source checksum. Inspection of the extracted
  source confirmed the RGA low-voltage, config-error, sequential, shadow-page,
  IOMMU/register fixes; the RKVENC2 multi-slice terminal-error fix; AV1/VSI
  IOMMU; and the production config.
- `debsign` signed the replacement `.dsc`, `.buildinfo`, and `.changes` with
  `0FDDE6BC55FF095DF2A92BB78F3025C4AA2228E6`; direct GPG verification passed.
  `dput` uploaded all five artifacts, and Launchpad accepted upload `38666840`
  as source publication
  [`18624245`](https://launchpad.net/~yi-ding/+archive/ubuntu/ubuntu-rock-5b/+sourcepub/18624245).
  Arm64 build
  [`33407351`](https://launchpad.net/~yi-ding/+archive/ubuntu/ubuntu-rock-5b/+build/33407351)
  was `Currently building` at 16:07 PDT.
- The physical-import hardening increased the Armbian forward-port series to
  38 patches. A Docker-backed full integration build completed image, DTB, and
  headers packages with build identity `P4825-Cb831`. The patch was present in
  the applied worktree, and `rga_mm.o` compiled successfully.
- Source version
  `6.18.38+rk3588av1fwport20260716.1-0ubuntu1~rk1` completed
  `dpkg-buildpackage -S -sa`; `dscverify --nosigcheck` and a fresh
  `dpkg-source -x` validated the source archive. Inspection of that extracted
  source confirmed the per-page linear-map check and both overflow guards.
- A cold, full arm64 binary build from the freshly extracted `.dsc` completed
  with exit code 0. Its stable local artifacts are under
  `packaging/ppa/out/artifacts/local-binaries/6.18.38+rk3588av1fwport20260716.1/`:
  - image: `960ee91fdbde134f5b2fe0aa86410d51f0b0b8c491311ef1c5ef7ca45ed2ed57`;
  - DTB: `7a6f656345067ddfee40e9f35270f4e9f203776fe01b7d1467ab33afd606e4c6`;
  - headers: `7a54115d43907d12ca4f1f31adc71bdf50c77b98c5dec3043c1cfb70249461d3`.
- `debsign` signed the hardened `.dsc`, source `.buildinfo`, and source
  `.changes` with `0FDDE6BC55FF095DF2A92BB78F3025C4AA2228E6`.
  Direct `gpg --verify` reported good signatures from
  `Yi Ding <yi.s.ding@gmail.com>` on all three files. `dput` passed its
  pre-upload checks and transferred all five source artifacts to the main PPA.
- Launchpad accepted the hardened upload as pending source publication
  [`18624583`](https://launchpad.net/~yi-ding/+archive/ubuntu/ubuntu-rock-5b/+sourcepub/18624583)
  and started arm64 build
  [`33407863`](https://launchpad.net/~yi-ding/+archive/ubuntu/ubuntu-rock-5b/+build/33407863)
  on `bos03-arm64-036`. It was `Currently building` at 22:52 PDT.
- The 2026-07-17 production integration build applied the complete 40-patch
  shipped series (41 forward-port commits minus the libbpf fix already present
  in Armbian), rebuilt `mpp_service.o` and `rga_mm.o`, and completed image,
  modules, DTBs, headers, and Debian packaging in eight minutes with build
  identity `Pbc61-C40aa`.
- Source version
  `6.18.38+rk3588av1fwport20260717-0ubuntu1~rk1` completed
  `dpkg-buildpackage -S -sa`. `dscverify --nosigcheck` and a fresh
  `dpkg-source -x` passed. Inspection of the extracted source confirmed the
  kref-based RGA session release, early MPP service-list unlink, and defensive
  RKVENC diagnostic guard; regenerating the packaged config with
  `olddefconfig` retained `CONFIG_ROCKCHIP_MPP_AV1DEC=y` and
  `CONFIG_VIDEO_ROCKCHIP_RGA=m`.
- The `.dsc`, source `.buildinfo`, and source `.changes` carry good signatures
  from `Yi Ding <yi.s.ding@gmail.com>`. `dput` uploaded all five artifacts;
  Launchpad accepted pending source publication
  [`18626523`](https://launchpad.net/~yi-ding/+archive/ubuntu/ubuntu-rock-5b/+sourcepub/18626523)
  and started arm64 build
  [`33412608`](https://launchpad.net/~yi-ding/+archive/ubuntu/ubuntu-rock-5b/+build/33412608).
- Build `33412608` completed successfully in 41m45s. The live arm64 PPA index
  contains the exact `linux-image-ysp-rockchip64` version and pool artifact.
- KASAN successor run `20260718-093751-kasan-narrowed` verifies forward-port
  patch `0042`: RESET_SESSION completed and the original double-free signature
  produced zero flagged kernel lines.
- KASAN codec-matrix run `20260718-103917-kasan-mpp-suite` verifies the memory
  paths through patches `0042`/`0043`: both kernel-log scans were empty and the
  ordinary H.264/H.265 encode cases passed. This was a later Armbian debug
  build, not a rebuild of the Published PPA package.
- Corrected run `20260720-213128-kasan-mpp-suite` passed the formerly failing
  multi-instance H.265 and both 120-frame low-delay slice cases with no flagged
  kernel line. Full `20260720-213542-mpp-suite` passed all 12 selected official
  MPP cases. The FFmpeg codec matrix and corrected H.264/H.265/VP9 bit-exact
  PSNR gate also passed with empty KASAN scans.
- The 2026-07-20 production rebuild pinned Armbian to exact Linux 6.18.38
  commit `e46dc0adfe39724bcf52cea47b8f9c9aed86a394`, removed the tracked
  heavy-debug override, discarded stale Kbuild metadata with
  `CLEAN_LEVEL=make-kernel`, and built without ccache. It completed all kernel,
  BTF, module, DTB, header, and Debian-package stages in 109 minutes with
  identity `Pf558-Cb831`. Inspection confirmed both lifetime fixes,
  `CONFIG_ROCKCHIP_MPP_AV1DEC=y`, `CONFIG_VIDEO_ROCKCHIP_RGA=m`, and no KASAN,
  lockdep, DMA-API-debug, or debug-SG options.
- Unsigned source version
  `6.18.38+rk3588av1fwport20260720-0ubuntu1~rk1` completed
  `dpkg-buildpackage -S -sa -us -uc`. `dscverify --nosigcheck` and a fresh
  `dpkg-source -x` passed; the extracted source and packaged config retain both
  fixes and the same AV1/RGA production settings. This candidate has not been
  uploaded to Launchpad.

Notes:

- The PPA packages deliberately use co-installable names and release strings:
  `6.18.N-ysp-rockchip64` instead of Armbian's
  `6.18.N-current-rockchip64`.
- Binary hashes differ from the Armbian debs because the local PPA build used
  the host resolute toolchain (`gcc 15`, binutils `2.46`, pahole `1.31`), while
  the comparison Armbian deb was built with Ubuntu 24.04-era `gcc 13`,
  binutils `2.42`, and pahole `1.25`.
- Header package file lists differ by `92` paths, primarily generated
  `include/config/*` entries that follow the compiler/config probe differences.

Current open gates:

- Run the exact `0109` tail under KASAN/lockdep through the RGA cancellation/session-close
  and decoder recovery/reset-contention gates; the production config cannot
  establish that memory-safety verdict.
- Run the targeted hostile/ownership gates for the `0076`–`0087` audit tail and
  the forced fragmented-DMA-BUF RGA2 path.
- Capture root-only debugfs counters plus authenticated RDP and physical-display
  integration. The separate clean-install/stale-package transaction remains an
  operational migration test for machines carrying incompatible archives; it
  does not gate this kernel's closed publication/install/boot milestone.
- Full `lintian` remains incomplete; earlier source and binary scans were
  stopped after several minutes with no output while traversing the kernel
  archive/payload.

Rollback is not on this list: the documented SD rescue + `kernel-revert.sh`
commands are operator-validated.

## Remaining Checklist

> **Use the canonical PPA flavor for every re-cut.**
> `build-kernel.sh ppa-forward-port` routes through the separate
> `armbian-build-ppa` Git worktree, takes a PPA-sequence lock, and stages and
> verifies the production series with `--patch-only` in the dedicated
> `…/linux-kernel-worktree/6.18__rockchip64__arm64__ppa-forward-port` lane, then
> restores that track's patch inputs and exports the exact lane. Direct
> `build-source-packages.sh kernel` calls use the same dedicated path by default
> but assume it has already been staged, so they are expert rebuilds rather than
> the ordinary entry point. The exporter rejects a kernel/package version
> mismatch before cutting an orig. The rewrite-path
> exclusion added after the 2026-07-25 incident does **not** cover shared files,
> and `rockchip-iommu.c` is exactly the shared file whose rewrite-branch tail
> [panicked the board](../../../findings/2026-07-29-mpp-isr-fault-handler-clear-sleeps-panics-idle-task.md).
> The staging verifier therefore still compares the incident function against
> the forward-port tree and rejects paths or shared-file symbols that the
> selected forward-port tree does not own before export.

**State as of 2026-12-30.** The series is `0001`–`0109` on Linux 6.18.71
(`267beb21927c`), Published and not booted. The same series on 6.18.68 passed
production conformance on 2026-12-16
([finding](../../../findings/2026-12-16-forward-port-6-18-68-production-conformance-run.md)).

**State as of 2026-08-11 (superseded).** Exact `0001`–`0097` source `e7ff978398825` is
packaged on Linux 6.18.44 as
`6.18.44+rk3588av1fwport20260811-0ubuntu1~rk1`, signed, checksum-, extraction-,
source-, config-, and `dput --check-only`-verified, and client-uploaded. An
immediate exact-version Launchpad API query returned no record; a later recheck
found exact source publication `18669946` in `Pending` state. Archive acceptance
is confirmed, while arm64 build, binary publication, installation, boot, and
runtime behavior remain unverified. The preceding `0001`–`0096` source `7698e7018e3d5`
is packaged as
`6.18.43+rk3588av1fwport20260808-0ubuntu1~rk1`, signed, checksum- and
extraction-verified, Published as source `18663042`, successfully built as arm64
build `33479597`, and Published as all three co-installable binaries. The image,
DTB, and headers are installed and booted as `6.18.43-ysp-rockchip64` with the
matching YSP DTB. Production conformance passes identity, ABI, MPP, and 30/31
required librga cases. Gray256 alone is rejected at policy because a high
physically contiguous USERPTR is mistaken for raw direct-address memory; the
former oversized-SG SWIOTLB signature is gone. Source `e7ff978398825` / patch
`0097` repairs that admission plus the matching MMU and address choices and is
strict-checkpatch, full-RGA `W=1 WERROR=1`, and source-package verified, but is
not booted or runtime-verified. The exact 6.18.42 campaign remains the broader integrated evidence
baseline: its functional/recovery verdict is green, with the decode fd-span
oracle explicitly non-green.

1. Boot the 6.18.71 package and repeat the production conformance set. Exact
   `0097`, gray256 and the two RGA2 USERPTR samples are closed: they passed
   150 of 150 on 6.18.68 on 2026-12-16. Still to do are the successful-bounce and
   oversized high DMA-BUF alias/staging paths and the hard-CCU fallback check.
2. Build the exact current tail under KASAN/lockdep and pass the RGA
   cancellation/session-close and decoder recovery/reset-contention gates.
3. Run the `0076`–`0087` targeted hostile/ownership regression set plus the
   forced fragmented-DMA-BUF RGA2 gate.
4. Capture root-only debugfs counters and authenticated RDP/physical-display
   integration. Exercise the separate clean-install/stale-package transaction
   when a machine actually migrates from an incompatible stack; do not treat
   that operational scenario as missing publication evidence for this exact
   kernel. The documented SD recovery procedure is already usable.
