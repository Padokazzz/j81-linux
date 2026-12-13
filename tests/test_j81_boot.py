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
        self.write_image()
        self.write_dtb("apple,j81")

    def write_image(self, flags=0b010, magic=b"ARM\x64", size=0x200000):
        header = bytearray(64)
        struct.pack_into("<QQQ", header, 8, 0, size, flags)
        header[56:60] = magic
        self.image.write_bytes(header)

    def write_dtb(self, board):
        subprocess.run(
            ["dtc", "-I", "dts", "-O", "dtb", "-o", self.dtb],
            input=f'/dts-v1/; / {{ compatible = "{board}", "apple,t7001"; }};',
            text=True,
            check=True,
        )

    def check_result(self, status, message):
        result = subprocess.run(
            [sys.executable, VALIDATOR, self.image, self.dtb], capture_output=True, text=True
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


if __name__ == "__main__":
    unittest.main()
