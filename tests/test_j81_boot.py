# SPDX-License-Identifier: GPL-2.0-only
import pathlib
import struct
import subprocess
import sys
import tempfile
import unittest


VALIDATOR = pathlib.Path(__file__).resolve().parents[1] / "scripts/verify-j81-boot.py"


class BootContractTests(unittest.TestCase):
    def setUp(self):
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        root = pathlib.Path(directory.name)
        self.image = root / "Image"
        self.dtb = root / "board.dtb"
        self.initramfs = root / "initramfs"
        self.initramfs.write_bytes(b"test payload")
        self.write_image()
        self.write_dtb("apple,j81")

    def write_image(self, flags=0b010, magic=b"ARM\x64", size=0x200000):
        header = bytearray(64)
        struct.pack_into("<QQQ", header, 8, 0, size, flags)
        header[56:60] = magic
        self.image.write_bytes(header)

    def write_dtb(self, board, chosen=""):
        subprocess.run(
            ["dtc", "-I", "dts", "-O", "dtb", "-o", self.dtb],
            input=f'/dts-v1/; / {{ compatible = "{board}", "apple,t7001"; {chosen} }};',
            text=True,
            check=True,
        )

    def check_result(self, status, message, *options):
        result = subprocess.run(
            [sys.executable, VALIDATOR, self.image, self.dtb, *options],
            capture_output=True,
            text=True,
        )
        self.assertEqual(result.returncode, status, result.stderr)
        self.assertIn(message, result.stdout + result.stderr)

    def test_j81(self):
        self.check_result(0, "static handoff inputs OK")

    def test_other_a8x_board(self):
        self.write_dtb("apple,j82")
        self.check_result(1, "must identify the J81 board")

    def test_non_arm64_image(self):
        self.write_image(magic=b"\x00" * 4)
        self.check_result(1, "missing the ARM64 Linux header")

    def test_wrong_page_size(self):
        self.write_image(flags=0b100)
        self.check_result(1, "4 KiB pages")

    def test_unspecified_image_size(self):
        self.write_image(size=0)
        self.check_result(1, "declare its effective size")

    def test_truncated_dtb(self):
        self.dtb.write_bytes(self.dtb.read_bytes()[:40])
        self.check_result(1, "invalid header")

    def check_layout(self, status, message, image="0x40000000", dtb="0x40400000",
                     initrd="0x40800000"):
        self.check_result(status, message, "--layout", image, dtb, initrd,
                          "--initramfs", self.initramfs)

    def test_valid_layout(self):
        self.check_layout(0, "address layout OK")

    def test_unaligned_image(self):
        self.check_layout(1, "2 MiB-aligned base", image="0x40001000")

    def test_unaligned_dtb(self):
        self.check_layout(1, "8-byte aligned", dtb="0x40400001")

    def test_image_and_dtb_overlap(self):
        self.check_layout(1, "Image overlaps DTB", dtb="0x40100000")

    def test_initrd_outside_window(self):
        self.check_layout(1, "32 GiB window", initrd="0x840000000")

    def test_initrd_address_overflow(self):
        self.check_layout(1, "outside 64-bit", initrd="0xffffffffffffffff")

    def check_runtime(self, status, message, initrd="0x40800000"):
        self.check_result(status, message, "--layout", "0x40000000", "0x40400000",
                          initrd, "--initramfs", self.initramfs, "--runtime-dtb")

    def test_runtime_dtb_above_four_gib(self):
        self.write_dtb("apple,j81", """
            chosen {
                linux,initrd-start = <0x1 0x08000000>;
                linux,initrd-end = <0x1 0x0800000c>;
            };
        """)
        self.check_runtime(0, "Runtime DTB initramfs bounds OK", "0x108000000")

    def test_runtime_dtb_with_wrong_end(self):
        self.write_dtb("apple,j81", """
            chosen {
                linux,initrd-start = <0x40800000>;
                linux,initrd-end = <0x4080000b>;
            };
        """)
        self.check_runtime(1, "expected 0x4080000c")

    def test_runtime_dtb_without_chosen(self):
        self.check_runtime(1, "linux,initrd-start must contain")


if __name__ == "__main__":
    unittest.main()
