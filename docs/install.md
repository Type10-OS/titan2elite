# Install

Type10 OS comes as a finished image, installed from a computer with a few commands. See also [update](#update-a-release-keeps-apps-and-data), [return to stock](#return-to-stock-erases-everything) and [help](#help). For an image that you built, see [build.md](build.md#images-you-build-yourself).

## Requirements

- **Phone:** a Titan 2 Elite with QWERTY keyboard and firmware V02.00.09, not a Titan 2 or a Titan 2 Elite Pro.
- **Computer:** Windows, macOS or Linux, with 4 GB of free space. The installation has been tested from Linux, except for unlocking with firmware V02.00.09; [test reports](../CONTRIBUTING.md#test-a-pre-release) from Windows and macOS are especially welcome.
- **Cable:** a USB data cable, connected without a hub.

You install Type10 OS at your own risk:

- The installation erases the phone.
- The bootloader stays unlocked, so someone with the phone in hand can replace the system. The phone can show a warning about this at every start. If the bootloader is locked while Type10 OS is installed, the phone does not start.
- Write only the `system` partition. A mistake with another one can make the phone permanently unusable.
- If a system does not start and the menu described under [Help](#help) does not appear either, there is no known way to recover the phone, because it has no key combination for fastboot.
- Calls over LTE can depend on the operator. Emergency calls are not verified. Wi-Fi calling and eSIM management are not supported yet; the [README](../README.md#contribute) lists open tasks and known issues.

## Install

### 1. Prepare

1. Check the firmware version in *Settings > About phone*. Update an older one under *System update*, then keep the phone on for some minutes so that the update can finish. With a newer one, install only if the release notes name it.
2. Back up your data and charge the phone above 50 %. Optionally, [get the stock image](#get-the-stock-image) now, so that a return to stock does not depend on Unihertz's server.
3. In *About phone*, tap *Build number* seven times. Then turn on *OEM unlocking* and *USB debugging* in *Settings > System > Developer options*.
4. On the computer, download `Type10-OS-…-titan2elite.zip` from the [release page](https://github.com/Type10-OS/titan2elite/releases) and Google's [platform-tools](https://developer.android.com/tools/releases/platform-tools) for your system. Unpack both and move `system.img` into the folder `platform-tools` that contains `adb`.
5. Open a command line in that folder:
   - **Windows:** type `cmd` into the address bar of the folder and press Enter.
   - **macOS:** right-click the folder, then *Services > New Terminal at Folder*.
   - **Linux:** open a terminal in the folder.
6. Connect the phone.

To check the download, enter this in the folder of the ZIP, with the real name of the file: `certutil -hashfile FILE.zip SHA256` on Windows, `shasum -a 256 FILE.zip` on macOS, `sha256sum FILE.zip` on Linux. The result must match the one in `SHA256SUMS` of the release.

Enter the commands below one line at a time, each after the previous one has finished. On macOS and Linux, commands within the text need `./` in front as well.

### 2. Unlock the bootloader

Windows:

```
adb reboot bootloader
```

macOS and Linux:

```
./adb reboot bootloader
```

If the phone asks whether to allow USB debugging, accept and enter the line again. It then restarts into the bootloader.

The next line erases the phone. After entering it, press the red side key below the power key within five seconds. The phone asks for Volume Up instead, but that key has no effect.

Windows:

```
fastboot flashing unlock
fastboot getvar unlocked
```

macOS and Linux:

```
./fastboot flashing unlock
./fastboot getvar unlocked
```

The answer to the second line must be `unlocked: yes`. If it is `no`, the key was not pressed in time: repeat the first line, which ends in `OKAY` even then. If the answer stays `no` or the first line ends in `FAILED`, enter `fastboot reboot`, check that *OEM unlocking* is on, and begin this step again.

If a line waits without an answer on Windows, see [Windows does not find the phone](#windows-does-not-find-the-phone).

### 3. Install Type10 OS

Windows:

```
fastboot reboot fastboot
fastboot getvar snapshot-update-status
```

macOS and Linux:

```
./fastboot reboot fastboot
./fastboot getvar snapshot-update-status
```

The phone shows a menu titled *fastbootd*. If the computer still waits for the phone a minute later, reconnect the cable; on Windows, fastbootd can need [its own driver](#windows-does-not-find-the-phone).

The second line must answer `none`. With another answer, the last firmware update has not finished: enter `fastboot reboot`, finish the setup assistant and keep the phone on for some minutes. Then turn on *USB debugging* again as in [Prepare](#1-prepare), enter `adb reboot fastboot` and repeat the second line.

Only after the answer `none`, continue:

Windows:

```
for %s in (a b) do @for %p in (system system_ext product vendor vendor_dlkm system_dlkm odm_dlkm) do @fastboot delete-logical-partition %p_%s-cow
fastboot flash system system.img
```

macOS and Linux:

```
for p in {system,system_ext,product,vendor,vendor_dlkm,system_dlkm,odm_dlkm}_{a,b}-cow; do ./fastboot delete-logical-partition $p; done
./fastboot flash system system.img
```

The first line removes leftovers of the last firmware update, which take up space. It answers `OKAY` for each name, whether or not there was something to remove. The second line writes the system. This takes a few minutes; keep the cable connected.

The message *Invalid sparse file format* is normal. Continue if no line says `FAILED`; otherwise see [Writing was cut off](#writing-was-cut-off).

Windows:

```
fastboot -w
fastboot reboot
```

macOS and Linux:

```
./fastboot -w
./fastboot reboot
```

This erases the old data and starts Type10 OS. Messages about `cache` and a raw file system are normal. The first start takes up to 10 minutes. If the phone stays in the menu, choose *Reboot system now*.

## Update a release (keeps apps and data)

The release notes say whether an update keeps apps and data. Back up first, move the new `system.img` into `platform-tools`, turn on *USB debugging* and connect the phone. If it asks whether to allow USB debugging, accept and enter the first line again.

Windows:

```
adb reboot fastboot
fastboot flash system system.img
```

macOS and Linux:

```
./adb reboot fastboot
./fastboot flash system system.img
```

If no line says `FAILED`, restart with `fastboot reboot`; otherwise see [Writing was cut off](#writing-was-cut-off). `fastboot -w` would erase everything and is left out.

The previous image can be written back in the same way if its security patch is not older. Firmware updates from Unihertz arrive only on the stock system.

## Return to stock (erases everything)

This needs the [stock `system` image](#get-the-stock-image) in the firmware version that was on the phone before Type10 OS. Back up, put the image into `platform-tools` as `stock.img`, turn on *USB debugging* and connect the phone. If it asks whether to allow USB debugging, accept and enter the first line again.

Windows:

```
adb reboot fastboot
fastboot flash system stock.img
```

macOS and Linux:

```
./adb reboot fastboot
./fastboot flash system stock.img
```

If no line says `FAILED`, erase the data with `fastboot -w` and restart with `fastboot reboot`; otherwise see [Writing was cut off](#writing-was-cut-off).

Leave the bootloader unlocked: locking it again has not been tested.

### Get the stock image

The complete package of V02.00.09 (3.5 GB, and another 5 GB when extracted) is available from the server of Unihertz's update service; this project is not permitted to redistribute it.

1. Download the package:
   `http://cloudflare.mayitek.com/ota/root_data02_2/agold/agold_mt6878_16.0/Titan%202/en-US/other/Titan%202%20Elite_V02.00.09-20261120/2026120309540521495.zip`
2. The connection is not encrypted, so compare the SHA-256 as in [Prepare](#1-prepare). It must be
   `79feabd6d9530ddcf123ff4470e76432cbe29c168b0e97f3d5e9b1cfa37f7713`.
3. Install [Python](https://www.python.org/downloads/) if it is missing, and save [payload-info.py](../scripts/payload-info.py) (*Download raw file*) in the folder of the package.
4. Open a command line in that folder and extract the images, which takes a while:
   - Windows: `py payload-info.py 2026120309540521495.zip stock`
   - macOS and Linux: `python3 payload-info.py 2026120309540521495.zip stock`
5. Copy `system.img` from the new folder `stock` to `platform-tools` as `stock.img`.

## Help

The steps under *Writing was cut off* and *The new system does not start* have not been tested.

### Windows does not find the phone

Windows can need a driver for each state of the phone: Android, bootloader and fastbootd. If `adb` finds no phone or a `fastboot` line waits without an answer, press Ctrl+C and install the driver:

1. Download and unpack [Google's USB driver](https://developer.android.com/studio/run/win-usb).
2. Right-click the Start button and open the *Device Manager*. Right-click the phone, which can be under *Other devices*, and choose *Update driver > Browse my computer*.
3. In fastbootd (USB ID `18d1:4ee0`), select the unpacked folder. In Android and in the bootloader, the phone has a USB ID of MediaTek (`0e8d`), which this driver does not list: choose *Let me pick > Show All Devices > Have Disk*, select `android_winusb.inf`, then *Android ADB Interface* for Android or *Android Bootloader Interface* for the bootloader.

This has not been confirmed on Windows yet; [reports](../CONTRIBUTING.md#test-a-pre-release) are welcome.

### Linux says "no permissions"

Install your distribution's package of udev rules for Android devices, for example `android-sdk-platform-tools-common` on Debian and Ubuntu or `android-udev` on Arch Linux. Then reconnect the cable.

### Writing was cut off

Leave the phone in fastbootd and do not restart it: its system is incomplete. Reconnect the cable, repeat the `fastboot flash` line and go on from there. If *Resizing* failed, first remove the leftovers as in [Install Type10 OS](#3-install-type10-os), again only after the answer `none`.

### The new system does not start

1. Wait 10 minutes.
2. If the phone shows *Can't load Android system*, choose *Try again*. *Factory data reset* erases all data; after a first install there is none to lose.
3. Reach fastbootd: with *Enter fastboot* in the menu of the phone, with `fastboot reboot fastboot` from the bootloader, or with `adb reboot fastboot`. There, write the previous image, if its security patch is not older, or [return to stock](#return-to-stock-erases-everything).

### Mobile data is on, but pages do not load

Turn airplane mode on and off. If it happens again, set *APN protocol* to *IPv4* in the settings of the access point.

## After the installation

- **Apps:** the image has no app store and no screen reader. [F-Droid](https://f-droid.org) is a store for open-source apps, among them screen readers and Aurora Store, which gets apps from Google Play.
- **Notifications:** many apps receive them only with device registration and push messages in microG. Both contact Google and are off at first.
