# Rewrite drivers reduced by 13 percent; two RGA defects fixed; hard CCU left alone

> Scope: clean-room rewrite MPP and RGA drivers (status track 4)
> Source: `rk3588-rewrite-6.18@f83a72ab6867` on `v6.18.68` and
> `rk3588-rewrite-mainline@72739c352be9` on `v7.4-rc3`: 35 commits on top of
> `6346124be84b` / `955e3e80e219`, byte-identical driver files
> Date: 2026-12-23
> Trust: SOURCE-INSPECTED; COMPILE-VERIFIED; MEASURED in a KVM guest with KUnit
> and with one million random RGA requests. Nothing here has run on the board.

> **Updated 2026-12-28 by** [the first board run](2026-12-28-rewrite-6-18-alpha-first-board-boot-production-conformance.md).
> The 6.18 tip boots and passes conformance on the board in a build without
> sanitizers. The KASAN build and unbind under load are still open.

## Result

Seven reviewers looked for code the drivers do not need. This change makes the
reductions that a virtual machine can check. Those that need the board or an
owner's decision, including the removal of hard CCU, are
[left out](#left-out).

| | Production lines | Test lines |
|---|---|---|
| MPP | 17,421 → 16,423 | 9,312 → 8,456 |
| RGA | 16,369 → 12,889 | 12,941 → 10,756 |
| Both | 33,790 → 29,312 | 22,253 → 19,212 |

### Two RGA defects

| Defect | Effect | Commit (6.18 / mainline) |
|---|---|---|
| An interrupt latched before a task starts could retire that task | The driver could release the mappings of a task the engine had just begun. No source of such an interrupt is known | `d95ccc94d4c9` / `f33a09e0275e` |
| Copy-back of a boundary shadow wrote back the whole shadowed part of a page | Two jobs writing different rows of one user-pointer buffer could undo each other's rows. Only changed bytes are written now | `32b9c9d599a1` / `f3cf2e97121a` |

The second fix has a limit. RGA2 reaches memory above 4 GiB through a bounce
copy of the whole buffer, made by the DMA API, and that copy still has the
problem.

### What is gone

RGA:

- Rotation, strides, format properties, the RGA2 feature of a blit and the RGA3
  blend factors are each worked out in one place. Validators and emitters read
  the result, so an emitter can no longer refuse a request.
- A request is only an ID. `REQUEST_CONFIG` used to keep tasks, buffers and
  fences that no later call read.
- Handles, DMA-BUF fds and user pointers share one buffer lookup.
- The set of cores that can run a task is decided once, at submission.

MPP:

- One walk finds the registers that carry an address. Translation, validation
  and register programming each had their own copy.
- The register builder's open and sealed states are gone. The ownership audit
  now lists the functions that may write a register image instead.
- An activation keeps the reason that won, not a list of all reasons.
- Range checks on compile-time constants are gone.

Both drivers: the tests moved from the middle of each file to its end, and no
test hook is left in production code. Test objects are set up by the same
functions the driver uses. Four RGA cases went with the code they tested, three
for stored requests and one for placeholder addresses; MPP still has 111.

## What behaves differently

Accepted requests, error codes and command words are otherwise unchanged.

| Change | Commit (6.18 / mainline) |
|---|---|
| RGA accepts more blits onto their own surface: a rotate mode that names no real turn is now treated as the copy or mirror both engines make of it | `81015bc04741` / `fb63eeb3ad54` |
| The RGA2-Pro compressed modes, which no RK3588 core decodes, are refused before the buffer is mapped (`-EOPNOTSUPP`; the request ioctls still return `-EFAULT`) | `36037d2ecf7b` / `a9040e040a2d` |
| `REQUEST_CONFIG` holds no buffers or fences after it returns | `303e4b12c261` / `7ab34c9a455d` |
| An RGA request with two faults may report the other one | `637d490bc64d` / `b13b15dbfae9`, `c96f3ec3551e` / `f67915edbe33`, `80fb6c1491fc` / `c0b80d66f389` |
| RGA debugfs: `import_count` also counts buffers passed directly while a job uses them, `unsupported_count` also counts jobs refused after their acquire fence, and the `reject-emit` event is gone | `b7cae126872c` / `55702559ccac`, `c44576d6a5f8` / `17398239abdd`, `29d3679ce76b` / `1b1da62da20e` |
| MPP debugfs: `state` prints one counter per line in its own section and includes `quarantine_count` | `df0fb7662f66` / `d60da7c0a1e2` |
| MPP returns `-ENOENT` from importing a buffer of a custom table at once. It used to be taken for "no custom table", and the job failed later with `-ERANGE` | `944e4736a4c3` / `b0de8c83e362` |

## Verification

| Check | Result |
|---|---|
| KUnit in the KVM guest, 6.18, plain | 111 MPP and 155 RGA cases pass, no kernel report |
| KUnit in the KVM guest, 6.18, KASAN | 111 MPP and 155 RGA cases pass, no kernel report |
| KUnit in the KVM guest, mainline, plain | 111 MPP and 155 RGA cases pass, no kernel report |
| KUnit in the KVM guest, mainline, KASAN | 111 MPP and 155 RGA cases pass, no kernel report |
| One million random RGA requests, before and after | Same verdicts and same command words, apart from the wider in-place rule above. The RGA2-Pro modes were left out |
| The same comparison with one wrong blend factor planted | Noticed: the hashes of the affected RGA3 blends changed, the verdicts did not |
| RGA image layout, old and new function side by side | 6,272,000 cases, no difference apart from the RGA2-Pro modes |
| MPP address walk, old and new side by side | Two million register images, same registers in the same order |
| Build gate, both lines, both IOMMU providers | `normal`, `test-disabled`, `memory` and `race` profiles compile without a warning |

The KUnit runs and the build gate ran on `baf45e6437f8` (6.18) and
`ae274bb13e6f` (mainline). The final commits have the same files; only the
format of a trailer in the commit messages changed afterwards.

During development, four intermediate RGA test runs logged a kernel warning from
a test helper and were first counted as clean. The helper is fixed, and the runs
in the table have no kernel report.

A fresh reader then checked reference counts, locking and error paths of the RGA
commits, which the random requests cannot reach, and found one regression. A
request that waits for a fence and has an invalid later task could have run its
first task if the fence signalled at the wrong moment. It is fixed inside
`c44576d6a5f8` / `17398239abdd`, and a KUnit case checks it.

The tests show that the arithmetic and the bookkeeping did not change. They say
nothing about timing, interrupts or recovery on real hardware.

## Left out

- **Hard CCU** (decision D1): about 3,600 production lines and 2,400 test lines,
  measured on a reviewer's copy that was never compiled.
- Reductions in recovery, power and reset code: no guest can exercise them, so
  they wait for the [recovery matrix](../kernel-drivers/docs/rewrite-validation-plan.md#4-fault-injection-recovery-matrix-net-new-highest-value).
- What an in-place mirror on both axes means is still different on RGA2 and
  RGA3 (decision D5).

One correction to the plan: the cluster power lease serves soft CCU too, so
removing hard CCU does not remove it.

## Verification gate

Boot a build of these tips on the board, then run the
[third-review gate](2026-12-23-rewrite-third-review-iotlb-and-overlay-placement.md#verification-gate).
*Updated 2026-12-28: both were done, except the KASAN build and unbind under load.*
