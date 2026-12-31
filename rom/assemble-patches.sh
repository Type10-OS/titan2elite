#!/bin/bash
# Build the ordered patch set: assemble-patches.sh OUT
#   OUT/1-system     patches/
#   OUT/2-keyboard   patches/ of open-physical-keyboard, at the revision in type10_manifest.xml
set -euo pipefail
: "${1:?usage: assemble-patches.sh OUT}"
here=$(cd "$(dirname "$0")" && pwd); out=$(realpath -m "$1"); manifest=$here/type10_manifest.xml
[ ! -e "$out" ] || { echo "error: $out exists" >&2; exit 1; }
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
url=$(sed -nE 's#.*<remote name="type10" fetch="([^"]+)".*#\1#p' "$manifest")
rev=$(sed -nE 's#.* name="open-physical-keyboard" .* revision="([^"]+)".*#\1#p' "$manifest")
git init -q "$tmp/keyboard"
git -C "$tmp/keyboard" fetch -q --depth 1 "${url}open-physical-keyboard" "$rev"
git -C "$tmp/keyboard" checkout -q FETCH_HEAD
mkdir -p "$out"
cp -r "$here/patches" "$out/1-system"
cp -r "$tmp/keyboard/patches" "$out/2-keyboard"
find "$out" -name '*.patch' | wc -l
