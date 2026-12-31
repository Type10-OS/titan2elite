#!/bin/bash
# Create a separate payload key for each APEX of a built image: apex-keys.sh TREE PRODUCT-DIR KEYS
#   TREE          source tree, for avbtool
#   PRODUCT-DIR   out/target/product/NAME after a build; only the names of its APEX files are read
#   KEYS          the directory that build.sh gets as KEYS. A key that exists is kept
# The build looks in KEYS for the file names of each apex_key module. If there is none, it takes the public key beside
# the module without a message (build/soong/apex/key.go). Run this again when a new Android version adds modules.
set -euo pipefail
[ $# = 3 ] || { echo "usage: apex-keys.sh TREE PRODUCT-DIR KEYS" >&2; exit 2; }
avbtool=$1/external/avb/avbtool.py keys=$3
[ -f "$avbtool" ] && [ -f "$keys/keys.mk" ] || { echo "error: no avbtool in $1, or no keys.mk in $keys" >&2; exit 2; }
[ -f "$2/system.img" ] || { echo "error: no finished build in $2" >&2; exit 2; }
shopt -s nullglob
files=("$2"/system/{,system_ext/,product/}apex/*.{apex,capex})
umask 077

# make NAME EXTENSION: NAME.pem and its public half
make() {
    local key=$keys/$1
    [ ! -s "$key.pem" ] || [ ! -s "$key.$2" ] || { echo "kept  $1"; return; }
    # An interrupted run leaves no half-written key under the final name.
    [ -s "$key.pem" ] || { openssl genrsa -out "$key.part" 4096 2> /dev/null; mv "$key.part" "$key.pem"; }
    python3 -I -B "$avbtool" extract_public_key --key "$key.pem" --output "$key.part"; mv "$key.part" "$key.$2"
    echo "made  $1"
}
for f in "${files[@]}"; do
    name=$(basename "$f"); name=${name%.*}
    case $name in
        com.android.apex.cts.shim) ;;   # signed by Google, the same on every phone
        com.android.vndk.v*) make com.android.vndk pubkey ;;
        com.android.hardware.*) make com.android.hardware avbpubkey ;;
        *) make "$name" avbpubkey ;;
    esac
done
