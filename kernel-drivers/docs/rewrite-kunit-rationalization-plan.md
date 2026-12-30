# Rewrite KUnit rationalization plan (closed)

> **Status:** Closed 2026-12-29. The refactor did what was left of it. This page
> says what became of the parts, because older findings link here. How the suites
> work today is in [`rewrite-kunit.md`](rewrite-kunit.md); the list of cases is the
> [manifest](../tests/rewrite-kunit-manifest.tsv).

In July the KUnit cases of both drivers sat inside the two source files. Some of
them built incomplete objects by hand, linked them into the live driver, or left
resources behind when an assertion failed. A failing test could crash the kernel or
break the driver for the rest of the boot. The plan had three aims: contain the
fixtures, drop checks that something stronger already makes, and split the test
code from the driver.

| Part of the plan | What became of it |
|---|---|
| Suites are off unless selected | Done in July. Both Kconfig symbols default to `n`. |
| No test touches the live driver or its service object | Done in July. The service object is `static` in `mpp_drv.c` and `rga_drv.c` now, so the compiler enforces it. |
| Shared builders that make complete objects | Done. `mpp_fixtures_kunit.[ch]` and `rga_kunit.[ch]` use the driver's own init functions. |
| Cleanup is registered when a resource is taken | Done for the shared builders. The audit that counted cases written in the old style is gone. |
| Split the test code from the driver | Done in December: a `*_kunit.c` file beside each file it tests, with a suite of its own. |
| No test hook in driver code | Done in December. |
| Merge cases that repeat one recipe | Done in part. Families became tables with a name per row. |
| Compare what ran with the source, not with a number | Done. The manifest is generated from the source, and the guest runner compares what ran with it. |
| Separate Kconfig symbols for pure and for lifecycle tests | Dropped. All cases use local objects, so nothing needs the distinction. |

What the plan never claimed is still true: KUnit proves logic, not hardware. Pixels,
bitstreams, interrupts, DMA, resets and speed belong to the
[board conformance suite](../tests/conformance.md).
