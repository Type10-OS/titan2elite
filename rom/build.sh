#!/bin/bash
# Build the system image from a synced and patched tree (docs/build.md).
#   build.sh TREE [make target, default systemimage]
#   build.sh TREE nothing        analysis only: finds product and module errors in minutes
# PRODUCT=name   build this product (default: lineage_titan2elite)
# KEYS=dir       sign with these keys; they are mounted at vendor/lineage-priv/keys for this build only.
#                Without KEYS the image carries the public test keys.
# VARIANT=user   build without root and debugging (default: userdebug)
# ADB_OPEN=1     root adb without a pairing prompt, for diagnosis only
# JOBS (8), HIGHMEM (1): parallel jobs, and parallel jobs that need much memory
set -eo pipefail
: "${1:?usage: build.sh TREE [TARGET]}"
if [ -z "${T2E_MOUNTED:-}" ]; then
    mounts=()
    # The image shows its build date with the time zone of this computer. The build drops TZ, so change the file.
    [ ! -e /etc/localtime ] || mounts+=(--ro-bind /usr/share/zoneinfo/UTC "$(realpath /etc/localtime)")
    if [ -n "${KEYS:-}" ]; then
        [ -f "$KEYS/keys.mk" ] || { echo "error: $KEYS has no keys.mk" >&2; exit 1; }
        mnt=$(cd "$1" && pwd)/vendor/lineage-priv/keys; mkdir -p "$mnt"
        mounts+=(--ro-bind "$(realpath "$KEYS")" "$mnt")
    fi
    T2E_MOUNTED=1 exec bwrap --dev-bind / / "${mounts[@]}" "$(realpath "$0")" "$@"
fi
[ "${VARIANT:-}" != user ] || [ -z "${ADB_OPEN:-}" ] || { echo "error: ADB_OPEN is not allowed in a user build" >&2; exit 1; }
top=$(cd "$1" && pwd); target=${2:-systemimage}; vol=$(dirname "$top"); cd "$top"
[ "$(stat -c %s external/chromium-webview/prebuilt/arm64/webview.apk)" -gt 1000000 ] || { echo "error: webview.apk is a Git LFS pointer; see sync.sh" >&2; exit 1; }
product=${PRODUCT:-lineage_titan2elite}
[ -z "${ADB_OPEN:-}" ] || export WITH_ADB_INSECURE=true
CCACHE_EXEC=$(command -v ccache) || { echo "error: ccache not found" >&2; exit 1; }
export USE_CCACHE=1 CCACHE_EXEC CCACHE_DIR=$vol/ccache
export TMPDIR=$vol/tmp; mkdir -p "$CCACHE_DIR" "$TMPDIR"; ccache -M "${CCACHE_SIZE:-25G}" > /dev/null
# Limits for computers with little memory: one R8, D8 or metalava job at a time, earlier garbage
# collection in soong_build, and no incremental analysis cache.
export NINJA_HIGHMEM_NUM_JOBS=${HIGHMEM:-1}
export SOONG_BUILD_GOGC=${SOONG_BUILD_GOGC:-30} SOONG_INCREMENTAL_ANALYSIS=${SOONG_INCREMENTAL_ANALYSIS:-false}
# Keep the login and host name out of the image.
export BUILD_USERNAME=builder BUILD_HOSTNAME=localhost
# Android runs its update steps only when this number changes; the build's own default can stay the same.
export BUILD_NUMBER=${BUILD_NUMBER:-$(date -u +%y%m%d%H%M)}
set +e   # the envsetup functions rely on failing commands
source build/envsetup.sh
lunch "$product-cp2a-${VARIANT:-userdebug}"
# lunch returns the status of its last helper, so check what it selected.
[ "$TARGET_PRODUCT" = "$product" ] && [ -n "$LINEAGE_BUILD" ] || { echo "error: lunch did not select $product" >&2; exit 1; }
m -j"${JOBS:-8}" "$target" || exit 1
[ "$target" != systemimage ] || ls -l "$OUT/system.img"
