# Hard-CCU test plan: keep it, make it the default, or remove it

> **Status:** Planned. Written 2026-12-28, checked against the refactored driver
> on 2026-12-29. This project has no recorded hardware result for hard CCU, with
> either driver. Nothing below is a hardware result unless it says so.
>
> **Not published yet:** the file and function names of the rewrite below are those
> of the refactored driver
> ([finding](../../../findings/2026-12-29-rewrite-drivers-split-and-refactored.md)).
> The published driver has the same mode, inside `mpp_rewrite.c`.
>
> **Why this plan exists:** the owner answered decision D1 of the
> [consolidation plan](../../docs/rewrite-consolidation-plan.md#decisions-for-the-owner)
> on 2026-12-28: keep hard CCU, isolate it, and test it, so that it can become
> the default or be removed. It is isolated now. What is known about hard CCU is
> in the [hard-CCU finding](../../iommu/docs/rewrite-hard-ccu-finding.md).
>
> **Compared source:** the rewrite, `mpp_rkvdec2_hard_ccu.c` and
> `mpp_rkvdec2_link.c`, against the forward port of Rockchip's driver
> (`mpp_rkvdec2_link.c`, `mpp_rkvdec2.c`) in the 6.18 tree at `f83a72ab6867`.

## The short version

The RK3588 has two H.264/H.265/VP9 decoder cores and a small coordinator, the
CCU. There are two ways to share work between the cores:

- **Soft CCU** (today): the CPU picks an idle core and writes that frame's
  registers into it. The next frame starts when the CPU has handled the
  interrupt.
- **Hard CCU:** the CPU writes each frame's registers into a descriptor in
  memory and links it to a chain. The CCU hands descriptors to whichever core
  is free, without waiting for the CPU.

Both run whole frames on both cores. Hard mode can only save two things: the
gap between frames on a core, and some CPU time. It does not add decoding
capacity.

Do the work in this order, because the cheap steps can end it early:

1. **Measure how much there is to win**, in soft mode, on the kernel that runs
   today (no risk).
2. **Run Rockchip's own driver in hard mode on this board.** The forward port
   already supports it. This shows whether the hardware, device tree and shared
   IOMMU work in hard mode at all, and how much hard mode gains when the driver
   was designed for it.
3. Only if 1 and 2 leave a reason to continue, **fix the known differences in
   the rewrite** and climb the test ladder.
4. Compare performance, then apply the decision rule. It is fixed below, before
   any measurement.

```mermaid
flowchart LR
  a["Soft mode:<br/>how much is there to win?"] --> b["Rockchip's driver<br/>in hard mode"]
  b --> g{"Gate 1:<br/>works and gains?"}
  g -- no --> x["Remove"]
  g -- yes --> c["Fix V1, V3, V4, V6, V10<br/>in the rewrite"]
  c --> d["Ladder: KASAN,<br/>then release, soak"]
  d -- "still fails after<br/>two fix rounds" --> x
  d --> e["Soft against hard,<br/>eight boots"]
  e --> f["Default, option,<br/>or remove"]
```

**The most likely false alarm:** the rewrite handles the "next" pointer of its
chain differently from Rockchip's driver ([V1](#v1)). A failure of the rewrite
with two or more frames in the chain says nothing about the hardware until that
is fixed.

## Objective

Give the owner enough evidence to choose one of three outcomes for hard CCU in
the rewrite: default, option, or removed.

## Non-goals

- Proving that hard CCU works on every RK3588 board or firmware.
- AV1 and the encoders. They do not use this CCU.
- Changing the soft-CCU path. Two frames of one stream may now be on the two
  cores at the same time, in both modes. In soft mode, which is the reference here,
  that [passed on the board](../../../findings/2026-12-31-refactored-rewrite-drivers-first-board-run.md#overlapping-frames)
  on 2026-12-31
  ([why it was limited before](../../../findings/2026-08-07-rewrite-mpp-same-session-dual-core-dispatch-race.md)).

## What is checked and what is assumed

| Statement | Basis |
|---|---|
| The board runs soft mode: the live property reads `00 00 00 01`. The installed forward-port, rewrite, KASAN and vendor 6.1 device trees also say `<1>`. | Read on the board, 2026-12-28 |
| Soft mode raises one interrupt per frame, split evenly over the two cores (150 frames: 75 and 75). | Measured 2026-12-28, 640x480 clips |
| Hardware output equals FFmpeg's software output byte for byte in soft mode for H.264, H.265 and VP9. | Measured 2026-12-28, 640x480 clips |
| The device-tree overlays below compile and apply to the installed rewrite, forward-port and KASAN device trees. | Checked offline with `fdtoverlay` |
| The two helper scripts below work in soft mode. | `hash` and `bench` run on the board; `step` run against a fake debugfs directory; `ccu-next-boot` run on a copy of the file |
| Decoder clock scaling is not built into the forward port (`..._RKVDEC2_DEVFREQ` is not set). | Kernel configuration |
| U-Boot applies the overlay at boot. | **Assumed**; stage 0 checks it |
| The CCU may read a descriptor's "next" pointer before the driver last changes it. | **Assumed**; the manual text quoted in this repository does not say |
| A core that the CCU has clock-gated can stall the whole chip when the CPU reads it. | **Inferred** in the [behaviour notes](../../docs/rk3588-video-hardware-behaviour.md#1-the-defining-hazard-mmio-to-a-gated-or-in-reset-block-stalls-the-whole-soc) |
| All durations below. | Estimates |

The Rockchip manual was not available while this was written. Before stage 4,
read "VDPU381 CCU configuration flow" (TRM Part 1, section 5.6.5) for two
answers: when the CCU reads the next pointer, and what the add mode requires.

## Rewrite compared with Rockchip's driver

### The same in both, so not a suspect

- **Descriptor layout:** 218 words; next pointer in word 0, read-back address in
  word 1, status in word 180; the same six written and two read-back register
  groups.
- **Node spacing and memory:** 1,024 bytes per node, coherent memory.
- **Start order:** core mask, automatic clock gating, first descriptor address,
  work enable, link mode, IOTLB flush, write barrier, then the doorbell. The
  IOTLB is flushed before every doorbell.
- **Interrupt:** the same raw bit, acknowledge mask and error mask (`0xf0`).
- **Power and clocks:** both cores and the CCU stay on while the chain runs.
- **IOMMU:** both cores must share one domain; the rewrite refuses hard mode
  with `-EXDEV` if they do not.
- **Line-buffer (RCB) setup** of each core, and the decoder's own timeout
  classes in the descriptor.

### Different

"Fix" means before the named stage. "Check" means the stage has a test for it.

| ID | Difference | How it could mislead the test | Action |
|---|---|---|---|
| <a id="v1"></a>V1 | **Next pointer.** Rockchip uses one pool of nodes for the CCU and links each node, before its doorbell, to the node that *will* be used next. The pointer is final. The rewrite has one pool per core, points the last node at a spare in its own core's pool, and rewrites the pointers of live nodes whenever a frame joins or leaves (`rk_mpp_hard_ccu_relink_locked()`). | If the CCU has already read the old pointer it follows it to a stale node: a timeout or a wrong picture, only with two or more frames in the chain. | **Fix before stage 5:** one ring of nodes per coordinator, linked once, before the doorbell. |
| V2 | **Lost completion.** After a link interrupt the rewrite looked at the chain only if the *core's* status register was not 0. | A finished frame was reported as a 500 ms timeout. | **Fixed:** `rk_mpp_hard_ccu_handle_irq()` looks at the chain after every interrupt, as Rockchip does. `rk_mpp_hard_ccu_wiped_status_kunit` covers it. |
| V3 | **Extra register read.** After each good frame `rk_mpp_hard_ccu_finish_job()` polls the bus-idle bit of the core that *holds* the frame in software. That core may not have run it and may be clock-gated. Rockchip does not do this in hard mode. | Possible silent stall of the whole board. The poll is advisory only. | **Fix before stage 4:** do not poll in hard mode. |
| V4 | **Chain depth.** Every frame in the chain holds the slot of a core, so at most two frames are in it, from one session or from two. Rockchip allows about 15. | Hard mode cannot show its main benefit; the result is a lower bound. | **Fix before the performance comparison:** let the chain hold one waiting frame per core or more. Frames of one session stay in the order in which they were submitted. |
| V5 | **Chain end.** The rewrite clears the work-enable bit when the chain empties and starts afresh. Rockchip leaves it set and keeps adding. If the bit stays set with an empty list, the rewrite answers every later frame with `-EBUSY`. | Second decode after a pause fails. | Check in stage 4 (repeat after idle). |
| V6 | **One bad frame hurts its neighbour.** On a decode error or IOMMU fault the rewrite stops the chain at once, resets both cores, and fails the *other* frame in the chain with `-EIO`. Rockchip waits until the cores have stopped, resets, and sends the unfinished frames again. In soft mode a neighbour is not touched. The rewrite does send again after a timeout, a session reset or a close (`rk_mpp_hard_ccu_may_resend()`). | A clean stream loses frames beside a corrupt one. That is driver design, not hardware. | **Fix before stage 8:** use the existing resend path for errors too. |
| V7 | **Reset steps.** Rockchip gives each core a soft reset, then a clock-and-reset-unit reset, one core at a time, then resets the CCU. The rewrite stops the CCU, checks that both cores are idle, and pulses all lines together for 10 µs. It has no per-core soft reset. | Recovery may leave a core unusable. | Check in stages 8 and 9: each one ends with a clean decode on both cores. |
| V8 | **Cache registers.** The rewrite writes the cache setup on both cores at chain start; Rockchip's hard path does not. | Low risk; the values are the ones soft mode uses. | Explained. |
| V9 | **Leftovers from soft mode.** Soft mode sets two CCU mode bits. Neither driver clears them for hard mode. | Hard mode after soft mode, without a power cycle, could behave differently. | Explained: the mode is chosen at boot only. Also the reason to refuse a run-time switch. |
| V10 | **Line-buffer setup can fail silently.** If a range check fails, `rk_mpp_rkvdec2_fix_core_rcb_regs()` returns without setting the "fixed RCB" bit. Both cores would then use one core's buffer. | Wrong pictures only when both cores run. | Fix or check before stage 5: refuse hard mode, with a message, if either core lacks the bit. |
| V11 | **IOMMU interrupt on a fault.** Rockchip masks it until recovery; the rewrite does not (soft mode behaves the same). | Many log lines during a fault. | Explained. |
| V12 | **Counters.** `started_`, `dispatched_` and `hw_total_ns_rkvdec_coreN` count the core that *owns* the frame in software. | Core balance looks wrong or right by accident. | Use `/proc/interrupts`: each core has its own line. |
| V13 | **Time limits.** Both allow 500 ms per frame, but the rewrite counts it per core slot. The CCU powers down after 200 ms idle in the rewrite, 2 s in Rockchip's driver. | More power cycles between frames. | Check with a power-stress run in stage 7. |
| V14 | **Hard-only Rockchip bug** `900dde95ad88`: a resent task was put on the running list twice. | Would corrupt the list after a reset. | Explained: fixed in the compared source, and `rk_mpp_hard_ccu_add_job()` skips a frame that is already listed. |
| V15 | **M14** in the [review register](../../../findings/2026-12-20-rewrite-driver-critique-recovery-ownership-rule-duplication.md): an outdated core mask, and a failed trylock that aborted every waiting frame. | Unexplained `-EIO` on clean streams after a kill. | **Both fixed.** The coordinator keeps the core mask once, exactly as written to its register, and a resend waits for the lock of a core instead of giving up. If stage 9 still shows such errors, the cause is something else. |

### Bugs already found by reading

The hard path never ran, so nobody noticed these. The refactor found and fixed
them. They are listed because each is a place to look at first if a stage fails
in an unexpected way:

- The coordinator could be told to use a core that no job kept powered.
- With no core left to use, the coordinator was switched on and stayed busy, so
  every later start failed with `-EBUSY`. There is no test for this one.
- A core that was bound while a chain ran could make the next forced stop take
  the whole decoder out of use until a reboot.
- If a core had read "hard" and its coordinator "soft", starting a job crashed.
- The IOMMU fault handler could read a register of a core that was in reset.

## Choosing the mode for one boot

| Way | For | Against |
|---|---|---|
| **Device-tree overlay loaded by U-Boot** | Works today with no driver change. The same overlay drives the rewrite, the forward port and the vendor kernel, which the control run needs. If U-Boot cannot apply it, it goes back to the plain device tree, which is soft. | Not visible on the kernel command line, so each evidence folder must record the live property. |
| Kernel command-line parameter | Visible in `/proc/cmdline`. | New driver code, rewrite only; no use for the control run. |
| Debugfs switch at run time | Fast. | Unsafe: V9, and the descriptor memory is allocated at probe. |
| A second kernel or device tree | Clear separation. | Slower, and easy to compare two different builds by mistake. |

**Recommendation: the overlay. The driver needs no new knob.** The driver
already reads `rockchip,ccu-mode` when each decoder core probes, treats a missing
value as soft, and falls back to soft with a warning on an invalid one.

If stage 0 shows that U-Boot does not apply overlays here, add exactly this and
nothing more:

| Field | Value |
|---|---|
| Name | `rkvdec_ccu_mode`, on the command line as `rockchip_mpp_rewrite.rkvdec_ccu_mode=` |
| Type and mode | `uint`, `0444` (read-only after boot) |
| Values | `0` follow the device tree, `1` soft, `2` hard |
| Default | `0` |
| Invalid value | one warning, then treated as `0` |
| Read | in the function that reads the device-tree property, once per decoder-core probe |

### Set up the overlay and the one-boot switch

Hard mode must never survive a crash. The switch is one digit in
`/boot/armbianEnv.txt`, overwritten in place. An early service puts it back to
soft on every boot, so **the boot after a hard boot is always soft**, including
after a watchdog reset.

```sh
for m in 1 2; do
  printf '/dts-v1/;\n/plugin/;\n\n&{/rkvdec-ccu@fdc30000} {\n\trockchip,ccu-mode = <%s>;\n};\n' "$m" |
    dtc -I dts -O dtb -o "rkvdec-ccu-mode$m.dtbo" -
done
sudo install -m 0644 rkvdec-ccu-mode?.dtbo /boot/overlay-user/
sudo cp -a /boot/armbianEnv.txt /boot/armbianEnv.before-hard-ccu
grep '^user_overlays=' /boot/armbianEnv.txt || echo none   # expect: none
echo 'user_overlays=rkvdec-ccu-mode1' | sudo tee -a /boot/armbianEnv.txt
sudo install -m 0755 ccu-next-boot /usr/local/sbin/        # script: appendix
sudo install -m 0644 ccu-soft-next-boot.service /etc/systemd/system/
sudo systemctl daemon-reload && sudo systemctl enable ccu-soft-next-boot.service
sync
```

If a `user_overlays=` line already exists, add the name to that line instead.

To run one hard boot:

```sh
sudo ccu-next-boot 2 && sudo reboot
# after the boot:
od -An -tx1 '/proc/device-tree/rkvdec-ccu@fdc30000/rockchip,ccu-mode'  # 00 00 00 02
grep -o 'rkvdec-ccu-mode[12]' /boot/armbianEnv.txt                    # ...mode1
```

If the second line does not say `mode1`, stop: the board is not protected.

## Surviving a wedged board

The failure to plan for is a **silent stall of the whole chip**. No oops, no
panic, no hung-task report and an empty pstore; only the hardware watchdog
recovers it, after about 89 seconds. It has happened at least four times in soft
mode. The [behaviour notes](../../docs/rk3588-video-hardware-behaviour.md) have
the evidence.

| Layer | What to do | What it catches |
|---|---|---|
| Serial console | **Required.** `ttyS2`, 1500000 baud, logged on a second machine (`tio -b 1500000 -t -L /dev/ttyUSB0`). | The last line before a stall. |
| Console level | The board boots with `verbosity=1`, which hides almost everything. Set `verbosity=7` in `armbianEnv.txt` for the campaign and restore it afterwards. | Makes the serial log useful. |
| Work from a second machine | Drive every step over SSH. Do not run it from a desktop or an agent session on the board. | You keep your record of what ran. |
| Netconsole | Optional second copy. It is a module here and needs the **wired** port; that link was down on 2026-12-28. | Warnings and oopses, not a stall. |
| Ramoops | Already on the command line. After a crash look in `/var/lib/systemd/pstore/` ([details](../../../boot-firmware/docs/ramoops-retention.md)). | Oops and panic. An empty folder after a stall is normal. |
| Panic settings, KASAN kernel | `sudo sysctl kernel.panic_on_oops=1 kernel.hung_task_panic=1 kernel.hung_task_timeout_secs=60 kernel.softlockup_panic=1 kernel.panic_on_rcu_stall=1` | Lock-ups where a CPU still runs. |
| Panic settings, release kernel | `sudo sysctl kernel.panic_on_oops=1 kernel.panic_on_rcu_stall=1` | The hung-task and soft-lockup detectors are not built in. |
| Watchdog | `systemctl show -p RuntimeWatchdogUSec` must say `1min` (it did on 2026-12-28). | The stall itself. |
| Journal | `SyncIntervalSec=1s` in a `journald.conf.d` drop-in for the campaign. | Keeps the last seconds of the log. |
| Files | Commit and push all work first. A hard reset loses the last 5 to 30 seconds of writes. `ccu-run step` syncs before and after each step. | |

After any watchdog reset or hang:

1. Do not start another test. **Unplug the power for ten seconds**; a warm reset
   may not clear a stalled video block.
2. Let the board boot soft. Save the serial log, `journalctl -b -1`, and
   `/var/lib/systemd/pstore/`.
3. Prove soft mode still works (stage 0, last command).
4. Write down the last step that started. Repeat it **at most once**, with
   `TRACE=7` and only if the first run did not show where it stopped.

If the board does not reach the service that restores soft mode, boot the rescue
SD card, copy `armbianEnv.before-hard-ccu` over `armbianEnv.txt` on the internal
disk, or select another kernel with
[`kernel-revert.sh`](../../scripts/kernel-revert.sh). Test the SD card **before**
stage 1.

## Phases

| Phase | Exit evidence | Dependencies | State |
|---|---|---|---|
| A. Prepare and measure the ceiling (stage 0) | Soft baseline hashes, noise level, and the busy share of both cores. | Serial console, rescue SD card. | Planned. |
| B. Control run with Rockchip's driver (stages 1 and 2) | Hard mode works or fails on this board, with a soft/hard comparison. | Phase A. | Planned. |
| **Gate 1** | Continue only if the [early exits](#early-exits) do not apply. | A and B. | |
| C. Fix V1, V3, V4, V6 and V10 in the rewrite | KUnit cases pass in the KVM guest, also with KASAN; soft-mode conformance unchanged on the board. | The refactored driver has passed conformance in soft mode on the board, with two frames of one stream overlapping: [met on 2026-12-31](../../../findings/2026-12-31-refactored-rewrite-drivers-first-board-run.md). | Planned. |
| D. Ladder on the KASAN and lockdep kernel (stages 3 to 12) | Every stage passes. | C and a KASAN build of that source; the installed one is older. | Planned. |
| E. Ladder and soak on the release kernel (stage 13) | Every stage passes again, then the soak. | D. | Planned. |
| F. Performance and decision | The numbers and the rule applied to them. | E. | Planned. |

Expected effort: A and B one day, D two days, E one day plus the soak, F half a
day, all without the driver work in C.

## Rules for every stage

- **Soft first.** Run each disruptive stage (8 to 12) in soft mode on the same
  build. A test that fails in soft mode is a separate bug and does not count
  against hard mode.
- **Stop** the campaign, return to soft and investigate, on any of these:
  1. the board stalls, resets, or needs the watchdog;
  2. one decoded picture of a clean stream is wrong;
  3. KASAN, lockdep, or any other kernel report;
  4. on clean streams: a timeout, reset, IOMMU fault, spurious interrupt,
     a core with `recovery_failed` set, or a failed or aborted frame;
  5. a process that cannot be killed, or a later decode that fails.
- Skipping a stage is allowed only if it is written down as "not run".
- Nothing else runs on the board: no builds, no other agents, no browser.

Commands run from the root of this repository. Set this once per boot:

```sh
export WORK=$PWD/../rock-5b/build/hard-ccu
export RUN=$WORK/$(uname -r)/mode$(od -An -tx1 '/proc/device-tree/rkvdec-ccu@fdc30000/rockchip,ccu-mode' | tr -dc '1-9')-$(cut -c1-8 /proc/sys/kernel/random/boot_id)
mkdir -p "$RUN"
{ uname -a; cat /proc/cmdline; sha256sum /sys/kernel/notes; } >"$RUN/identity"
sudo grep -A12 '^# hardware' /sys/kernel/debug/rk_mpp_rewrite/state | tee -a "$RUN/identity"
```

`ccu-run` is in the [appendix](#appendix-helper-scripts). `ccu-run step` records
state, events, counters and the kernel log with
[`mpp-debug-capture.sh`](../../tests/mpp-debug-capture.sh), and fails if a
forbidden counter moved or the log contains a fatal line. Also look at
`failed_job_count`, `aborted_job_count`, `reset_count`, `recovery_failure_count` and
`rkvdec_bus_not_idle_count` in its `counter-delta.tsv`: all must be 0 on clean
streams.

## Stages

### Stage 0: preparation, in soft mode (half a day)

Make the clips. The script also compares hardware with software output.

```sh
for s in "640 480" "1280 720" "1920 1080" "3840 2160"; do
  set -- $s
  W=$1 H=$2 DUR=2 ASSET_DIR=$WORK/clips/$1x$2 OUT=$WORK/diff/$1x$2 \
    bash kernel-drivers/tests/decode-differential.sh || break
done
for d in 640x480 1280x720 1920x1080 3840x2160; do
  printf '%s-h264\t7\t%s/test_h264.h264\n%s-h265\t16777220\t%s/test_h265.h265\n%s-vp9\t10\t%s/test_vp9.ivf\n' \
    $d "$WORK/clips/$d" $d "$WORK/clips/$d" $d "$WORK/clips/$d"
done >"$WORK/all.tsv"
grep 640x480 "$WORK/all.tsv" >"$WORK/small.tsv"
ffmpeg -v error -y -i "$WORK/clips/1920x1080/test_h265.h265" -frames:v 1 -c copy "$WORK/one.h265"
printf 'one\t16777220\t%s\n' "$WORK/one.h265" >"$WORK/one.tsv"
```

These clips are synthetic. Add one real film clip of at least 1,000 frames, in
1080p H.265, as `film.mkv` and as raw `film.h265`:
`ffmpeg -i film.mkv -map 0:v:0 -c copy -bsf:v hevc_mp4toannexb film.h265`.
Add its row to `all.tsv`. If a 10-bit clip is used, compare soft with hard only:
its raw layout differs from FFmpeg's.

Record the reference hashes, then the soft baseline:

```sh
./ccu-run hash "$WORK/all.tsv" 1 "$WORK/reference"
./ccu-run hash "$WORK/one.tsv" 1 "$WORK/reference-one"
sudo bash kernel-drivers/tests/run-conformance.sh --target rewrite --configuration production --only mpp,ffmpeg
```

**Ceiling.** Read the per-core busy time before and after a saturated run:

```sh
D=/sys/kernel/debug/rk_mpp_rewrite
sudo grep . $D/hw_total_ns_rkvdec_core0 $D/hw_total_ns_rkvdec_core1
./ccu-run bench 16777220 "$WORK/film.h265" 8 2000
sudo grep . $D/hw_total_ns_rkvdec_core0 $D/hw_total_ns_rkvdec_core1
```

Busy share = the increase of both values / (2 x the run time in ns). The idle
rest is roughly the most that hard mode could win back. It is slightly too low,
because the driver's busy time includes the wake-up of the interrupt thread.

- **Pass:** all hashes match software output, conformance passes, and an
  overlay boot with `mode1` changes nothing.
- **Then** do one hard boot with *no decode*, on the rewrite, to prove the switch
  and the restore service. Reboot, and check that the board is soft again.
- **Stop:** the overlay does not apply (add the parameter), or the restore
  service did not run.

### Stage 1: Rockchip's driver in hard mode (2 hours)

```sh
sudo bash kernel-drivers/scripts/kernel-revert.sh switch 6.18.68-ysp-rockchip64
sudo reboot                                   # soft reference on this kernel
./ccu-run hash "$WORK/all.tsv" 1 "$RUN/soft"; cmp "$RUN/soft/result" "$WORK/reference/result"
sudo ccu-next-boot 2 && sudo reboot
sudo dmesg | grep 'ccu-mode:'                 # expect: ccu-mode: 2
./ccu-run hash "$WORK/one.tsv" 1 "$RUN/one"
./ccu-run hash "$WORK/small.tsv" 1 "$RUN/small"
./ccu-run hash "$WORK/all.tsv" 1 "$RUN/all1"; cmp "$RUN/all1/result" "$WORK/reference/result"
for n in 2 4; do ./ccu-run hash "$WORK/small.tsv" $n "$RUN/small$n"; done
sudo bash kernel-drivers/tests/run-conformance.sh --target forward-port --configuration production --only mpp,ffmpeg
```

Set the variables again after each reboot. `hash` starts every row of the file at
once, so for the first run of each codec use a file with a single row. `ccu-run
step` cannot be used here: it needs the rewrite's debugfs. Check `sudo dmesg`
after each command instead.

- **Pass:** every hash equals the reference and the kernel log is clean.
- **Read it like this:**

| Rockchip's driver, hard | Rewrite, hard | Meaning |
|---|---|---|
| works | works | Go on to performance. |
| works | fails | A rewrite bug. Start with V1, V3 and V10. |
| fails | not run | Hardware, firmware, device tree or the shared IOMMU, or a bug that both drivers share. One day to explain it, then remove. |
| fails | works | Possible. Judge the rewrite on its own results. |

### Stage 2: how much Rockchip's driver gains (2 hours)

Run the [performance comparison](#performance-comparison) on the forward port,
in the short form: four boots, soft, hard, hard, soft. Four boots only show the
size of a gain; they cannot prove a small one. Afterwards switch back to the
rewrite kernel with `kernel-revert.sh`.

<a id="early-exits"></a>**Gate 1, early exits.** Do not start the driver work if:

- Rockchip's driver fails in hard mode and one day does not explain it; or
- it gains less than 5% throughput **and** less than 10% CPU time per frame at 4
  and at 8 streams, **and** the busy share from stage 0 is 95% or more.

Both lead to "remove". The second one says that even a perfect rewrite has
nothing to win on this board.

### Stage 3: probe and register check, no decode (30 minutes)

From here on: the rewrite with the fixes, first on the KASAN and lockdep kernel
([how to build it](../../docs/debug-kernel.md)).

```sh
sudo ccu-next-boot 2 && sudo reboot
sudo dmesg | grep -E 'hard-ccu|link table dma'
sudo bash kernel-drivers/tests/rewrite-kunit-log-check.sh
sudo grep -A12 '^# hardware' /sys/kernel/debug/rk_mpp_rewrite/state
TRACE=0 ./ccu-run step probe true
```

- **Pass:** both decoder cores print `hard-ccu` and a link table with 1,024-byte
  nodes below 4 GiB; both show `ccu_mode` as `hard`; KUnit is complete; all
  counters are 0.
- **Stop:** `soft` in that column, or any warning.

### Stage 4: one frame (30 minutes)

```sh
TRACE=7 ./ccu-run step one "$PWD/ccu-run" hash "$WORK/one.tsv" 1 "$RUN/one"
for i in $(seq 20); do ./ccu-run hash "$WORK/one.tsv" 1 "$RUN/one-idle" || break; sleep 1; done
for i in $(seq 20); do ./ccu-run hash "$WORK/one.tsv" 1 "$RUN/one-warm" || break; done
```

- **Pass:** the hash equals `$WORK/reference-one`; each run adds exactly one
  decoder interrupt in `/proc/interrupts`; the event list shows queued,
  dispatch, started, irq, done.
- **What it proves:** descriptor layout, doorbell, interrupt, read-back, and the
  restart after the block powered down (first loop, V5).
- **On a stall:** repeat with one core. After a hard boot, before any decode:
  `echo fdc40100.video-codec | sudo tee /sys/bus/platform/drivers/rk-mpp-rewrite-hw/unbind`.
  If one core works and two do not, suspect clock gating or V3.

### Stage 5: one stream, each codec and size (1 hour)

One stream can have a frame on each core. So this is the first stage with a real
chain. Run it twice: first with core 1 unbound as in stage 4, so that the chain
never holds more than one frame, then with both cores and a new `RUN` directory.

```sh
while IFS= read -r row; do
  printf '%s\n' "$row" >"$RUN/row.tsv"; name=${row%%$'\t'*}
  ./ccu-run step "single-$name" "$PWD/ccu-run" hash "$RUN/row.tsv" 1 "$RUN/h-$name" </dev/null || break
done <"$WORK/all.tsv"
cat "$RUN"/h-*/result | sort | diff - <(sort "$WORK/reference/result")
```

- **Pass:** no difference from the reference; all counters clean.
- **Stop:** if it works with one core and not with two, look at V1 first for a
  timeout, and at V1 or V10 for a wrong picture. If the same clip is also wrong
  in soft mode with two cores, the problem is the overlap itself and not hard
  CCU.

### Stage 6: two streams in one chain (1 hour)

```sh
grep 640x480-h265 "$WORK/all.tsv" >"$RUN/two.tsv"
for i in 1 2 3 4 5; do
  ./ccu-run step "two-$i" "$PWD/ccu-run" hash "$RUN/two.tsv" 2 "$RUN/two-$i" || break
done
grep video-codec /proc/interrupts
```

- **Pass:** each `result` has one line with count 2 and the reference hash; both
  cores raised interrupts; the total equals the number of frames.
- **Stop:** a timeout here points to V1 first, a wrong picture to V1 or V10.

### Stage 7: many streams, mixed codecs and sizes (2 hours)

```sh
for n in 2 4 8; do ./ccu-run step "small-x$n" "$PWD/ccu-run" hash "$WORK/small.tsv" $n "$RUN/small$n" || break; done
./ccu-run step mixed "$PWD/ccu-run" hash "$WORK/all.tsv" 1 "$RUN/mixed"
diff <(sort "$RUN/mixed/result") <(sort "$WORK/reference/result")
sudo env PAIR_CASES='mpi_dec_mt_h264 mpi_dec_h265 mpi_dec_h264 mpi_dec_mt_h265 mpi_dec_vp9' \
  bash kernel-drivers/tests/rewrite-case-pair-matrix.sh
sudo bash kernel-drivers/tests/pm-stress-knobs.sh apply      # power down at once
./ccu-run step pm "$PWD/ccu-run" hash "$WORK/small.tsv" 2 "$RUN/pm"
sudo bash kernel-drivers/tests/pm-stress-knobs.sh restore
```

`small.tsv` with 8 copies is 24 streams. If memory runs out, that is not a
driver result; use fewer.

- **Pass:** one hash per clip, equal to the reference; both cores active; clean
  counters; the pair matrix completes.
- **Also** play two film clips side by side for ten minutes and watch them.

### Stage 8: corrupt streams (1 hour, soft first)

```sh
python3 kernel-drivers/tests/rewrite-corrupt-stream.py \
  --input "$WORK/clips/1920x1080/test_h265.h265" --output "$WORK/bad.h265"
export FORBID_POSITIVE_COUNTERS='mpp:timeout_count mpp:recovery_failure_count mpp:iommu_fault_count'
./ccu-run step bad-alone mpi_dec_test -i "$WORK/bad.h265" -t 16777220 -n 0 -v q
touch "$RUN/keep"
while [ -e "$RUN/keep" ]; do mpi_dec_test -i "$WORK/bad.h265" -t 16777220 -n 0 -v q >/dev/null 2>&1; done &
./ccu-run step bystander "$PWD/ccu-run" hash "$WORK/small.tsv" 2 "$RUN/bystander"
rm "$RUN/keep"; wait; unset FORBID_POSITIVE_COUNTERS
sudo env OUT="$RUN/reset-contention" RESET_DURATION_S=60 bash kernel-drivers/tests/rewrite-reset-contention.sh
./ccu-run step after-bad "$PWD/ccu-run" hash "$WORK/small.tsv" 1 "$RUN/after-bad"
```

The corruptor handles H.264 and H.265 only, so VP9 errors stay untested.

The exit status of `bad-alone` does not matter; its counters and log do.

- **Pass:** the bad stream reaches the error path (`reset_count` rises); the
  clean streams beside it stay **bit-exact**; the last command is clean.
- **Known limit:** without the V6 fix the clean streams lose frames. Then hard
  mode cannot become the default, whatever the speed.

### Stage 9: kill, close and reset under load (1 hour, soft first)

```sh
sudo env OUT="$RUN/kill-reset" RECOVERY_CASES='kill reset' RECOVERY_LOOPS=10 \
  RECOVERY_WORKLOAD_CMD="$PWD/ccu-run bench 16777220 $WORK/clips/1920x1080/test_h265.h265 4 3000" \
  bash kernel-drivers/tests/rewrite-recovery-stress.sh
./ccu-run step after-kill "$PWD/ccu-run" hash "$WORK/small.tsv" 2 "$RUN/after-kill"
```

- **Pass:** every loop recovers; the decode afterwards is clean; no process is
  left in state D. Kill one of four streams by hand as well: the other three must
  finish bit-exact (V15).

### Stage 10: unbind and rebind (1 hour, soft first)

Core 1 first. Core 0 shares its power domain with the CCU and owns the shared
IOMMU domain, so it is the harder case and gets its own boot.

```sh
sudo env OUT="$RUN/unbind1" RECOVERY_CASES=unbind RECOVERY_LOOPS=5 \
  RECOVERY_UNBIND_TARGETS=rk-mpp-rewrite-hw:fdc40100.video-codec \
  RECOVERY_WORKLOAD_CMD="$PWD/ccu-run bench 16777220 $WORK/clips/1920x1080/test_h265.h265 4 3000" \
  bash kernel-drivers/tests/rewrite-recovery-stress.sh
./ccu-run step after-unbind "$PWD/ccu-run" hash "$WORK/small.tsv" 2 "$RUN/after-unbind"
```

- **Pass:** active frames end with an error code, unbind returns, and after the
  rebind both cores show `hard` and decode correctly. Unbind under load has not
  run in soft mode on the current source either.

### Stage 11: suspend and resume (1 hour, soft first)

```sh
for i in $(seq 10); do
  sudo /usr/sbin/rtcwake -m mem -s 30 || break
  ./ccu-run step "resume-$i" "$PWD/ccu-run" hash "$WORK/small.tsv" 1 "$RUN/resume-$i" || break
done
```

Then three more with a decode running.

- **Pass:** the same behaviour as soft mode. A refused suspend (`-EBUSY`) while a
  decode runs is a known open item (R13), not a hard-mode failure.
- If the board does not resume in soft mode, record "not run".

### Stage 12: injected timeout and IOMMU fault

**Blocked** until the fault-injection knobs of the
[consolidation plan](../../docs/rewrite-consolidation-plan.md) (Phase 1) exist.
Do not replace them with a hand-made bad request. When they exist, inject one
timeout and one fault, with one stream and then with four, and repeat 20 times.

- **Pass:** the affected frame ends with an error, the other streams stay
  bit-exact (resend works), and no frame is completed twice (V14).

### Stage 13: release kernel, conformance and soak (1 day plus the soak)

Timing on a KASAN kernel is slower, which can hide V1. Repeat stages 3 to 11 on
the release build of the same source. Then:

```sh
sudo bash kernel-drivers/tests/run-conformance.sh --target rewrite --configuration production
./ccu-run hash "$WORK/all.tsv" 2 "$RUN/soak-ref"
end=$(( $(date +%s) + 86400 ))
while [ "$(date +%s)" -lt "$end" ]; do
  ./ccu-run hash "$WORK/all.tsv" 2 "$RUN/soak" >/dev/null || break
  cmp "$RUN/soak/result" "$RUN/soak-ref/result" || break
  date +%s >"$RUN/soak-last-good"
done
```

Run this inside `tmux`. Compare `soak-ref` with the reference hashes by hand
first: each count is 2 and each hash the same.

- **Pass:** the full conformance set; 24 hours on the release kernel and 8 hours
  on the KASAN kernel with no difference, no stop condition, and lockdep still
  active at the end (`debug_locks: 1` in `/proc/lockdep_stats`).

## Performance comparison

Release kernel only, with V4 fixed. If V4 is not fixed, the result is a lower
bound and cannot support "remove for lack of speed" on its own; use the stage 2
numbers for that.

### What to measure

| Metric | How | Notes |
|---|---|---|
| Throughput at 1, 2, 4, 8 streams | `fps` from `ccu-run bench` | Choose the frame count so that each run lasts at least 10 s. |
| **CPU time per frame** | `cpu_ms_per_frame` from `ccu-run bench` | Whole board, 10 ms resolution over the run. |
| Interrupts per frame | `irq_per_frame` | Soft mode is 1.0. Hard mode also raises one per frame by design, so expect no gain. |
| Core balance | `core0_share` | From each core's interrupt line. 0.45 to 0.55 is balanced. |
| Frame latency p50, p95, p99, maximum | Four copies of `ffmpeg -v error -re -stream_loop -1 -t 60 -c:v hevc_rkmpp -i film.mkv -f null -`, with the kernel's `sys_enter_ioctl` and `sys_exit_ioctl` trace events. Latency = entry of the send call to exit of the matching wait, per thread. | Real-time playback; in a saturated run latency only shows the queue. Works on both drivers. **Needs a small parser that does not exist yet.** |
| Power | An external USB-C meter, average over 5 minutes at 4 streams, equal frame rate | The board has no power sensor. Leave it out if there is no meter. |

Clips: 1080p H.265 film (primary), 1080p H.264, 2160p H.265.

### How to run it

1. Set the `performance` governor on all CPU clusters, a fixed fan speed, no
   desktop session. Start only below 60 °C package temperature. Check that the
   board is idle: `mpstat 10 1` shows at least 99% idle.
2. Eight boots in this order: soft, hard, hard, soft, hard, soft, soft, hard.
3. In each boot: one warm-up run that is thrown away, then every clip and stream
   count three times, in random order. Keep the median of the three.

```sh
for r in 1 2 3; do
  for n in $(shuf -e 1 2 4 8); do
    ./ccu-run bench 16777220 "$WORK/film.h265" "$n" 6000 | tee -a "$RUN/bench-film"
  done
done
```

This is about 10 minutes per boot for each clip.

### Difference or noise

One boot gives one value per metric. The runs inside a boot are not independent.

- **Noise level:** the largest minus the smallest of the four soft values, as a
  percentage of their median. If it exceeds 3% for throughput or 5% for CPU
  time, find the disturbance and start again. Do not average it away.
- **A difference is real** only if all four hard values lie on the same side of
  all four soft values. By chance that happens in 1 of 70 cases for a given
  direction. Its size is the difference of the two medians.
- Anything else is "no difference", also when the medians differ. A veto in the
  decision rule also needs a real difference.
- The primary metrics are throughput and CPU time per frame for the 1080p H.265
  film at **4 streams**. The other results can veto (see below) but cannot make
  the case, because with many metrics one of them will look good by chance.

## Decision rule

Confirm or change these numbers **before stage 1**, then leave them alone. They
are proposals. The reasoning: soft mode works today, Rockchip ships it as the
default, and hard mode costs about 1,700 production lines and 1,650 test lines.
That is about 12% of the driver's production code. It must earn that.

| Outcome | All of these |
|---|---|
| **Default** | Stages 3 to 13 pass on both kernels, stage 12 included. At 4 streams: throughput at least **10%** higher, *or* CPU time per frame at least **20%** lower with throughput no more than 2% lower. No veto: throughput at 1 stream no more than 2% lower, p99 latency no more than 5% higher, power no more than 3% higher. Clean streams beside a corrupt one stay bit-exact. |
| **Option** (soft stays the default) | Stages 3 to 11 and 13 pass; a loss for neighbours of a corrupt stream is allowed if documented. At 4 or 8 streams: throughput at least **5%** higher *or* CPU time per frame at least **10%** lower. The owner accepts the running cost: stages 3 to 9 in hard mode, about a day, for every new kernel series and every change to the scheduler or recovery code. |
| **Remove** | Anything else. In particular: an early exit at gate 1; a stage that still fails after two rounds of fixes; ten working days after the first hard boot without a pass; or nobody will run the option's tests. |

An untested option is worse than none, so "keep it, but do not test it" is not
one of the choices.

If the result is mixed:

| Result | Decision |
|---|---|
| Faster, but neighbours of a corrupt stream lose frames | Option at most. |
| Gain only at 8 streams | Option at most. |
| Faster for one codec, slower for another | Option at most; the veto decides. |
| Rockchip's driver gains, the rewrite does not | One round on chain depth (V4). Then judge what is measured. |
| Correct on KASAN, wrong on the release kernel (or the reverse) | Failed. Timing is part of the result. |
| One unexplained stall in the whole campaign | Not the default. Option only if 48 further hours of soak are clean. |
| Stage 12 still blocked | Not the default yet. The other two outcomes can be decided. |

If the rule says "default", make it the default in the alpha package for 30 days
of normal use first. One board is a small sample.

## What each outcome means in code

Hard CCU has its own files behind a small table of functions
(`struct rk_mpp_group_ops`), and one line in `rk_mpp_rkvdec2_init()` chooses it.
That keeps all three cheap.

| | Default | Option | Remove |
|---|---|---|---|
| Device tree | `rockchip,ccu-mode = <2>` in the board's CCU node, one line. This also switches Rockchip's driver if it uses the same device tree, so change only the rewrite's. | Stays `<1>`. Ship the `mode2` overlay and one paragraph on how to use it. | Stays `<1>`. The driver still reads the property: `<2>` gives the existing warning and soft mode. |
| Driver | No change. The soft path stays as the fallback. | No change. | Delete `mpp_rkvdec2_hard_ccu.c`, its header and its KUnit file, the line that selects them, and small hunks in 13 other files: the group functions and what only they use. This was tried on 2026-12-29: about 1,700 production lines go, KUnit passes, and the simulated hardware sees the same register accesses in soft mode. |
| Must stay | Soft mode and its tests. | Both. | The power hold on both cores, the coordinator lock, the shared-domain check and the `ccu_mode` column. Soft mode or the scripts need them. |
| Tests | Conformance in hard mode; a short soft run as well. | The running cost above. | The hard-only rows of the recovery matrix go. |
| Records | Finding, `status.md`, D1 closed. | Same, with the date of the next rerun. | Same. Git history and Rockchip's driver keep the code. |

## Dependencies and risks

- The campaign needs the board for itself. Other work on it must stop.
- A KASAN kernel from the fixed source must be built and booted first; none from
  the current source has run.
- Stage 12 depends on Phase 1 of the consolidation plan.
- The latency parser must be written and tried in soft mode.
- Rockchip's driver in hard mode can wedge the board too. It is a control, not a
  safe reference.
- A pass on one board and one firmware version is evidence for that combination.

## Public/private boundary

This plan uses only valid streams, the repository's stream corruptor, and
recovery tests that are already public. It contains no memory-corruption
reproducer. If a stage finds a memory-safety bug, stop, keep the inputs and logs
out of this repository, and continue in the private `rock-5b-security`
repository.

## Definition of done

- One dated finding holds the stage results, the numbers and the exact kernel
  identities. Logs stay under `../rock-5b/build/hard-ccu/`.
- D1 in the [consolidation plan](../../docs/rewrite-consolidation-plan.md) is
  closed, and the [hard-CCU finding](../../iommu/docs/rewrite-hard-ccu-finding.md)
  and [`status.md`](../../../status.md) say the same.
- The outcome is carried out in code and device tree, or has an owner and a date.
- The board is restored. Remove the journald drop-in, select the normal kernel,
  run the commands below and reboot; the mode then reads `00 00 00 01`.

```sh
sudo systemctl disable --now ccu-soft-next-boot.service
sudo rm /etc/systemd/system/ccu-soft-next-boot.service /usr/local/sbin/ccu-next-boot
sudo cp /boot/armbianEnv.before-hard-ccu /boot/armbianEnv.txt && sync
sudo rm /boot/overlay-user/rkvdec-ccu-mode?.dtbo
```

## Appendix: helper scripts

If the plan is adopted, add `ccu-run` to
[`kernel-drivers/tests`](../../tests/README.md) and delete it from here.

`ccu-next-boot`:

```sh
#!/bin/sh
# usage: ccu-next-boot 1|2     1 = soft, 2 = hard
# Overwrites one digit of armbianEnv.txt in place, so there is no moment
# at which the file is missing, truncated or renamed.
set -eu
env=${ENV_FILE:-/boot/armbianEnv.txt}
key=${CCU_KEY:-rkvdec-ccu-mode}
case "${1:-}" in 1|2) ;; *) echo "usage: $0 1|2" >&2; exit 2 ;; esac
off=$(grep -bo "${key}[12]" "$env" | head -n1 | cut -d: -f1)
[ -n "$off" ] || { echo "${key}<digit> is not in $env" >&2; exit 1; }
printf %s "$1" | dd of="$env" bs=1 seek=$((off + ${#key})) \
	conv=notrunc,fsync status=none
grep -o "${key}[12]" "$env"
```

`ccu-soft-next-boot.service`:

```ini
[Unit]
Description=Return the next boot to soft CCU
DefaultDependencies=no
RequiresMountsFor=/boot
After=systemd-remount-fs.service
Before=sysinit.target

[Service]
Type=oneshot
ExecStart=/usr/local/sbin/ccu-next-boot 1

[Install]
WantedBy=sysinit.target
```

`ccu-run`:

```bash
#!/usr/bin/env bash
# usage: ccu-run hash  CLIPS.tsv COPIES OUT_DIR
#        ccu-run bench CODING_ID FILE COPIES FRAMES_PER_COPY
#        ccu-run step  NAME COMMAND [ARG...]
# CLIPS.tsv has three tab-separated columns: name, MPP coding id, file.
set -uo pipefail
TESTS=${TESTS:-kernel-drivers/tests}
SUDO=${SUDO-sudo}

irqs() { awk '/fdc38100/{for(i=2;i<10;i++)a+=$i} /fdc40100/{for(i=2;i<10;i++)b+=$i}
	END{print a+0, b+0}' /proc/interrupts; }
busy() { awk '/^cpu /{print $2+$3+$4+$7+$8}' /proc/stat; }

hash_one() { # name coding file out copy
	mpi_dec_test -i "$3" -t "$2" -n 0 -v q \
		-o >(sha256sum | cut -d' ' -f1 >"$4/$1.$5.sha256") \
		>"$4/$1.$5.log" 2>&1
	echo "$1.$5 rc=$?" >>"$4/status"
}

case "${1:-}" in
hash)
	mkdir -p "$4"; : >"$4/status"
	while IFS=$'\t' read -r name coding file; do
		for n in $(seq "$3"); do hash_one "$name" "$coding" "$file" "$4" "$n" & done
	done <"$2"
	wait; sleep 1; sync
	# one line per clip and distinct hash: count, clip, hash
	for f in "$4"/*.sha256; do n=${f##*/}; echo "${n%.*.sha256} $(cat "$f")"; done |
		sort | uniq -c | tee "$4/result"
	! grep -v 'rc=0$' "$4/status"
	;;
bench)
	total=$(($4 * $5))
	read -r a0 b0 < <(irqs); c0=$(busy); t0=$(date +%s%N)
	for _ in $(seq "$4"); do
		mpi_dec_test -i "$3" -t "$2" -n "$5" -v q >/dev/null 2>&1 &
	done
	wait
	t1=$(date +%s%N); c1=$(busy); read -r a1 b1 < <(irqs)
	awk -v f="$total" -v ns=$((t1 - t0)) -v j=$((c1 - c0)) -v n="$4" \
		-v a=$((a1 - a0)) -v b=$((b1 - b0)) 'BEGIN {
		printf "streams=%d frames=%d s=%.2f fps=%.1f cpu_ms_per_frame=%.3f irq_per_frame=%.3f core0_share=%.3f\n",
			n, f, ns/1e9, f*1e9/ns, j*10/f, (a+b)/f, (a+b) ? a/(a+b) : 0 }'
	;;
step)
	out=${RUN:?set RUN to the evidence directory}/$2; shift 2; sync
	$SUDO bash "$TESTS/mpp-debug-capture.sh" -o "$out" \
		--trace-mask "${TRACE:-0}" -- "$@"
	rc=$?
	$SUDO chown -R "$(id -u):$(id -g)" "$RUN"
	# shellcheck source=/dev/null
	. "$TESTS/suite-common.sh"
	if grep -E "$SUITE_DMESG_FATAL_RE" "$out/dmesg-new.txt"; then rc=1; fi
	COUNTERS_FILE=$out/counter-delta.tsv REQUIRE_COUNTER_FILE=1 \
		bash "$TESTS/debugfs-counter-check.sh" || rc=1
	sync
	echo "step rc=$rc evidence=$out"
	exit "$rc"
	;;
*) sed -n 2,5p "$0"; exit 2 ;;
esac
```

## Driver work before the ladder

Each is a separate commit that touches only hard CCU:

| Change | For | KUnit case to add |
|---|---|---|
| One node ring per coordinator; the next pointer is final before the doorbell | V1 | Published nodes never change their next pointer, except in a resend after a reset |
| No bus-idle poll in hard mode | V3 | A completion does not touch the registers of the core that holds the job |
| Hard mode refused, with a message, if a core's RCB setup fails | V10 | A range failure gives an error, not silence |
| Send again after a decode error or IOMMU fault | V6 | The neighbour's frame is sent again once and completes once |
| More than one waiting frame | V4 | Two sessions queue behind one core; the frames of one session keep their order |
| Optional: count link interrupts per core and show the CCU's decoded and total counts in `state` | V12 | |

### What this plan needs from the driver

A change to one of these needs a change here:

1. **The device-tree contract.** `rockchip,ccu-mode` is read once per probe in
   `rk_mpp_rkvdec2_read_ccu_mode()`: 1 soft, 2 hard, missing means soft, invalid
   means a warning and soft.
2. **What the stages read:** the words `hard-ccu` and `soft-ccu` in the probe line,
   the `rkvdec link table dma` line, the `ccu_mode` column in `state`, and the
   names of the counters, of the events and of the `trace_mask` bits.
3. **The start order and barriers** listed under
   [the same in both](#the-same-in-both-so-not-a-suspect), with the IOTLB flush
   before every doorbell.
4. **Rebind:** an unbound and rebound core reads the mode and allocates its
   descriptors again.
5. **The KUnit cases of hard CCU,** in their own suite and file. Until stage 3
   they are the only guard against mistakes in this code. If hard CCU ever gets a
   Kconfig switch, the build without it needs a test lane too.
