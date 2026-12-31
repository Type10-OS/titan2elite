#!/bin/bash
# Check a system image and the phone, then write the image to the system partition of the current slot.
# Usage: flash-image.sh [--check] MODE --key PUBLIC-KEY IMAGE
#   MODE  --update         keep apps and data: Type10 OS is flashed and running
#         --update --older the same, but accept an image built before the running one
#         --first-install  replace another system; stops in fastbootd and prints the wipe steps
#         --resume         the phone already is in fastbootd: after a write that was cut off, with the same image, or
#                          to write any image to a phone that does not start
#   --check   check, print the fastboot steps, change nothing (default: check, ask, then flash)
#   --key     your AVB public key: PEM, or the output of 'avbtool extract_public_key'
#   IMAGE     raw system.img from build.sh, signed with KEYS
# Environment: ADB, FASTBOOT, AVBTOOL (avbtool.py), MIN_BATTERY (40 %), YES=1 (do not ask), and for --resume
# MIN_MV (3750 mV; 0 if the phone does not report its voltage).
# Writes only system_a or system_b, and that partition's size. It never erases: it prints those commands.
# Until a write is complete, its mode, slot and image are kept in ~/.local/state/t2e-flash (XDG_STATE_HOME) for --resume.
# Exit status: 0 done, 1 error, 3 the image is good but the phone must first be put in another state.
set -euo pipefail

adb=${ADB:-$(command -v adb || true)}
fb=${FASTBOOT:-$(command -v fastboot || true)}
avbtool=${AVBTOOL:-$(command -v avbtool || true)}
min_battery=${MIN_BATTERY:-40}
product=Titan_2   # as fastbootd reports it; the older Titan 2 may report the same
ours=lineage_titan2elite

# SHA-256 of the public APK test certificates in build/make/target/product/security.
test_certs="
a40da80a59d170caa950cf15c18c454d47a39b26989d8b640ecd745ba71bf5dc
c8a2e9bccf597c2fb6dc66bee293fc13f2fc47ec77bc6b2b0d52c11f51192ab8
465983f7791f2abeb43ea2cbdc7f21a8260b72bc08a55c839fc1a43bc741a81e
28bbfe4a7b97e74681dc55c2fbb6ccb8d6c74963733f6af6ae74d8c3a6e879fd
e1dbadce60dc080d15b58a014b0dcf9400e24de23fa00b287a5a982bfebda2ee
a6ccc500ff0e7421200eb66a7fe174ef1b00e52ca91727070cbedf061ff76c35
abf21f9e2af1d881cc673fddcefa6ed9c269a437bd64b279cf45844cfd589126
fae9122a8721d6e2a196d2224dffcf773c9127e2bb956cbddb40b009192ffdfd"
# SHA-1 of the public AVB test keys in external/avb/test/data (2048, 4096 and 8192 bits).
test_avb="cdbb77177f731920bbe0a0f94f84d9038ae0617d 2597c218aae470a130f61162feaae70afd97f011 5227b569de003adc7f8ec3fc03e05dfbd969abad"

die() { echo "error: $*" >&2; exit 1; }
state() { printf '%s\n' "$@" >&2; exit 3; }

check='' mode='' older='' key='' resume='' incomplete=''
while [ $# -gt 0 ]; do
    case $1 in
        --check) check=1 ;;
        --update | --first-install | --resume) [ -z "$mode" ] || die "give one mode only"; mode=${1#--} ;;
        --older) older=1 ;;
        --key) key=${2:?--key needs a file}; shift ;;
        -h | --help) sed -n '2,16s/^# \{0,1\}//p' "$0"; exit 0 ;;
        -*) die "unknown option $1" ;;
        *) break ;;
    esac
    shift
done
[ $# = 1 ] && [ -n "$mode" ] && [ -n "$key" ] || die "usage: flash-image.sh [--check] --update|--first-install|--resume --key PUBLIC-KEY IMAGE"
[ -z "$older" ] || [ "$mode" = update ] || die "--older goes with --update"
image=$1
[ -f "$image" ] || die "no such file: $image"
[ -f "$key" ] || die "no such file: $key"
[ -f "$avbtool" ] || die "avbtool not found; set AVBTOOL to external/avb/avbtool.py"
command -v debugfs > /dev/null || die "debugfs not found (package e2fsprogs)"
! grep -aq 'PRIVATE KEY' "$key" || die "$key is a private key. Give the public key only"

# --- Image ---
work=$(mktemp -d)
finish() {
    rm -rf -- "$work"
    [ -z "$incomplete" ] || echo "The phone has no complete system now: leave it in fastbootd, replug the cable, and run this again with --resume and the same image" >&2
}
trap finish EXIT
# 'timeout' can catch Ctrl-C, and bash would then go on with the next command.
trap 'exit 130' INT
avb() { python3 -I -B "$avbtool" "$@"; }

size=$(stat -c %s "$image")
[ $((size % 4096)) = 0 ] || die "the size is not a multiple of 4096 bytes"
[ "$(head -c 4 "$image" | od -An -tx1 | tr -d ' ')" != 3aff26ed ] || die "sparse image: convert it to raw with simg2img"
# Copies the public key out of the footer; prints "algorithm-number flags".
facts=$(python3 -I -B - "$image" "$work/embedded" << 'P'
import struct, sys
f = open(sys.argv[1], "rb")
end = f.seek(0, 2)
f.seek(end - 64)
magic, _, _, _, offset, size = struct.unpack(">4sIIQQQ", f.read(36))
if magic != b"AVBf" or offset + size > end or size > 65536:
    sys.exit("the image has no AVB footer")
f.seek(offset)
v = f.read(size)
if v[:4] != b"AVB0":
    sys.exit("the image has no vbmeta data")
auth, = struct.unpack(">Q", v[12:20])
algorithm, = struct.unpack(">I", v[28:32])
key, length = struct.unpack(">QQ", v[64:80])
open(sys.argv[2], "wb").write(v[256 + auth + key:][:length])
print(algorithm, struct.unpack(">I", v[120:124])[0])
P
) || die "cannot read the AVB footer"
read -r algorithm flags <<< "$facts"
[ "$algorithm" != 0 ] || die "the image is not signed"
[ "$flags" = 0 ] || die "the image switches verification off (flags $flags)"
if head -c 11 "$key" | grep -aq -e '-----BEGIN'; then
    avb extract_public_key --key "$key" --output "$work/ours" > /dev/null 2>&1 || die "cannot read $key"
else
    cp -- "$key" "$work/ours"
fi
sum=$(sha1sum < "$work/embedded"); sum=${sum%% *}
case " $test_avb " in *" $sum "*) die "the image is signed with a public AVB test key" ;; esac
cmp -s "$work/embedded" "$work/ours" || die "the image is signed with another AVB key (sha1 $sum)"

cat_() { debugfs -R "cat $1" "$image" 2> /dev/null; }
cat_ /system/build.prop > "$work/build.prop"
{ cat_ /system/system_ext/etc/build.prop; cat_ /system/product/etc/build.prop; } > "$work/more.prop"
prop() { sed -n "s/^$1=//p" "$work/build.prop" | head -n 1; }
flavor=$(prop ro.build.flavor); number=$(prop ro.build.version.incremental); date=$(prop ro.build.date.utc)
patch=$(prop ro.build.version.security_patch); sdk=$(prop ro.build.version.sdk)
[ -n "$number" ] && [ -n "$date" ] && [ -n "$patch" ] && [ -n "$sdk" ] || die "cannot read /system/build.prop: not a system image"
[ "${flavor%-*}" = "$ours" ] || die "not Type10 OS: ${flavor:-no build flavor}"
[ "$(prop ro.build.tags)" = release-keys ] || die "the image has test keys (ro.build.tags): build it with KEYS"
secure=$(sed -n 's/^ro\.adb\.secure=//p' "$work/build.prop" "$work/more.prop" | sort -u)
[ "$secure" = 1 ] && [ -z "$(cat_ /system/product/etc/security/adb_keys)" ] ||
    die "the image lets computers use adb without asking (ADB_OPEN): only for a trial with try-image.sh"
# Without this file stock's system_ext and product would be mounted over those of the image.
[ -n "$(cat_ /system/system_ext/etc/init/config/skip_mount.cfg)" ] || die "skip_mount.cfg is missing"
# This boot script of generic images keeps init from formatting /metadata after 'fastboot -w'. The key of the data partition, stored
# there, is then lost at the next restart.
[ -z "$(cat_ /system/etc/init/00-fix-metadata.rc)" ] || die "the image has 00-fix-metadata.rc: after a wipe all data would be lost at the first restart"
cat_ /system/etc/selinux/plat_mac_permissions.xml > "$work/certs.xml"
certs=$(python3 -I -B -c '
import hashlib, re, sys
for s in re.findall(r"signature=\"([0-9a-fA-F]+)\"", sys.stdin.read()):
    print(hashlib.sha256(bytes.fromhex(s)).hexdigest())' < "$work/certs.xml")
[ -n "$certs" ] || die "cannot read the platform certificates"
for c in $certs; do
    case $test_certs in *"$c"*) die "a system certificate is a public test key: build with KEYS" ;; esac
done
echo "image: ${flavor%-*}, ${flavor##*-} build $number, Android SDK $sdk, security patch $patch, $size bytes; verifying it"
# avbtool looks for 'system.img' in the image's folder, whatever name it was given.
ln -s "$(realpath "$image")" "$work/system.img"
out=$(avb verify_image --image "$work/system.img" 2>&1) || die "AVB verification failed: $(tail -n 1 <<< "$out")"
grep -q '^system: Successfully verified .*hashtree' <<< "$out" || die "avbtool did not verify a hashtree for 'system'"
echo "image: signature and hash tree are good, AVB key sha1 $sum"
image_sum=$(sha256sum < "$image"); image_sum=${image_sum%% *}
echo "image: sha256 $image_sum"

# --- Phone ---
# Messages of adb and fastboot are not shown where they can contain the serial number. Each command names the phone and
# has a time limit in seconds. With --foreground, Ctrl-C still reaches it.
[ -x "$adb" ] && [ -x "$fb" ] || die "adb or fastboot not found; set ADB and FASTBOOT"
adb_() { timeout --foreground "${LIMIT:-30}" "$adb" ${serial:+-s "$serial"} "$@" < /dev/null; }
sh_() { adb_ shell "$@" | tr -d '\r'; }
fb_() { timeout --foreground "${LIMIT:-10}" "$fb" -s "$serial" "$@" < /dev/null; }
getvar() { { LIMIT=${WAIT:-10} fb_ getvar "$1" 2>&1 || true; } | sed -n "s/^$1: *//p" | tr -d '\r' | head -n 1; }
devices() { timeout --foreground 10 "$fb" devices 2> /dev/null < /dev/null | awk 'NF { print $1 }' || true; }

stop() { die "$*. Nothing was written$([ -n "$resume" ] || echo "; 'fastboot reboot' returns to Android")"; }
# Reads only.
check_fastbootd() {
    local current mv
    [ "$(devices | wc -l)" = 1 ] || stop "more than one phone in fastboot"
    [ "$(getvar product)" = "$product" ] || stop "this phone does not report the product $product"
    [ "$(getvar serialno)" = "$serial" ] || stop "this is not the phone that was checked"
    [ "$(getvar unlocked)" = yes ] || stop "the bootloader is locked"
    current=$(getvar current-slot)
    case $current in a | b) ;; *) stop "cannot read the current slot" ;; esac
    [ -z "$slot" ] || [ "$slot" = "_$current" ] || stop "the slot changed from ${slot#_} to $current"
    slot=_$current; p=system_$current
    [ "$(getvar snapshot-update-status)" = none ] || stop "a firmware update is not finished: let Android run for some minutes"
    [ "$(getvar "is-logical:$p")" = yes ] || stop "$p is not a logical partition"
    [ -n "$resume" ] || return 0
    mv=$(getvar battery-voltage); mv=${mv%%[!0-9]*}
    [ -n "$mv" ] || [ "${MIN_MV:-}" = 0 ] || stop "cannot read the battery voltage; charge the phone and set MIN_MV=0"
    [ "${mv:-0}" -ge "${MIN_MV:-3750}" ] || stop "battery at $mv mV: charge it first"
}

slot='' serial='' p=''
if [ "$mode" != resume ]; then
    adb_ start-server > /dev/null 2>&1 || true
    conn=$(adb_ get-state 2>&1) || true
    case $conn in
        device) ;;
        *unauthorized*) state "The phone does not trust this computer: accept the prompt on it." ;;
        *"more than one"*) state "More than one device is connected." ;;
        *) state "No phone in adb. Unlock it, enable USB debugging, replug the cable." ;;
    esac
    serial=$(adb_ get-serialno 2> /dev/null | tr -d '\r') || true
    case $serial in '' | unknown | *:* | *._tcp*) state "Connect the phone by USB, not over the network." ;; esac
    [ "$(sh_ getprop ro.hardware)" = mt6878 ] && [ "$(sh_ getprop ro.product.board)" = G72BoardV1 ] || die "the connected phone is not a Titan 2 Elite"
    [ "$(sh_ getprop sys.boot_completed)" = 1 ] || state "The phone has not finished starting."
    [ "$(sh_ getprop ro.boot.verifiedbootstate)" = orange ] || die "the bootloader is locked: the phone would not start this image"
    slot=$(sh_ getprop ro.boot.slot_suffix)
    case $slot in _a | _b) ;; *) die "cannot read the current slot" ;; esac
    level=$(sh_ dumpsys battery | awk '$1 == "level:" { print $2; exit }')
    [[ $level =~ ^[0-9]+$ ]] || die "cannot read the battery level"
    [ "$level" -ge "$min_battery" ] || state "Battery at $level %: charge to $min_battery % first."
    dsu=$(sh_ gsi_tool status 2>&1) || die "gsi_tool status failed"
    has() { grep -qx "$1" <<< "$dsu"; }
    has normal || has installed || die "unexpected answer from gsi_tool status"
    if [ "$mode" = update ]; then
        ! has running || state "The phone runs a DSU. An update keeps the data of the flashed system, not of the DSU." \
            "Go back to the flashed system: adb shell gsi_tool disable && adb reboot"
        ! has enabled || state "A DSU is enabled and would start instead: adb shell gsi_tool disable"
        old_flavor=$(sh_ getprop ro.build.flavor)
        [ "${old_flavor%-*}" = "$ours" ] && [ "$(sh_ getprop ro.build.tags)" = release-keys ] ||
            state "The running system is not Type10 OS with release keys. Its data cannot be kept: use --first-install."
        old_patch=$(sh_ getprop ro.build.version.security_patch); old_sdk=$(sh_ getprop ro.build.version.sdk)
        old_number=$(sh_ getprop ro.build.version.incremental); old_date=$(sh_ getprop ro.build.date.utc)
        [[ $old_sdk =~ ^[0-9]+$ && $old_date =~ ^[0-9]+$ && $old_patch =~ ^20[0-9-]{8}$ ]] || die "cannot read the running version"
        echo "phone: build $old_number, Android SDK $old_sdk, security patch $old_patch"
        # KeyMint takes the patch level and the version from the system: keys do not open under a lower one.
        [[ ! $patch < $old_patch ]] || die "older security patch than the running system: the data would become unreadable"
        [ "$sdk" -ge "$old_sdk" ] || die "older Android version than the running system: needs a wipe"
        [ "$number" != "$old_number" ] || die "same build number as the running system: already installed, or built without a new BUILD_NUMBER"
        [ "$date" -gt "$old_date" ] || [ -n "$older" ] || die "the image is older than the running system; --older accepts it"
        # The policy file with the certificates is closed to adb. The package that the platform key signs is not.
        signer=$({ LIMIT=120 adb_ exec-out cat /system/framework/framework-res.apk 2> /dev/null || true; } | python3 -I -B -c '
import re, sys
cert = re.search(r"signature=\"([0-9a-fA-F]+)\"><seinfo value=\"platform\"", open(sys.argv[1]).read())
apk = sys.stdin.buffer.read()
if cert and b"APK Sig Block 42" in apk:
    print("same" if bytes.fromhex(cert[1]) in apk else "other")' "$work/certs.xml")
        case $signer in
            same) echo "phone: the running system has the same platform key" ;;
            other) state "The running system has another platform key. Its data cannot be kept: use --first-install." ;;
            *) echo "phone: the platform key of the running system cannot be read and was not compared" ;;
        esac
    fi
    echo "phone: Titan 2 Elite, slot ${slot#_}, unlocked, battery $level %, DSU: $(paste -sd ' ' <<< "$dsu")"
else
    resume=1
    serial=$(devices)
    case $serial in *[[:space:]]*) stop "more than one phone in fastboot" ;; esac
    [ -n "$serial" ] && [ "$(getvar is-userspace)" = yes ] || state "No phone in fastbootd. From the bootloader: fastboot reboot fastboot"
fi
# One file per phone, without its serial number.
record=${XDG_STATE_HOME:-$HOME/.local/state}/t2e-flash/$(printf %s "$serial" | sha256sum | cut -c 1-16)
if [ -n "$resume" ]; then
    if [ -f "$record" ]; then
        incomplete=1
        read -r mode slot saved_sum < "$record" || stop "cannot read $record"
        case $mode in update | first-install | resume) ;; *) stop "cannot read $record" ;; esac
        [ "$saved_sum" = "$image_sum" ] ||
            stop "the write that was cut off was of another image, sha256 $saved_sum. To write this one instead, delete $record"
    fi
    check_fastbootd
    echo "phone: $product in fastbootd, slot ${slot#_}, unlocked, no update pending"
fi

p=system$slot
wipe=("fastboot gsi wipe     # 'No GSI is installed' is fine" "fastboot -w           # erases all apps and data, also those of a DSU")
if [ -n "$check" ]; then
    echo "check passed; nothing was changed. Steps:"
    [ -n "$resume" ] || echo "    adb reboot fastboot"
    echo "    fastboot resize-logical-partition $p $size"
    echo "    fastboot flash $p $image"
    [ "$mode" != first-install ] || printf '    %s\n' "${wipe[@]}"
    echo "    fastboot reboot"
    exit 0
fi
case $mode in
    first-install) echo "This replaces the flashed system. All apps and data, also of a DSU, will have to be erased." ;;
    resume) echo "The version of the installed system cannot be compared in this mode." ;;
esac
if [ -z "${YES:-}" ]; then
    read -r -p "Write $image to the phone? Type yes: " answer
    [ "$answer" = yes ] || die "stopped; nothing was changed"
fi

# --- fastbootd ---
if [ -z "$resume" ]; then
    adb_ reboot fastboot > /dev/null 2>&1 || die "adb reboot fastboot failed"
    echo "waiting for fastbootd; replug the cable only if nothing happens for a minute, never while it writes"
    end=$((SECONDS + ${TIMEOUT:-300}))
    until [ "$(getvar is-userspace)" = yes ]; do
        [ "$SECONDS" -lt "$end" ] || die "no phone in fastbootd. Nothing was written; 'Reboot system now' on the phone returns to Android"
        sleep "${POLL:-2}"
    done
fi
check_fastbootd

# 'fastboot flash' resizes too. Resize first, so that a lack of space shows before anything is written.
bytes() { local v; v=$(getvar "partition-size:$p"); v=${v#0x}; [[ ! $v =~ ^[0-9a-fA-F]+$ ]] || echo $((16#$v)); }
before=$(bytes)
[ -n "$before" ] || stop "cannot read the size of $p"
known=$incomplete
mkdir -p "$(dirname "$record")" && echo "$mode $slot $image_sum" > "$record" || stop "cannot write $record"
incomplete=1
# The subshell keeps the message after Ctrl-C out of /dev/null.
(LIMIT=60 fb_ resize-logical-partition "$p" "$size") > /dev/null 2>&1 || true
now=$(bytes)
if [ "$now" != "$size" ]; then
    [ "$now" = "$before" ] || die "resizing $p ended in an unknown state"
    [ -n "$known" ] || { incomplete=''; rm -f -- "$record"; }
    stop "$p cannot take $size bytes. Delete leftover *-cow partitions (docs/install.md)"
fi
LIMIT=${WRITE_LIMIT:-1800} fb_ flash "$p" "$image" || die "writing failed"
incomplete=''
rm -f -- "$record"
echo "written: build $number to $p"
if [ "$mode" = first-install ]; then
    echo "The phone stays in fastbootd. Before the first start, erase the old data:"
    printf '    %s\n' "${wipe[@]}" "fastboot reboot"
elif [ "$mode" = resume ]; then
    echo "Start it with 'fastboot reboot'. If this was a first install, erase the old data before:"
    printf '    %s\n' "${wipe[@]}"
else
    fb_ reboot > /dev/null 2>&1 || echo "run: fastboot reboot"
    echo "restarting. The first start takes longer. Then: adb shell getprop ro.build.version.incremental   # $number"
    echo "If the phone offers 'Factory data reset', choose 'Try again' and see docs/install.md."
fi
