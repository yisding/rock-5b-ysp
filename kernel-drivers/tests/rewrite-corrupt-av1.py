#!/usr/bin/env python3
# SPDX-FileCopyrightText: 2027 Yi Ding
# SPDX-License-Identifier: GPL-2.0-only
"""Damage the picture data of an AV1 clip (IVF), and nothing else.

The question is what the hardware does with a broken frame, so userspace has to
accept the clip and submit it. Sequence headers, frame headers and the container
stay right. Only tile data changes, in one of two ways:

  noise  change one byte in every --stride. AV1's entropy decoder makes a picture
         of any bytes, so the hardware may well finish and report no error.
  cut    keep the first --keep percent of the tile data, and correct the sizes.
         The decoder runs out of data in the middle of the frame.

The first --skip-frames coded frames stay as they are, so that decoding starts
with a good key frame. rewrite-corrupt-stream.py does the same for H.264 and
H.265, which have no sizes to correct.
"""

from __future__ import annotations

import argparse
import pathlib
import struct
import sys

IVF_HEADER = 32
IVF_FRAME_HEADER = 12
OBU_TILE_GROUP = 4
OBU_FRAME = 6


class BadClip(Exception):
    """The input is not what this tool can damage safely."""


def read_leb128(data: bytes, pos: int) -> tuple[int, int]:
    """Return the value at pos, and where the next byte is."""
    value = 0
    for i in range(8):
        if pos >= len(data):
            break
        byte = data[pos]
        pos += 1
        value |= (byte & 0x7F) << (7 * i)
        if not byte & 0x80:
            return value, pos
    raise BadClip("an OBU size does not end")


def leb128(value: int) -> bytes:
    out = bytearray()
    while True:
        byte = value & 0x7F
        value >>= 7
        if not value:
            out.append(byte)
            return bytes(out)
        out.append(byte | 0x80)


def read_ivf(data: bytes) -> tuple[bytes, list[tuple[int, bytes]]]:
    """Return the file header, and (timestamp, content) of every frame."""
    if len(data) < IVF_HEADER or data[:4] != b"DKIF" or data[8:12] != b"AV01":
        raise BadClip("not an IVF file with AV1 in it")
    start = struct.unpack_from("<H", data, 6)[0]
    frames = []
    pos = start
    while pos < len(data):
        if pos + IVF_FRAME_HEADER > len(data):
            raise BadClip("the last IVF frame header is cut off")
        size, timestamp = struct.unpack_from("<IQ", data, pos)
        pos += IVF_FRAME_HEADER
        if pos + size > len(data):
            raise BadClip("the last IVF frame is cut off")
        frames.append((timestamp, data[pos:pos + size]))
        pos += size
    return data[:start], frames


def read_obus(unit: bytes) -> list[tuple[bytes, bytes]]:
    """Split a temporal unit into (header bytes, payload)."""
    obus = []
    pos = 0
    while pos < len(unit):
        first = unit[pos]
        if first & 0x80:
            raise BadClip("an OBU header has the forbidden bit set")
        if not first & 0x02:
            raise BadClip("an OBU has no size field")
        header_end = pos + (2 if first & 0x04 else 1)
        size, body = read_leb128(unit, header_end)
        if body + size > len(unit):
            raise BadClip("an OBU is longer than its temporal unit")
        obus.append((unit[pos:header_end], unit[body:body + size]))
        pos = body + size
    return obus


def obu_type(header: bytes) -> int:
    return (header[0] >> 3) & 0x0F


def damage(payload: bytes, mode: str, header_skip: int, stride: int,
           keep: int) -> bytes:
    """Damage what follows the first header_skip bytes, which may be headers."""
    if mode == "cut":
        tiles = len(payload) - header_skip
        return payload[:header_skip + max(1, tiles * keep // 100)]
    out = bytearray(payload)
    for pos in range(header_skip, len(out), stride):
        out[pos] ^= 0x5A
    return bytes(out)


def corrupt(data: bytes, mode: str, skip_frames: int, every: int,
            header_skip: int, stride: int, keep: int) -> tuple[bytes, int, int]:
    """Return the new clip, and how many coded frames it has and were damaged."""
    file_header, units = read_ivf(data)
    out = bytearray(file_header)
    seen = 0
    damaged = 0

    for timestamp, unit in units:
        content = bytearray()
        for header, payload in read_obus(unit):
            if obu_type(header) in (OBU_FRAME, OBU_TILE_GROUP):
                seen += 1
                # A short one could be all header.
                if (seen > skip_frames
                        and (seen - skip_frames - 1) % every == 0
                        and len(payload) > 2 * header_skip):
                    payload = damage(payload, mode, header_skip, stride, keep)
                    damaged += 1
            content += header + leb128(len(payload)) + payload
        out += struct.pack("<IQ", len(content), timestamp) + content

    return bytes(out), seen, damaged


def main() -> int:
    parser = argparse.ArgumentParser(
        description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--input", required=True, type=pathlib.Path)
    parser.add_argument("--output", required=True, type=pathlib.Path)
    parser.add_argument("--mode", choices=("noise", "cut"), required=True)
    parser.add_argument("--skip-frames", type=int, default=2,
                        help="leave this many coded frames intact (default: 2)")
    parser.add_argument("--every", type=int, default=1,
                        help="then damage one frame in N (default: 1)")
    parser.add_argument("--header-skip", type=int, default=128,
                        help="bytes at the start of a frame that may be headers "
                             "(default: 128)")
    parser.add_argument("--stride", type=int, default=7,
                        help="noise: change one byte in N (default: 7)")
    parser.add_argument("--keep", type=int, default=50,
                        help="cut: percent of the tile data to keep (default: 50)")
    args = parser.parse_args()
    if min(args.every, args.stride, args.header_skip) < 1 or args.skip_frames < 0:
        parser.error("--every, --stride and --header-skip start at 1, "
                     "--skip-frames at 0")
    if not 0 <= args.keep < 100:
        parser.error("--keep goes from 0 to 99")

    try:
        out, frames, damaged = corrupt(
            args.input.read_bytes(), args.mode, args.skip_frames, args.every,
            args.header_skip, args.stride, args.keep)
    except BadClip as error:
        print(f"error: {args.input}: {error}", file=sys.stderr)
        return 1
    if not damaged:
        print(f"error: none of the {frames} coded frames was damaged",
              file=sys.stderr)
        return 1

    args.output.write_bytes(out)
    print(f"mode={args.mode} coded_frames={frames} damaged={damaged}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
