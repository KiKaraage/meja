#!/usr/bin/env python3
"""Check a screenshot's size and that it is not a flat color.

The headless pixman desk draws a real scene. A zero-byte file, a truncated
PNG, or a solid black screen should fail the test. This script reads the
PNG chunks without third-party modules and samples the decoded pixels.

Usage: check-png.py FILE WIDTH HEIGHT
Exit code 0 when the dimensions match and the sample has enough color.
"""

from __future__ import annotations

import struct
import sys
import zlib

PNG_SIG = b"\x89PNG\r\n\x1a\n"


def read_png(path: str) -> tuple[int, int, int, bytes]:
    data = open(path, "rb").read()
    if not data.startswith(PNG_SIG):
        raise ValueError("not a PNG file")
    pos = 8
    width = height = bit_depth = color_type = interlace = None
    idat = bytearray()
    while pos + 8 <= len(data):
        length = struct.unpack(">I", data[pos : pos + 4])[0]
        ctype = data[pos + 4 : pos + 8]
        body = data[pos + 8 : pos + 8 + length]
        if ctype == b"IHDR":
            width, height, bit_depth, color_type, _comp, _filter, interlace = struct.unpack(
                ">IIBBBBB", body
            )
        elif ctype == b"IDAT":
            idat.extend(body)
        elif ctype == b"IEND":
            break
        pos += 12 + length
    if width is None or not idat:
        raise ValueError("missing IHDR or IDAT")
    if bit_depth != 8:
        raise ValueError(f"unsupported bit depth {bit_depth}")
    if interlace:
        raise ValueError("interlaced PNG is not supported by this checker")
    channels = {0: 1, 2: 3, 3: 1, 4: 2, 6: 4}.get(color_type)
    if channels is None:
        raise ValueError(f"unsupported color type {color_type}")
    raw = zlib.decompress(bytes(idat))
    stride = width * channels
    expected = height * (stride + 1)
    if len(raw) < expected:
        raise ValueError(f"short PNG image data: {len(raw)} < {expected}")
    out = bytearray(height * stride)
    prev = bytearray(stride)
    pos = 0
    for y in range(height):
        filter_type = raw[pos]
        pos += 1
        line = bytearray(raw[pos : pos + stride])
        pos += stride
        if filter_type == 0:
            pass
        elif filter_type == 1:
            for i in range(channels, stride):
                line[i] = (line[i] + line[i - channels]) & 0xFF
        elif filter_type == 2:
            for i in range(stride):
                line[i] = (line[i] + prev[i]) & 0xFF
        elif filter_type == 3:
            for i in range(stride):
                left = line[i - channels] if i >= channels else 0
                line[i] = (line[i] + ((left + prev[i]) >> 1)) & 0xFF
        elif filter_type == 4:
            for i in range(stride):
                left = line[i - channels] if i >= channels else 0
                above = prev[i]
                ul = prev[i - channels] if i >= channels else 0
                p = left + above - ul
                pa, pb, pc = abs(p - left), abs(p - above), abs(p - ul)
                predictor = left if pa <= pb and pa <= pc else (above if pb <= pc else ul)
                line[i] = (line[i] + predictor) & 0xFF
        else:
            raise ValueError(f"unsupported PNG filter {filter_type}")
        out[y * stride : (y + 1) * stride] = line
        prev = line
    return width, height, channels, bytes(out)


def main() -> int:
    if len(sys.argv) != 4:
        print("usage: check-png.py FILE WIDTH HEIGHT", file=sys.stderr)
        return 2
    path, want_w, want_h = sys.argv[1], int(sys.argv[2]), int(sys.argv[3])
    try:
        width, height, channels, pixels = read_png(path)
    except Exception as exc:  # noqa: BLE001 - the checker reports any PNG problem
        print(f"PNG_FAIL {path}: {exc}")
        return 1
    if width != want_w or height != want_h:
        print(f"PNG_FAIL {path}: {width}x{height}, expected {want_w}x{want_h}")
        return 1

    # Sample every 17th pixel. The scene has thousands of colors; a blank
    # or frozen screen has one or a few.
    sample = pixels[::channels * 17]
    colors = set()
    for i in range(0, len(sample) - channels + 1, channels):
        colors.add(sample[i : i + channels])
    if len(colors) < 16:
        print(f"PNG_FAIL {path}: only {len(colors)} colors in the sample")
        return 1
    print(f"PNG_OK {path} {width}x{height} colors~{len(colors)} channels={channels}")
    return 0


if __name__ == "__main__":
    sys.exit(main())