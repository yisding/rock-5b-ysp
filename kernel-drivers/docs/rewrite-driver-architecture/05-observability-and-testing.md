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
| `state` | all of that, the list of cores, the queue and the encoder handshake |
| `events` | the last events, with core, session, job, result and interrupt status |
| `trace_mask` | which events also go to the kernel log |

`state` does not wait for the driver. If a lock is taken it returns `-EBUSY`, so
that it can still be read after something has gone wrong and a lock was never
released. An encoder job that is starting or ending is enough for that; read it
again. The `irq` column is 0 while the register window is closed, because the
register may not be read then.

`/proc/mpp_service` is part of the ABI: `supports-device` lists the codecs that
have a working core, `supports-cmd` the commands.

**RGA**, in `/sys/kernel/debug/rk_rga_rewrite`: one file per counter, `events`,
`trace_mask`, and `route_b/` for user memory that got a driver-made address
range. `events` matters most. A refused request always returns `-EFAULT` to
userspace, because the vendor driver does that. The ring keeps the real errno
and what RGA3 and RGA2 each said.

## 9. Testing

No single kind of test is enough. Each sees something the others cannot.

| Kind | What it is good at | What it cannot see |
|------|--------------------|--------------------|
| **KUnit** ([guide](../rewrite-kunit.md)) | decisions: which event wins, what is undone after a failed step, which request is refused, which command words come out | real registers, interrupts, DMA, timing |
| **Layering check** ([`rewrite-layering-check.py`](../../tests/rewrite-layering-check.py)) | a call that goes the wrong way, a reset line or a slot touched from the wrong file | whether the right file does the right thing |
| **Comparison with old code on simulated hardware** | whether a rework changed register writes, results or their order | bugs that old and new share |
| **Build profiles** | warnings, builds without tests, KASAN and KCSAN builds, sparse | anything at run time |
| **The board** ([conformance](../../tests/conformance.md)) | pictures and streams, real interrupts, resets, faults, speed | rare races that did not happen this time |

### 9.1 KUnit

The test file `x_kunit.c` sits next to `x.c` and tests what `x.c` promises. The
suites are named after the file, for example `rk_mpp_rewrite_run`. The list of
all cases is the [manifest](../../tests/rewrite-kunit-manifest.tsv), which is
written by a tool and never by hand.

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

C lets one file call any non-static function of another. The check is one short
table: which files may call which, and which functions or fields belong to a
single file. For example, only `mpp_reset.c` moves a reset line. Each row says
why. A row that matches nothing is an error, so the table cannot outlive the
code.

It reads text and has no list of accepted exceptions. If it complains, either
the change is wrong or the table is out of date; decide which.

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
