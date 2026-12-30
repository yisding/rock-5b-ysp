#!/usr/bin/env python3
# SPDX-FileCopyrightText: 2026 Yi Ding
# SPDX-License-Identifier: GPL-2.0-only
"""Who may call whom and who may touch what in the rewrite drivers.

  rewrite-layering-check.py TREE...    kernel trees with both drivers

C already keeps one file from calling the static functions of another. These two
tables say what C cannot: LAYERS, that calls go down, and RULES, that a kernel
service or a field of a shared struct belongs to one part of the driver.

The check reads text. It does not see an access through a macro or a copied
pointer, a call that a header makes, nor whether the right file does things in
the right order. The KUnit cases of the drivers cover the order.

An entry that matches nothing, or allows more than the drivers need, is an
error. So the tables describe the drivers as they are, and shrink with them.
"""
from fnmatch import fnmatchcase
import pathlib
import re
import sys

# A file may call the functions of files that come later. UPWARD lists the calls
# that go the other way.
LAYERS = {
    "mpp": """
        mpp_drv.c mpp_debugfs.c mpp_procfs.c
        mpp_hw.c mpp_ioctl.c mpp_session.c mpp_sched.c
        mpp_rkvdec2_hard_ccu.c mpp_rkvdec2.c mpp_rkvdec2_link.c
        mpp_rkvenc2.c mpp_rkvenc2_dchs.c mpp_av1.c mpp_av1_afbc.c
        mpp_run.c mpp_reset.c mpp_iommu.c mpp_irq.c
        mpp_poll.c mpp_job.c mpp_regio.c mpp_image.c mpp_import.c
        mpp_power.c mpp_topology.c mpp_debug.c
    """,
    "rga": """
        rga_drv.c rga_ioctl.c rga_job.c rga_fence.c rga_sched.c rga_run.c
        rga_map.c rga_resolve.c
        rga2.c rga2_validate.c rga2_emit.c rga2_mmu.c rga2_format.c
        rga3.c rga3_validate.c rga3_emit.c rga3_format.c
        rga_task.c rga_userptr.c rga_userptr_iommu.c rga_import.c
        rga_core.c rga_format.c rga_dma.c rga_debugfs.c
    """,
}

# caller: functions, with the reason above
UPWARD = {
    "mpp": {
        # Probe looks for the one service object.
        "mpp_hw.c": "rk_mpp_service",
        # The decoder hands a core over if the device tree asks for hard CCU.
        "mpp_rkvdec2.c": "rk_mpp_rkvdec2_hard_ccu_init",
        # The hardware reports something about the running job.
        "mpp_irq.c": "rk_mpp_hw_handle_irq",
        "mpp_iommu.c": "rk_mpp_hw_report_iommu_fault rk_mpp_hw_flush_iommu_fault",
        # A finished job wakes who waits for it, and lets its session go.
        "mpp_job.c": "rk_mpp_session_poll_notify rk_mpp_session_put",
        "mpp_poll.c": "rk_mpp_poll_interrupt_result",
        # Power, reset lines and auxiliary interrupts change together.
        "mpp_power.c": "rk_mpp_hw_leave_reset rk_mpp_hw_deactivate_aux_irqs"
                       " rk_mpp_hw_runs_generation",
        # To choose a core, or give one up, one must know what it does.
        "mpp_topology.c": "rk_mpp_hw_is_idle rk_mpp_hw_disable_irq",
        "mpp_debug.c": "rk_mpp_hw_get_activity",
    },
    "rga": {
        # All four end something that began further up, in a thread of its own.
        "rga_fence.c": "rk_rga_job_acquired",
        "rga_run.c": "rk_rga_sched_run_done",
        "rga_sched.c": "rk_rga_job_complete rk_rga_jobs_abort_stranded",
    },
}

# (kind, names, files, why): only these files may use these names. Names are
# regular expressions; mpp_av1* stands for every file that begins like this.
RULES = {
    "mpp": [
        ("word", r"reset_control_\w+", "mpp_reset.c",
         "a reset line moves only under reset_lock"),
        ("call", r"clk_(?!get_rate)\w+ pm_runtime_(get|put|resume)\w*",
         "mpp_power.c", "clocks and power follow io.count"),
        ("store", r"io\.count window_open window_generation terminally_drained",
         "mpp_power.c", "the register window follows the clocks"),
        ("word", r"(disable|enable|synchronize)_(hard)?irq\w*", "mpp_irq.c",
         "how often a line is masked is counted in one place"),
        ("call", r"iommu_\w+", "mpp_iommu.c",
         "one file decides what a core can reach in memory"),
        ("word", r"rockchip_iommu_\w+", "mpp_iommu.c",
         "the other files do not care which IOMMU a core has"),
        ("word", r"vsi_iommu_\w+", "mpp_iommu.c mpp_av1.c mpp_hw.c",
         "only the AV1 core has this IOMMU"),
        ("store", "isolated terminally_stopped", "mpp_iommu.c",
         "a core that lost its memory access never gets it back"),
        ("call", r"dma_buf_\w+", "mpp_import.c", "an import owns its attachment"),
        ("word", r"readl\w* writel\w*",
         "mpp_rkvdec2* mpp_rkvenc2.c mpp_av1* mpp_regio.c mpp_run.c mpp_hw.c",
         "only who knows that the clocks are on may touch registers"),
        ("word", r"debugfs_create_\w+", "mpp_debugfs.c",
         "scripts read these files, so one place lists them"),
        ("word", r"proc_create\w*", "mpp_procfs.c",
         "Rockchip's userspace reads these files, so one place lists them"),
        ("field", "slot", "mpp_run.c", "one file starts and ends jobs"),
        ("field", r"start(?=\()", "mpp_run.c", "the slot has a job before it starts"),
        # A codec does not write START, but gives the register to that function.
        ("word", r"writel\w*\([^;]*_START_BASE", "",
         "rk_mpp_hw_start() writes START, after the watchdog is armed"),
        ("store", "state", "mpp_job.c mpp_sched.c",
         "a job is done only after its core and buffers are free"),
        ("store", "failed", "mpp_topology.c",
         "a core that failed stays out of use"),
        ("store", "online", "mpp_hw.c", "a core comes and goes with its device"),
        ("field", "queued_jobs", "mpp_sched.c mpp_drv.c mpp_debugfs.c",
         "one file owns the queue"),
        ("store", "rkvenc_dchs", "mpp_rkvenc2_dchs.c",
         "one file pairs the frames of two encoder cores"),
        ("word", r"rk_mpp_(rkvdec2|rkvenc2|av1)_\w+",
         "mpp_rkvdec2* mpp_rkvenc2* mpp_av1* mpp.h mpp_job.h"
         " mpp_hw.c mpp_image.c mpp_regio.c",
         "the rest of the driver reaches a codec through hw->ops"),
        # Hard CCU may be removed one day: these files and hooks, no more.
        ("word", r"rk_mpp_hard_\w+ rk_mpp_rkvdec2_hard_ccu_\w+",
         "mpp_rkvdec2_hard_ccu* mpp_rkvdec2.c mpp_rkvdec2.h mpp.h",
         "hard CCU stays behind its header"),
        ("field", "hard", "mpp_rkvdec2_hard_ccu.c",
         "hard CCU stays behind its header"),
        ("field", "group_ops", "mpp_rkvdec2_hard_ccu.c mpp_hw.c mpp_run.c"
                               " mpp_irq.c mpp_iommu.c mpp_topology.c",
         "these are the places where hard CCU shows in common code"),
        ("word", r"KUNIT_(?!STATIC_STUB_REDIRECT)\w+ kunit_\w+", "",
         "tests are in the _kunit files"),
    ],
    "rga": [
        ("word", r"reset_control_\w+", "rga_core.c", "there is one way to reset"),
        ("call", r"clk_\w+ pm_runtime_(get|put|resume)\w*", "rga_core.c",
         "clocks and power follow regs_live_count"),
        ("store", "regs_live_count", "rga_core.c",
         "the hard interrupt reads registers only while this is not zero"),
        ("store", "recovery_failed", "rga_core.c",
         "a core that failed stays out of use"),
        ("word", r"dma_buf_(get|put) (un)?pin_user_pages\w*", "rga_import.c",
         "an import owns its memory"),
        ("word", r"dma_buf_(attach|detach) dma_buf_(un)?map_attachment\w*",
         "rga_map.c", "a run owns its mappings"),
        ("store", "on_device", "rga_map.c",
         "it says whether the CPU or the engine has the pages"),
        # Route B may be removed one day: this file and its three callers.
        ("word", r"alloc_iova\w* free_iova\w* iommu_dma_get_iova_domain"
                 r" iommu_map\w* iommu_unmap\w*", "rga_userptr_iommu.c",
         "only route B maps memory without the DMA API"),
        ("word", r"rk_rga_userptr_iommu_\w+",
         "rga_userptr_iommu.c rga_userptr.c rga_mem.h",
         "route B stays behind three functions"),
        ("word", r"dma_fence_(?!cb|ops|put)\w+ sync_file_(create|get_fence)",
         "rga_fence.c", "the rules of fences and their fds are in one place"),
        ("word", r"debugfs_create_\w+", "rga_debugfs.c",
         "scripts read these files, so one place lists them"),
        ("word", r"readl\w* writel\w*", "rga_drv.h",
         "registers go through rk_rga_read() and rk_rga_write()"),
        ("word", "rk_rga_read rk_rga_write", "rga2.c rga3.c rga_drv.h",
         "only an engine knows its registers"),
        ("word", "rk_rga_cmd_write", "rga2_emit.c rga3_emit.c rga_drv.h",
         "only an emitter writes command words"),
        ("word", r"rk_rga[23]_\w+",
         "rga2* rga3* rga_drv.c rga_sched.c rga_resolve.c"
         " rga_drv.h rga_image.h rga_mem.h",
         "the rest of the driver reaches an engine through hw->engine"),
        # rga2_validate.c has a field of this name in a struct of its own.
        ("store", "active", "rga_sched.c rga_run.c rga2_validate.c",
         "a job enters the slot by dispatch and leaves it by a claim"),
        ("store", "irq_seen fault_seen", "rga_run.c",
         "what a run has seen decides who may end it"),
        ("field", r"start(?=\()", "rga_run.c", "no start without a deadline"),
        ("store", "current_task", "rga_sched.c",
         "the next task starts after the last one has ended"),
        ("field", "job_queue queued_jobs", "rga_sched.c rga_drv.c",
         "one file owns the queues"),
        ("word", r"KUNIT_\w+ kunit_\w+", "", "tests are in the _kunit files"),
    ],
}

KINDS = {
    # an identifier: a function, macro, type or global
    "word": r"(?<![\w.>])(?:%s)\b",
    # a call; for names that types and fields have, too
    "call": r"(?<![\w.>])(?:%s)\(",
    # any use of a struct field
    "field": r"(?:->|\.)\s*(?:%s)\b",
    # a change of a struct field
    "store": r"(?:->|\.)(?:%s)(?:\[[^]]*\])?\s*(?:[-+|&^]|<<|>>)?=(?!=)"
             r"|(?:->|\.)(?:%s)\s*(?:\+\+|--)"
             r"|(?:\+\+|--)[A-Za-z_][\w.\->\[\]]*(?:->|\.)(?:%s)\b"
             r"|\b(?:WRITE_ONCE|smp_store_\w+|\w*xchg\w*|swap)"
             r"\([^,;]*(?:->|\.)(?:%s)(?:\[[^]]*\])?\s*,",
}
COMMENT_OR_STRING = re.compile(
    r'/\*.*?\*/|//[^\n]*|"(?:\\.|[^"\\\n])*"|\'(?:\\.|[^\'\\\n])*\'', re.S)
DEFINITION = re.compile(r"^(\w[^;{}()#]*?)\b(\w+)\([^;{}]*\)\n\{", re.M)
IDENTIFIER = re.compile(r"(?<!struct )\b[A-Za-z_]\w*")


def strip(text):
    """Blank comments and strings, but keep the line numbers."""
    return COMMENT_OR_STRING.sub(lambda m: re.sub(r"[^\n]", " ", m[0]), text)


def read_driver(directory):
    return {path.name: strip(path.read_text())
            for path in sorted(directory.glob("*.[ch]"))
            if "_kunit." not in path.name}


def line_of(text, match):
    return text.count("\n", 0, match.start()) + 1


def check_rules(sources, rules):
    errors = []
    for kind, names, files, why in rules:
        allowed, needed = files.split(), set()
        for name in names.split():
            pattern = re.compile(KINDS[kind].replace("%s", name))
            uses = [(file, line_of(text, match)) for file, text in sources.items()
                    for match in pattern.finditer(text)]
            if allowed and not uses:
                errors.append(f"RULES: {kind} {name} matches nothing")
            for file, line in uses:
                home = [entry for entry in allowed if fnmatchcase(file, entry)]
                needed.update(home)
                if not home:
                    errors.append(f"{file}:{line}: {kind} {name}: {why}"
                                  f" (allowed: {files or 'nowhere'})")
        errors += [f"RULES: {kind} {names}: not needed for {entry}"
                   for entry in allowed if entry not in needed]
    return errors


def check_layers(sources, driver, order, upward):
    order, errors, used = order.split(), [], set()
    code = {file: text for file, text in sources.items() if file.endswith(".c")}
    functions = [(file, *found) for file, text in code.items()
                 for found in DEFINITION.findall(text)]
    errors += [f"LAYERS: {file} is not in the driver" for file in order if file not in code]
    errors += [f"LAYERS: {file} has no place" for file in code if file not in order]
    home = {name: file for file, kind, name in functions if "static" not in kind}
    # The gate does not always build without KUnit, and there these are static.
    private = {name for _, kind, name in functions if "VISIBLE_IF_KUNIT" in kind}
    errors += [f"{file}: {name}() is not static and does not begin with rk_{driver}"
               for name, file in home.items() if not re.match(rf"rk_{driver}\d?_", name)]
    allowed = {(file, name) for file, names in upward.items() for name in names.split()}
    rank = {file: place for place, file in enumerate(order)}
    for file, text in code.items():
        for match in IDENTIFIER.finditer(text):
            target = home.get(match[0], file)
            if target != file and match[0] in private:
                errors.append(f"{file}:{line_of(text, match)}: {match[0]}()"
                              f" is static in {target} without KUnit")
            if rank.get(target, 0) >= rank.get(file, 0):
                continue
            used.add((file, match[0]))
            if (file, match[0]) not in allowed:
                errors.append(f"{file}:{line_of(text, match)}: {match[0]}()"
                              f" is further up, in {target}")
    errors += [f"UPWARD: {file} does not call {name}()"
               for file, name in sorted(allowed - used)]
    return errors


def main(trees):
    failed = False
    for tree in trees:
        for driver in LAYERS:
            directory = pathlib.Path(tree, "drivers/video/rockchip", f"{driver}-rewrite")
            sources = read_driver(directory)
            if not sources:
                sys.exit(f"{directory}: no source files")
            errors = (check_layers(sources, driver, LAYERS[driver], UPWARD[driver])
                      + check_rules(sources, RULES[driver]))
            print(f"{'FAIL' if errors else 'PASS'}: layering of {directory},"
                  f" {len(sources)} files", *errors, sep="\n  ")
            failed |= bool(errors)
    return failed


if __name__ == "__main__":
    if len(sys.argv) < 2 or sys.argv[1].startswith("-"):
        print(__doc__)
        sys.exit(sys.argv[1:2] not in (["-h"], ["--help"]))
    sys.exit(main(sys.argv[1:]))
