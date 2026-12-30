# RGA features the rewrite lacks against the BSP: rare modes, parallel tasks, and physical addresses, which should stay out

> Scope: clean-room RGA rewrite against the BSP-derived forward port, RK3588
> Source: `rk3588-rewrite-mainline@72739c352be9`
> `drivers/video/rockchip/rga-rewrite/ABI.rst` and `rga_rewrite.c`;
> `rk3588-rewrite-6.18@f83a72ab6867` `drivers/video/rockchip/rga3/`
> (`rga_hw_config.c`, `rga_policy.c`, `rga2_reg_info.c`, `rga_mm.c`);
> `librga-fork` `samples/`
> Date: 2026-12-30
> Trust: SOURCE-INSPECTED. "The BSP accepts it" is not evidence that the
> result is correct there.

## Result

No program used on this board needs one of the missing features, as far as the
[consumer survey](../kernel-drivers/rga/docs/userspace-consumers.md) and the
conformance runs show. The pixel formats are nearly the same.

| Feature | BSP-derived driver | Rewrite |
|---|---|---|
| Physical addresses, direct or imported | accepted; our forward port refuses imports | refused with `-EOPNOTSUPP`, on purpose |
| Tasks of one request on several cores at once | yes | no, they run in turn; separate requests do use several cores |
| Raster operations | any ROP code, with pattern and mask fields | six ROP2 codes: AND, OR, NOT_DST, NOT_SRC, XOR, NOT_XOR |
| Pattern image | general use | alpha overlay, alpha bitmap, OSD, two-image color key |
| Full CSC matrix | coefficients of the caller | RGA2: RGB to YUV or gray. RGA3: one compatibility form that uses the native BT.709 conversion |
| Special effects combined in one task | passed to the hardware | mostly one effect for each task |
| In-place work | few checks | nonoverlapping mirror and border copies, mosaic, and destination-update blends; no scaling, conversion, or rotation |
| Rotation for each channel | accepted | refused |
| 10-bit output on RGA2E | in the format table | RGA2E reads 10-bit, only RGA3 writes it |
| DMA-BUF and user memory in one request | accepted | only if the user pages are all anonymous |
| DMA-BUF with real gaps on RGA3 | mapped by the driver's own code | refused |
| Handles and request ids | global lists | belong to the open file |
| `RGA_IOC_REQUEST_CONFIG` | stores the tasks | checks them and keeps nothing; each submit brings its own |
| Debugging | `rga_debugger` | counters, the `events` file, KUnit |
| Other chips | many RGA variants | the RK3588's two RGA3 and one RGA2E |

**Not a gap on this board:** RFBC64x4 and AFBC32x8 need RGA2-Pro, which the
RK3588 does not have. The vendor's table for its cores does not list them.

A refused request leaves its reason in the `events` file in debugfs, so a
program that needs a missing mode can be recognized quickly.

## Physical addresses

There is no need to support them, and good reason not to.

- **The kernel cannot tell whose memory it is.** A raw range names no object,
  so there is no owner, reference, or lifetime to check. The forward port now
  checks that the range is ordinary RAM, after
  [an import crashed the board](../kernel-drivers/rga/docs/raw-physical-import-crash.md).
  It cannot check more than that.
- **DMA-BUF does the same job** without a copy, and with a lifetime. User
  memory works as well.
- **Programs cannot easily get such an address here.** librga's demo asks the
  display driver through the vendor ioctl `DRM_ROCKCHIP_GEM_GET_PHYS`, which
  neither kernel line has. The consumer survey found one program that writes
  a physical address, an old RKNN preprocessing example.
- **`rga_allocator_drm_phy_demo` therefore proves nothing about the rewrite.**
  It fails on the forward port too, for example in the
  [6.18.68 run](2026-12-16-forward-port-6-18-68-production-conformance-run.md).

The legitimate users are embedded systems with memory set aside at boot or
shared with another processor. The driver that owns such memory can export it
as a DMA-BUF. If direct support were ever needed, it should be limited to
administrators and to regions named in the device tree, and be off by default.

The forward port refuses to import a physical address since patch `0085`, but it
does not refuse them everywhere. Refusing them completely is possible and small,
but departs from the BSP's behavior. That is the owner's decision and is open.

## Which gap would be worth closing

Only parallel tasks. They help a program that puts several independent tasks
into one request. The survey found none that does so in normal operation:
compound librga helpers such as `immakeBorder()` and the task-API samples are
the known cases. Everything else can wait for a program that needs it.

## Boundary

- The comparison comes from reading. The missing modes were not run on the
  forward port to see whether their output is right.
- The consumer survey dates from 2026-07-06 and covers public code only.
- The refactored RGA driver, not yet published, keeps this scope. Its board
  run is outstanding.
