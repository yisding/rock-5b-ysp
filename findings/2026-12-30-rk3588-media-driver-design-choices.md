# Why the BSP, rewrite, mainline, and maxline media drivers differ, and what each is good for

> Scope: MPP and RGA on RK3588: BSP and its forward port, clean-room rewrite,
> mainline V4L2, maxline
> Source: `rockchip-kernel@b4ef083dc0c3` (6.1.141);
> `rk3588-rewrite-6.18@f83a72ab6867` (forward port);
> `rk3588-rewrite-mainline@72739c352be9` (published rewrite); Linux `v7.4`;
> `maxline-public-20261221.1@f1c3103bfbe4`
> Date: 2026-12-30
> Trust: SOURCE-INSPECTED for structure, counts, and support; INFERRED for the
> reasons behind the BSP's design and for effort on other chips

This adds what the
[architecture comparison](../kernel-drivers/docs/driver-architecture-comparison.md)
does not cover: why the BSP looks as it does, what other chips would cost, how
all four lines compare, and why the rewrite cannot use V4L2's shared code.

## Result

- The BSP trades ease of repair for breadth. The rewrite makes the opposite
  trade. Both fit their purpose.
- Mainline is a different kind of driver, not a tidier version of the same
  one: the kernel, not a library, works out the registers.
- The rewrite is a bridge. It keeps libmpp and librga working until mainline
  has a good H.264/HEVC encoder and the programs speak V4L2.

## Who ends a job

A running job lets the hardware write into memory. Five events can end it:
completion, timeout, an IOMMU fault, the program closing, and unbinding the
core. If two of them clean up, memory is freed twice. If none does, the program
waits forever. If one cleans up too early, the hardware writes into memory that
belongs to someone else.

| Line | Who keeps track |
|---|---|
| BSP, RGA | The scheduler knows the running job, the request manager counts finished tasks in a global list, and the memory manager holds the buffers. `rga_job.c` clears `running_job` in six places, each with its own cleanup |
| Published rewrite | The job holds its buffers, session, and result. Each event still has its own path, with extra records to prove who may act |
| Refactored rewrite, not yet published | Each core has one slot for its job. An event claims the job from the slot, and one function ends it. If the hardware has not stopped, the job goes back with its memory, and the core gets no more work |

The refactor has its own finding, which lands together with the drivers.

## Why the BSP looks like this

Rockchip's reasons are not documented. The code suggests these:

1. **Many chips.** The MPP driver matches 48 hardware variants. A framework
   with shared managers makes the next variant cheap.
2. **Growth over time.** The copyright years run from 2019 to 2024, and version
   checks range from Linux 4.4 to 6.11. Workarounds have files of their own,
   such as the 30 KB `mpp_rkvdec2_hack_rk3568.c`.
3. **Old programs.** The managers shape how requests behave, so replacing them
   can break products.
4. **Rare failures.** A camera or TV box runs a few trusted programs all day.
   Killed programs, unbinding, and hostile input matter more on a desktop.
5. **Little return.** A rewrite adds no feature and has to be tested on every
   chip.

The rewrite also had help the BSP did not have: a working driver to compare
with, one chip, and a known set of programs. It did not start out simple
either; it grew for months before it was cut back.

| Lines, `wc -l` | MPP | RGA |
|---|---:|---:|
| BSP 6.1.141 | 27,136 | 19,068 |
| Forward port 6.18 | 18,075 | 21,090 |

## What another chip would cost the rewrite

Queues, memory, timeouts, and the end of a job are shared code. An engine adds
a few functions. In the refactored tree (local, `d4b6c6a749e2`), without tests:

| Engine | Lines |
|---|---:|
| Encoder (RKVENC2) | about 600 |
| Decoder (RKVDEC2) without hard CCU | about 830 |
| AV1 | about 700 |
| RGA3 | about 910 |
| RGA2 | about 1,890 |

| Target | Expected effort |
|---|---|
| RK3588S boards | Should mostly work, same engines. Untested |
| A chip with similar engines | Small on paper: an entry plus workarounds, which can be the real work |
| A newer generation such as RK3576 | Medium: new engine files and tests |
| Older chips with combined blocks | Hardest: several functions share one block, which the rewrite does not model |

Still tied to RK3588: the RGA core numbers, a few codec checks in shared code,
the list of known hardware versions, and helper functions in the IOMMU drivers.
Each chip also needs its register details and a board. The BSP already has the
details for more than a dozen chips.

Do not generalize ahead of a second chip. Add that chip, and let it show which
assumptions are wrong.

## The four lines side by side

| RK3588 | BSP or forward port | Rewrite | Mainline 7.4 | Maxline |
|---|---|---|---|---|
| Who works out the registers | libmpp; the kernel checks and relocates | the same | the kernel driver | the kernel driver |
| libmpp and librga | yes | yes | no | no |
| H.264 and HEVC decode | yes | yes | yes | yes |
| VP9 decode | yes | yes | no | added |
| AV1 decode | yes | yes | yes | yes |
| H.264 and HEVC encode | yes | yes | **no** | **no** |
| JPEG | yes | no | encode only | adds decode |
| Both decoder cores | yes, also for one stream | yes, but one stream has one job in flight for now | one core | separate streams only |
| RGA | full vendor set | [most of it](2026-12-30-rewrite-rga-scope-against-the-bsp.md) | basic scaling and conversion | adds RGA3 multicore |
| Reviewed by kernel maintainers | no | no | yes | partly; some series are proposals |
| Run on this board | broadly | four conformance passes, three of them under KASAN | no | builds, not booted |

- **Mainline** has the best interface: a program never sends register values, so
  whole classes of checks are not needed. Its decoder driver covers five chips
  in about 11,000 lines.
- **Maxline** shows mainline's future early, at the price of 391 extra commits
  that must be redone for each new kernel.
- **Forward port:** ship it today. It has the evidence.
- **Rewrite:** the candidate for the years in between, if the board agrees.

## Why the rewrite cannot use V4L2's shared code

It does use shared kernel code for DMA-BUF, mapping, fences, power, timers, and
work queues. What it cannot use is the video layer (videobuf2, mem2mem). That
code expects two queues with known formats, and jobs that take one buffer from
each.

| | V4L2 | `/dev/mpp_service` |
|---|---|---|
| A job is | an input and an output buffer | a list of register values |
| Buffers | set up in advance, with roles | file descriptors among the registers, up to 80 to translate |
| The kernel knows | format and size | numbers |
| Results | a finished buffer | registers to read back, or encoder slices while the frame still runs |

An adapter would have to invent formats and queues that libmpp never mentions,
and translate everything back. RGA is similar: one request carries several
tasks with up to three images each, plus fences.

`drm_sched` is the one shared piece that might fit, because it is not tied to
V4L2. `accel/rocket` uses it. Three problems are likely: an entity stays on one
scheduler while it has work queued, but one stream needs both decoder cores;
hardware that does not stop still needs our own rule; and paired cores need our
own coordination. In December 2026 the `rocket` developers
[met the first problem](https://lists.infradead.org/pipermail/linux-rockchip/2026-December/081707.html)
and proposed one entity for each core. If the board shows that our own queueing
causes bugs, a small trial on RGA is the place to start, because its cores work
independently.

An NPU driver is the opposite case: the vendor NPU ABI already sits on DRM. See
the [NPU survey](2026-12-30-rk3588-npu-drivers-ports-and-rocket.md).

## Boundary

- Nothing here was measured on hardware for this finding.
- "BSP" support means that the driver has the code, not that each mode was
  tested here.
- The refactored rewrite first ran on the board a day later
  ([result](2026-12-31-refactored-rewrite-drivers-first-board-run.md)). Its figures here are
  from a local tree and will change.
- Effort on other chips is a judgment. No such port was tried.
