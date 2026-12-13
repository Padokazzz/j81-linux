#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-2.0-only
"""Validate the static Linux-side inputs of a J81 kernel handoff."""

import argparse
from pathlib import Path
import struct
import subprocess
import sys


def validate(image: Path, dtb: Path) -> None:
    with image.open("rb") as stream:
        header = stream.read(64)
    if len(header) != 64 or header[56:60] != b"ARM\x64":
        raise ValueError("Image is missing the ARM64 Linux header")

    text_offset, image_size, flags = struct.unpack_from("<QQQ", header, 8)
    if not image_size:
        raise ValueError("Image must declare its effective size")
    if flags & 0b111 != 0b010:
        raise ValueError("Image must declare little-endian ARM64 with 4 KiB pages")

    with dtb.open("rb") as stream:
        fdt_header = stream.read(40)
    if len(fdt_header) != 40:
        raise ValueError("Device tree header is truncated")
    magic, total_size = struct.unpack_from(">II", fdt_header)
    if magic != 0xD00DFEED or not 40 <= total_size <= min(dtb.stat().st_size, 2 << 20):
        raise ValueError("Device tree has an invalid header or exceeds the ARM64 2 MiB limit")

    result = subprocess.run(
        ["fdtget", "-t", "s", dtb, "/", "compatible"],
        check=True,
        capture_output=True,
        text=True,
    )
    compatible = result.stdout.split()
    if compatible[:2] != ["apple,j81", "apple,t7001"]:
        raise ValueError("Device tree must identify the J81 board and T7001 SoC in order")

    print(f"J81 static handoff inputs OK: offset={text_offset:#x}, "
          f"effective_image_size={image_size:#x}, dtb_size={total_size}")


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("image", type=Path)
    parser.add_argument("dtb", type=Path)
    args = parser.parse_args()
    try:
        validate(args.image, args.dtb)
    except (OSError, ValueError, subprocess.CalledProcessError) as error:
        print(f"J81 validation failed: {getattr(error, 'stderr', None) or error}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
