#!/bin/bash
# Offline checks on a finished user image before it goes to the phone. Reads only.
# Usage: check-user-image.sh IMAGE
#   IMAGE     raw system.img. Everything is read from it, nothing from the folder it was built in
# Any part of MediaTek's closed ImsService is a failure. A pass says nothing about the licences of other parts
# TREE=dir     source tree with built host tools and the public test keys (default: four levels above IMAGE)
# VENDOR=dir   etc/selinux in the unpacked stock vendor: also links the policy with it, as init does on the phone, compares
#              the interfaces and includes the vendor's privileged apps. Without it these checks count as skipped
# FAST=1       skips the signatures, the verity footer and the APEX payload keys
# JOBS         parallel jobs (default 8)
# TMPDIR       needs 5 GB (default /var/tmp)
# The last line has the result and the SHA-256 of the image it is valid for; flash-image.sh prints the same sum.
# Exit status: 0 passed, 1 failures, 2 not run, 3 no failure but checks were skipped.
set -euo pipefail
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
die() { echo "error: $*" >&2; exit 2; }

case ${1:-} in -h | --help) sed -n '2,13s/^# \{0,1\}//p' "$0"; exit 0 ;; esac
[ $# = 1 ] || die "usage: check-user-image.sh IMAGE"
[ -f "$1" ] || die "no such file: $1"
image=$(realpath "$1")
TREE=${TREE:-$(realpath -m "$(dirname "$image")/../../../..")}
VENDOR=${VENDOR:-} FAST=${FAST:-}

bin=$TREE/out/host/linux-x86/bin
export PATH=$TREE/prebuilts/jdk/jdk21/linux-x86/bin:$PATH
need=("$bin"/{aapt2,apksigner,deapexer,debugfs_static,fsck.erofs,secilc} "$TREE"/{external/avb/avbtool.py,prebuilts/sdk/tools/linux/bin/dexdump})
[ -z "$VENDOR" ] || need+=("$VENDOR"/{plat_pub_versioned,vendor_sepolicy}.cil "$VENDOR"/../{../build.prop,vintf/manifest.xml} "$bin/assemble_vintf")
missing=()
for f in "${need[@]}"; do [ -f "$f" ] || missing+=("$f"); done
for f in java openssl python3 sha256sum; do command -v "$f" > /dev/null || missing+=("$f"); done
[ ${#missing[@]} = 0 ] || die "missing: ${missing[*]}. TREE must be a source tree in which an image was built"

work=$(mktemp -d -p "${TMPDIR:-/var/tmp}")
trap 'rm -rf -- "$work"' EXIT
sum=$(sha256sum < "$image")
export TREE VENDOR FAST
python3 -I -B "$here/user_image.py" "$image" "${sum%% *}" "$work"
