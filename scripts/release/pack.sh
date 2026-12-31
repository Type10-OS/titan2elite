#!/bin/bash
# Put together the files of a release: pack.sh TREE IMAGE CHECK-LOG PLEKTRA-SOURCE.tar.gz NEW-DIR
#   TREE             the source tree in which the image was built
#   IMAGE            system.img
#   CHECK-LOG        what check-user-image.sh printed about this image: PASSED, without a warning
#   PLEKTRA-SOURCE   source archive from the release of the Plektra version in the image
#   NEW-DIR          gets the ZIP with system.img, both source archives, build-manifest.xml and SHA256SUMS
# LIMIT is the greatest size of a file at GitHub, in bytes. sources.sh needs the network. Publishes nothing; the other
# steps are in docs/release.md.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
die() { echo "error: $*" >&2; exit 1; }
[ $# = 5 ] || die "usage: pack.sh TREE IMAGE CHECK-LOG PLEKTRA-SOURCE.tar.gz NEW-DIR"
tree=$1 log=$3 plektra=$4
for f in debugfs git python3 unzip zip zstd; do command -v "$f" > /dev/null || die "$f not found"; done
for f in "$2" "$log" "$plektra"; do [ -f "$f" ] || die "no such file: $f"; done
[ ! -e "$5" ] || die "$5 exists already"
image=$(realpath "$2") sum=$(sha256sum < "$2"); sum=${sum%% *}
[ "$(tail -n 1 "$log")" = "PASSED  sha256 $sum" ] || die "$log does not say PASSED for this image, sha256 $sum"
grep -qx '0 warnings' "$log" || die "$log has warnings: $(grep ' warnings: ' "$log")"

# The version of the image, such as 24.0-20270115-UNOFFICIAL-Type10-titan2elite
version=$(debugfs -R "cat /system/product/etc/build.prop" "$image" 2> /dev/null | sed -n 's/^ro\.lineage\.version=//p')
[[ $version =~ ^([0-9.]+-[0-9]{8})-.+-([a-z0-9]+)$ ]] || die "cannot read ro.lineage.version: ${version:-missing}"
tag=${BASH_REMATCH[1]} device=${BASH_REMATCH[2]}
[ -d "$here/../../rom/device/unihertz/$device" ] || die "no product $device in rom/device/unihertz"
pinned=$(sed -nE 's#.*/plektra/releases/download/v([^/]+)/.*#\1#p' "$here/../../rom/vendor/t2e/fetch-prebuilts.sh")
[ "$(basename "$plektra")" = "Plektra-$pinned-source.tar.gz" ] || die "the image has Plektra $pinned: $plektra is not Plektra-$pinned-source.tar.gz"

mkdir -p "$5"; out=$(realpath "$5"); work=$(mktemp -d); done=''
trap 'rm -rf -- "$work"; [ -n "$done" ] || echo "not complete: delete $out" >&2' EXIT
debugfs -R "dump /system/product/etc/build-manifest.xml $out/build-manifest.xml" "$image" 2> /dev/null
[ -s "$out/build-manifest.xml" ] || die "the image has no build-manifest.xml"
# The release notes and rom/type10_manifest.xml name the source, so the image must have the same revisions.
revisions() {
    python3 -I -B -c '
import sys, xml.etree.ElementTree
for p in xml.etree.ElementTree.parse(sys.argv[1]).iter("project"):
    print(p.get("name"), p.get("revision"))' "$1" | LC_ALL=C sort
}
other=$(LC_ALL=C comm -23 <(revisions "$here/../../rom/type10_manifest.xml") <(revisions "$out/build-manifest.xml"))
[ -z "$other" ] || die "the image was not built from these revisions of rom/type10_manifest.xml: $other"
"$here/sources.sh" "$tree" "$out/build-manifest.xml" "$out/sources.tar.zst"
cp -- "$plektra" "$out/"
zip=$out/Type10-OS-$tag-$device.zip
ln -s "$image" "$work/system.img"
(cd "$work" && TZ=UTC zip -q -X -9 "$zip" system.img)
[ "$(stat -c %s "$zip")" -lt "${LIMIT:-2147483648}" ] || die "the ZIP has 2 GiB or more, which GitHub does not take"
[ "$(unzip -p "$zip" system.img | sha256sum)" = "$sum  -" ] || die "the ZIP does not hold the same image"
(cd "$out" && sha256sum -- * > "$work/SHA256SUMS" && cp "$work/SHA256SUMS" .)
done=1
ls -l "$out"
echo "For the release notes: tag $tag, sha256 of system.img $sum, $(stat -c %s "$image") bytes"
debugfs -R "cat /system/build.prop" "$image" 2> /dev/null | grep -E '^ro\.build\.version\.(incremental|security_patch)=' || true
