#!/bin/bash
# Pack the source of the parts of an image whose licence asks for it: sources.sh TREE BUILD-MANIFEST OUTPUT.tar.zst
#   TREE             the source tree in which the image was built
#   BUILD-MANIFEST   /product/etc/build-manifest.xml of the image: each project must be at the commit it names
# Needs the network for one part, see below. Plektra's source is a file of its own release.
# THIRD-PARTY.md lists the parts; a new one belongs in both places.
set -euo pipefail
[ $# = 3 ] || { echo "usage: sources.sh TREE BUILD-MANIFEST OUTPUT.tar.zst" >&2; exit 2; }
manifest=$(realpath "$2") out=$(realpath "$3")
projects=(
    external/{bash,nano,rsync,htop,ntfs-3g,ethtool,e2fsprogs,f2fs-tools,erofs-utils,exfatprogs,iptables,iproute2}
    external/{dnsmasq,gptfdisk,iputils,bpftool,elfutils,libexif,fec,libnl,selinux,hyphenation-patterns,eigen,junit}
    external/{libfuse,oj-libjdwp,aac} art libcore packages/apps/Etar system/bpfprogs
)
# The VNDK 34 module holds ready-made libraries of Android 14, built from the branch android14-gsi. The tree has only
# newer source of them, so take that branch's from Google: the revisions below belong to this one of the libraries.
libraries="prebuilts/vndk/v34 c6a2527f4e03a89896f9d44331bc6fe91f679aab"
vndk=(
    external/libexif=32aeb20cdcec4e7ee65824622ef98f136fa7b6b2
    external/libnl=7523b7d9f2c3977a400d162670a8c0bc8eaa94b0
    external/eigen=933dd9fcbc250726e11d5408e3084a85aee3679e
)
work=$(mktemp -d "$out.XXXX"); trap 'rm -rf -- "$work"' EXIT
python3 -I -B -c '
import sys, xml.etree.ElementTree
for p in xml.etree.ElementTree.parse(sys.argv[1]).iter("project"):
    print(p.get("path", p.get("name")), p.get("revision"))' "$manifest" > "$work/pinned"
mkdir "$work/files"
cd "$1"
for p in "${projects[@]}"; do
    [ -z "$(git -C "$p" status --porcelain)" ] || { echo "error: $p has local changes" >&2; exit 1; }
    line="$p $(git -C "$p" rev-parse HEAD)"
    grep -qxF "$line" "$work/pinned" || { echo "error: $p is not at the commit in the image" >&2; exit 1; }
    git -C "$p" archive --prefix="$p/" HEAD | tar -x -C "$work/files"
    echo "$line" >> "$work/files/COMMITS"
done
grep -qxF "$libraries" "$work/pinned" || { echo "error: the image has other VNDK 34 libraries: find their source anew" >&2; exit 1; }
git init -q --bare "$work/git"
for x in "${vndk[@]}"; do
    p=${x%=*} rev=${x#*=}
    git -C "$work/git" fetch -q --depth 1 "https://android.googlesource.com/platform/$p" "$rev"
    git -C "$work/git" archive --prefix="vndk-34/$p/" FETCH_HEAD | tar -x -C "$work/files"
    echo "vndk-34/$p $rev" >> "$work/files/COMMITS"
done
tar -C "$work/files" --sort=name --owner=0 --group=0 --numeric-owner --mtime=@0 -c . | zstd -T0 -12 -q -f -o "$out"
