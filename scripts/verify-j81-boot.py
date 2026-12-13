#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-2.0-only
"""Validate the static Linux-side inputs of a J81 kernel handoff."""

import argparse
from itertools import pairwise
from pathlib import Path
import struct
import subprocess
import sys


def validate(image: Path, dtb: Path) -> tuple[int, int, int]:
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
    return text_offset, image_size, total_size


def validate_layout(
    addresses: list[int], text_offset: int, image_size: int, dtb_size: int, initrd_size: int
) -> None:
    image_address, dtb_address, initrd_address = addresses
    if image_address < text_offset or (image_address - text_offset) % (2 << 20):
        raise ValueError("Image must start at text_offset above a 2 MiB-aligned base")
    if dtb_address % 8:
        raise ValueError("DTB address must be 8-byte aligned")
    ranges = sorted(
        (address, address + size, name)
        for address, size, name in zip(addresses, (image_size, dtb_size, initrd_size),
                                       ("Image", "DTB", "initramfs"), strict=True)
    )
    for start, end, name in ranges:
        if not 0 <= start < end <= 1 << 64:
            raise ValueError(f"{name} range is empty or outside 64-bit physical addresses")
    for (_, end, name), (next_start, _, next_name) in pairwise(ranges):
        if end > next_start:
            raise ValueError(f"{name} overlaps {next_name}")

    window_start = min(image_address, initrd_address) & ~((1 << 30) - 1)
    if max(image_address + image_size, initrd_address + initrd_size) - window_start > 32 << 30:
        raise ValueError("Image and initramfs exceed their shared 32 GiB window")
    print("ARM64 handoff address layout OK")


def validate_runtime_dtb(dtb: Path, initrd_address: int, initrd_size: int) -> None:
    for prop, expected in (
        ("linux,initrd-start", initrd_address),
        ("linux,initrd-end", initrd_address + initrd_size),
    ):
        result = subprocess.run(
            ["fdtget", "-t", "x", dtb, "/chosen", prop],
            capture_output=True,
            text=True,
        )
        cells = result.stdout.split()
        if result.returncode or len(cells) not in (1, 2):
            raise ValueError(f"/chosen/{prop} must contain one or two address cells")
        actual = 0
        for cell in cells:
            actual = (actual << 32) | int(cell, 16)
        if actual != expected:
            raise ValueError(f"/chosen/{prop} is {actual:#x}, expected {expected:#x}")
    print("Runtime DTB initramfs bounds OK")


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("image", type=Path)
    parser.add_argument("dtb", type=Path)
    parser.add_argument("--layout", nargs=3, type=lambda value: int(value, 0),
                        metavar=("IMAGE_ADDR", "DTB_ADDR", "INITRD_ADDR"))
    parser.add_argument("--initramfs", type=Path)
    parser.add_argument("--runtime-dtb", action="store_true",
                        help="check initramfs bounds in the loader-prepared DTB")
    args = parser.parse_args()
    if (args.layout is None) != (args.initramfs is None):
        parser.error("--layout and --initramfs must be provided together")
    if args.runtime_dtb and args.layout is None:
        parser.error("--runtime-dtb requires --layout and --initramfs")
    try:
        dimensions = validate(args.image, args.dtb)
        if args.layout is not None:
            initrd_size = args.initramfs.stat().st_size
            validate_layout(args.layout, *dimensions, initrd_size)
            if args.runtime_dtb:
                validate_runtime_dtb(args.dtb, args.layout[2], initrd_size)
    except (OSError, ValueError, subprocess.CalledProcessError) as error:
        print(f"J81 validation failed: {getattr(error, 'stderr', None) or error}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
