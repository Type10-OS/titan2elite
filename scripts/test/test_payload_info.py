"""Offline tests of payload-info.py with small synthetic update packages.

Usage: python3 scripts/test/test_payload_info.py

Each test compares the files left behind with the files that should be there.
"""
import bz2
import hashlib
import lzma
import os
import struct
import subprocess
import sys
import tempfile
import unittest
import zipfile

TOOL = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "payload-info.py")
BLOCK = 4096
REPLACE, REPLACE_BZ, SOURCE_COPY, ZERO, REPLACE_XZ = 0, 1, 4, 6, 8


def noise(blocks, seed):
    """Deterministic bytes that differ from block to block."""
    return b"".join(hashlib.sha256(b"%d %d" % (seed, i)).digest() for i in range(blocks * BLOCK // 32))


def sha256(data):
    return hashlib.sha256(data).digest()


def varint(n):
    out = b""
    while n > 0x7F:
        out += bytes([n & 0x7F | 0x80])
        n >>= 7
    return out + bytes([n])


def field(num, val):
    """Encode one protobuf field: an int as a varint, bytes as a length-delimited value."""
    if isinstance(val, int):
        return varint(num << 3) + varint(val)
    return varint(num << 3 | 2) + varint(len(val)) + val


def op(kind, image, start, count):
    """An install operation that writes count blocks of image at block start."""
    data = image[start * BLOCK:(start + count) * BLOCK]
    encode = {REPLACE: bytes, REPLACE_BZ: bz2.compress, REPLACE_XZ: lzma.compress}
    return kind, encode[kind](data) if kind in encode else b"", start, count


def payload(parts):
    """Build payload.bin from (name, size, sha256, operations) per partition."""
    manifest, blobs, sig = field(3, BLOCK), b"", b"signature"
    for name, size, sha, ops in parts:
        part = field(1, name.encode()) + field(7, field(1, size) + field(2, sha))
        for kind, blob, start, count in ops:
            data = field(2, len(blobs)) + field(3, len(blob)) if blob else b""
            part += field(8, field(1, kind) + data + field(6, field(1, start) + field(2, count)))
            blobs += blob
        manifest += field(13, part)
    return b"CrAU" + struct.pack(">QQI", 2, len(manifest), len(sig)) + manifest + sig + blobs


class PayloadInfo(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.tmp = tmp.name
        self.system = noise(2, 1) + bytes(BLOCK) + noise(1, 2)
        self.boot = noise(1, 3)
        # The operations are out of block order, and the image has one of each full kind.
        self.system_ops = [op(REPLACE_XZ, self.system, 3, 1), op(REPLACE, self.system, 0, 1),
                           op(ZERO, self.system, 2, 1), op(REPLACE_BZ, self.system, 1, 1)]
        self.boot_ops = [op(REPLACE, self.boot, 0, 1)]

    def read(self, name):
        with open(os.path.join(self.tmp, name), "rb") as f:
            return f.read()

    def files(self):
        """Every file under the temporary directory, so a stray or partial file shows up."""
        return sorted(os.path.relpath(os.path.join(d, f), self.tmp).replace(os.sep, "/")
                      for d, _, names in os.walk(self.tmp) for f in names)

    def run_tool(self, *args):
        """Run the tool in the temporary directory; return (exit status, stdout, stderr)."""
        try:
            p = subprocess.run([sys.executable, TOOL, *args],
                               cwd=self.tmp, capture_output=True, text=True, timeout=30)
        except subprocess.TimeoutExpired:
            self.fail(f"payload-info.py {' '.join(args)} did not finish within 30 s")
        return p.returncode, p.stdout, p.stderr

    def refused(self, result, message, status=1):
        """A checked error: the exit status, a message on stderr and no traceback."""
        self.assertEqual(result[0], status, result)
        self.assertIn(message, result[2])
        self.assertNotIn("Traceback", result[2])

    def write_ota(self, parts, keep=None):
        with zipfile.ZipFile(os.path.join(self.tmp, "ota.zip"), "w") as z:
            z.writestr("payload.bin", payload(parts)[:keep])

    def good(self):
        return [("system", len(self.system), sha256(self.system), self.system_ops),
                ("boot", len(self.boot), sha256(self.boot), self.boot_ops),
                ("vendor", 8 * BLOCK, sha256(b"vendor"), [op(SOURCE_COPY, b"", 0, 8)])]

    def test_list_writes_nothing(self):
        self.write_ota(self.good())
        self.assertEqual(self.run_tool("ota.zip"), (0, (
            "partition       kind    size MiB\n"
            "system          full         0.0\n"
            "boot            full         0.0\n"
            "vendor          patch        0.0\n"), ""))
        self.assertEqual(self.files(), ["ota.zip"])

    def test_extracted_images_are_byte_identical(self):
        self.write_ota(self.good())
        self.assertEqual(self.run_tool("ota.zip", "out"), (0, (
            "partition       kind    size MiB\n"
            "system          full         0.0  ok\n"
            "boot            full         0.0  ok\n"
            "vendor          patch        0.0\n"), ""))
        self.assertEqual(self.files(), ["ota.zip", "out/boot.img", "out/system.img"])
        self.assertEqual(self.read("out/system.img"), self.system)
        self.assertEqual(self.read("out/boot.img"), self.boot)

    def test_hash_mismatch_fails_and_keeps_no_image(self):
        self.write_ota([("system", len(self.system), sha256(b"something else"), self.system_ops),
                  ("boot", len(self.boot), sha256(self.boot), self.boot_ops)])
        result = self.run_tool("ota.zip", "out")
        self.refused(result, "hash mismatch, not written: system")
        self.assertIn("system          full         0.0  HASH MISMATCH\n", result[1])
        self.assertIn("boot            full         0.0  ok\n", result[1])
        self.assertEqual(self.files(), ["ota.zip", "out/boot.img"])

    def test_payload_shorter_than_its_data(self):
        whole = len(payload(self.good()))
        self.write_ota(self.good(), keep=whole - 100)
        self.refused(self.run_tool("ota.zip", "out"), "truncated payload")
        self.assertEqual(self.files(), ["ota.zip", "out/system.img"])
        self.assertEqual(self.read("out/system.img"), self.system)

    def test_payload_shorter_than_its_manifest(self):
        # Cut at the end of the first partition's entry, where the rest still parses.
        first, = struct.unpack(">Q", payload(self.good()[:1])[12:20])
        self.write_ota(self.good(), keep=24 + first)
        self.refused(self.run_tool("ota.zip"), "truncated payload")

    def test_bad_compressed_data_keeps_no_image(self):
        kind, blob, start, count = op(REPLACE_BZ, self.system, 0, 4)
        self.write_ota([("system", len(self.system), sha256(self.system), [(kind, blob[:-8], start, count)])])
        self.assertNotEqual(self.run_tool("ota.zip", "out")[0], 0)
        self.assertEqual(self.files(), ["ota.zip"])

    def test_unsafe_partition_name(self):
        for name in "../escaped", "sub/system", "":
            with self.subTest(name=name):
                self.write_ota([(name, len(self.boot), sha256(self.boot), self.boot_ops)])
                self.refused(self.run_tool("ota.zip", "out"), "unsafe partition name")
                self.assertEqual(self.files(), ["ota.zip"])

    def test_usage(self):
        for args in [], ["-h"], ["--help"]:
            with self.subTest(args=args):
                self.refused(self.run_tool(*args), "usage: payload-info.py update.zip [output-dir]", 2)


if __name__ == "__main__":
    unittest.main()
