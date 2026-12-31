#!/usr/bin/env python3
"""Stand-in for external/avb/avbtool.py: its commands and file layout, but a SHA-256 instead of signature and hash tree."""
import argparse
import hashlib
import os
import struct
import subprocess
import sys

parser = argparse.ArgumentParser()
parser.add_argument('command', choices=('extract_public_key', 'add_hashtree_footer', 'verify_image'))
for name in 'image', 'key', 'output', 'partition_name', 'partition_size', 'hash_algorithm', 'algorithm':
    parser.add_argument('--' + name)
parser.add_argument('--do_not_generate_fec', action='store_true')
args = parser.parse_args()


def public_key():
    with open(args.key, 'rb') as f:
        kind = ['-pubin'] if b'PUBLIC' in f.readline() else []
    return subprocess.run(['openssl', 'rsa', *kind, '-in', args.key, '-pubout', '-outform', 'DER'], check=True, capture_output=True).stdout


if args.command == 'extract_public_key':
    with open(args.output, 'wb') as f:
        f.write(public_key())
elif args.command == 'add_hashtree_footer':
    with open(args.image, 'rb') as f:
        data = f.read()
    key, name = public_key(), args.partition_name.encode()
    header = struct.pack('>4sIIQQI', b'AVB0', 1, 0, 32, len(key + name), 1).ljust(64, b'\0')
    header = (header + struct.pack('>QQ', 0, len(key))).ljust(256, b'\0')
    vbmeta = header + hashlib.sha256(data + header + key + name).digest() + key + name
    footer = struct.pack('>4sIIQQQ', b'AVBf', 1, 0, len(data), len(data), len(vbmeta)).ljust(64, b'\0')
    with open(args.image, 'wb') as f:
        f.write((data + vbmeta).ljust(int(args.partition_size) - 64, b'\0') + footer)
else:
    with open(args.image, 'rb') as f:
        image = f.read()
    size, offset, length = struct.unpack('>QQQ', image[-52:-28])
    vbmeta = image[offset:offset + length]
    key_size, = struct.unpack('>Q', vbmeta[72:80])
    name = vbmeta[288 + key_size:].decode()
    if not os.path.exists(os.path.join(os.path.dirname(args.image), name + '.img')):
        sys.exit(f'no image for {name}')
    if hashlib.sha256(image[:size] + vbmeta[:256] + vbmeta[288:]).digest() != vbmeta[256:288]:
        sys.exit(f'{name}: the hash differs')
    print(f'{name}: Successfully verified sha256 hashtree of {args.image}')
