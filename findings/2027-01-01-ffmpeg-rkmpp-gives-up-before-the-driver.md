# FFmpeg's rkmpp decoder gives up on a slow frame before the kernel driver does

> Scope: `video-libraries/ffmpeg` with either kernel driver
> Source: `yisding/ffmpeg-rockchip` @ `4101d237c38e`, `libavcodec/rkmppdec.c` `rkmpp_decode_receive_frame()` and `rkmpp_get_frame()`, `libavcodec/decode.c` `avcodec_send_packet()`, `fftools/ffmpeg_dec.c` `packet_decode()`
> Date: 2027-01-01
> Trust: **SOURCE-INSPECTED**; not reproduced

## Result

When decoding stalls for about 400 ms, the `ffmpeg` program can stop with "A decoder
returned an unexpected error code. This is a bug, please report it." The kernel
drivers allow a job 500 ms before they call it a timeout. So one frame that takes too
long can end the program before the driver can fail that frame and go on.

How it happens, once MPP's input queue is full:

1. The decoder holds packet A, which MPP does not take. It waits 100 ms for a frame,
   gets none, and answers "try again".
2. `avcodec_send_packet()` tries once and `avcodec_receive_frame()` once more, so each
   packet waits up to 200 ms.
3. Packet B is then kept in libavcodec's own buffer, for another 200 ms.
4. Packet C finds that buffer full. `avcodec_send_packet()` returns `EAGAIN`, which
   `ffmpeg` does not expect, since it always fetches all frames first.

This is a likely explanation for the `h264_rkmpp` `AVERROR_BUG` seen
[in August](2026-08-07-rewrite-mpp-same-session-dual-core-dispatch-race.md), and it
means that a stall such as the
[1.16 s pause of 2026-12-31](2026-12-31-refactored-rewrite-drivers-first-board-run.md)
could end a transcode. That pause hit `mpi_dec_test`, which has no such limit.

Returning after a limited time is right in itself: a caller that holds all decoded
frames can only release them once the decoder returns. A longer wait is the simple
change to consider. It has to exceed the driver's limit and the recovery after it.

## Boundary

Read only. No stall was provoked, and the August error was not reproduced. Players
that use libavcodec directly may treat `EAGAIN` differently.
