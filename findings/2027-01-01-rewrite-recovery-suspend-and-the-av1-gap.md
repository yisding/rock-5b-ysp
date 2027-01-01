# What recovery and suspend rest on in the rewrite drivers, and how AV1 could recover

> Scope: `kernel-drivers` — stopping a core after an error, system suspend, and the AV1 decoder
> Source: local refactor `5abd2673c33f` — `mpp_reset.c` `rk_mpp_hw_reset()`, `mpp_hw.c` `rk_mpp_hw_stop_until_quiet()`, `drivers/pmdomain/rockchip/pm-domains.c` `rockchip_pd_power()`, `rk3588-base.dtsi`
> Date: 2027-01-01
> Trust: **SOURCE-INSPECTED**; nothing here has run on the board unless a sentence says so

## Result

The refactored drivers depend on three things that they have not yet had to show on
the board:

| What | What it rests on | If it does not hold |
|---|---|---|
| A decoder or encoder core has stopped after an error | The reset call returned without an error | The core may still write to memory that has been given back |
| Suspend under load | Every running job ends in time | Suspend is refused with `-EBUSY`, and the system stays awake |
| A core that will not stop | The driver tries again every second, without an end | Unbinding the driver hangs, and so can a reboot |

In the board run of 2026-12-31 the counters for timeouts, IOMMU faults and failed
recoveries all stayed at 0. It was a good run, but it says nothing about recovery.
The older driver has more behind it for the first row: in August it reset the decoder
after damaged H.265 frames thousands of times, and
[17 runs in a row](2026-08-01-rewrite-soft-ccu-cross-core-reset-wedge.md) stayed clean
once resets were serialized.

## AV1 is lost after the first error

After an error interrupt, a timeout or an IOMMU fault the driver resets the AV1
decoder. It then treats even a successful reset as "not proven", cuts the decoder
off from memory and keeps it off. No program can decode AV1 until the next reboot.
A program that is merely closed or killed no longer causes this.

The rule is stricter than for the other codecs, where the same reset counts as
proof. The stated reason is that AV1 has no documented signal that its memory
accesses are finished. That is right for the decoder's own registers.

**The power controller can give the answer.** Before it switches a domain off,
`rockchip_pd_power()` asks that domain's bus interface to finish, and waits up to
10 ms each for the acknowledgement and the idle status. If either does not come,
the domain stays on and the call fails. So a domain that is off is proof that the
bus was quiet.

- AV1 has a domain of its own with these bits. In the device tree only the decoder
  and its IOMMU use it.
- It is a routine path: the decoder is powered off after 200 ms without work.

The reset we do today is the riskier way. AV1 is the only core whose reset list
includes the two bus-interface resets. The driver pulses all four, without asking
the bus to go idle first. The vendor driver asks first and resets only the decoder;
on our device tree that request is switched off, and in the forward port it is an
empty function. The mainline `hantro` driver does not reset this decoder at all: it
fails the frame and goes on.

| After an AV1 error | For | Against |
|---|---|---|
| Keep it off until reboot (today) | Cannot corrupt memory | One bad frame costs every program AV1 |
| Trust the reset, as for other codecs | Smallest change | The bus-interface reset without an idle request stays |
| Fail the frame and go on, as in mainline | Simple | No proof after a timeout |
| **Power the domain off, go on if it is off** | A real proof, no reset, a routine path | Costs a power cycle per bad frame; needs a check that the domain is really off |

The last one is the recommendation: no reset for AV1; power decoder and IOMMU off;
if the domain is off, release the buffers and continue; if not, keep AV1 off as
today. It is a proposal. Nothing has been built.

## First find out what the hardware does

Nobody has seen how this decoder reacts to a damaged frame. It may report an error,
hang, or finish as if nothing were wrong: AV1's entropy decoder makes a picture of
almost any bytes. Only the first two lead to the loss.

[`rewrite-av1-recovery.sh`](../kernel-drivers/tests/rewrite-av1-recovery.sh) answers
that. It decodes clips with five kinds of damage, notes which driver counters
moved, asks whether AV1 is still offered, and compares a good clip before and after.
[`rewrite-corrupt-av1.py`](../kernel-drivers/tests/rewrite-corrupt-av1.py) makes the
clips. Both were checked without the decoder on 2027-01-01:

- All headers of ten damaged clips are equal to the originals, apart from the size
  fields, as read by FFmpeg's `trace_headers`.
- The software decoder dav1d reports errors on every one of them.
- With a pretend driver and decoder the script tells "lost", "kept", "nothing was
  provoked" and "wrong pictures afterwards" apart
  (`scripts/tests/test_av1_recovery.py`).

## Two limits of this board

- **Full suspend would lose the disk.** `pcie-dw-rockchip.c` in 6.18 has no suspend
  support, and the NVMe root disk and the Wi-Fi are on PCIe. So the driver's suspend
  path can only be tested by stopping the suspend before the PCIe controllers go
  down. The maxline kernel [carries patches for this](../kernel-versions/maxline/board-support.md),
  which are untested here.
- **A stuck frame can end FFmpeg first.** The driver gives a job 500 ms, FFmpeg
  [gives up after about 400 ms](2027-01-01-ffmpeg-rkmpp-gives-up-before-the-driver.md).

## Verification gate

First a kernel that [does not time out good frames](2027-01-01-rewrite-clock-started-before-the-hardware.md#verification-gate):
a false timeout resets a core, which is what these steps try to provoke under control. Then, in this order,
because each step can cost more than the one before:

1. Suspend and resume under load, on the KASAN kernel.
2. `sudo EXPECT=clean bash rewrite-reset-contention.sh`: damaged H.265. In August
   this kind of reset [froze the board](2026-08-01-rewrite-soft-ccu-cross-core-reset-wedge.md);
   the cause has been fixed since.
3. `sudo AV1_MAY_BE_LOST=1 bash rewrite-av1-recovery.sh`. Reboot if AV1 is lost.
4. Timeouts and IOMMU faults on purpose. There is no good test for these yet.

If step 3 loses AV1, build the power-off recovery and repeat with `EXPECT=kept`.
If the decoder reports no error for any clip, the loss is rarer than feared, and a
timeout or a fault has to be forced to test it.

## Boundary

That a domain which is off proves a quiet bus is read from the code and the meaning
of the idle request; no manual says so for this decoder. Whether the request is
answered while the decoder hangs is unknown, and it is the case that matters most.
