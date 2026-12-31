#!/usr/bin/env python3
"""Inspect an A/B OTA zip: list partitions, and extract those stored as full images.

Usage: payload-info.py update.zip [output-dir]

Without output-dir, lists each partition and whether it is a full image or a patch.
With output-dir, writes every full image there and verifies its SHA-256.
An image whose hash does not match the manifest is not kept, and the exit status is 1.
"""
import bz2
import hashlib
import lzma
import os
import re
import struct
import sys
import zipfile

REPLACE, REPLACE_BZ, ZERO, DISCARD, REPLACE_XZ = 0, 1, 6, 7, 8
FULL_OPS = {REPLACE, REPLACE_BZ, ZERO, DISCARD, REPLACE_XZ}
DECODE = {REPLACE: bytes, REPLACE_BZ: bz2.decompress, REPLACE_XZ: lzma.decompress}


def varint(buf, i):
    shift = val = 0
    while True:
        b = buf[i]
        i += 1
        val |= (b & 0x7F) << shift
        if not b & 0x80:
            return val, i
        shift += 7


def fields(buf):
    """Yield (field number, value) for each field of a protobuf message."""
    i = 0
    while i < len(buf):
        key, i = varint(buf, i)
        num, wire = key >> 3, key & 7
        if wire == 0:
            val, i = varint(buf, i)
        elif wire == 2:
            n, i = varint(buf, i)
            val, i = buf[i:i + n], i + n
        elif wire in (1, 5):
            n = 8 if wire == 1 else 4
            val, i = buf[i:i + n], i + n
        else:
            raise ValueError(f"unsupported wire type {wire}")
        yield num, val


def partitions(manifest):
    """Yield (name, size, sha256, operations) per partition; an operation is a field dict."""
    for num, part in fields(manifest):
        if num != 13:  # DeltaArchiveManifest.partitions
            continue
        name, info, ops = "", {}, []
        for n, v in fields(part):
            if n == 1:
                name = v.decode()
            elif n == 7:  # new_partition_info: size, hash
                info = dict(fields(v))
            elif n == 8:  # operations
                op = {"type": 0, "extents": []}
                for k, x in fields(v):
                    if k == 1:
                        op["type"] = x
                    elif k == 2:
                        op["offset"] = x
                    elif k == 3:
                        op["length"] = x
                    elif k == 6:  # dst_extents: start_block, num_blocks
                        e = dict(fields(x))
                        op["extents"].append((e.get(1, 0), e.get(2, 0)))
                ops.append(op)
        yield name, info.get(1, 0), info.get(2, b""), ops


def read(payload, size):
    """Read exactly size bytes; fewer means the payload is cut off."""
    data = payload.read(size)
    if len(data) != size:
        sys.exit(f"truncated payload: {len(data)} of {size} bytes")
    return data


def extract(payload, base, block, size, ops, path):
    with open(path, "wb+") as out:
        out.truncate(size)
        for op in ops:
            if op["type"] not in DECODE:
                continue  # ZERO and DISCARD: already zero
            payload.seek(base + op["offset"])
            data = DECODE[op["type"]](read(payload, op["length"]))
            pos = 0
            for start, count in op["extents"]:
                out.seek(start * block)
                out.write(data[pos:pos + count * block])
                pos += count * block
        out.seek(0)
        digest = hashlib.sha256()
        while chunk := out.read(1 << 20):
            digest.update(chunk)
    return digest.digest()


def main():
    if len(sys.argv) < 2 or {"-h", "--help"} & set(sys.argv[1:]):
        print("usage: payload-info.py update.zip [output-dir]", file=sys.stderr)
        sys.exit(2)
    out_dir = sys.argv[2] if len(sys.argv) > 2 else None
    bad = []
    with zipfile.ZipFile(sys.argv[1]) as z, z.open("payload.bin") as payload:
        magic, version, size, sig = struct.unpack(">4sQQI", read(payload, 24))
        if magic != b"CrAU" or version != 2:
            sys.exit("not a version 2 A/B payload")
        manifest = read(payload, size)
        block = dict(fields(manifest)).get(3, 4096)
        if out_dir:
            os.makedirs(out_dir, exist_ok=True)
        print(f"{'partition':<16}{'kind':<7}{'size MiB':>9}")
        for name, psize, sha, ops in partitions(manifest):
            full = {op["type"] for op in ops} <= FULL_OPS
            status = ""
            if out_dir and full:
                # The name comes from the package and becomes part of a path.
                if not re.fullmatch("[A-Za-z0-9_-]+", name):
                    sys.exit(f"unsafe partition name {name!r}")
                path = os.path.join(out_dir, name + ".img")
                # The image keeps a temporary name until its hash is right, so a
                # bad or half-written image never gets the final name.
                try:
                    got = extract(payload, 24 + size + sig, block, psize, ops, path + ".part")
                    if got == sha:
                        os.replace(path + ".part", path)
                    else:
                        bad.append(name)
                finally:
                    if os.path.exists(path + ".part"):
                        os.remove(path + ".part")
                status = "  ok" if got == sha else "  HASH MISMATCH"
            print(f"{name:<16}{'full' if full else 'patch':<7}{psize / 2**20:>9.1f}{status}")
    if bad:
        sys.exit(f"hash mismatch, not written: {' '.join(bad)}")


if __name__ == "__main__":
    main()
