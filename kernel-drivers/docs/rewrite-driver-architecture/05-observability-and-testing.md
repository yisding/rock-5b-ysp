# Observability and testing

[← Design lessons](04-design-lessons.md) · [Guide home](README.md) ·
[Next: source reading and review →](06-source-reading-and-review.md)

## 8. Observability

Count what happens inside, not only what goes in. A test that wants to show that
the hardware worked can then require that "started" went up, that hardware time
was used, and that timeouts and faults did not move.

**MPP**, in `/sys/kernel/debug/rk_mpp_rewrite`:

| File | What it shows |
|------|---------------|
| one file per counter | jobs submitted, started, completed, failed; interrupts; timeouts; IOMMU faults; resets, also per core |
| `state` | the plain counters, the list of cores, the queue and the encoder handshake |
| `events` | the last events, with core, session, job, result and interrupt status |
| `trace_mask` | which events also go to the kernel log |

`state` never waits. If a lock is taken it returns `-EBUSY`, so a stuck driver
cannot hang the reader. An encoder job that is starting or ending is enough for
that; read it again. The `irq` column is the status that the hard interrupt handler
has noted and the thread has not taken yet, so it is nearly always 0.

`/proc/mpp_service` is part of the ABI: `supports-device` lists the codecs that
have a working core, `supports-cmd` the commands.

**RGA**, in `/sys/kernel/debug/rk_rga_rewrite`: one file per counter, `events`,
`trace_mask`, and `route_b/` for user memory that got a driver-made address
range. Here `trace_mask` says which events are recorded at all.
`events` matters most. A newer request (`REQUEST_CONFIG`, `REQUEST_SUBMIT`) that is
well formed and refused anyway always returns `-EFAULT` to userspace, because the
vendor driver does that. The old blit ioctls return the reason itself. The ring
keeps the real errno, and for a task that no engine can run also what RGA3 and
RGA2 each said.

## 9. Testing

No single kind of test is enough. Each sees something the others cannot.

| Kind | What it is good at | What it cannot see |
|------|--------------------|--------------------|
| **KUnit** ([guide](../rewrite-kunit.md)) | decisions: which event wins, what is undone after a failed step, which request is refused, which command words come out | real registers, interrupts, DMA, timing |
| **Layering check** (`rewrite-layering-check.py`, §9.3) | a call that goes the wrong way, a reset line or a slot touched from the wrong file | whether the right file does the right thing |
| **Comparison with old code on simulated hardware** | whether a rework changed register writes, results or their order | bugs that old and new share |
| **Build profiles** | warnings, builds without tests, KASAN and KCSAN builds, sparse | anything at run time |
| **The board** ([conformance](../../tests/conformance.md)) | pictures and streams, real interrupts, resets, faults, speed | rare races that did not happen this time |

### 9.1 KUnit

The test file `x_kunit.c` sits next to `x.c` and tests what `x.c` promises. The
suites are named after the file, for example `rk_mpp_rewrite_run`. The list of
all cases is the [manifest](../../tests/rewrite-kunit-manifest.tsv). It lists the
published drivers' cases until the refactored drivers land.

The tests run in a virtual machine in well under a minute
([`rewrite-kunit-qemu.sh`](../../tests/rewrite-kunit-qemu.sh)). Run them after
every commit, and with KASAN before you call something finished. They use the
driver's own functions to set up cores, sessions and jobs, so a fixture cannot
forget a field that probe would have set.

### 9.2 Do the tests notice?

A green test proves little until it has been red once. During the rework of
December 2026 faults were planted on purpose: a lock dropped, a check inverted, a
step skipped, a counter not raised. Every fault that no test noticed was a
missing test. Do the same for a new rule: break it, watch the test fail, then put
it back.

### 9.3 The layering check

C lets one file call any non-static function of another. The check is a script,
`rewrite-layering-check.py`, that lands together with the refactored drivers. It has two short
tables. One puts the files in an order: a file may call those below it, and the few
calls that go up are listed with a reason. The other says which kernel functions or
fields belong to one file. For example, only `mpp_reset.c` moves a reset line. A row
that matches nothing is an error, so the tables cannot outlive the code.

It reads text. If it complains, either the change is wrong or a table is out of
date; decide which.

It does not see the order of steps inside the right file, and it does not see a
memory barrier that was deleted. KUnit covers the order. Nothing covers the
barrier but a reader.

### 9.4 What only the board can show

- pictures and streams that are bit-exact;
- every core, the VSI IOMMU and the AV1 compressor;
- whether a reset really stops the engine, and what it does to the IOMMU;
- a real timeout, a real IOMMU fault, suspend, unbind under load;
- two decoder cores on one stream;
- hard CCU, which has [a plan of its own](../../mpp/docs/hard-ccu-test-plan.md).

A record of a board run names the source commit, the installed package, the
suites with their commands, the counters before and after, and a scan of the
kernel log for the whole time. The
[validation plan](../rewrite-validation-plan.md) says what has to be shown before
these drivers can be relied on; [`status.md`](../../../status.md#next-gates) says
what comes next.

---

[← Design lessons](04-design-lessons.md) · [Guide home](README.md) ·
[Next: source reading and review →](06-source-reading-and-review.md)
