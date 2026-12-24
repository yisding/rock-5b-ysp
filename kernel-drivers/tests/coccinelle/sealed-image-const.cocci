// SPDX-FileCopyrightText: 2026 Yi Ding
// SPDX-License-Identifier: GPL-2.0-only
// Coccinelle rule: no writes through validated MPP register images.
//
// Backends take the image as `const struct rk_mpp_reg_image *`.  Any store
// through that pointer is a bug, as is any helper that takes it and writes
// through it.
//
// This rule flags direct field stores and common helper calls that imply such
// a write.  The functions that assemble and translate a job write the image
// through `job->reg_image`; rewrite-ownership-source-audit.py lists them.

@r@
identifier img;
expression f, v;
position p;
@@

(
  img@p->f = v
|
  *img@p = v
|
  memcpy(img@p, ..., ...)
|
  memset(img@p, ..., ...)
)

@script:python depends on r@
img << r.img;
p << r.p;
@@

# A precise type-flow check would need full type info; this is a heuristic.
fn = p[0].current_element
if "reg_builder" not in coccilib.org_file:
    coccilib.report.print_report(p[0], "possible write through a validated MPP image -- it is const after validation; write it while the job is assembled")

// Narrower: direct check for const sealed image dereference in same function
@sealed@
const struct rk_mpp_reg_image *img;
position p;
@@

img@p->... = ...

@script:python depends on sealed@
p << sealed.p;
@@
coccilib.report.print_report(p[0], "write through const MPP image pointer -- write it while the job is assembled")
