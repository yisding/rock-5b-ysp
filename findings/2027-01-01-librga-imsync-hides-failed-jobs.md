# librga reported failed RGA jobs as finished, so FFmpeg delivered wrong frames; and FFmpeg dropped requests for RGA2

> Scope: librga `imsync()`, the RKRGA filters of ffmpeg-rockchip, and RGA2/RGA3 on RK3588
> Source: librga `yisding/librga` `main` `957cbdff38c3` (before: `26a50ef`, `core/rga_sync.cpp`
> `rga_sync_wait()`); FFmpeg `yisding/ffmpeg-rockchip-81` `fix/rkmpp-output-timeout`
> `4101d237c38e` (before: `52244650d8`, `libavfilter/rkrga_common.c` `verify_rga_frame_info()`)
> Date: 2027-01-01
> Trust: MEASURED, ROOT-CAUSED for the two userspace defects; the rotation difference is
> PARTIAL (cause unknown)

## Result

All runs were on `6.18.71-video-rewrite-kasan-rockchip64` (the refactored, unpublished rewrite
drivers, `3a94f0ec108f`), with test pictures from FFmpeg's `testsrc2`.

**librga hid failures.** `imsync()` waits for the release fence of an asynchronous job with
`poll()`. That says that the fence has signaled, not whether the job failed. Both the rewrite
and the forward-port driver signal the fence of a failed job with an error, but nobody read it,
so the caller got `IM_STATUS_SUCCESS`. FFmpeg's RGA filters then passed on a frame that was
never written and exited with 0.

| Jobs on RGA2 | Installed librga `26a50ef` | librga `957cbdf` |
|---|---|---|
| 4K RGBA copies, 36 in each of two runs | 6 and 6 failed, none reported | 6 and 18 failed, all reported |
| FFmpeg, 4K NV12 to 1080p ARGB | exit code 0 with 8 of 33, and 29 of 43, jobs failed | stops with "RGA sync failed", 4 of 4 runs |

No good job was reported as failed. The fix asks the kernel for the status of the fence
(`SYNC_IOC_FILE_INFO`) after the wait. It also closes the fence on failure, which callers leave
to `imsync()`. Where the kernel does not know that ioctl, nothing changes.

**Why the jobs fail** was known already: RGA2 reaches only 4 GiB, and one mapping through the
kernel's bounce buffer can be at most 256 KiB. The system heap hands out pieces of 1 MiB. If one of them
lies above 4 GiB, the mapping ends with `-EIO`, even though the bounce buffer is nearly empty
([cause](2026-08-05-rewrite-rga2-dmabuf-userptr-bounce-followup.md#dma-buf-root-cause-and-fix)).
The driver then moves the job to RGA3, unless RGA3 cannot do it or the caller asked for RGA2.
The result depends on where the memory lies, so it changes from run to run. A 1280x720 quarter
turn on RGA2 failed in all 9 jobs and gave black frames; at 640x360 all jobs passed.

**FFmpeg dropped requests for RGA2.** On a chip with both engines, `core=rga2_core0` was reset to
"any core": the filter marks RGA3 as unavailable for such a request, and a later step took that
for a chip with one engine. Of 43 jobs, 1 (`scale_rkrga`) and 3 (`vpp_rkrga` with a quarter turn)
ran on RGA2. With `4101d237c38e` all 43 do. Jobs without a request and jobs for an RGA3 core go
where they went before, with the same pictures. The two fixes belong together: the FFmpeg one
sends more jobs to RGA2, and the FFmpeg package therefore needs the new librga.

## Open: quarter turns on RGA3 differ between runs

The same 1280x720 NV12 video, turned by 90 degrees on RGA3, does not give the same pictures
twice. In the frames looked at, 2 to 419 bytes differed, by up to 102 levels, in the first 57
rows. No job reports an error.

| On RGA3, 30 frames, 5 runs each | Frames that differ between runs |
|---|---|
| Scaling only | 0 |
| Half turn with scaling | 0 |
| Quarter turn with scaling | 7 |
| Quarter turn without scaling | 5 |
| Quarter turn with scaling, one job at a time (`async_depth=0`) | 27 to 29 |

It happens on either RGA3 core and with the old librga too. Waiting 20 ms before reading the
picture changes nothing. It does not look like the
[corruption of August](2026-08-07-rga3-cross-process-vpp-corruption-lead.md), which ruined whole
frames. The conformance case for quarter turns compares by PSNR with a threshold, so it may not
notice this.

## Boundary

- Nothing here ran on another kernel. For the forward-port driver only the code was read. Whether
  the published rewrite driver or the forward port has the rotation difference is unknown, so it
  may or may not come from the refactoring.
- librga's array calls (`imfillArray()` and the like) can still lose an error when they run
  asynchronously: merging fences drops the ones that have already signaled.
- An overlay of RGB pictures on RGA2 is refused by this driver (`-EOPNOTSUPP`). With
  `core=rga2_core0` it ran on RGA3 before and now fails.
- FFmpeg was tested as a small build with the RGA filters, not as the full package.

## Verification gate

1. Run the quarter-turn comparison on a forward-port kernel and on the published rewrite kernel.
   This has to be settled before the refactored drivers are published.
2. Install both packages and repeat the 4K to ARGB conversion: it must either finish with correct
   frames or stop with an error.
