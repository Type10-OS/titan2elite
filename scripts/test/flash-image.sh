#!/bin/bash
# Offline tests of flash-image.sh with fake adb and fastboot and small throwaway images.
# Usage: scripts/test/flash-image.sh [AVBTOOL]
#   AVBTOOL   external/avb/avbtool.py in a source tree: real signatures, and two more tests with the public test keys.
#             Without it a stand-in is used
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd); script=$here/../flash-image.sh
export AVBTOOL=${1:-$here/bin/avbtool.py} ADB=$here/bin/adb FASTBOOT=$here/bin/fastboot POLL=0 WAIT=2 TIMEOUT=6
W=$(mktemp -d); trap 'rm -rf -- "$W"' EXIT
export FAKE=$W/fake XDG_STATE_HOME=$W/state
avb() { python3 -I -B "$AVBTOOL" "$@"; }

# mkimg NAME AVB-KEY CERT-HEX TAGS NUMBER DATE PATCH SDK
mkimg() {
    local t=$W/tree; rm -rf -- "$t"
    mkdir -p "$t/system/etc/selinux" "$t/system/system_ext/etc/init/config"
    [ "$1" = noskip ] || echo /product > "$t/system/system_ext/etc/init/config/skip_mount.cfg"
    [ "$1" != metafix ] || { mkdir -p "$t/system/etc/init"; echo "on early-init" > "$t/system/etc/init/00-fix-metadata.rc"; }
    echo "<policy><signer signature=\"$3\"><seinfo value=\"platform\" /></signer></policy>" > "$t/system/etc/selinux/plat_mac_permissions.xml"
    [ "$1" != adbkeys ] || { mkdir -p "$t/system/product/etc/security"; echo key > "$t/system/product/etc/security/adb_keys"; }
    printf '%s\n' "ro.adb.secure=1" "ro.build.flavor=${FLAVOR:-lineage_titan2elite}-user" "ro.build.tags=$4" "ro.build.version.incremental=$5" \
        "ro.build.date.utc=$6" "ro.build.version.security_patch=$7" "ro.build.version.sdk=$8" "ro.build.version.sdk=$8" > "$t/system/build.prop"
    mkdir -p "$t/system/product/etc"
    echo "ro.adb.secure=${SECURE:-1}" > "$t/system/system_ext/etc/build.prop"
    mke2fs -q -t ext4 -O ^has_journal -b 4096 -d "$t" "$W/$1.img" 4M
    [ -z "$2" ] || avb add_hashtree_footer --image "$W/$1.img" --partition_name "${PART:-system}" --partition_size 8388608 \
        --hash_algorithm sha256 --do_not_generate_fec --key "$2" --algorithm SHA256_RSA2048
}
openssl genrsa -out "$W/own.pem" 2048 2> /dev/null; openssl rsa -in "$W/own.pem" -pubout -out "$W/own.pub" 2> /dev/null
openssl genrsa -out "$W/other.pem" 2048 2> /dev/null; openssl rsa -in "$W/other.pem" -pubout -out "$W/other.pub" 2> /dev/null
avb extract_public_key --key "$W/own.pem" --output "$W/own.bin"
R=release-keys C=3082000102030405
mkimg good "$W/own.pem" $C $R 200 2000 2027-01-05 37
mkimg sameno "$W/own.pem" $C $R 100 2000 2026-12-01 37
mkimg lowpatch "$W/own.pem" $C $R 200 2000 2026-11-01 37
mkimg lowsdk "$W/own.pem" $C $R 200 2000 2026-12-01 36
mkimg older "$W/own.pem" $C $R 90 900 2026-12-01 37
mkimg tags "$W/own.pem" $C test-keys 200 2000 2027-01-05 37
if [ $# = 1 ]; then
    testkey=$(dirname "$AVBTOOL")/test/data/testkey_rsa2048.pem
    openssl rsa -in "$testkey" -pubout -out "$W/test.pub" 2> /dev/null
    platform=$(openssl x509 -in "$(dirname "$AVBTOOL")/../../build/make/target/product/security/platform.x509.pem" -outform DER | od -An -v -tx1 | tr -d ' \n')
    mkimg cert "$W/own.pem" "$platform" $R 200 2000 2027-01-05 37
    mkimg avbtest "$testkey" $C $R 200 2000 2027-01-05 37
fi
mkimg noskip "$W/own.pem" $C $R 200 2000 2027-01-05 37
mkimg metafix "$W/own.pem" $C $R 200 2000 2027-01-05 37
mkimg nofooter "" $C $R 200 2000 2027-01-05 37
SECURE=0 mkimg openadb "$W/own.pem" $C $R 200 2000 2027-01-05 37
mkimg adbkeys "$W/own.pem" $C $R 200 2000 2027-01-05 37
PART=vendor mkimg vendor "$W/own.pem" $C $R 200 2000 2027-01-05 37
FLAVOR=other mkimg flavor "$W/own.pem" $C $R 200 2000 2027-01-05 37
cp "$W/good.img" "$W/broken.img"; printf X | dd of="$W/broken.img" bs=1 seek=3000000 conv=notrunc 2> /dev/null

reset() {
    rm -rf -- "$FAKE"; mkdir "$FAKE"
    echo adb > "$FAKE/mode"; echo SECRETSERIAL > "$FAKE/serial"; echo normal > "$FAKE/gsi"; echo 80 > "$FAKE/level"
    printf '%b' '\x30\x82\x00\x01\x02\x03\x04\x05APK Sig Block 42' > "$FAKE/framework"
    echo 16777216 > "$FAKE/size"; echo 99999999 > "$FAKE/room"
    printf '%s\n' ro.hardware=mt6878 ro.product.board=G72BoardV1 sys.boot_completed=1 ro.boot.verifiedbootstate=orange ro.boot.slot_suffix=_a \
        ro.build.flavor=lineage_titan2elite-user ro.build.tags=release-keys ro.build.version.security_patch=2026-12-01 \
        ro.build.version.sdk=37 ro.build.version.incremental=100 ro.build.date.utc=1000 > "$FAKE/props"
    printf '%s\n' is-userspace=yes product=Titan_2 unlocked=yes current-slot=a snapshot-update-status=none is-logical:system_a=yes battery-voltage=4000 > "$FAKE/vars"
}
set_() { sed -i "s|^$2=.*|$2=$3|" "$FAKE/$1"; }
pass=0 fail=0
# is NAME STATUS: counts a condition that the caller has just tested
is() { if [ "$2" = 0 ]; then pass=$((pass + 1)); echo "ok    $1"; else fail=$((fail + 1)); echo "FAIL  $1"; fi; }
# t NAME EXPECTED-STATUS EXPECTED-TEXT ARGS...   (state prepared by the caller; then reset)
# WRITES=1 allows writes, NOT=text must not appear, KEEP=1 keeps what the script saved for --resume
t() {
    local name=$1 want=$2 text=$3 out rc ok=1; shift 3
    # shellcheck disable=SC2086
    out=$(${RUN:-} "$script" "$@" 2>&1 < "${IN:-/dev/null}"); rc=$?
    [ $rc = "$want" ] || ok=''
    grep -qF -- "$text" <<< "$out" || ok=''
    [ -z "${NOT:-}" ] || ! grep -qF -- "$NOT" <<< "$out" || { ok=''; echo "text that must not appear: $NOT"; }
    ! grep -q SECRETSERIAL <<< "$out" || { ok=''; echo "serial shown"; }
    ! grep -q FORBIDDEN "$FAKE/log" 2> /dev/null || ok=''
    # Unless a write is expected, there must be none.
    [ -n "${WRITES:-}" ] || ! grep -qE 'fastboot (flash|resize|reboot)' "$FAKE/log" 2> /dev/null || { ok=''; echo "unexpected write"; }
    if [ -n "$ok" ]; then pass=$((pass + 1)); echo "ok    $name"; else fail=$((fail + 1)); echo "FAIL  $name (rc $rc, want $want: $text)"; sed 's/^/      /' <<< "$out"; fi
    cp "$FAKE/log" "$W/lastlog" 2> /dev/null; rm -f "$W/written.img"; cp "$FAKE/system_a.img" "$W/written.img" 2> /dev/null; reset
    [ -n "${KEEP:-}" ] || rm -rf -- "$XDG_STATE_HOME"
}
K="--key $W/own.pub"; reset
# Images. K holds two arguments.
# shellcheck disable=SC2086
{
t "check, good image, PEM key" 0 "check passed; nothing was changed" --check --update $K "$W/good.img"
t "check, key as avbtool blob" 0 "check passed" --check --update --key "$W/own.bin" "$W/good.img"
t "private key refused" 1 "is a private key" --check --update --key "$W/own.pem" "$W/good.img"
t "other AVB key" 1 "signed with another AVB key" --check --update --key "$W/other.pub" "$W/good.img"
if [ $# = 1 ]; then
    t "AVB test key" 1 "public AVB test key" --check --update --key "$W/test.pub" "$W/avbtest.img"
    t "platform test certificate" 1 "system certificate is a public test key" --check --update $K "$W/cert.img"
else
    echo "skip  AVB test key, platform test certificate: need AVBTOOL"
fi
t "test-keys tag" 1 "test keys (ro.build.tags)" --check --update $K "$W/tags.img"
t "no footer" 1 "no AVB footer" --check --update $K "$W/nofooter.img"
t "one changed byte" 1 "AVB verification failed" --check --update $K "$W/broken.img"
t "image of another partition" 1 "AVB verification failed" --check --update $K "$W/vendor.img"
t "other product" 1 "not Type10 OS" --check --update $K "$W/flavor.img"
t "skip_mount.cfg missing" 1 "skip_mount.cfg is missing" --check --update $K "$W/noskip.img"
t "00-fix-metadata.rc present" 1 "all data would be lost" --check --first-install $K "$W/metafix.img"
t "adb without asking" 1 "adb without asking" --check --first-install $K "$W/openadb.img"
t "built-in adb key" 1 "adb without asking" --check --first-install $K "$W/adbkeys.img"
# Phone
echo none > "$FAKE/mode"; t "no phone" 3 "No phone in adb" --check --update $K "$W/good.img"
echo 192.0.2.1:5555 > "$FAKE/serial"; t "phone over the network" 3 "by USB" --check --update $K "$W/good.img"
set_ props ro.product.board Titan2; t "other phone" 1 "not a Titan 2 Elite" --check --update $K "$W/good.img"
set_ props ro.boot.verifiedbootstate green; t "locked" 1 "bootloader is locked" --check --update $K "$W/good.img"
echo 20 > "$FAKE/level"; t "battery low" 3 "Battery at 20 %" --check --update $K "$W/good.img"
printf 'running\ninstalled\nenabled\n' > "$FAKE/gsi"; t "update from a DSU" 3 "The phone runs a DSU" --check --update $K "$W/good.img"
printf 'installed\nenabled\n' > "$FAKE/gsi"; t "DSU enabled" 3 "A DSU is enabled" --check --update $K "$W/good.img"
printf 'installed\ndisabled\n' > "$FAKE/gsi"; t "DSU disabled" 0 "check passed" --check --update $K "$W/good.img"
printf 'running\ninstalled\nenabled\n' > "$FAKE/gsi"; t "first install from a DSU" 0 "fastboot -w" --check --first-install $K "$W/good.img"
set_ props ro.build.flavor other-userdebug; t "update over another system" 3 "not Type10 OS" --check --update $K "$W/good.img"
t "lower security patch" 1 "older security patch" --check --update $K "$W/lowpatch.img"
t "lower security patch, --older" 1 "older security patch" --check --update --older $K "$W/lowpatch.img"
t "lower Android version" 1 "older Android version" --check --update $K "$W/lowsdk.img"
t "same build number" 1 "same build number" --check --update $K "$W/sameno.img"
t "older image" 1 "older than the running system" --check --update $K "$W/older.img"
t "older image, --older" 0 "check passed" --check --update --older $K "$W/older.img"
t "same platform key" 0 "has the same platform key" --check --update $K "$W/good.img"
echo "other APK Sig Block 42" > "$FAKE/framework"; t "other platform key" 3 "another platform key" --check --update $K "$W/good.img"
rm "$FAKE/framework"; t "platform key not readable" 0 "was not compared" --check --update $K "$W/good.img"
# Flashing
echo no > "$W/no"; IN=$W/no t "not confirmed" 1 "stopped" --update $K "$W/good.img"
export YES=1
WRITES=1 t "update" 0 "written: build 200 to system_a" --update $K "$W/good.img"
cmp -s "$W/good.img" "$W/written.img"; is "image arrived unchanged" $?
echo "      calls: $(grep -vE 'getvar|adb shell|get-|start-server|devices' "$W/lastlog" | sed "s|$W/||" | paste -sd ';')"
printf 'running\ninstalled\nenabled\n' > "$FAKE/gsi"; WRITES=1 t "first install" 0 "stays in fastbootd" --first-install $K "$W/good.img"
! grep -q 'fastboot reboot' "$W/lastlog"; is "first install does not restart" $?
FB_SERIAL=OTHER t "another phone in fastboot" 1 "not the phone that was checked" --update $K "$W/good.img"
touch "$FAKE/two"; t "two phones in fastboot" 1 "more than one phone" --update $K "$W/good.img"
set_ vars current-slot b; t "slot changed" 1 "slot changed" --update $K "$W/good.img"
set_ vars snapshot-update-status merging; t "firmware update unfinished" 1 "update is not finished" --update $K "$W/good.img"
echo 4194304 > "$FAKE/size"; echo 5000000 > "$FAKE/room"; WRITES=1 NOT="no complete system" t "no room in super" 1 "cannot take" --update $K "$W/good.img"
! grep -q 'fastboot flash' "$W/lastlog"; is "nothing flashed after a failed resize" $?
# Continuing a write
F() { echo fastbootd > "$FAKE/mode"; }
again="run this again with --resume"
touch "$FAKE/lost"; WRITES=1 t "phone lost after the resize" 1 "$again" --update $K "$W/good.img"
touch "$FAKE/flashhang"; WRITE_LIMIT=1 WRITES=1 t "write hangs" 1 "$again" --update $K "$W/good.img"
echo flash > "$FAKE/ctrlc"; RUN="setsid -w" WRITES=1 t "Ctrl-C while it writes" 130 "$again" --update $K "$W/good.img"
echo resize-logical-partition > "$FAKE/ctrlc"; RUN="setsid -w" WRITES=1 t "Ctrl-C while it resizes" 130 "$again" --update $K "$W/good.img"
! grep -q 'fastboot flash' "$W/lastlog"; is "nothing flashed after Ctrl-C" $?
touch "$FAKE/flashfail"; KEEP=1 WRITES=1 t "write fails" 1 "$again" --update $K "$W/good.img"
F; KEEP=1 t "resume with another image" 1 "was of another image" --resume $K "$W/older.img"
F; set_ vars current-slot b; KEEP=1 t "resume in another slot" 1 "slot changed" --resume $K "$W/good.img"
F; set_ vars unlocked no; NOT="returns to Android" KEEP=1 t "resume stops: still incomplete" 1 "$again" --resume $K "$W/good.img"
F; echo 5000000 > "$FAKE/room"; KEEP=1 WRITES=1 t "resume, no room" 1 "$again" --resume $K "$W/good.img"
F; echo OTHERPHONE > "$FAKE/serial"; KEEP=1 t "another phone has nothing to continue" 0 "check passed" --check --resume $K "$W/older.img"
F; KEEP=1 WRITES=1 NOT="no complete system" t "resume an update" 0 "restarting" --resume $K "$W/good.img"
cmp -s "$W/good.img" "$W/written.img"; is "image arrived unchanged after resume" $?
[ -z "$(find "$XDG_STATE_HOME" -type f)" ]; is "nothing left to continue" $?
touch "$FAKE/flashfail"; KEEP=1 WRITES=1 t "first install, write fails" 1 "$again" --first-install $K "$W/good.img"
F; WRITES=1 t "resume a first install" 0 "Before the first start, erase the old data" --resume $K "$W/good.img"
! grep -q 'fastboot reboot' "$W/lastlog"; is "resumed first install does not restart" $?
# A phone that does not start: nothing saved
F; WRITES=1 t "resume" 0 "written: build 200" --resume $K "$W/good.img"
F; set_ vars battery-voltage 3500; t "resume, battery low" 1 "charge it first" --resume $K "$W/good.img"
F; t "resume check, real slot shown" 0 "flash system_a" --check --resume $K "$W/good.img"
F; set_ vars product SOME_OTHER; t "resume, other phone" 1 "does not report the product" --resume $K "$W/good.img"
F; set_ vars unlocked no; t "resume check, locked" 1 "bootloader is locked" --check --resume $K "$W/good.img"
F; set_ vars snapshot-update-status merging; t "resume check, update unfinished" 1 "update is not finished" --check --resume $K "$W/good.img"
F; set_ vars battery-voltage ""; t "resume, no voltage" 1 "cannot read the battery voltage" --resume $K "$W/good.img"
F; set_ vars battery-voltage ""; MIN_MV=0 WRITES=1 t "resume, no voltage, MIN_MV=0" 0 "written: build 200" --resume $K "$W/good.img"
t "resume, not in fastbootd" 3 "No phone in fastbootd" --resume $K "$W/good.img"
unset YES
}
echo "$pass passed, $fail failed$([ $# = 1 ] || echo ", 2 skipped")"; [ $fail = 0 ]
