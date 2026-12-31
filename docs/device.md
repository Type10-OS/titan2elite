# Device facts

For firmware V02.00.09.

| Item | Value |
|---|---|
| SoC | MediaTek MT6878 (Dimensity 7400: 4 cores at 2.6 GHz, 4 at 2.0 GHz), arm64 only |
| Board / product | `G72BoardV1` / `Titan_2` (same product name as the Titan 2) |
| Display | 1080x1200 |
| Android | 17 (SDK 37), security patch 2026-09-05 |
| NFC | TMS THN31. The antenna is at the raised camera area |
| Infrared, FM radio | The phone has an infrared transmitter and an FM receiver |
| Vendor API level | 34 (Android 14 vendor), Treble enabled. A system image must ship the VNDK 34 APEX |
| Kernel | 6.1.172 `android14` GKI, prebuilt; no source from Unihertz is known |
| Partitions | A/B, virtual A/B with compression, dynamic partitions in `super` |
| Boot chain | `boot`, `init_boot`, `vendor_boot`, `dtbo`, `vbmeta`, `vbmeta_system`, `vbmeta_vendor`. What a system image has to respect: [build.md](build.md#verified-boot) |
| Bootloader | Can be unlocked. USB ID `0e8d:201c`; fastbootd has `18d1:4ee0` |

## Input devices

| Name | Role |
|---|---|
| `TitanKey` | Keyboard matrix (vendor/product `2533:2533`), driver `aw9523_key.ko`. Reports keys only |
| `touchPad` | Touch surface over the keyboard, driver `kb_touchpad` |
| `fts_ts` | Touchscreen, driver `FT3383.ko` |
| `mtk-pmic-keys` | Power key, and the programmable side key with scan code 249 |

The key layout, character map and input device configuration live in `/system`, so a replacement system image loses them. Those of Type10 OS are in `rom/vendor/t2e/input`.

- The stock `TitanKey.kl` uses two keycodes that AOSP does not define: `AGUI_SYM` (scan code 253) and `FUNC3` (251, Fn).
- Stock classifies `touchPad` as a touchscreen and relies on vendor apps (`com.agui.*`) for scrolling and key rewriting.
- The fingerprint sensor is in the power button. The HAL declares a rear sensor.
- The fingerprint HAL counts rejected touches itself. Five in a row start a 30-second lockout. Its timer stops while the phone sleeps, so it can last longer; the PIN ends it at once.

## Keyboard backlight

Driver `agold,keypad-led` (AW36404). Brightness is `/sys/devices/platform/keypad_led/keyled_brightness`, range 0 to 100, writable by `system`. It is not an LED class device, so AOSP's lights service does not see it. The driver has 19 steps, turns the light off below 11 and never changes it by itself, not even when the display turns off.

## Bootloader

Fastboot product `g72_dfl_tee`.

These two points are not tested with V02.00.09:

- Unlock: enable OEM unlocking, `adb reboot bootloader`, `fastboot flashing unlock`. Wipes the phone.
- The confirmation prompt lasts five seconds and is answered with the **programmable side key**, not Volume Up as the prompt says. The bootloader does not read the volume buttons.

`fastboot flashing unlock` ends in `OKAY` even if the key was not pressed in time. Only `fastboot getvar unlocked` tells the result: `unlocked: yes`.

`fastboot reboot fastboot` goes from the bootloader straight to fastbootd. Neither state offers Microsoft's USB descriptors, so Windows does not choose the driver from them.

From the [Luma](https://github.com/SimplyLuma/luma/tree/devices/titan2elite) install notes, not tested:

- There is no key combination for fastboot; use `adb reboot bootloader`.
- Flashing uses standard fastboot; `fastboot boot` is not supported.
- A `boot` image without an AVB hash footer can brick the phone.
- Never write `preloader`, `lk`, `tee`, `seccfg`, `nvram`, `nvdata`, `nvcfg`, `proinfo`, `protect1/2` or `modem`: a mistake can make the phone unusable for good or lose its calibration data.

## Firmware updates

Updates come from the Adups service (`com.agui.update`, server `fota5p.adups.com`); Unihertz publishes no download. The package of V02.00.09 holds a complete image of every updatable partition. Its address and checksum are in [install.md](install.md#get-the-stock-image); `scripts/payload-info.py` lists and extracts the images.

An update can leave `*-cow` partitions in the super metadata. They are unused once `snapshot-update-status` is `none`.

To install a downloaded package on the stock system:

- Recovery refuses it: `adb reboot sideload` ends with "OTA updates are disabled in recovery".
- The updater installs it: copy the ZIP to `Download`, open *Settings > About phone > System update*, choose **Local updates** in the menu at the top right and pick the file. No network is needed, and the phone permission it asks for can be declined.

## Related projects

| Project | Use |
|---|---|
| [SimplyLuma/luma](https://github.com/SimplyLuma/luma/tree/devices/titan2elite) | Fedora on a mainline kernel. Unlock steps, bootloader constraints, hardware inventory, key matrix |
| [pkb-rocks/plektra](https://github.com/pkb-rocks/plektra) | Keyboard input method, included in the image. Recognises the phone by the board name `G72` |
| UBports' `kernel-unihertz-mt6878-device-modules` and `kernel-unihertz-mt6878-modules` | Published source of kernel modules for the Titan 2 |
| Motorola and Volla MT6878 sources, LineageOS for the CMF Phone 1 (`Tetris`) | Device trees and kernel modules for the same SoC |
