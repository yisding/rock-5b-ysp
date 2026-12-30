# vendor-libraries/rga/ — librga

The userspace RGA library (`librga`): the 2D API, buffer import (fd or virtual
address), command normalization, and core-profile selection over `/dev/rga`.
Source lives in the sibling tree `../rock-5b/rockchip-userspace/librga-fork`.

## Brief

| Field | Contents |
|-------|----------|
| Purpose | How to use librga well, and the 10-bit (P010/P210) RKRGA ABI facts. |
| Developer focus | Buffer imports, format/stride flags, core-profile negotiation, fences, 10-bit layout compatibility, and the public IM2D/legacy API boundary. |
| Owns | The librga docs under [`docs/`](docs/librga-guide.md), the exported [`patches/`](patches/), this front door, and [`keywords.md`](keywords.md). |
| Depends on | A compatible [`../../kernel-drivers/rga/`](../../kernel-drivers/rga/README.md) `/dev/rga` ABI, dma-buf allocation/access, and consuming tests or media applications. |
| Code lives in | The upstream `airockchip/librga` lineage and the public patched fork; [`../../packaging/ppa/build-source-packages.sh`](../../packaging/ppa/build-source-packages.sh) owns the intended package checkout and commit. |
| Evidence boundary | The [P010/P210 contract](docs/librga-p010-p210-rkrga.md) owns exercised formats, paired kernel requirements, and shipping limits; status owns the public runtime verdict. |

## Scoped docs

| Doc | One-liner |
|-----|-----------|
| [`docs/librga-guide.md`](docs/librga-guide.md) | librga guide for users and media developers — what RGA acceleration is and how to use the library well. |
| [`docs/librga-p010-p210-rkrga.md`](docs/librga-p010-p210-rkrga.md) | The P010/P210 10-bit RKRGA investigation and the userspace fix series (`is_10b_compact`/`is_10b_endian`), plus shipping guidance. |
| [`docs/librga-rust-rewrite-assessment.md`](docs/librga-rust-rewrite-assessment.md) | Cost/scope of a Rust `librga` rewrite vs the `rga-rewrite` kernel-driver track. |
| [`docs/imcheck-per-core-implementation.md`](docs/imcheck-per-core-implementation.md) | librga per-core imcheck honesty — detailed implementation plan. |
| [`patches/`](patches/) | Source patch series from `2cffdf6` to the fixed `a632217` tree. |

Shared cross-library explanation: [`../docs/how-the-userspace-libs-work.md`](../docs/how-the-userspace-libs-work.md).
Kernel side: [`../../kernel-drivers/rga/`](../../kernel-drivers/rga/README.md).
Project vocabulary: [`keywords.md`](keywords.md).
