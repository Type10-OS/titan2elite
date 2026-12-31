#!/bin/bash
# Install a system image as a Dynamic System Update (DSU) next to the flashed system.
# Usage: try-image.sh [--check] [--replace] [--boot] IMAGE
#   IMAGE      raw system.img
#   --check    check the image and the phone, change nothing
#   --replace  allow deleting a DSU that is installed but not running, with its apps and data
#   --boot     after the install, enable one boot of the DSU and restart over adb
#              (default: tap Restart in the notification, which does the same)
# Environment: ADB, CACHE (compressed image, default ./cache next to this script), JOBS (2), TIMEOUT (1800 s).
# Writes no partition: the phone's own installer stores the image as files in the data partition.
# Exit status: 0 done, 1 error, 3 the phone must first be put in another state (steps are printed).
set -euo pipefail

here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
adb=${ADB:-$(command -v adb || true)}
cache=${CACHE:-$here/cache}
remote=/storage/emulated/0/Download/system_raw.gz
userdata=8589934592
# gsid keeps as much space free as the super partition has (GetMinimumFreeSpaceThreshold in partition_installer.cpp).
reserve=9663676416
slack=1073741824   # file system overhead of the two image files

die() { echo "error: $*" >&2; exit 1; }
state() { printf '%s\n' "$@" >&2; exit 3; }
gib() { awk -v b="$1" 'BEGIN { printf "%.1f GiB", b / 1073741824 }'; }
sh_() { "$adb" shell "$@" < /dev/null; }

check='' replace='' boot=''
while [ $# -gt 0 ]; do
    case $1 in
        --check) check=1 ;;
        --replace) replace=1 ;;
        --boot) boot=1 ;;
        -h | --help) sed -n '2,13s/^# \{0,1\}//p' "$0"; exit 0 ;;
        -*) die "unknown option $1" ;;
        *) break ;;
    esac
    shift
done
[ $# = 1 ] || die "usage: try-image.sh [--check] [--replace] [--boot] IMAGE"
image=$1
[ -f "$image" ] || die "no such file: $image"

# Image
bytes() { od -An -tx1 -j "$1" -N "$2" "$image" | tr -d ' \n'; }
size=$(stat -c %s "$image")
[ "$(bytes 0 4)" != 3aff26ed ] || die "sparse image: convert it to raw with simg2img"
[ "$(bytes 1080 2)" = 53ef ] || die "no ext4 file system: not a system image"
[ $((size % 4096)) = 0 ] || die "the size is not a multiple of 4096 bytes"
echo "image: $(gib "$size")"

# Phone. adb's own messages are not shown: they can contain the serial number.
[ -x "$adb" ] || die "adb not found; set ADB"
"$adb" start-server > /dev/null 2>&1 < /dev/null || true
conn=$("$adb" get-state 2>&1 < /dev/null) || true
case $conn in
    *unauthorized*) die "phone found, but this computer is not authorized: accept the prompt on the phone" ;;
    *"more than one"*) die "more than one device connected" ;;
    device) ;;
    *) die "no phone in adb. Unlock it, replug the cable, then retry" ;;
esac
[ "$(sh_ getprop ro.hardware)" = mt6878 ] || die "the connected phone is not an MT6878 device"
[ "$(sh_ getprop sys.boot_completed)" = 1 ] || die "the phone has not finished starting"

# adb shell cannot read ro.gsid.image_running (gsid_prop), so getprop would always look like
# "not running". gsi_tool asks gsid, which answers the shell user.
status=$(sh_ gsi_tool status 2>&1) || die "gsi_tool status failed: $status"
has() { grep -qx "$1" <<< "$status"; }
if has running; then
    state "The phone is running a DSU. Return to the flashed system before installing another:" \
        "    adb shell gsi_tool disable" \
        "    adb reboot" \
        "Then run this script with --replace, which deletes the present DSU with its apps and data."
fi
old=''
if has installed; then
    old=1
elif ! has normal; then
    die "unexpected answer from gsi_tool status: $status"
fi
if [ -n "$old" ] && [ -z "$replace" ]; then
    state "A DSU is already installed ($(tail -n 1 <<< "$status")), and only one can exist." \
        "Run again with --replace to delete it with its apps and data."
fi

avail=$(sh_ df -k /data | awk 'NR > 1 && $(NF-2) ~ /^[0-9]+$/ { print $(NF-2) * 1024; exit }')
[ -n "$avail" ] || die "cannot read the free space of /data"
# The compressed copy is on the phone during the install; its size is not known yet, so count the raw size.
need=$((size + size + userdata + reserve + slack))
echo "phone: flashed system running, $(gib "$avail") free, at most $(gib "$need") needed" \
    "(image twice, 8 GiB user data, 9 GiB that gsid keeps free, 1 GiB margin)"
if [ "$avail" -lt "$need" ]; then
    [ -z "$old" ] || state "Not enough free space while the old DSU is installed. Delete it, then run again:" \
        "    adb shell gsi_tool wipe"
    die "not enough free space on the phone"
fi
# The framework prefers a writable FAT32 SD card over the data partition (DynamicSystemService.java).
if sh_ sm list-volumes public 2> /dev/null | awk '$2 == "mounted" { f = 1 } END { exit !f }'; then
    echo "warning: an SD card is mounted. If it is FAT32 and 30 GB or larger, the DSU goes there: remove it to avoid that." >&2
fi
level=$(sh_ dumpsys battery | awk '$1 == "level:" { print $2; exit }')
[ "${level:-100}" -ge 25 ] || die "battery at $level%: charge it first"
if [ -n "$check" ]; then echo "check passed; nothing was changed"; exit 0; fi

# Compress and copy
mkdir -p "$cache"
gz=$cache/system_raw.gz
stamp="$(realpath "$image") $(stat -c '%s %Y' "$image")"
if [ ! -f "$gz" ] || [ "$(cat "$gz.src" 2> /dev/null)" != "$stamp" ]; then
    rm -f "$gz" "$gz.src"
    pack=(gzip -4)
    if command -v pigz > /dev/null; then pack=(pigz -4 -p "${JOBS:-2}"); fi
    echo "compressing with ${pack[0]}"
    nice "${pack[@]}" < "$image" > "$gz.part"
    mv "$gz.part" "$gz"
    echo "$stamp" > "$gz.src"
fi
echo "copying $(gib "$(stat -c %s "$gz")") to the phone's Download folder"
"$adb" push "$gz" "$remote" < /dev/null > /dev/null || die "adb push failed"
sum=$(sha256sum < "$gz")
# Once the install has started, a failure must not leave the copy behind.
failed() {
    sh_ rm -f "$remote" || true
    die "$*${old:+. The previous DSU may already be deleted; the flashed system is untouched}"
}
[ "$(sh_ sha256sum "$remote" | cut -d ' ' -f 1)" = "${sum%% *}" ] || failed "the copy on the phone differs"

# Install
since=$(sh_ "date '+%m-%d %H:%M:%S.000'")
out=$(sh_ am start-activity -n com.android.dynsystem/com.android.dynsystem.VerificationActivity \
    -a android.os.image.action.START_INSTALL -d "file://$remote" \
    --el KEY_SYSTEM_SIZE "$size" --el KEY_USERDATA_SIZE "$userdata" 2>&1) || true
case $out in *Error* | *Exception*) failed "the installer did not start: $out" ;; esac
echo "Confirm on the phone (screen lock, if any). Progress is in the notification; it takes several minutes."

log() {
    sh_ "logcat -d -T '$since' -s InstallationAsyncTask:D DynamicSystemInstallationService:D VerificationActivity:D gsid:E" || true
}
end=$((SECONDS + ${TIMEOUT:-1800})) result=''
while [ -z "$result" ]; do
    [ "$SECONDS" -lt "$end" ] || die "no result after ${TIMEOUT:-1800} s; look at the notification on the phone. When it has ended: adb shell rm $remote"
    sleep "${POLL:-10}"
    text=$(log)
    result=$(sed -n 's/.*onPostExecute(), URL: .*, result: \([0-9]*\).*/\1/p' <<< "$text" | tail -n 1)
    case $text in
        *KEYGUARD_DISMISSED*) failed "the screen lock prompt was dismissed; run again" ;;
        *"onCancelled()"*) failed "the install was cancelled on the phone" ;;
        *"already running in DynamicSystem"*) failed "the phone reports that it runs a DSU" ;;
        *"already an installation task"*) die "another install is in progress; cancel it in the notification" ;;
        *"Verification failed"*) failed "the installer rejected the request" ;;
    esac
done
if [ "$result" != 1 ]; then
    grep -E ' [EW] ' <<< "$text" | tail -n 15 >&2 || true
    failed "install failed with result $result (3 I/O or space, 4 URL, 5 format, 6 other)"
fi
status=$(sh_ gsi_tool status 2>&1) || true
has installed || die "the installer reported success, but gsi_tool says: $status"
sh_ rm -f "$remote"
echo "installed"

# Without -s, every restart would return to the DSU even if it never finishes starting.
if [ -n "$boot" ]; then
    out=$(sh_ gsi_tool enable -s 2>&1) || die "gsi_tool enable -s failed: $out"
    "$adb" reboot < /dev/null
    echo "restarting into the DSU"
else
    echo "Tap Restart in the 'Dynamic System' notification."
fi
cat << 'T'
The first start takes several minutes; replug the cable if adb does not find the phone.
This DSU starts once: any restart, also after a crash, returns to the flashed system.
To start it again with its data, from the flashed system: adb shell gsi_tool enable -s && adb reboot
If it does not start, see 'Try an image without installing it' in docs/build.md.
T
