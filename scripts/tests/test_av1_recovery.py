# SPDX-FileCopyrightText: 2027 Yi Ding
# SPDX-License-Identifier: GPL-2.0-only
"""The AV1 recovery test, with a pretend driver and decoder instead of a board."""

import importlib.util
import os
import pathlib
import struct
import subprocess
import tempfile
import unittest

TESTS = pathlib.Path(__file__).resolve().parents[2] / "kernel-drivers" / "tests"
SCRIPT = TESTS / "rewrite-av1-recovery.sh"

spec = importlib.util.spec_from_file_location(
    "corrupt_av1", TESTS / "rewrite-corrupt-av1.py")
assert spec and spec.loader
corrupt_av1 = importlib.util.module_from_spec(spec)
spec.loader.exec_module(corrupt_av1)

# Pictures are the checksum of the clip, or nothing once AV1 is gone.
DECODER = """#!/bin/bash
while [ $# -gt 0 ]; do case "$1" in -i) in=$2; shift;; -slt) out=$2; shift;; esac; shift; done
bump() { echo $(($(cat "$FAKE/$1") + 1)) > "$FAKE/$1"; }
[ "$(cat "$FAKE/hw_support")" != 0 ] || exit 1
bump started_job_count
case "$BEHAVIOUR:$(basename "$in")" in
*:good.ivf) ;;
lost:cut-half.ivf) bump failed_job_count; bump reset_count; echo 0 > "$FAKE/hw_support";;
kept:cut-*) bump failed_job_count; bump timeout_count;;
stale:cut-all.ivf) bump failed_job_count; touch "$FAKE/stale";;
esac
[ ! -e "$FAKE/stale" ] || { echo stale > "$out"; exit 0; }
cksum < "$in" > "$out"
"""


def obu(kind: int, payload: bytes) -> bytes:
    return bytes([kind << 3 | 2]) + corrupt_av1.leb128(len(payload)) + payload


def clip(frames: int = 30) -> bytes:
    out = struct.pack("<4sHH4sHHIIIxxxx", b"DKIF", 0, 32, b"AV01", 64, 64, 30, 1, frames)
    for i in range(frames):
        unit = obu(2, b"") + obu(1, b"sequence") + obu(6, bytes([i]) * 1000)
        out += struct.pack("<IQ", len(unit), i) + unit
    return out


class DamageTest(unittest.TestCase):
    def parts(self, data):
        return [(stamp, [(h, p) for h, p in corrupt_av1.read_obus(unit)])
                for stamp, unit in corrupt_av1.read_ivf(data)[1]]

    def damage(self, mode, **options):
        settings = dict(skip_frames=2, every=1, header_skip=128, stride=7, keep=50)
        settings.update(options)
        return corrupt_av1.corrupt(clip(), mode, **settings)

    def check(self, mode, **options):
        """Only tile data of the chosen frames may change.  Return their sizes."""
        out, seen, damaged = self.damage(mode, **options)
        self.assertEqual(seen, 30)
        changed = []
        for (stamp, good), (new_stamp, bad) in zip(self.parts(clip()), self.parts(out),
                                                   strict=True):
            self.assertEqual(stamp, new_stamp)
            for (head, body), (new_head, new_body) in zip(good, bad, strict=True):
                self.assertEqual(head, new_head)
                self.assertEqual(body[:128], new_body[:128])
                if body != new_body:
                    self.assertEqual(corrupt_av1.obu_type(head), 6)
                    changed.append((stamp, len(new_body)))
        self.assertEqual(len(changed), damaged)
        return changed

    def test_noise_keeps_sizes(self):
        self.assertEqual(self.check("noise"), [(i, 1000) for i in range(2, 30)])

    def test_cut_corrects_sizes(self):
        self.assertEqual(self.check("cut"), [(i, 564) for i in range(2, 30)])
        self.assertEqual(self.check("cut", keep=0)[0], (2, 129))

    def test_every(self):
        self.assertEqual([i for i, _ in self.check("noise", every=10)], [2, 12, 22])

    def test_sizes_of_any_length(self):
        for value in (0, 1, 127, 128, 16383, 16384, 2**32 - 1):
            data = corrupt_av1.leb128(value)
            self.assertEqual(corrupt_av1.read_leb128(data, 0), (value, len(data)))

    def test_refuses_what_it_does_not_know(self):
        for data in (b"", b"x" * 64, clip()[:-1], clip()[:40]):
            with self.assertRaises(corrupt_av1.BadClip):
                corrupt_av1.corrupt(data, "cut", 2, 1, 128, 7, 50)


class RecoveryTest(unittest.TestCase):
    def run_script(self, behaviour, expect="report", **env):
        with tempfile.TemporaryDirectory() as name:
            top = pathlib.Path(name)
            fake = top / "debugfs"
            fake.mkdir()
            for counter in ("started_job_count", "completed_job_count", "failed_job_count",
                            "irq_count", "timeout_count", "iommu_fault_count", "reset_count",
                            "recovery_failure_count", "av1_reset_idle_unproven_count",
                            "events"):
                (fake / counter).write_text("7\n")
            (fake / "hw_support").write_text("16\n")
            (top / "good.ivf").write_bytes(clip())
            (top / "decoder").write_text(DECODER)
            (top / "decoder").chmod(0o755)
            # A kernel log that stays empty: the host's is not part of this.
            for tool in ("dmesg", "journalctl"):
                (top / tool).write_text("#!/bin/sh\nexit 0\n")
                (top / tool).chmod(0o755)
            result = subprocess.run(
                ["bash", str(SCRIPT)], capture_output=True, text=True, timeout=120,
                env={**os.environ, "PATH": f"{top}:{os.environ['PATH']}",
                     "FAKE": str(fake), "DEBUGFS_DIR": str(fake),
                     "BEHAVIOUR": behaviour, "EXPECT": expect, "AV1_REPEAT": "1",
                     "AV1_MAY_BE_LOST": "1", "AV1_INPUT": str(top / "good.ivf"),
                     "DEC_BIN": str(top / "decoder"), "OUT": str(top / "out"), **env})
            summary = top / "out" / "summary.tsv"
            rows = summary.read_text().splitlines()[1:] if summary.exists() else []
            return result, [row.split("\t") for row in rows]

    def test_lost(self):
        result, rows = self.run_script("lost", "lost")
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertIn("AV1 was LOST after: cut-half, run 1", result.stdout)
        # The milder ones came first, and nothing runs after the loss.
        self.assertEqual([row[0] for row in rows],
                         ["noise-one-in-ten", "noise", "cut-one-in-ten", "cut-half"])
        self.assertEqual(rows[-1][3:], ["no", "WRONG", "started_job_count+1 "
                                        "failed_job_count+1 reset_count+1"])
        self.assertEqual(self.run_script("lost", "kept")[0].returncode, 1)

    def test_kept(self):
        result, rows = self.run_script("kept", "kept")
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertIn("AV1 SURVIVED 6 ", result.stdout)
        self.assertEqual(len(rows), 5)
        self.assertEqual(self.run_script("kept", "lost")[0].returncode, 1)

    def test_nothing_provoked_is_not_a_pass(self):
        result, _ = self.run_script("harmless", "kept")
        self.assertEqual(result.returncode, 78, result.stdout + result.stderr)
        self.assertIn("saw no error in 5 jobs", result.stdout)
        self.assertIn("would have taken 5:", result.stdout)

    def test_wrong_pictures_afterwards_fail(self):
        result, rows = self.run_script("stale", "kept")
        self.assertEqual(result.returncode, 1, result.stdout + result.stderr)
        self.assertEqual(rows[-1][4], "WRONG")

    def test_needs_consent(self):
        result, _ = self.run_script("lost", AV1_MAY_BE_LOST="0")
        self.assertEqual(result.returncode, 77)


if __name__ == "__main__":
    unittest.main()
