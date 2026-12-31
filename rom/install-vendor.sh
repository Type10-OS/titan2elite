#!/bin/bash
# Copy vendor/t2e and device/unihertz into a source tree and fetch the APKs: install-vendor.sh TREE
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd); tree=${1:?usage: install-vendor.sh TREE}
[ -d "$tree/.repo" ] || { echo "error: $tree has no .repo" >&2; exit 2; }
while read -r path rev; do
    [ "$(git -C "$tree/$path" rev-parse HEAD 2> /dev/null)" = "$rev" ] ||
        { echo "error: $path is not at the revision in type10_manifest.xml: copy that file to .repo/local_manifests/type10.xml and sync" >&2; exit 1; }
done < <(sed -nE 's#.*<project path="([^"]+)".* revision="([^"]+)".*#\1 \2#p' "$here/type10_manifest.xml")
# install DIR [rsync option...]: replace DIR in the tree, or stop if this script did not make it
install() {
    local dir=$1; shift
    [ ! -e "$tree/$dir" ] || [ -e "$tree/$dir/.from-t2e" ] || { echo "error: $tree/$dir was not installed by this script" >&2; exit 1; }
    mkdir -p "$tree/$dir"; touch "$tree/$dir/.from-t2e"
    rsync -rlpt --checksum --delete --exclude=/.from-t2e "$@" "$here/$dir/" "$tree/$dir/"
}
install device/unihertz
install vendor/t2e --exclude='/microg/*.apk' --exclude='/plektra/*.apk' --exclude=/NOTICE.xml.gz
"$tree/vendor/t2e/fetch-prebuilts.sh"
