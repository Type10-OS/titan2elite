# Build

The result is `system.img`: Type10 OS, an unofficial LineageOS 24.0 for the Titan 2 Elite, product `lineage_titan2elite`. What it adds is in [vendor/t2e](../rom/vendor/t2e/README.md) and [device](../rom/device/unihertz/titan2elite-common/README.md).

## Requirements

- x86-64 Linux. Google recommends 64 GB RAM; with less, add swap. `build.sh` limits the jobs that need much memory. The first build takes many hours, a rebuild much less.
- About 400 GB on a Linux file system.
- `git-lfs`, `ccache`, `rsync`, `curl`, `unzip`, `python3`, `bubblewrap`, and `openssl` for making keys. The JDK is part of the source tree.

## Sources

| Piece | Source |
|---|---|
| LineageOS | Manifest branch `lineage-24.2`, currently the same commit as `lineage-24.0` (`android-17.0.0_r1`) |
| Type10 OS repositories | `rom/type10_manifest.xml`, pinned: [open-physical-keyboard](https://github.com/Type10-OS/open-physical-keyboard), the keyboard software and patches for it, and [open-mediatek-ims](https://github.com/Type10-OS/open-mediatek-ims), the service for calls over LTE |
| Patches | `rom/patches`, one folder for each project of the source tree |
| APKs | microG and Plektra, pinned in `rom/vendor/t2e/fetch-prebuilts.sh` |

## Steps

Run in an empty build directory, with `R` set to the full path of this repository's `rom/`:

```sh
mkdir bin lineage
curl -o bin/repo https://storage.googleapis.com/git-repo-downloads/repo
cp $R/sync.sh bin/
(cd lineage && python3 ../bin/repo init -u https://github.com/LineageOS/android.git -b lineage-24.2 --depth=1 --git-lfs)
mkdir -p lineage/.repo/local_manifests
cp $R/type10_manifest.xml lineage/.repo/local_manifests/type10.xml
bin/sync.sh                                    # resumable
$R/assemble-patches.sh patches && export PATCHES=$PWD/patches
$R/apply-patches.sh --check lineage && $R/apply-patches.sh lineage
$R/install-vendor.sh lineage
$R/build.sh lineage nothing                    # analysis only; finds module errors early
export VARIANT=user KEYS=dir                   # keys: see below
$R/build.sh lineage selinux_policy             # policy tests that the image alone does not run
$R/build.sh lineage                            # lineage/out/target/product/titan2elite/system.img
```

For a later build in the same directory, first run `PATCHES=$PWD/patches $R/apply-patches.sh --reset lineage` with the patches of the last build. Then delete `patches` and repeat the steps from the copy of `type10_manifest.xml` on.

To use a new version of open-physical-keyboard or open-mediatek-ims, change its `revision` in `rom/type10_manifest.xml`. `install-vendor.sh` refuses a tree with a different revision, because the patches and the code must match. To build from local copies, for example during development, put both repositories side by side in one folder and run this command once; the scripts then need no change:

```sh
git config --global url."/path/to/folder/".insteadOf https://github.com/Type10-OS/
```

## Signing keys

`KEYS=dir` signs the image with your own keys; the directory is mounted into the tree for that build only. Without `KEYS` the image carries the public test keys and must not be installed permanently. To make the keys once, in the build directory:

```sh
mkdir -p lineage/vendor/lineage-priv
cp -r lineage/lineage/scripts/lineage-priv-template lineage/vendor/lineage-priv/keys
(cd lineage/vendor/lineage-priv/keys && ./keys.sh)   # works only at this place; needs openssl
chmod -R go= lineage/vendor/lineage-priv/keys
mv lineage/vendor/lineage-priv/keys dir              # the directory for KEYS, outside the source tree
```

It then holds `keys.mk`, `Android.bp`, `avb.pk8`, and a `.pk8` and `.x509.pem` file for each other key, such as `testkey`, `platform` and `com.android.wifi.certificate.override`. LineageOS signs with `testkey`, which is your own key here; `releasekey` is a link to it.

Keep the keys out of git, readable by their owner only, with an encrypted backup. Changing or losing them means wiping the phone at the next update.

Each APEX also contains a payload with a key of its own. If `KEYS` contains no such key, the build silently uses the public key from the source tree, and `check-user-image.sh` then fails. Create these keys once after the first build, then build again:

```sh
$R/../scripts/release/apex-keys.sh lineage lineage/out/target/product/titan2elite dir
```

It keeps existing keys. Run it again when a new Android version brings more modules. According to the source code, an update from an image with public payload keys keeps the data; this is not tested.

## Name

*About phone* shows the version as `24-DATE-UNOFFICIAL-Type10-titan2elite`. A fork puts its own name in `TARGET_UNOFFICIAL_BUILD_ID` in `rom/device/unihertz/titan2elite/lineage_titan2elite.mk`.

## What must never change

Once an image is in use, changing any of these can make the phone's data unreadable or prevent the phone from starting:

| Fixed | Reason |
|---|---|
| `PRODUCT_BRAND`, `PRODUCT_MODEL`, `PRODUCT_NAME`, `DeviceName` and `DeviceProduct` in `lineage_titan2elite.mk` | The vendor's `teed` and KeyMint pass them to the trusted OS, which ties the keys of the data to them. "Titan 2" therefore stays, although it is the name of the other phone |
| The signing keys, except those of the APEX payloads | Android rejects an app or a module signed with a different key |
| The security patch level, which must never decrease | KeyMint cannot use existing keys under an older patch level |
| Package names: `org.t2e.keyboard`, `org.type10.keyboard`, `org.type10.mediatekims` | Android treats an app with a new package name as a different app, without the existing settings |

## Checks

- `scripts/bringup/check-user-image.sh system.img` checks a finished `user` image. It fails if the keyboard software or the calling service is missing, if Android could not load the key handler, if any part of MediaTek's closed calling app is present, and if an APEX payload has a public key. The last lines name every failure. It warns about programs without a licence text, which matters only if you pass the image on: see [release.md](release.md). Passing says nothing about the licences of the other parts: read [THIRD-PARTY.md](../THIRD-PARTY.md) and the [README](../README.md#licence) before you publish an image. Without `VENDOR` the result is INCOMPLETE, not PASSED: extract `vendor.img` from the full update package with `scripts/payload-info.py`, unpack it with `lineage/out/host/linux-x86/bin/fsck.erofs --extract=DIR vendor.img`, and set `VENDOR=DIR/etc/selinux`. The last line names the SHA-256 of the image it is valid for; `flash-image.sh` prints the same sum.
- `scripts/bringup/try-image.sh` installs an image next to the flashed system through Dynamic System Updates (DSU) and starts it once: see [below](#try-an-image-without-installing-it).
- `scripts/test/all.sh` runs every check of this repository that needs neither a phone nor a source tree, in a sandbox: tests of the scripts, `shellcheck` if installed, and the tracked files. `scripts/test/flash-image.sh AVBTOOL` repeats the tests of the flashing script with real signatures.

In a `user` build, adb is off until enabled on the phone and asks before it accepts a computer.

## Images you build yourself

On Linux, `scripts/flash-image.sh` checks the signature, the build and the phone, and writes only `system` of the current slot; `--check` changes nothing. It refuses an image built with `ADB_OPEN`. The [requirements](install.md#requirements) apply here too. [Unlock the bootloader](install.md#2-unlock-the-bootloader) first, and have the [stock image](install.md#get-the-stock-image) ready.

Install `adb`, `fastboot`, `python3`, `openssl` and `e2fsprogs`. After a firmware update, first remove its leftovers as in [install.md](install.md#3-install-type10-os).

```
export AVBTOOL=.../external/avb/avbtool.py
KEY=avb.avbpubkey      # the public half of the key you signed with
python3 $AVBTOOL extract_public_key --key KEYS/avb.pk8 --output $KEY
```

### First install with the script (erases everything)

1. `scripts/flash-image.sh --check --first-install --key $KEY system.img`
2. `scripts/flash-image.sh --first-install --key $KEY system.img`. It restarts the phone into fastbootd; replug the cable if it is not found within a minute. If a system does not start, reach fastbootd through recovery (*Enter fastboot*) and use `--resume` instead. In this mode the script cannot tell a Titan 2 from a Titan 2 Elite.
3. Erase the old data and start: `fastboot gsi wipe` for a trial system (DSU), where *No GSI is installed* is a normal answer, then `fastboot -w` and `fastboot reboot`.
4. Turn on USB debugging. Before setting anything up, check that data survives: `adb shell cat /proc/mounts` must show `/metadata` as `f2fs`, not `tmpfs`. Then set a PIN, copy a file to the phone and restart: the PIN must open the phone, and the file must still be there.

### Update with the script (keeps apps and data)

`scripts/flash-image.sh --update --key $KEY system.img`, without `-w`. The script refuses an image with a lower security patch or Android version, with the same build number, of another product, or signed with another key than the running system: the data would be lost or the update ignored. The signers of Plektra and microG must also stay the same. Keep every flashed image: the previous one is the way back, as long as its security patch is not older. Under an older one the data can become unreadable, and `--resume` does not check this. While the system runs, going back needs `--update --older`.

Replug the cable only while the script waits for fastbootd, never while it writes. If a write is cut off, the data is safe but the system is incomplete: stay in fastbootd, replug, and run the script with `--resume` instead of `--update` and with the same image. It continues only with the image and slot it had begun with, and ends as `--update` would. After a first install that was cut off, it prints the steps for erasing again. If `fastboot getvar current-slot` answers with something other than `a` or `b`, the replies are out of step: replug again first.

### Try an image without installing it

Dynamic System Updates (DSU) runs the image from the data partition and leaves the installed system in place. It needs an unlocked bootloader (unlocking erases the phone), USB debugging, and free space for the image twice plus 18 GiB. Back up the data of the installed system first: both systems share the storage of the trusted OS.

1. `scripts/bringup/try-image.sh --check system.img` checks the image and the phone.
2. `scripts/bringup/try-image.sh system.img` copies the image and starts the install; confirm it on the phone.
3. When the notification reports ready, tap *Restart* in it.

The image starts once. Every later start, also after a crash, is the installed system again. If the image does not start:

1. Wait 10 minutes, then hold the power key to restart. In the bootloader use `fastboot reboot`; in recovery *Reboot system now* or *Try again*. Do not choose *Factory data reset*: it erases the data of the installed system.
2. In the installed system, before any further restart, read the log of the failed start with `adb shell logcat -L -b all -d`, and that of the kernel with `adb shell cat /sys/fs/pstore/console-ramoops-0`. Both contain identifiers: do not publish them.
3. If the trial system starts again, use `adb reboot fastboot`, then `fastboot gsi disable`.

These steps for a failed start are not tested.

## Verified boot

No verified-boot partition has to change:

- The bootloader checks `vbmeta`, which hashes `dtbo`, `init_boot` and `vendor_boot` and chains `boot`, `vbmeta_system` and `vbmeta_vendor`.
- `system` is checked later, by Android's first-stage init. Its fstab entry carries `avb_keys=` (the GSI keys), so init first looks for a verity footer on the partition itself and falls back to `vbmeta_system` only if there is none. On an unlocked phone an unknown or missing signature on that footer is allowed. `rom/build.sh` writes such a footer.
- The image ships `skip_mount.cfg`, so stock `product` and `system_ext` are not mounted over it.

With the stock `vbmeta` in place, `vendor_dlkm`, `system_dlkm` and `vendor_boot` cannot be replaced, and `product` and `system_ext` cannot be separate partitions: `vbmeta` holds their digests, and first-stage mount fails on a mismatch. This follows from the boot code and images; it is not tested.

## Design decisions

- **Calls over LTE.** Android includes no implementation that works with this modem, and MediaTek's app is closed source. OpenMediatekIms replaces it: see [vendor/t2e](../rom/vendor/t2e/README.md#calls-over-lte). Without such a service, calls work only over 2G and 3G, and not at all where the operator has shut these networks down.
- **microG.** GmsCore and FakeStore are presigned prebuilts. LineageOS allows signature spoofing only in `userdebug` builds; a patch extends this to `user`.
- **App store and updater.** None in the image. An update is a new image, flashed without a wipe.
- **Keyboard surface.** Android ignores the raw device (`excluded-input-devices.xml`); `opkd` reads it in its own SELinux domain. No domain is permissive.
